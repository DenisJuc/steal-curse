"""Brand art for Cursed Shrine Studios and Seal a Curse, drawn as clean vector shapes (no renders,
no third-party art): a crimson torii gate in front of a full moon, two paper talismans drifting
in violet mist, inside a gold-ringed crest.

Run:  python tools/brand_art.py
  -> store/group/emblem.png        512 x 512   community emblem (crest on dark)
  -> store/group/cover.png         1440 x 456  community cover photo
  -> store/game_icon.png           512 x 512   experience icon (full-bleed scene, no text)
Drawn at 4x and scaled down for smooth edges. Palette: docs/ART_STYLE.md (violet #BE96F0, gold).
"""

import math
import os
import random

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_GROUP = os.path.join(ROOT, "store", "group")
FONT_TITLE = "C:/Windows/Fonts/BOOKOSB.TTF"
FONT_SUB = "C:/Windows/Fonts/seguisb.ttf"
FONT_GLYPH = "C:/Windows/Fonts/msgothic.ttc"

INK = (16, 11, 26)
DEEP = (44, 26, 70)
VIOLET = (190, 150, 240)
GOLD = (240, 194, 104)
GOLD_LIGHT = (255, 232, 170)
GOLD_DARK = (122, 86, 38)
CRIMSON = (178, 44, 56)
CRIMSON_DARK = (104, 22, 32)
MOON = (255, 230, 178)
PAPER = (244, 232, 206)
OUTLINE = (20, 10, 18)


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def radial(size, center, radius, inner, outer, power=1.0):
    """RGB radial gradient image."""
    w, h = size
    cx, cy = center
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    t = np.minimum(1.0, np.hypot(xs - cx, ys - cy) / radius) ** power
    a, b = np.array(inner, np.float32), np.array(outer, np.float32)
    rgb = a + (b - a) * t[..., None]
    return Image.fromarray(np.clip(rgb + 0.5, 0, 255).astype(np.uint8), "RGB")


def glow(base, mask, color, blur, strength=1.0):
    layer = Image.new("RGB", base.size, color)
    m = mask.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: min(255, int(v * strength)))
    base.paste(layer, (0, 0), m)


def fill(base, mask, color, outline=0):
    """Paste a flat shape with an optional dark cartoon outline."""
    if outline:
        # Dilate by blurring and thresholding (a big MaxFilter is very slow at 4x size).
        ring = mask.filter(ImageFilter.GaussianBlur(outline * 0.6)).point(lambda v: 255 if v > 6 else 0)
        base.paste(Image.new("RGB", base.size, OUTLINE), (0, 0), ring)
    base.paste(Image.new("RGB", base.size, color), (0, 0), mask)


def torii_masks(size, cx, ground, unit):
    """(body, shade, tablet) masks of a torii centred on cx, standing on `ground`; unit = scale."""
    body = Image.new("L", size, 0)
    shade = Image.new("L", size, 0)
    d, s = ImageDraw.Draw(body), ImageDraw.Draw(shade)
    u = unit
    # Pillars, a little wider at the foot.
    for side in (-1, 1):
        x = cx + side * 0.42 * u
        top, bottom = ground - 0.86 * u, ground
        d.polygon([(x - 0.055 * u, top), (x + 0.055 * u, top), (x + 0.07 * u, bottom), (x - 0.07 * u, bottom)], fill=255)
        s.polygon([(x + 0.012 * u, top), (x + 0.055 * u, top), (x + 0.07 * u, bottom), (x + 0.02 * u, bottom)], fill=255)
        # Stone footing.
        d.rectangle((x - 0.09 * u, bottom - 0.06 * u, x + 0.09 * u, bottom), fill=255)
    # Kasagi: the top beam, ends sweeping up.
    half, y0, thick = 0.80 * u, ground - 0.98 * u, 0.12 * u
    top_pts, bot_pts = [], []
    for i in range(41):
        t = -1 + i / 20
        lift = (abs(t) ** 3.2) * 0.13 * u
        x = cx + t * half
        top_pts.append((x, y0 - lift))
        bot_pts.append((x, y0 + thick - lift * 0.55))
    d.polygon(top_pts + bot_pts[::-1], fill=255)
    s.polygon([(p[0], p[1] + thick * 0.62) for p in top_pts] + bot_pts[::-1], fill=255)
    # Shimaki under it, then the nuki tie beam.
    d.rectangle((cx - 0.68 * u, y0 + thick, cx + 0.68 * u, y0 + thick + 0.06 * u), fill=255)
    ny = ground - 0.62 * u
    d.rectangle((cx - 0.60 * u, ny, cx + 0.60 * u, ny + 0.085 * u), fill=255)
    s.rectangle((cx - 0.60 * u, ny + 0.05 * u, cx + 0.60 * u, ny + 0.085 * u), fill=255)
    # Gakuzuka: the name tablet between the beams.
    tablet = Image.new("L", size, 0)
    ImageDraw.Draw(tablet).rounded_rectangle(
        (cx - 0.085 * u, y0 + thick + 0.02 * u, cx + 0.085 * u, ny + 0.01 * u), radius=0.02 * u, fill=255
    )
    return body, shade, tablet


