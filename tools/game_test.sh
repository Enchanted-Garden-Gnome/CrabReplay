#!/usr/bin/env bash
# Runs a scenario of tools/ReplayTest in the real game, with this mod installed:
#
#   tools/game_test.sh <scenario> [headless|offscreen] [KEY=VALUE ...]
#
# headless: no picture and no sound (faster; no shooting by mouse, no screenshots). offscreen: draws and makes
# screenshots, but shows no window (no keys and mouse, no sound). KEY=VALUE pairs reach the
# scenario as options; TIMEOUT=seconds is the longest one start of the game may take (default 170). NORECORD=1: the
# installed mod does not record; NOMOD=1: it is not started at all (the scenario runs it itself);
# COMPACT=1: Windows compresses the recordings; WATCHFILES=1: lists the files of
# yours each start changed; REUSE=name: skips start 1 and uses the recordings of an earlier run (.screenshots/name).
# A scenario can print "INPUT KEY W 1000" for keys and mouse (see input.ps1).
# It can also ask for a new start of the game ("NEXT"); its files stay for the next start.
#
# Your saves, settings files, Crab Trials records, recordings and an installed Crab Replay are backed up first and
# put back at the end, also when interrupted. Nothing runs while the game is open. Results (logs, pictures, the
# test's recordings) are in .screenshots/<scenario>/. Exit code 0 only when the scenario passed.
# RES_X, RES_Y (environment): the size of the window, 1280 by 720 unless set. MOD (environment): the CrabReplay folder
# to test, for example from an unzipped release.
set -uo pipefail
. "$(dirname "$0")/common.sh"
NAME="${1:?scenario}"; shift
[ -f "$REPO/tools/ReplayTest/Scripts/scenarios/$NAME.lua" ] || { echo "no scenario $NAME" >&2; exit 2; }
WINDOW=(-windowed "-ResX=${RES_X:-1280}" "-ResY=${RES_Y:-720}"); HEADLESS=; TIMEOUT=170; OPTS=()
for a in "$@"; do case "$a" in
  headless) HEADLESS=1; WINDOW=(-nullrhi -nosound -unattended);;
  offscreen) HEADLESS=1; OPTS+=(OFFSCREEN=1); WINDOW=(-RenderOffscreen -nosound -unattended -ForceRes "-ResX=${RES_X:-1920}" "-ResY=${RES_Y:-1080}");;
  TIMEOUT=*) TIMEOUT="${a#*=}";;
  *=*) OPTS+=("$a");;
  *) echo "unknown option $a" >&2; exit 2;;
esac; done
running && { echo "the game is open - close it first" >&2; exit 2; }

