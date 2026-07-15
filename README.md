# Tile Terminals — one-click even grid for all your terminal windows

A tiny Linux utility that grabs **every open terminal window**, pulls them onto
the current workspace, and lays them out in an even grid on your largest
monitor. Trigger it from a panel button or with `Super+T`.

Built and tested on X11 + Cinnamon (Muffin), but the approach is generic to any
EWMH-compliant window manager.

![4x3 grid of terminals on the wide monitor](demo.png) <!-- add your own screenshot -->

---

## Quick start

```bash
git clone https://github.com/YOUR_USERNAME/tile-terminals.git
cd tile-terminals
./install.sh            # installs the script, icon, and menu launcher
./install.sh --keybind  # (optional) also bind Super+T on Cinnamon
```

Then either:
- **Panel button** — open your menu, search **Tile Terminals**, right-click →
  **Add to panel** (or drag it onto the panel), or
- **Keyboard** — press `Super+T` (if you ran `--keybind`), or bind
  `~/.local/bin/tile-terminals.sh` to any key in your DE's keyboard settings.

Uninstall any time with `./uninstall.sh`.

### Dependencies

X11 session + `wmctrl`, `xdotool`, `xprop`, `xrandr` (and optional
`notify-send` for a "Tiled N terminals" toast). `install.sh` checks for these
and prints the right package command for your distro. On Debian/Ubuntu/Mint:

```bash
sudo apt install wmctrl xdotool x11-utils x11-xserver-utils libnotify-bin
```

> **Wayland note:** `wmctrl`/`xdotool` can't move Wayland windows, so this only
> works in an **X11** session. Check with `echo $XDG_SESSION_TYPE` (should say
> `x11`).

---

## Why

I habitually end up with a dozen terminal windows scattered across two
monitors — different projects, different agents, all buried behind each other.
I wanted a single click that says "show me everything at once," evenly, on the
big screen. No tiling WM, no reconfiguring my desktop, no snapping windows one
at a time.

## What it does

On each trigger it:

1. **Finds the target monitor** — parses `xrandr --listmonitors` and picks the
   one with the largest area (override with `TILE_MONITOR=<name>`).
2. **Collects terminal windows** — any window whose `WM_CLASS` matches
   gnome-terminal, kitty, konsole, xterm, alacritty, tilix, terminator, or
   xfce4-terminal (configurable).
3. **Picks a grid shape** — searches every column count and chooses the one
   whose cells land closest to a pleasant landscape aspect (~1.5), lightly
   penalizing wasted/empty cells. 11 windows → a 4×3 grid, automatically.
4. **Places each window** — un-maximizes it, moves it to the active workspace,
   and sets its geometry to fill its cell (see the calibration trick below).

Everything recalculates on every run, so it adapts as you open and close
terminals.

## How it works (the interesting bits)

The whole thing is a Bash script leaning on standard X11 tools.

**Monitor geometry** comes from `xrandr --listmonitors`, whose rows look like:

```
 1: +DP-2 2560/798x1080/334+1920+0  DP-2
```

That `2560/798x1080/334+1920+0` is `WIDTH/mmWidth x HEIGHT/mmHeight +X +Y`. An
`awk` pass strips the `/mm` parts and pulls out width, height, and the X/Y
offset of the monitor within the virtual desktop.

**Choosing the grid** — instead of a fixed layout, it tries every possible
column count from 1..N, computes the resulting cell size, and scores each by
how far the cell aspect ratio is from ~1.5, plus a small penalty per empty
cell. Lowest score wins. This keeps terminals readably wide rather than tall
slivers, and avoids awkward layouts like 1×11.

**Placement** uses `wmctrl`:

```bash
wmctrl -i -r "$WINDOW_ID" -b remove,maximized_vert,maximized_horz,fullscreen
wmctrl -i -r "$WINDOW_ID" -e "0,$X,$Y,$WIDTH,$HEIGHT"
```

The `-e` gravity/x/y/w/h call is the core move.