def ofuda(size, cx, cy, unit, angle):
    """Mask of a paper talisman (tall strip, pointed top) and its red-ink mask."""
    w, h = 0.16 * unit, 0.44 * unit
    paper = Image.new("L", (int(w * 3), int(h * 1.6)), 0)
    ink = Image.new("L", paper.size, 0)
    ox, oy = paper.size[0] / 2, paper.size[1] / 2
    pts = [(ox - w / 2, oy - h / 2 + w * 0.35), (ox, oy - h / 2), (ox + w / 2, oy - h / 2 + w * 0.35), (ox + w / 2, oy + h / 2), (ox - w / 2, oy + h / 2)]
    ImageDraw.Draw(paper).polygon(pts, fill=255)
    di = ImageDraw.Draw(ink)
    # A red border line and three brush strokes.
    inset = w * 0.16
    di.line([(ox - w / 2 + inset, oy - h / 2 + w * 0.5), (ox - w / 2 + inset, oy + h / 2 - inset), (ox + w / 2 - inset, oy + h / 2 - inset), (ox + w / 2 - inset, oy - h / 2 + w * 0.5)], fill=255, width=max(2, int(w * 0.06)))
    for k, frac in enumerate((0.30, 0.50, 0.68)):
        y = oy - h / 2 + h * frac
        half = w * (0.26 if k != 1 else 0.18)
        di.line([(ox - half, y), (ox + half, y + w * 0.06)], fill=255, width=max(2, int(w * 0.11)))
    di.line([(ox, oy - h / 2 + h * 0.22), (ox, oy + h / 2 - h * 0.2)], fill=255, width=max(2, int(w * 0.08)))
    paper = paper.rotate(angle, resample=Image.BICUBIC, expand=True)
    ink = ink.rotate(angle, resample=Image.BICUBIC, expand=True)
    full_p, full_i = Image.new("L", size, 0), Image.new("L", size, 0)
    at = (int(cx - paper.size[0] / 2), int(cy - paper.size[1] / 2))
    full_p.paste(paper, at)
    full_i.paste(ink, at)
    return full_p, ImageChops.multiply(full_i, full_p)


