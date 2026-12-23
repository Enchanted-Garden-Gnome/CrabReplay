#!/usr/bin/env bash
# Films a trailer scenario (trailer/scenario/<name>.lua): trailer/record.sh <name> [KEY=VALUE ...]
# The game runs in a 1920x1080 window through tools/game_test.sh, which backs up and restores your files. Only the
# window's part of the screen is filmed, and it is blacked out wherever another window was in front. Leave the mouse
# and keyboard alone. Output in trailer/out: raw_<name>.mkv, and marks_<name>.txt (seconds into the film, text).
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; REPO="$(cd "$HERE/.." && pwd)"; OUT="$HERE/out"
. "$REPO/tools/common.sh"
name="$1"; shift
SC="$REPO/tools/ReplayTest/Scripts/scenarios/$name.lua"
mkdir -p "$OUT"; cp "$HERE/scenario/$name.lua" "$SC"; trap 'rm -f "$SC"' EXIT
rm -f "$OUT/raw_$name.mkv" "$OUT/marks_$name.txt"
RES_X=1920 RES_Y=1080 LINES_SHOWN=70 "$REPO/tools/game_test.sh" "$name" TIMEOUT=300 "$@" > "$OUT/runner_$name.txt" 2>&1 &
runner=$!
sleep 6
until grep -aq "\[RT\] - let it settle" "$LOG" 2>/dev/null; do kill -0 $runner 2>/dev/null || break; sleep 0.3; done
read -r x y w h <<< "$(powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$HERE/window_rect.ps1")" | tr -d '\r')"
echo "filming ${w}x$h at $x,$y"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$HERE/foreground.ps1")" -Out "$(cygpath -w "$OUT/front_$name.txt")" &
date +%s.%N > "$OUT/start_$name.txt"
( while kill -0 $runner 2>/dev/null && running; do sleep 0.5; done; echo q ) | \
  ffmpeg -hide_banner -loglevel error -f gdigrab -framerate 60 -offset_x "$x" -offset_y "$y" -video_size "${w}x$h" \
    -draw_mouse "${MOUSE:-0}" -i desktop -c:v h264_nvenc -preset p4 -rc constqp -qp 15 -pix_fmt yuv420p "$OUT/raw_$name.mkv"
wait $runner
python "$(cygpath -w "$HERE/blackout.py")" "$(cygpath -w "$OUT/raw_$name.mkv")" "$(cygpath -w "$OUT/start_$name.txt")" "$(cygpath -w "$OUT/front_$name.txt")"
python - "$(cygpath -w "$REPO/.screenshots/$name")" "$(cygpath -w "$OUT")" "$name" <<'P'
import datetime, glob, re, sys
folder, out, name = sys.argv[1:]
start = float(open(f"{out}/start_{name}.txt").read())
with open(f"{out}/marks_{name}.txt", "w") as f:
    for line in open(sorted(glob.glob(folder + "/start*.log"))[-1], encoding="utf-8", errors="replace"):
        m = re.match(r"\[([\d-]+ [\d:.]+)\].*\[RT\] (.*)", line)
        if m and not re.search("INPUT|FIRE", m[2]):
            t = datetime.datetime.strptime(m[1][:26], "%Y-%m-%d %H:%M:%S.%f").timestamp() - start
            f.write(f"{t:.2f} {m[2].strip()}\n")
P
tail -4 "$OUT/runner_$name.txt"; ls -la "$OUT/raw_$name.mkv"
grep -q "^RESULT: PASS" "$OUT/runner_$name.txt" && ! grep -q " 0$" "$OUT/front_$name.txt" # (failed, or something was in front)
