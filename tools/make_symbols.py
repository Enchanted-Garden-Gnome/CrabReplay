"""Makes the small symbols in CrabReplay/Symbols from the pictures of the game's 3D models:

    tools/game_test.sh portal_symbols offscreen NORECORD=1 PICS=<folder>
    python tools/make_symbols.py <folder>        (needs Pillow and numpy)

Each is white with the shape's shading, so the timeline can give it the portal's colour.
"""
import pathlib
import sys

import numpy as np
from PIL import Image

SIZE, MARGIN = 64, 2
source, out = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent.parent / "CrabReplay" / "Symbols"
for file in sorted(source.glob("*_0.png")):
    name = file.name[:-6]
    if name == "DoubleReward":  # (not used)
        continue
    shape = 255 - np.asarray(Image.open(file).convert("RGBA"))[..., 3]
    facing = np.asarray(Image.open(source / f"{name}_6.png").convert("RGB"))[..., 0]
    ys, xs = np.nonzero(shape > 127)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    light = np.where(shape > 127, 70 + facing.astype(float) * 185 / 255, 255).astype("uint8")
    fit = (SIZE - 2 * MARGIN) / max(box[2] - box[0], box[3] - box[1])
    size = (round((box[2] - box[0]) * fit), round((box[3] - box[1]) * fit))
    small = [Image.fromarray(a).crop(box).resize(size, Image.LANCZOS) for a in (light, shape)]
    picture = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    picture.paste(Image.merge("RGBA", (small[0],) * 3 + (small[1],)), ((SIZE - size[0]) // 2, (SIZE - size[1]) // 2))
    picture.save(out / f"{name.removesuffix('_Temp')}.png", optimize=True)
    print(name, size)