def scene(size, cx, ground, unit, sky_center, sky_radius):
    """The torii-and-moon scene on a violet night sky, as RGB."""
    img = radial(size, sky_center, sky_radius, DEEP, INK, 0.9)
    W, H = size
    # Stars.
    rnd = random.Random(11)
    d = ImageDraw.Draw(img)
    for _ in range(int(W * H / 9000)):
        x, y = rnd.uniform(0, W), rnd.uniform(0, ground - 0.2 * unit)
        r = rnd.uniform(0.6, 1.8) * unit / 200
        d.ellipse((x - r, y - r, x + r, y + r), fill=lerp(INK, (230, 220, 255), rnd.uniform(0.3, 0.9)))
    # The moon and its halo.
    mx, my, mr = cx, ground - 0.80 * unit, 0.46 * unit
    moon = Image.new("L", size, 0)
    ImageDraw.Draw(moon).ellipse((mx - mr, my - mr, mx + mr, my + mr), fill=255)
    glow(img, moon, VIOLET, unit * 0.22, 0.9)
    glow(img, moon, GOLD, unit * 0.08, 0.8)
    moon_face = radial(size, (mx - mr * 0.3, my - mr * 0.35), mr * 1.6, (255, 244, 214), (244, 196, 128), 1.2)
    img.paste(moon_face, (0, 0), moon)
    # Soft craters.
    cr = Image.new("L", size, 0)
    dc = ImageDraw.Draw(cr)
    for fx, fy, fr in ((0.28, -0.2, 0.16), (-0.32, 0.25, 0.12), (0.1, 0.42, 0.09), (-0.12, -0.38, 0.07)):
        dc.ellipse((mx + fx * mr - fr * mr, my + fy * mr - fr * mr, mx + fx * mr + fr * mr, my + fy * mr + fr * mr), fill=70)
    cr = ImageChops.multiply(cr.filter(ImageFilter.GaussianBlur(unit * 0.01)), moon)
    img.paste(Image.new("RGB", size, (214, 150, 96)), (0, 0), cr)
    # Hills / ground silhouette and mist.
    hill = Image.new("L", size, 0)
    dh = ImageDraw.Draw(hill)
    pts = [(0, H)]
    for i in range(61):
        x = W * i / 60
        y = ground - 0.05 * unit + math.sin(i * 0.55) * 0.025 * unit + math.cos(i * 0.21) * 0.04 * unit
        pts.append((x, y))
    pts.append((W, H))
    dh.polygon(pts, fill=255)
    img.paste(Image.new("RGB", size, (24, 16, 36)), (0, 0), hill)
    mist = Image.new("L", size, 0)
    ImageDraw.Draw(mist).ellipse((cx - 1.3 * unit, ground - 0.16 * unit, cx + 1.3 * unit, ground + 0.22 * unit), fill=150)
    glow(img, mist, VIOLET, unit * 0.09, 0.75)
    # The torii.
    body, shade, tablet = torii_masks(size, cx, ground, unit)
    glow(img, body, CRIMSON, unit * 0.05, 0.5)
    fill(img, body, CRIMSON, outline=max(2, int(unit * 0.018)))
    img.paste(Image.new("RGB", size, CRIMSON_DARK), (0, 0), ImageChops.multiply(shade, body))
    fill(img, tablet, GOLD, outline=max(1, int(unit * 0.01)))
    # 封 on the tablet.
    tb = tablet.getbbox()
    if tb:
        font = ImageFont.truetype(FONT_GLYPH, int((tb[3] - tb[1]) * 0.62))
        gl = Image.new("L", size, 0)
        dg = ImageDraw.Draw(gl)
        box = dg.textbbox((0, 0), "\u5c01", font=font)
        gx = (tb[0] + tb[2]) / 2 - (box[2] - box[0]) / 2 - box[0]
        gy = (tb[1] + tb[3]) / 2 - (box[3] - box[1]) / 2 - box[1]
        dg.text((gx, gy), "\u5c01", font=font, fill=255)
        img.paste(Image.new("RGB", size, CRIMSON_DARK), (0, 0), gl)
    # Two talismans drifting either side, with a faint gold glow.
    for fx, fy, ang in ((-0.86, -0.62, 14), (0.88, -0.34, -11)):
        paper, ink = ofuda(size, cx + fx * unit, ground + fy * unit, unit, ang)
        glow(img, paper, GOLD, unit * 0.04, 0.6)
        fill(img, paper, PAPER, outline=max(1, int(unit * 0.01)))
        img.paste(Image.new("RGB", size, CRIMSON), (0, 0), ink)
    # Sparks.
    for _ in range(18):
        a, rr = rnd.uniform(0, 2 * math.pi), rnd.uniform(0.55, 1.05) * unit
        x, y = cx + math.cos(a) * rr, ground - 0.7 * unit + math.sin(a) * rr * 0.8
        r = rnd.uniform(1.5, 3.5) * unit / 200
        d.ellipse((x - r, y - r, x + r, y + r), fill=rnd.choice([GOLD_LIGHT, (220, 200, 255)]))
    return img


