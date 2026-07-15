#!/usr/bin/env bash
# uninstall.sh — remove Tile Terminals from your XDG user dirs.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${XDG_BIN_HOME:-$HOME/.local/bin}"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
APP_DIR="$DATA_DIR/applications"
ICON_DIR="$DATA_DIR/icons"

echo "Removing Tile Terminals…"
rm -fv "$BIN_DIR/tile-terminals.sh" \
       "$APP_DIR/tile-terminals.desktop" \
       "$ICON_DIR/tile-terminals.svg"
command -v update-desktop-database >/dev/null 2>&1 && \
  update-desktop-database "$APP_DIR" 2>/dev/null || true

# remove the Cinnamon keybinding if it's there
"$REPO_DIR/scripts/unset-cinnamon-keybinding.sh" 2>/dev/null || true

echo "Done. (If you added a panel button, remove it via right-click -> Remove.)"
