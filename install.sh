#!/usr/bin/env bash
# install.sh — install Tile Terminals into your XDG user dirs.
# Usage: ./install.sh [--keybind]
#   --keybind   also bind Super+T (Cinnamon only)
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
APP_DIR="$DATA_DIR/applications"
ICON_DIR="$DATA_DIR/icons"

echo "Installing Tile Terminals…"

# --- dependency check ---------------------------------------------------
missing=()
for c in wmctrl xdotool xprop xrandr; do
  command -v "$c" >/dev/null 2>&1 || missing+=("$c")
done
if [ "${#missing[@]}" -gt 0 ]; then
  echo
  echo "!! Missing dependencies: ${missing[*]}"
  echo "   Debian/Ubuntu/Mint:  sudo apt install wmctrl xdotool x11-utils x11-xserver-utils libnotify-bin"
  echo "   Fedora:              sudo dnf install wmctrl xdotool xorg-x11-utils xrandr libnotify"
  echo "   Arch:                sudo pacman -S wmctrl xdotool xorg-xprop xorg-xrandr libnotify"
  echo "   (install them, then re-run ./install.sh)"
  echo
fi

if [ "${XDG_SESSION_TYPE:-}" = "wayland" ]; then
  echo "!! You appear to be on Wayland. wmctrl/xdotool can't move Wayland windows;"
  echo "   this tool only works in an X11 session. Installing anyway."
  echo
fi

# --- copy files ---------------------------------------------------------
mkdir -p "$BIN_DIR" "$APP_DIR" "$ICON_DIR"
install -m 0755 "$REPO_DIR/bin/tile-terminals.sh"        "$BIN_DIR/tile-terminals.sh"
install -m 0644 "$REPO_DIR/share/icons/tile-terminals.svg" "$ICON_DIR/tile-terminals.svg"

# generate the .desktop launcher with absolute paths
sed -e "s|@EXEC@|$BIN_DIR/tile-terminals.sh|g" \
    -e "s|@ICON@|$ICON_DIR/tile-terminals.svg|g" \
    "$REPO_DIR/share/applications/tile-terminals.desktop.in" \
    > "$APP_DIR/tile-terminals.desktop"
chmod 0644 "$APP_DIR/tile-terminals.desktop"
command -v update-desktop-database >/dev/null 2>&1 && \
  update-desktop-database "$APP_DIR" 2>/dev/null || true

echo "  ✓ script    -> $BIN_DIR/tile-terminals.sh"
echo "  ✓ launcher  -> $APP_DIR/tile-terminals.desktop"
echo "  ✓ icon      -> $ICON_DIR/tile-terminals.svg"

# --- optional keybinding ------------------------------------------------
if [ "${1:-}" = "--keybind" ] || [ "${TT_KEYBIND:-}" = "1" ]; then
  echo
  "$REPO_DIR/scripts/set-cinnamon-keybinding.sh" "$BIN_DIR/tile-terminals.sh" \
    || echo "  (keybinding step skipped — not on Cinnamon, or gsettings unavailable)"
fi

# --- PATH hint ----------------------------------------------------------
case ":$PATH:" in
  *":$BIN_DIR:"*) : ;;
  *) echo; echo "Note: $BIN_DIR is not on your PATH (the panel button still works — it uses the full path)." ;;
esac

cat <<EOF

Done. Two ways to run it:

  1. Panel button — open your menu, search "Tile Terminals",
     right-click it -> "Add to panel" (Cinnamon) or drag it onto the panel.
  2. Keyboard shortcut — run  ./install.sh --keybind  to bind Super+T (Cinnamon),
     or bind $BIN_DIR/tile-terminals.sh to any key in your DE's settings.

Test it now:  $BIN_DIR/tile-terminals.sh
EOF
