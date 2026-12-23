#!/usr/bin/env bash
# Puts your files back after a game test that was killed before it could do so itself:  tools/restore.sh
set -uo pipefail
. "$(dirname "$0")/common.sh"
running && { echo "close the game first" >&2; exit 2; }
for b in "$REPO"/.screenshots/backup_*; do
  [ -f "$b/complete" ] || continue
  restore "$b" || { echo "not everything could be put back; the backup stays in $b" >&2; exit 1; }
  rm -rf "$b"; echo "your files are back as they were before that test"
  break # (the oldest one; a second one would hold files of a test)
done
rm -rf "$MODS/ReplayTest"; rmdir "$REPO/.screenshots/lock" 2>/dev/null
ls -d "$REPO"/.screenshots/backup_* 2>/dev/null && echo "these backups were left alone: look at them before you delete them"
exit 0
