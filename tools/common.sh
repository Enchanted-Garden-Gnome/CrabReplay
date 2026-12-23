# What the scripts here share. Source it. CRAB_WIN64: the game's Binaries/Win64 folder (default: Steam's
# standard install path).
WIN64="${CRAB_WIN64:-/c/Program Files (x86)/Steam/steamapps/common/Crab Champions/CrabChampions/Binaries/Win64}"
EXE=CrabChampions-Win64-Shipping.exe
MODS="$WIN64/ue4ss/Mods"; LOG="$WIN64/ue4ss/UE4SS.log"
SAVED="$LOCALAPPDATA/CrabChampions/Saved"; DEMOS="$SAVED/Demos"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

[ -d "$MODS" ] || { echo "the game's UE4SS Mods folder was not found: $MODS (set CRAB_WIN64)" >&2; exit 2; }

running() { tasklist //FI "IMAGENAME eq $EXE" //FO CSV //NH 2>/dev/null | grep -qi "$EXE"; }

# What a test run could change: saves, settings files, Crab Trials' records, recordings, an installed Crab Replay.
# One "name<TAB>folder" per line.
player_folders() {
  printf '%s\t%s\n' SaveGames "$SAVED/SaveGames" ini "$SAVED/Config/WindowsNoEditor" trials "$SAVED/CrabTrials" \
    trialsdata "$MODS/CrabTrials/data" demos "$DEMOS" installed "$MODS/CrabReplay"
}

# Did a test run end without putting your files back, or is one going on? Says so.
unfinished_test() {
  [ -d "$MODS/ReplayTest" ] || [ -d "$REPO/.screenshots/lock" ] || ls "$REPO"/.screenshots/backup_*/complete >/dev/null 2>&1 || return 1
  echo "a game test is running, or was killed before it put your files back." >&2
  echo "If none is running: tools/restore.sh" >&2
}

# backup DIR: copies those folders into DIR and checks the copies. Fails if one does not match.
backup() {
  mkdir -p "$1" || return 1
  while IFS=$'\t' read -r name dir; do
    if [ -d "$dir" ]; then
      cp -a "$dir" "$1/$name" && diff -rq "$dir" "$1/$name" >/dev/null || { echo "could not back up $dir" >&2; return 1; }
    else : > "$1/no_$name"; fi
  done < <(player_folders)
  : > "$1/complete"
}

# restore DIR: puts them back exactly, only from a complete backup.
restore() {
  [ -f "$1/complete" ] || { echo "no complete backup in $1: your files were left as they are" >&2; return 1; }
  local bad=0
  while IFS=$'\t' read -r name dir; do
    if [ -d "$1/$name" ]; then
      diff -rq "$dir" "$1/$name" >/dev/null 2>&1 && continue
      rm -rf "$dir"; cp -a "$1/$name" "$dir"; diff -rq "$dir" "$1/$name" || bad=1
    elif [ -f "$1/no_$name" ]; then rm -rf "$dir"; fi
  done < <(player_folders)
  return $bad
}

# Starts the game in the background. SteamAppId stops it from starting itself again through Steam.
launch_game() { ( cd "$WIN64" && SteamAppId=774801 SteamGameId=774801 "./$EXE" "$@" >/dev/null 2>&1 & ); }