**The gotcha that ate an hour — the window manager lies about geometry.** When
you ask Muffin (Cinnamon's WM, a Mutter fork) to place a window at `(x, y)` with
size `(w, h)`, it doesn't. It applies a *constant* offset: on my box every
window landed **+10px right, +72px down, 2px narrower, 9px shorter** than
requested — and `xdotool` produced the identical result, so it's the compositor,
not the tool. Naively, that constant shift pushed my whole grid down until the
bottom row's shell prompt slid under the taskbar.

Two dead ends before the fix:

- *Per-window frame-extent math* (`_NET_FRAME_EXTENTS` → `left, right, top,
  bottom`) accounts for the title bar but not the extra ~40px of mystery shift.
- *A two-pass "measure the residual and nudge" loop* worked mid-screen but blew
  up at the top edge, where the WM **clamps** a window so its title bar stays
  on-screen — breaking the constant-offset assumption exactly where the grid
  starts.

The robust fix is a one-shot **calibration probe**: before laying anything out,
throw one window at a known safe spot mid-screen, read back where it *actually*
landed with `wmctrl -lG`, and compute the offset `(Δx, Δy, Δw, Δh)`. Then every
real placement requests `target − offset`, so it lands dead on target. To dodge
the top-edge clamping, the grid's top margin is held at least `Δy − titlebar`
below the work-area top, so no compensated request is ever negative. One probe,
no magic numbers, adapts to whatever the WM is doing.

The other subtlety: read the real usable area from `_NET_WORKAREA` (panels
already subtracted) and intersect it with the target monitor's rectangle,
instead of hard-coding a panel height. That's what guarantees the bottom row
clears the taskbar on any panel configuration.

## Configuration

Knobs live at the top of `bin/tile-terminals.sh`:

| Variable        | Default | Meaning |
|-----------------|---------|---------|
| `TERM_CLASSES`  | (many)  | Pipe-separated `WM_CLASS` substrings treated as terminals |
| `GAP`           | `8`     | Pixels of spacing between and around tiles |
| `TILE_MONITOR`  | (unset) | Env var to force a monitor by name, e.g. `DP-2` |

Panel/taskbar space needs no config — it's read live from `_NET_WORKAREA`.

Force a specific monitor for one run:

```bash
TILE_MONITOR=HDMI-1 ~/.local/bin/tile-terminals.sh
```

## Repo layout

```
tile-terminals/
├── bin/tile-terminals.sh                    # the tool
├── share/
│   ├── applications/tile-terminals.desktop.in  # launcher template (paths filled at install)
│   └── icons/tile-terminals.svg             # button icon
├── scripts/
│   ├── set-cinnamon-keybinding.sh           # bind/unbind Super+T (Cinnamon)
│   └── unset-cinnamon-keybinding.sh
├── install.sh                               # copy files, generate launcher, deps check
└── uninstall.sh
```

`install.sh` copies into your XDG dirs (`~/.local/bin`, `~/.local/share/...`)
and generates the `.desktop` launcher with absolute paths, so nothing is
hard-coded to a particular username.

## Other desktops (GNOME / KDE / XFCE)

The tiler itself is DE-agnostic — only the *shortcut* and *panel button* setup
differ. `install.sh` still installs the script, icon, and menu launcher. For the
hotkey, bind `~/.local/bin/tile-terminals.sh` to a key in your DE's keyboard
settings. (The `--keybind` helper is Cinnamon-only.)

## Ideas / possible extensions

- Include or exclude specific apps (browsers, editors) via `TERM_CLASSES`.
- A "cycle layouts" mode (grid → columns → main-plus-stack).
- Remember and restore the pre-tile positions (a toggle).
- Wayland support via the compositor's own scripting (e.g. a GNOME extension),
  since `wmctrl` can't drive Wayland windows.

## Contributing

Issues and PRs welcome — especially confirmations (or offset quirks!) from
other window managers, since the calibration approach should generalize.

## License

MIT — see [LICENSE](LICENSE).
