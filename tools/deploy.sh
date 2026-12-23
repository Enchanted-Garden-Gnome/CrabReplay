#!/usr/bin/env bash
# Installs Crab Replay into the game's UE4SS Mods folder. An installed settings.txt is kept.
set -euo pipefail
. "$(dirname "$0")/common.sh"
running && { echo "close the game first" >&2; exit 2; }
unfinished_test && exit 2
KEEP=; [ -f "$MODS/CrabReplay/Scripts/settings.txt" ] && KEEP="$(cat "$MODS/CrabReplay/Scripts/settings.txt")"
rm -rf "$MODS/CrabReplay"
cp -r "$REPO/CrabReplay" "$MODS/CrabReplay"
[ -n "$KEEP" ] && printf '%s\n' "$KEEP" > "$MODS/CrabReplay/Scripts/settings.txt"
echo "installed to $MODS/CrabReplay"
