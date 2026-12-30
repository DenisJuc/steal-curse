"""Cuts out the purchase and Fortune Slip art: assets/Icons/unlock/*.png, 512 px, transparent.

    python tools/unlock_art.py <folder with ChestShut.png, ChestOpen.png and Slip<Tier>.png>

Slips go through icon_cutout (each fills its picture). The two chests share one crop, so the open one
sits exactly on the shut one when the lid snaps open (client UI/UnlockShow).
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import icon_cutout  # noqa: E402
from icon_cutout import SIZE, background_mask, cutout  # noqa: E402

# The holes in the bows are small, and nothing in this art is the background's grey.
icon_cutout.POCKET_SHARE = 0.0001

OUT = Path(__file__).resolve().parents[1] / "assets" / "Icons" / "unlock"
SLIPS = ["SlipRare", "SlipEpic", "SlipLegendary", "SlipMythic"]


def cut(path: Path) -> Image.Image:
    image = Image.open(path).convert("RGB")
    solid = ~background_mask(np.asarray(image).astype(np.int16))
    alpha = Image.fromarray((solid * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    image.putalpha(alpha)
    return image


def main(folder: Path) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name in SLIPS:
        cutout(str(folder / f"{name}.png"), str(OUT / f"{name}.png"), False)
    shut, opened = cut(folder / "ChestShut.png"), cut(folder / "ChestOpen.png")
    box = opened.split()[3].point(lambda v: 255 if v > 16 else 0).getbbox()
    side = int(max(box[2] - box[0], box[3] - box[1]) * 1.04)
    left, top = (box[0] + box[2] - side) // 2, (box[1] + box[3] - side) // 2
    for name, art in (("ChestShut", shut), ("ChestOpen", opened)):
        art.crop((left, top, left + side, top + side)).resize((SIZE, SIZE), Image.LANCZOS).save(OUT / f"{name}.png")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
