#!/usr/bin/env bash
# unset-cinnamon-keybinding.sh — remove the Super+T Cinnamon keybinding.
set -euo pipefail

KEY="tile-terminals"
SCHEMA="org.cinnamon.desktop.keybindings"
CUSTOM="$SCHEMA.custom-keybinding"
PATHBASE="/org/cinnamon/desktop/keybindings/custom-keybindings/$KEY/"

command -v gsettings >/dev/null 2>&1 || exit 0
# read into a var first (pipefail + grep -q SIGPIPE would falsely bail)
SCHEMAS="$(gsettings list-schemas 2>/dev/null || true)"
grep -qx "$SCHEMA" <<<"$SCHEMAS" || exit 0

# Drop KEY from custom-list (pure-bash: strip brackets, split, filter, rejoin).
current="$(gsettings get "$SCHEMA" custom-list)"
inner="$(printf '%s' "$current" | sed -e 's/^@as //' -e 's/^\[//' -e 's/\]$//')"
new=""
IFS=',' read -ra parts <<< "$inner"
for p in "${parts[@]}"; do
  p="$(printf '%s' "$p" | sed -e 's/^ *//' -e 's/ *$//')"   # trim
  [ -z "$p" ] && continue
  [ "$p" = "'$KEY'" ] && continue                            # drop ours
  new="${new:+$new, }$p"
done
if [ -z "$new" ]; then
  gsettings set "$SCHEMA" custom-list "@as []"
else
  gsettings set "$SCHEMA" custom-list "[$new]"
fi

# Reset the slot's keys so it can't fire even if the list edit was a no-op.
gsettings reset "$CUSTOM:$PATHBASE" binding 2>/dev/null || true
gsettings reset "$CUSTOM:$PATHBASE" command 2>/dev/null || true
gsettings reset "$CUSTOM:$PATHBASE" name    2>/dev/null || true
echo "  ✓ removed Tile Terminals keybinding"
