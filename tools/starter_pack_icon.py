"""Builds the Starter Pack game pass image (512 px, Creator Hub) in the store icon style.

The medallion, rim and gold tag come from store_icons.py. The centrepiece is the pack's exclusive
relic, Moonlit Gojo's Blindfold: its concept art (the image its 3D model was made from) cut out of
its grey background, sparkles dropped, recoloured to the Moonlit violet (#BE96F0) and given the
icon pack's navy outline, with violet sparkles drawn back on.

Run:  python tools/starter_pack_icon.py   ->  store/icons/passes/StarterPack.png
"""

import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import icon_cutout  # noqa: E402
import store_icons  # noqa: E402

ROOT = store_icons.ROOT
SOURCE = os.path.join(ROOT, "work", "models", "concepts_nov10", "BlackenedRope.png")
TARGET = os.path.join(store_icons.OUT, "passes", "StarterPack.png")
SIZE = store_icons.SIZE

# Moonlit ramp: shadow, mid (the variant colour, #BE96F0), highlight.
RAMP = [(0.0, (34, 18, 64)), (0.45, (110, 70, 184)), (0.8, (190, 150, 240)), (1.0, (244, 232, 255))]


def ramp(t: np.ndarray) -> np.ndarray:
    out = np.zeros(t.shape + (3,))
    for (t0, c0), (t1, c1) in zip(RAMP, RAMP[1:]):
        inside = (t >= t0) & (t <= t1)
        k = ((t - t0) / (t1 - t0))[..., None]
        out = np.where(inside[..., None], np.array(c0) + (np.array(c1) - np.array(c0)) * k, out)
    return out


def relic_art() -> Image.Image:
    image = Image.open(SOURCE).convert("RGB")
    rgb = np.asarray(image).astype(np.int16)
    solid = ~icon_cutout.background_mask(rgb)
    # Keep only the blindfold (the largest piece): the glowing sparkles go.
    labels, count = ndimage.label(solid)
    sizes = ndimage.sum(solid, labels, range(1, count + 1))
    keep = labels == (int(np.argmax(sizes)) + 1)
    keep = ndimage.binary_fill_holes(keep) & solid | (labels == (int(np.argmax(sizes)) + 1))

    # Recolour by brightness, stretched over the cloth's own range so the folds still read.
    lum = rgb.astype(np.float64) @ np.array([0.299, 0.587, 0.114]) / 255
    lo, hi = np.percentile(lum[keep], [2, 99.5])
    t = np.clip((lum - lo) / max(1e-6, hi - lo), 0, 1) ** 0.8
    colour = ramp(t).astype(np.uint8)

    alpha = Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    art = Image.fromarray(colour)
    art.putalpha(alpha)
    art = art.crop(alpha.point(lambda v: 255 if v > 16 else 0).getbbox())
    side = max(art.size)
    canvas = Image.new("RGBA", (int(side * 1.16), int(side * 1.16)), (0, 0, 0, 0))
    canvas.paste(art, ((canvas.width - art.width) // 2, (canvas.height - art.height) // 2))
    return icon_cutout.add_outline(canvas.resize((SIZE, SIZE), Image.LANCZOS))


def sparkle(img: Image.Image, x: float, y: float, r: float) -> None:
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((x - r * 1.4, y - r * 1.4, x + r * 1.4, y + r * 1.4), fill=(190, 150, 240, 150))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(r * 0.6)))
    d = ImageDraw.Draw(img)
    w = r * 0.28
    star = [(x, y - r), (x + w, y - w), (x + r, y), (x + w, y + w), (x, y + r), (x - w, y + w), (x - r, y), (x - w, y - w)]
    d.polygon(star, fill=(250, 244, 255))


def build() -> None:
    img = store_icons.medallion(store_icons.VIOLET, store_icons.GOLD)
    art = relic_art()
    side = 300
    art = art.resize((side, side), Image.LANCZOS)
    x, y = round(SIZE / 2 - side / 2), round(SIZE / 2 - side / 2 - 26)
    shadow = Image.new("RGBA", art.size, (0, 0, 0, 0))
    shadow.putalpha(art.getchannel("A").point(lambda a: a * 0.55))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(8)), (x + 4, y + 10))
    img.alpha_composite(art, (x, y))
    for sx, sy, r in [(150, 150, 20), (372, 136, 14), (384, 300, 18), (128, 288, 12)]:
        sparkle(img, sx, sy, r)
    # Smaller type than the short tags ("x2", "25") so the word stays inside the circle crop.
    store_icons.tag(img, "STARTER", 50)
    img.save(TARGET)
    print(TARGET)


if __name__ == "__main__":
    # Distance check: everything must sit inside the circle Roblox crops to.
    assert math.hypot(150 - SIZE / 2, 150 - SIZE / 2) < 216
    build()
