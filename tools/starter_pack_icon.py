"""The Starter Pack's pass picture: store/icons/passes/StarterPack.png (512 px, Creator Dashboard).

    python tools/starter_pack_icon.py

The art (Dec 30, Denis: "make a cool icon for the starter pack") is the Straw Hat chest bursting open,
drawn with an image model and framed so the whole chest fits the circle Roblox crops pass icons to.
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]

art = Image.open(ROOT / "assets" / "Icons" / "unlock" / "StarterPackArt.jpg").convert("RGB")
art.resize((512, 512), Image.LANCZOS).save(ROOT / "store" / "icons" / "passes" / "StarterPack.png", optimize=True)