OUT="$REPO/.screenshots/$NAME${TAG:+_$TAG}"; B="$REPO/.screenshots/backup_$(date +%Y%m%d_%H%M%S)"; TEST="$MODS/ReplayTest"
unfinished_test && exit 2
mkdir -p "$REPO/.screenshots"; mkdir "$REPO/.screenshots/lock" || exit 2 # (one test at a time)
rm -rf "$OUT"; mkdir -p "$OUT"
PICTURES="$SAVED/Screenshots"; pictures_before=; [ -d "$PICTURES" ] && pictures_before=1; : > "$OUT/.begin"
PID=
stop_game() {
  [ -n "$PID" ] && taskkill //PID "$PID" //F >/dev/null 2>&1
  PID=; for _ in 1 2 3 4 5 6 7 8 9 10; do running || return 0; sleep 1; done
  echo "the game is still running" >&2
}
finish() {
  trap - EXIT INT TERM
  stop_game
  rm -rf "$TEST"
  [ -f "$B/complete" ] && [ -d "$DEMOS" ] && cp -a "$DEMOS" "$OUT/Demos" && { has COMPACT=1 && compact.exe "$(cygpath -w "$DEMOS")\\*" | tail -4; }
  rmdir "$REPO/.screenshots/lock"
  if restore "$B"; then echo "your files are back as they were"; rm -rf "$B"; else echo "RESTORE FAILED - backup kept in $B" >&2; exit 3; fi
}
trap finish EXIT; trap 'exit 130' INT TERM
backup "$B" || exit 2
rm -rf "$DEMOS" "$MODS/CrabReplay"
cp -r "${MOD:-$REPO/CrabReplay}" "$MODS/CrabReplay"
# SETTLE=ms: the test's copy of the mod waits this long in the lobby (the test's clicks take a second or two each)
settle=$(printf '%s\n' "${OPTS[@]+"${OPTS[@]}"}" | sed -n 's/^SETTLE=//p')
[ -z "$settle" ] || sed -i "s/^local SETTLE_MS = [0-9]*/local SETTLE_MS = $settle/" "$MODS/CrabReplay/Scripts/main.lua"
has() { printf '%s\n' "${OPTS[@]+"${OPTS[@]}"}" | grep -qx "$1"; }
has NOMOD=1 && rm "$MODS/CrabReplay/enabled.txt"
has NORECORD=1 && echo "record = 0" > "$MODS/CrabReplay/Scripts/settings.txt"
has COMPACT=1 && { mkdir -p "$DEMOS"; compact.exe //C "$(cygpath -w "$DEMOS")" >/dev/null; } # (new files in it too)

ps1() { powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$REPO/tools/$1")" "${@:2}"; }
start=0; result=FAIL
reuse=$(printf '%s\n' "${OPTS[@]+"${OPTS[@]}"}" | sed -n 's/^REUSE=//p')
[ -n "$reuse" ] && { cp -r "$REPO/.screenshots/$reuse/Demos" "$DEMOS" || exit 2; start=1; }
while :; do
  start=$((start + 1))
  rm -rf "$TEST"; cp -r "$REPO/tools/ReplayTest" "$TEST"; : > "$TEST/enabled.txt"
  { echo "SCENARIO=$NAME"; echo "START=$start"; echo "OUT=$(cygpath -m "$OUT")"; echo "HEADLESS=$HEADLESS"; printf '%s\n' "${OPTS[@]+"${OPTS[@]}"}"; } > "$TEST/Scripts/OPTIONS"
  has WATCHFILES=1 && { rm -rf "$OUT/before"; backup "$OUT/before"; }
  : > "$LOG"; t0=$(date +%s); shots=0; inputs=0; fired=; again=
  launch_game "${WINDOW[@]}"
  while :; do
    sleep 0.4; t=$(( $(date +%s) - t0 ))
    [ -z "$PID" ] && PID=$(tasklist //FI "IMAGENAME eq $EXE" //FO CSV //NH | grep -i "$EXE" | head -1 | cut -d'"' -f4)
    if [ -z "$HEADLESS" ]; then
      n=$(grep -ac "\[RT\] SHOT" "$LOG")
      if [ "$n" -gt "$shots" ]; then shots=$n; pic=$(grep -a "\[RT\] SHOT" "$LOG" | tail -1 | tr -d '\r' | awk '{print $NF}')
        ps1 capture_window.ps1 -Out "$(cygpath -w "$OUT/$pic.png")"; fi
      while line=$(grep -a "\[RT\] INPUT" "$LOG" | sed -n "$((inputs + 1))p" | tr -d '\r' | sed 's/.*INPUT //'); [ -n "$line" ]; do
        inputs=$((inputs + 1)); ps1 input.ps1 $line; done
      if [ -z "$fired" ] && grep -aq "\[RT\] FIRE" "$LOG"; then fired=1
        ps1 fire.ps1 -Seconds "$(grep -a "\[RT\] FIRE" "$LOG" | head -1 | tr -d '\r' | awk '{print $NF}')" >/dev/null 2>&1 & fi
    fi
    grep -aq "\[RT\] NEXT" "$LOG" && { again=1; break; }
    grep -aq "\[RT\] RESULT" "$LOG" && { result=$(grep -a "\[RT\] RESULT" "$LOG" | head -1 | tr -d '\r' | sed 's/.*RESULT //'); break; }
    [ "$t" -gt "$TIMEOUT" ] && { result="FAIL no result after $TIMEOUT s"; break; }
    [ "$t" -gt 20 ] && ! running && { result="FAIL the game exited"; break; }
  done
  stop_game
  has WATCHFILES=1 && while IFS=$'\t' read -r name dir; do
    [ -d "$dir" ] && diff -rq "$OUT/before/$name" "$dir" | sed "s/^/  changed by start $start: /"
  done < <(player_folders)
  cp "$LOG" "$OUT/start$start.log"
  if has OFFSCREEN=1; then # (the game numbers its pictures; the log has their names in the same order)
    names=($(grep -a "\[RT\] SHOT" "$LOG" | tr -d '\r' | awk '{print $NF}')); i=0
    while IFS= read -r pic; do mv "$pic" "$OUT/${names[$i]:-extra$i}.png"; i=$((i + 1)); done < <(find "$PICTURES" -name 'ScreenShot*.png' -newer "$OUT/.begin" 2>/dev/null | sort)
    [ "$i" = "${#names[@]}" ] || echo "${#names[@]} pictures asked for, $i made"
    [ -n "$pictures_before" ] || { rmdir "$PICTURES/WindowsNoEditor" "$PICTURES" 2>/dev/null; }
  fi
  grep -a "\[RT\]" "$LOG" | grep -av "SHOT\|FIRE\|INPUT" | sed 's/^.*\[RT\] /  /' | tail -"${LINES_SHOWN:-40}"
  grep -a "\[CrabReplay\].*error\|Error:" "$LOG" | head -10
  echo "start $start took $(( $(date +%s) - t0 )) s"
  [ -n "$again" ] || break
done
# scenarios that compare: <x>recorded.txt with <x>played.txt, and with <x>jumped.txt from 3 s on
PY="$REPO/.venv/Scripts/python.exe"; [ -x "$PY" ] || PY=python
for r in "$OUT"/*recorded.txt; do
  [ -f "$r" ] || continue
  x="${r%recorded.txt}"; echo "$(basename "$x" | sed "s/^$NAME\$//")"
  "$PY" "$REPO/tools/compare_shots.py" "$r" "${x}played.txt" || result="FAIL a replay differs"
  [ ! -f "${x}jumped.txt" ] || "$PY" "$REPO/tools/compare_shots.py" "$r" "${x}jumped.txt" --from 3 || result="FAIL a replay differs after a jump"
done
for r in "$OUT"/*_rec.txt; do # (enemy_shots)
  [ -f "$r" ] || continue
  echo "$(basename "$r" _rec.txt)"
  "$PY" "$REPO/tools/compare_bullets.py" "$r" "${r%_rec.txt}_play.txt" || result="FAIL enemy bullets differ"
done
echo "RESULT: $result"
[ "${result%% *}" = PASS ]
