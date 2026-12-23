#!/usr/bin/env bash
# The whole filming session: the fights, then the camera shots, the mod's screens and the texts (about 7 minutes).
# The menu and the run stats need no window: see scenario/trailer_run.lua and scenario/trailer_stats.lua.
cd "$(dirname "$0")/.."
trailer/record.sh trailer_fight PORTAL=4 || exit 1
rm -rf .screenshots/keep_trailer; cp -r .screenshots/trailer_fight .screenshots/keep_trailer
trailer/record.sh trailer_film REUSE=keep_trailer || exit 1
MOUSE=1 trailer/record.sh trailer_ui REUSE=keep_trailer || exit 1
[ -n "${NOTEXT:-}" ] || trailer/record.sh trailer_text LINES="$(cygpath -m "$PWD/trailer/text/lines.txt")"