def emblem(px=512):
    S = px * 4
    c = S / 2
    R = S * 0.46  # outer ring radius
    inner = R * 0.86
    base = Image.new("RGB", (S, S), INK)
    # The scene, drawn for the crest face.
    face = scene((S, S), c, c + inner * 0.62, inner * 0.95, (c, c - inner * 0.2), inner * 1.15)
    disc = Image.new("L", (S, S), 0)
    ImageDraw.Draw(disc).ellipse((c - inner, c - inner, c + inner, c + inner), fill=255)
    # Outer glow, then the gold ring (bevel: dark edge, bright band, thin inner rule), then the face.
    ring = Image.new("L", (S, S), 0)
    ImageDraw.Draw(ring).ellipse((c - R, c - R, c + R, c + R), fill=255)
    glow(base, ring, VIOLET, S * 0.03, 0.7)
    d = ImageDraw.Draw(base)
    steps = 40
    for i in range(steps):
        t = i / (steps - 1)
        r = R - (R - inner) * t
        col = lerp(GOLD_DARK, GOLD_LIGHT, math.sin(t * math.pi) ** 0.8) if 0.08 < t < 0.92 else GOLD_DARK
        d.ellipse((c - r, c - r, c + r, c + r), fill=col)
    base.paste(face, (0, 0), disc)
    d.ellipse((c - inner, c - inner, c + inner, c + inner), outline=OUTLINE, width=int(S * 0.008))
    d.ellipse((c - R, c - R, c + R, c + R), outline=OUTLINE, width=int(S * 0.008))
    # Studs on the ring.
    mid = (R + inner) / 2
    for i in range(12):
        a = math.radians(i * 30 + 15)
        x, y = c + math.cos(a) * mid, c + math.sin(a) * mid
        sr = S * 0.012
        d.ellipse((x - sr * 1.25, y - sr * 1.25, x + sr * 1.25, y + sr * 1.25), fill=GOLD_DARK)
        d.ellipse((x - sr, y - sr, x + sr, y + sr), fill=(255, 246, 214))
    return base.resize((px, px), Image.LANCZOS)


def game_icon(px=512):
    S = px * 4
    unit = S * 0.47
    img = scene((S, S), S / 2, S * 0.88, unit, (S / 2, S * 0.38), S * 0.75)
    # Gentle vignette.
    vig = Image.new("L", (S, S), 0)
    ImageDraw.Draw(vig).ellipse((-S * 0.15, -S * 0.15, S * 1.15, S * 1.15), fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(S * 0.08))
    img = Image.composite(img, Image.new("RGB", (S, S), (8, 5, 14)), vig)
    return img.resize((px, px), Image.LANCZOS)


def cover():
    W, H = 1440, 456
    S = 2
    big = (W * S, H * S)
    unit = H * S * 0.56
    img = scene(big, W * S * 0.78, H * S * 0.97, unit, (W * S * 0.78, H * S * 0.35), W * S * 0.55)
    # Darken the left for the title.
    ramp = (np.maximum(0, 1 - np.arange(big[0]) / (big[0] * 0.62)) ** 1.4 * 200).astype(np.uint8)
    shade = Image.fromarray(np.tile(ramp, (big[1], 1)), "L")
    img.paste(Image.new("RGB", big, INK), (0, 0), shade)
    img = img.resize((W, H), Image.LANCZOS)
    d = ImageDraw.Draw(img)
    title = ImageFont.truetype(FONT_TITLE, 70)
    sub = ImageFont.truetype(FONT_SUB, 28)
    x = 90
    d.text((x, 132), "CURSED SHRINE", font=title, fill=GOLD_LIGHT, stroke_width=3, stroke_fill=GOLD_DARK)
    d.text((x, 210), "STUDIOS", font=title, fill=GOLD, stroke_width=3, stroke_fill=GOLD_DARK)
    d.line((x + 4, 304, x + 360, 304), fill=VIOLET, width=3)
    d.text((x + 4, 318), "Makers of Seal a Curse", font=sub, fill=(232, 220, 250))
    return img


if __name__ == "__main__":
    os.makedirs(OUT_GROUP, exist_ok=True)
    em = emblem(512)
    em.save(os.path.join(OUT_GROUP, "emblem.png"))
    cover().save(os.path.join(OUT_GROUP, "cover.png"))
    game_icon(512).save(os.path.join(ROOT, "store", "game_icon.png"))
    print("emblem, cover, game icon written")
