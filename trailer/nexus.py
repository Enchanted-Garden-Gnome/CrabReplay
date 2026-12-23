"""The Nexus Mods page's pictures, from the trailer's recordings: out/nexus/ gets 1-main.jpg (the main image), one
captioned 1920x1080 picture per feature and header-1300x372.jpg.

    python trailer/nexus.py
"""
import os
import subprocess
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter
from cut import OUT, FFMPEG
from style import style

W, H = 1920, 1080
HW, HH = 1300, 372
DEST = os.path.join(OUT, "nexus")

# file, recording, seconds into it, title, line
SCENES = [
    ("4-fly-anywhere", "film", 121.0, "FLY ANYWHERE", "Free camera, even while paused", "low"),
    ("5-slow-it-down", "film", 24.0, "SLOW IT DOWN", "From 0.1x to 4x speed", "low"),
    ("6-jump-to-any-moment", "ui", 48.0, "JUMP TO ANY MOMENT", "Just click the timeline", "high"),
]
# file, picture in out/stills, the part of it that matters, title, line
SCREENS = [
    ("2-run-stats", "overview", (40, 0, 1880, 780), "SEE THE WHOLE RUN", "Portals, items, health, shields, kills and crystals"),
    ("3-inventory", "play_24", (40, 0, 1880, 1012), "CHECK YOUR BUILD", "Your inventory at any moment of the run"),
    ("7-pick-any-island", "menu_islands", (470, 150, 1450, 930), "PICK ANY ISLAND", "Start watching wherever you like"),
    ("8-settings", "settings", (470, 150, 1450, 930), "MAKE IT YOURS", "Change the keys, the camera and the file size"),
]


def grab(clip, at):
    path = os.path.join(DEST, "_frame.png")
    subprocess.run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", "-ss", f"{at:.3f}", "-i", os.path.join(OUT, f"raw_trailer_{clip}.mkv"),
                    "-frames:v", "1", "-vf", f"delogo=x=1:y=1:w=70:h=18,scale={W}:{H}:flags=lanczos,eq=contrast=1.05:saturation=1.1", path], check=True)
    im = Image.open(path).convert("RGBA")
    os.remove(path)
    return im


def shade(im, amount):
    """Darkens the picture by amount(y) (0-1), so a text reads on it."""
    g = Image.new("L", (1, im.height))
    for y in range(im.height):
        g.putpixel((0, y), int(255 * amount(y / im.height)))
    dark = Image.new("RGBA", im.size, (0, 0, 0, 255))
    dark.putalpha(g.resize(im.size))
    im.alpha_composite(dark)


def put(im, text, cx, cy):
    im.alpha_composite(text, (round(cx - text.width / 2), round(cy - text.height / 2)))


def save(im, name):
    im.convert("RGB").save(os.path.join(DEST, name + ".jpg"), quality=93)
    print(name)


def header():
    """Nexus lays its own title and buttons over the bottom (wide page) or the left side (narrow page): the name
    goes to the top right."""
    im = grab("film", 34.0)
    band = round(W / 3.5)
    im = im.crop((0, 330, W, 330 + band)).resize((HW, HH), Image.LANCZOS)
    title, line = style("CRAB REPLAY", "title", 84), style("REWATCH YOUR BEST RUNS", "sub", 27)
    cx, cy = HW - title.width / 2 - 6, 78
    glow = Image.new("L", (HW, HH), 0)
    ImageDraw.Draw(glow).ellipse((cx - 380, cy - 130, cx + 380, cy + 150), fill=165)
    dark = Image.new("RGBA", (HW, HH), (0, 0, 0, 255))
    dark.putalpha(glow.filter(ImageFilter.GaussianBlur(45)))
    im.alpha_composite(dark)
    put(im, title, cx, cy)
    put(im, line, cx, cy + 78)
    save(im, "header-1300x372")


def main():
    os.makedirs(DEST, exist_ok=True)
    im = grab("film", 34.0)
    shade(im, lambda y: 0.6 * max(0.0, 1 - y / 0.5) ** 1.3)
    put(im, style("CRAB REPLAY", "title", 196), W / 2, 165)
    put(im, style("REWATCH YOUR BEST RUNS", "sub", 72), W / 2, 345)
    save(im, "1-main")
    for name, clip, at, title, line, where in SCENES:
        im = grab(clip, at)
        if where == "low":
            shade(im, lambda y: 0.7 * max(0.0, (y - 0.55) / 0.45) ** 1.4)
        else:
            shade(im, lambda y: 0.6 * max(0.0, 1 - y / 0.4) ** 1.3)
        a, b = style(title, "section", 112 if len(title) > 16 else 130), style(line, "sub", 52)
        y = 860 if where == "low" else 120
        put(im, a, 70 + a.width / 2, y)
        put(im, b, 82 + b.width / 2, y + 120)
        save(im, name)
    for name, still, part, title, line in SCREENS:
        full = Image.open(os.path.join(OUT, "stills", still + ".png")).convert("RGB")
        im = ImageEnhance.Brightness(grab("film", 34.0).convert("RGB").filter(ImageFilter.GaussianBlur(28))).enhance(0.45).convert("RGBA")
        cut = full.crop(part)
        k = min(1840 / cut.width, 830 / cut.height)
        cut = cut.resize((round(cut.width * k), round(cut.height * k)), Image.LANCZOS)
        im.paste(cut, ((W - cut.width) // 2, 145 + (830 - cut.height) // 2))
        put(im, style(title, "section", 92), W / 2, 75)
        put(im, style(line, "sub", 46), W / 2, 1026)
        save(im, name)
    header()


if __name__ == "__main__":
    main()
