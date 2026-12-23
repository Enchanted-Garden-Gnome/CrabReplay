"""Cuts the trailer (timeline.py) from the recordings, with the texts (cards.py) and the music (music.py).

    python trailer/cut.py     out/trailer_full.mp4 and out/trailer_discord.mp4 (under 10 MB)

EDL: (trailer time, length, recording, seconds into it, speed).
"""
import os
import subprocess
import timeline as tl

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
FFMPEG = "ffmpeg"
LIMIT_MB = 9.3 # (Discord takes 10 without Nitro)
AUDIO_KBPS = 96

EDL = [
    (0.0, 4.0, "fight", 16.4, 1.0),       # the live fight
    (4.0, 4.0, "film", 9.6, 1.0),         # the same fight as a replay, behind the logo
    (8.0, 3.5, "fight", 11.9, 1.0),       # F9 is pressed
    (11.5, 1.5, "stills", 0.0, 1.0),      # the menu: a run, then an island
    (13.0, 2.0, "stills", 1.5, 1.0),
    (15.0, 2.5, "film", 79.2, 1.0),       # flying along, then around a paused moment
    (17.5, 2.5, "film", 32.9, 1.0),
    (20.0, 4.5, "film", 21.6, 1.0),       # slow motion
    (24.5, 1.75, "ui", 33.6, 1.0),        # two clicks on the timeline
    (26.25, 1.75, "ui", 38.3, 1.0),
    (28.0, 2.5, "stills", 3.5, 1.0),      # the run stats, then the playhead with the inventory
    (30.5, 3.5, "stills", 6.0, 1.0),
    (34.0, 6.0, "film", 120.0, 1.0),      # rising above the snow
]
# out/stills/*.png (from scenario/trailer_stats.lua) and how long each is shown: the recording "stills"
STILLS = [("menu_runs", 1.5), ("menu_islands", 2.0), ("overview", 2.5)] + [(f"play_{i:02d}", 3.5 / 40) for i in range(40)] + [("play_39", 0.5)]


def run(args):
    subprocess.run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y"] + args, check=True)


def stills():
    lst = os.path.join(OUT, "stills", "list.txt")
    with open(lst, "w") as fh:
        for name, seconds in STILLS:
            fh.write(f"file '{name}.png'\nduration {seconds}\n")
    run(["-f", "concat", "-safe", "0", "-i", lst, "-r", "60", "-c:v", "libx264", "-crf", "8", "-pix_fmt", "yuv420p",
         os.path.join(OUT, "raw_trailer_stills.mkv")])


def build():
    import cards
    stills()
    seg_dir = os.path.join(OUT, "segments")
    os.makedirs(seg_dir, exist_ok=True)
    grade = "eq=contrast=1.05:saturation=1.1:gamma=0.98,vignette=PI/7"
    names, t = [], 0.0
    for i, (at, length, clip, offset, speed) in enumerate(sorted(EDL)):
        assert abs(at - t) < 1e-6, f"gap or overlap at {at} (expected {t})"
        frames = round((at + length) * tl.FPS) - round(at * tl.FPS)
        video, s = os.path.join(OUT, f"raw_trailer_{clip}.mkv"), offset
        f = os.path.join(seg_dir, f"p{i:03d}.mp4")
        run(["-ss", f"{s:.3f}", "-t", f"{length * speed + 0.3:.3f}", "-i", video,
             "-vf", f"setpts=PTS/{speed},scale={tl.W}:{tl.H}:flags=lanczos,fps={tl.FPS},{grade}",
             "-frames:v", str(frames), "-an", "-c:v", "libx264", "-crf", "12", "-pix_fmt", "yuv420p", f])
        names.append(f)
        t = at + length
    assert abs(t - tl.TOTAL) < 1e-6, f"the EDL ends at {t}, the timeline at {tl.TOTAL}"
    lst = os.path.join(seg_dir, "list.txt")
    with open(lst, "w") as fh:
        for f in names:
            fh.write(f"file '{f.replace(os.sep, '/')}'\n")
    footage = os.path.join(OUT, "footage.mp4")
    run(["-f", "concat", "-safe", "0", "-i", lst, "-c:v", "libx264", "-crf", "12", "-r", str(tl.FPS), "-pix_fmt", "yuv420p", footage])
    master = os.path.join(OUT, "master.mov")
    p = subprocess.Popen([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", "-i", footage,
                          "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{tl.W}x{tl.H}", "-r", str(tl.FPS), "-i", "-",
                          "-i", os.path.join(OUT, "music.wav"),
                          "-filter_complex", "[0:v][1:v]overlay=format=auto,format=yuv420p[v]", "-map", "[v]", "-map", "2:a",
                          "-t", f"{tl.TOTAL}", "-c:v", "libx264", "-crf", "10", "-preset", "medium", "-c:a", "pcm_s16le", master],
                         stdin=subprocess.PIPE)
    for k in range(int(tl.TOTAL * tl.FPS)):
        p.stdin.write(cards.frame(k / tl.FPS).tobytes())
    p.stdin.close()
    p.wait()
    # the full-quality trailer
    full = os.path.join(OUT, "trailer_full.mp4")
    run(["-i", master, "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
         "-movflags", "+faststart", full])
    # a Discord copy under 10 MB, two passes
    kbps = int(LIMIT_MB * 8 * 1024 / tl.TOTAL - AUDIO_KBPS)
    small = os.path.join(OUT, "trailer_discord.mp4")
    passlog = os.path.join(OUT, "pass")
    common = ["-i", master, "-c:v", "libx264", "-preset", "veryslow", "-tune", "film",
              "-b:v", f"{kbps}k", "-maxrate", f"{int(kbps * 1.6)}k", "-bufsize", f"{kbps * 2}k", "-pix_fmt", "yuv420p", "-passlogfile", passlog]
    run(common + ["-pass", "1", "-an", "-f", "mp4", "NUL" if os.name == "nt" else os.devnull])
    run(common + ["-pass", "2", "-c:a", "aac", "-b:a", f"{AUDIO_KBPS}k", "-movflags", "+faststart", small])
    for f in (full, small):
        print(f"wrote {f}: {os.path.getsize(f) / 1048576:.1f} MB")


if __name__ == "__main__":
    build()
