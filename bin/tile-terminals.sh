#!/usr/bin/env bash
# tile-terminals.sh — evenly tile all terminal windows across the largest monitor.
# X11 + wmctrl + xdotool. Written for Cinnamon/Muffin but generic.
# NB: no `set -e` — wmctrl/read calls can return non-zero harmlessly and we
# handle failures explicitly; aborting mid-layout would leave windows stranded.
set -uo pipefail

# --- config -------------------------------------------------------------
# WM_CLASS substrings that count as "a terminal" (case-insensitive).
TERM_CLASSES='gnome-terminal|kitty|konsole|xterm|alacritty|tilix|terminator|xfce4-terminal'
GAP=8                # pixels of breathing room between/around tiles
MONITOR="${TILE_MONITOR:-}"   # optional: force a monitor by name, e.g. TILE_MONITOR=DP-2
# ------------------------------------------------------------------------

# 1) Pick the target monitor (largest area, unless TILE_MONITOR is set).
read -r MX MY MW MH < <(
  xrandr --listmonitors | tail -n +2 | awk -v want="$MONITOR" '
    {
      name=$NF
      geo=$3                              # e.g. 2560/798x1080/334+1920+0
      gsub(/\/[0-9]+/,"",geo)             # strip the /mm parts -> 2560x1080+1920+0
      split(geo, a, /[x+]/)               # a[1]=W a[2]=H a[3]=X a[4]=Y
      w=a[1]; h=a[2]; x=a[3]; y=a[4]; area=w*h
      if (want != "") { if (name==want) { print x, y, w, h; exit } }
      else if (area > best) { best=area; bx=x; by=y; bw=w; bh=h }
    }
    END { if (want=="") print bx, by, bw, bh }
  '
)

# 1b) Intersect the monitor with _NET_WORKAREA so we never cover the panel.
# _NET_WORKAREA gives usable desktop bounds (panels already subtracted).
read -r WAX WAY WAW WAH < <(
  xprop -root _NET_WORKAREA | grep -o '[0-9][0-9, ]*' | tr ',' ' ' | awk '{print $1, $2, $3, $4}'
)
: "${WAX:=$MX}" "${WAY:=$MY}" "${WAW:=$MW}" "${WAH:=$MH}"
U_LEFT=$(( MX > WAX ? MX : WAX ))
U_TOP=$(( MY > WAY ? MY : WAY ))
M_RIGHT=$(( MX + MW )); WA_RIGHT=$(( WAX + WAW ))
M_BOT=$(( MY + MH ));   WA_BOT=$(( WAY + WAH ))
U_RIGHT=$(( M_RIGHT < WA_RIGHT ? M_RIGHT : WA_RIGHT ))
U_BOT=$(( M_BOT < WA_BOT ? M_BOT : WA_BOT ))

# Usable region (with a gap margin) that the grid must fit inside.
AX=$(( U_LEFT + GAP ))
AY=$(( U_TOP + GAP ))
AW=$(( U_RIGHT - U_LEFT - 2*GAP ))
AH=$(( U_BOT - U_TOP - 2*GAP ))

# 2) Collect terminal window IDs.
mapfile -t WINS < <(wmctrl -lx | grep -iE "\.($TERM_CLASSES)|($TERM_CLASSES)-server" | awk '{print $1}')
# broaden: also catch classes where the substring is anywhere in the WM_CLASS field
mapfile -t WINS < <(wmctrl -lx | awk -v pat="$TERM_CLASSES" 'tolower($3) ~ pat {print $1}')

