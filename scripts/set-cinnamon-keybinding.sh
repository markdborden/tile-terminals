#!/usr/bin/env bash
# set-cinnamon-keybinding.sh [COMMAND] [ACCEL]
# Bind a key (default Super+T) to the tiler via a Cinnamon custom keybinding.
# Idempotent: re-running just updates the existing entry.
set -euo pipefail

CMD="${1:-$HOME/.local/bin/tile-terminals.sh}"
ACCEL="${2:-<Super>t}"
KEY="tile-terminals"                          # our custom-keybinding slot name
SCHEMA="org.cinnamon.desktop.keybindings"
CUSTOM="$SCHEMA.custom-keybinding"
PATHBASE="/org/cinnamon/desktop/keybindings/custom-keybindings/$KEY/"

if ! command -v gsettings >/dev/null 2>&1; then
  echo "gsettings not available — skipping keybinding."
  exit 1
fi
# Read schemas into a var first: piping into `grep -q` closes the pipe early and,
# under `set -o pipefail`, the SIGPIPE'd gsettings would look like a failure.
SCHEMAS="$(gsettings list-schemas 2>/dev/null || true)"
if ! grep -qx "$SCHEMA" <<<"$SCHEMAS"; then
  echo "Not a Cinnamon session (no $SCHEMA schema) — skipping keybinding."
  exit 1
fi

gsettings set "$CUSTOM:$PATHBASE" name 'Tile Terminals'
gsettings set "$CUSTOM:$PATHBASE" command "$CMD"
gsettings set "$CUSTOM:$PATHBASE" binding "['$ACCEL']"

# Append KEY to custom-list unless it's already there (pure-bash list edit).
current="$(gsettings get "$SCHEMA" custom-list)"   # e.g. ['a', 'b']  or  @as []
if ! printf '%s' "$current" | grep -q "'$KEY'"; then
  case "$current" in
    "@as []"|"[]") new="['$KEY']" ;;
    *)             new="${current%]}, '$KEY']" ;;  # insert before the closing ]
  esac
  gsettings set "$SCHEMA" custom-list "$new"
fi

echo "  ✓ bound ${ACCEL//[<>]/} -> $CMD"
