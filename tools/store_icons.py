"""Builds the 512 px store icons (game passes, developer products, badges) for the Creator Hub.

Each icon is a dark lacquer medallion with a metal rim and a soft violet or gold glow, with an
icon from assets/PackIcons (gvesster "Free Icon Pack", commercial use allowed; icons are only
scaled, never redrawn or recoloured) and, for some, a short gold tag ("x2", "25"). Content stays
inside the central circle because Roblox shows badges cropped to a circle.

Run:  python tools/store_icons.py      ->  store/icons/{passes,products,badges}/<Key>.png
"""

import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICONS = os.path.join(ROOT, "assets", "PackIcons")
OUT = os.path.join(ROOT, "store", "icons")
SIZE = 512
FONT = "C:/Windows/Fonts/seguibl.ttf"

GOLD = (240, 194, 104)
GOLD_DARK = (122, 86, 38)
VIOLET = (190, 150, 240)
CRIMSON = (184, 50, 63)
INK = (24, 16, 34)

# key -> (icon file(s), glow, rim, tag)
PASSES = {
    "DoubleLuck": (["Luck"], GOLD, GOLD, "x2"),
    "FasterSeal": (["PotionHaste"], VIOLET, GOLD, None),
    "MoreIncome": (["CursedEnergyPurpleFire"], VIOLET, GOLD, "+50%"),
    "AutoEquip": (["Pedestals"], GOLD, GOLD, None),
    "GoldenPedestal": (["Pedestals"], GOLD, GOLD, "7th"),
}
PRODUCTS = {
    "LuckPotion": (["PotionLuck"], GOLD, GOLD, None),
    "PotionBundle": (["PotionHaste", "PotionLuck", "PotionFortune"], VIOLET, GOLD, None),
    "ServerLuck": (["Luck"], GOLD, GOLD, "x2"),
    "EventBloodMoon": (["Shrine"], CRIMSON, GOLD, None),
    "EventSpiritStorm": (["Lightning"], VIOLET, GOLD, None),
    "EventStarFall": (["SpiritSight"], GOLD, GOLD, None),
}
BADGES = {
    "FirstSeal": (["Bind"], VIOLET, GOLD, None),
    "FirstShowcase": (["Crown"], GOLD, GOLD, None),
    "HuntStreak2": (["Streak"], GOLD, GOLD, "x2"),
    "FirstLegendary": (["Diamond"], GOLD, GOLD, None),
    "FirstMythic": (["Diamond"], CRIMSON, CRIMSON, None),
    "FirstCosmic": (["Diamond"], VIOLET, VIOLET, None),
    "Codex25": (["Codex"], VIOLET, GOLD, "25"),
    "Codex50": (["Codex"], VIOLET, GOLD, "50"),
    "Codex100": (["Codex"], GOLD, GOLD, "100"),
    "FirstRebirth": (["Rebirth"], VIOLET, GOLD, None),
}


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def medallion(glow, rim):
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    c = SIZE / 2
    # Soft outer glow.
    halo = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(halo)
    d.ellipse((24, 24, SIZE - 24, SIZE - 24), fill=glow + (150,))
    halo = halo.filter(ImageFilter.GaussianBlur(22))
    img.alpha_composite(halo)
    # Lacquer face: radial gradient, lighter at the top.
    face = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    px = face.load()
    r = 216
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x - c, y - c
            dist = math.hypot(dx, dy)
            if dist <= r:
                t = min(1, dist / r)
                top = max(0, -dy / r) * 0.35
                base = lerp((58, 38, 80), INK, t * 0.9)
                col = lerp(base, glow, top * 0.35 + (1 - t) * 0.12)
                px[x, y] = col + (255,)
    img.alpha_composite(face)
    d = ImageDraw.Draw(img)
    # Metal rim with a dark outer edge and a thin inner rule.
    d.ellipse((c - r - 10, c - r - 10, c + r + 10, c + r + 10), outline=lerp(rim, (0, 0, 0), 0.55), width=6)
    d.ellipse((c - r - 4, c - r - 4, c + r + 4, c + r + 4), outline=rim, width=10)
    d.ellipse((c - r + 16, c - r + 16, c + r - 16, c + r - 16), outline=rim + (110,), width=2)
    # Eight studs on the rim.
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        x, y = c + math.cos(a) * (r + 1), c + math.sin(a) * (r + 1)
        d.ellipse((x - 5, y - 5, x + 5, y + 5), fill=(255, 246, 214))
    # Glow pool behind the icon.
    pool = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(pool).ellipse((c - 120, c - 120, c + 120, c + 120), fill=glow + (120,))
    img.alpha_composite(pool.filter(ImageFilter.GaussianBlur(40)))
    return img


def paste_icons(img, names, has_tag):
    loaded = [Image.open(os.path.join(ICONS, n + ".png")).convert("RGBA") for n in names]
    if len(loaded) == 1:
        side = 250 if has_tag else 290
        spots = [(SIZE / 2, SIZE / 2 - (18 if has_tag else 0), side)]
    else:
        side = 190
        spots = [(SIZE / 2 - 92, SIZE / 2 + 18, side), (SIZE / 2 + 92, SIZE / 2 + 18, side), (SIZE / 2, SIZE / 2 - 50, side)]
    for icon, (x, y, s) in zip(loaded, spots):
        icon = icon.resize((s, s), Image.LANCZOS)
        shadow = Image.new("RGBA", icon.size, (0, 0, 0, 0))
        shadow.putalpha(icon.getchannel("A").point(lambda a: a * 0.55))
        shadow = shadow.filter(ImageFilter.GaussianBlur(8))
        img.alpha_composite(shadow, (round(x - s / 2 + 4), round(y - s / 2 + 10)))
        img.alpha_composite(icon, (round(x - s / 2), round(y - s / 2)))


def tag(img, text, size=None):
    d = ImageDraw.Draw(img)
    font = ImageFont.truetype(FONT, size or (78 if len(text) <= 3 else 64))
    box = d.textbbox((0, 0), text, font=font)
    w, h = box[2] - box[0], box[3] - box[1]
    pad_x, pad_y = 26, 12
    cx, cy = SIZE / 2, SIZE / 2 + 128
    rect = (cx - w / 2 - pad_x, cy - h / 2 - pad_y, cx + w / 2 + pad_x, cy + h / 2 + pad_y)
    d.rounded_rectangle(rect, radius=26, fill=INK + (235,), outline=GOLD, width=5)
    d.text((cx - w / 2 - box[0], cy - h / 2 - box[1]), text, font=font, fill=GOLD, stroke_width=3, stroke_fill=GOLD_DARK)


def build(group, table):
    folder = os.path.join(OUT, group)
    os.makedirs(folder, exist_ok=True)
    for key, (names, glow, rim, text) in table.items():
        img = medallion(glow, rim)
        paste_icons(img, names, text is not None)
        if text:
            tag(img, text)
        img.save(os.path.join(folder, key + ".png"))
        print(group, key)


if __name__ == "__main__":
    build("passes", PASSES)
    build("products", PRODUCTS)
    build("badges", BADGES)