N=${#WINS[@]}
if [ "$N" -eq 0 ]; then
  command -v notify-send >/dev/null && notify-send "Tile terminals" "No terminal windows found."
  echo "No terminal windows found." >&2
  exit 0
fi

# 3) Choose a grid whose cells are closest to a pleasant landscape aspect.
TARGET_ASPECT=150   # ~1.5, expressed x100 to stay integer
best_cols=1; best_score=999999
for ((cols=1; cols<=N; cols++)); do
  rows=$(( (N + cols - 1) / cols ))
  cw=$(( AW / cols )); ch=$(( AH / rows ))
  [ "$ch" -le 0 ] && continue
  aspect=$(( cw * 100 / ch ))
  diff=$(( aspect - TARGET_ASPECT )); [ "$diff" -lt 0 ] && diff=$(( -diff ))
  empty=$(( cols*rows - N ))
  score=$(( diff + empty*40 ))          # penalize wasted cells a bit
  if [ "$score" -lt "$best_score" ]; then best_score=$score; best_cols=$cols; fi
done
COLS=$best_cols
ROWS=$(( (N + COLS - 1) / COLS ))

CELL_W=$(( (AW - (COLS-1)*GAP) / COLS ))
CELL_H=$(( (AH - (ROWS-1)*GAP) / ROWS ))

# helper: read a window's current client geometry (as wmctrl reports) -> "X Y W H"
geom() { wmctrl -lG | awk -v id="$1" 'toupper($1)==toupper(id){print $3,$4,$5,$6; exit}'; }
# small settle: poll geometry a few times so we read the WM's result (no fixed sleep)
settle() { local id="$1" g; for _ in 1 2 3 4 5 6; do g=$(geom "$id"); [ -n "$g" ] && break; done; }

CUR_WS="$(wmctrl -d | awk '$2=="*"{print $1}')"

# 4) Calibrate the WM's constant placement offset. Window managers (Muffin here)
# apply a fixed shift/shrink to whatever geometry you request. Place one probe
# window at a safe mid-screen spot, measure request-vs-actual, and cancel it out.
probe="${WINS[0]}"
PX=$(( AX + 100 )); PY=$(( AY + 200 )); PW=500; PH=400
wmctrl -i -r "$probe" -b remove,maximized_vert,maximized_horz,fullscreen,hidden 2>/dev/null || true
wmctrl -i -r "$probe" -t "$CUR_WS" 2>/dev/null || true
wmctrl -i -r "$probe" -e "0,${PX},${PY},${PW},${PH}"
settle "$probe"
ax=""; ay=""; aw=""; ah=""; read -r ax ay aw ah < <(geom "$probe") || true; : "${ax:=$PX}" "${ay:=$PY}" "${aw:=$PW}" "${ah:=$PH}"
DX=$(( ax - PX )); DY=$(( ay - PY )); DW=$(( aw - PW )); DH=$(( ah - PH ))

# title-bar (top frame) height — assume uniform across terminals; read from probe
FT=$(xprop -id "$probe" _NET_FRAME_EXTENTS 2>/dev/null | grep -o '[0-9]\+' | sed -n '3p'); FT=${FT:-0}

# 5) Hold the top margin high enough that no compensated request goes negative
# (that's the one spot the WM clamps and the offset breaks). Reachable client
# top is ~DY, so the outer frame can't start above DY-FT. Re-fit rows/cells.
TOP_MIN=$(( DY - FT )); [ "$TOP_MIN" -lt "$GAP" ] && TOP_MIN=$GAP
if [ "$TOP_MIN" -gt "$AY" ]; then
  AH=$(( AH - (TOP_MIN - AY) ))
  AY=$TOP_MIN
fi
CELL_H=$(( (AH - (ROWS-1)*GAP) / ROWS ))

# 6) Place each window: aim the OUTER frame at its cell, request (target - offset).
i=0
for w in "${WINS[@]}"; do
  r=$(( i / COLS )); c=$(( i % COLS ))
  cx=$(( AX + c*(CELL_W + GAP) ))       # outer-frame target top-left
  cy=$(( AY + r*(CELL_H + GAP) ))
  # desired client geometry (frame occupies the cell; only a top title bar here)
  tcx=$cx;            tcy=$(( cy + FT ))
  tcw=$CELL_W;        tch=$(( CELL_H - FT ))
  # request = desired - measured offset, so the WM lands it exactly on target
  x=$(( tcx - DX ));  y=$(( tcy - DY ))
  ww=$(( tcw - DW )); wh=$(( tch - DH ))
  [ "$y" -lt 0 ] && y=0
  [ "$ww" -lt 120 ] && ww=120
  [ "$wh" -lt 80 ]  && wh=80

  wmctrl -i -r "$w" -b remove,maximized_vert,maximized_horz,fullscreen,hidden 2>/dev/null || true
  wmctrl -i -r "$w" -t "$CUR_WS" 2>/dev/null || true
  wmctrl -i -r "$w" -e "0,${x},${y},${ww},${wh}"
  i=$(( i + 1 ))
done

command -v notify-send >/dev/null && notify-send "Tile terminals" "Tiled $N terminals in a ${COLS}×${ROWS} grid."
echo "Tiled $N terminals in a ${COLS}x${ROWS} grid on monitor ${MX}+${MY} ${MW}x${MH}."
