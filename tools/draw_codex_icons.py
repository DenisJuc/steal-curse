"""(Dec 10: the zone icons are now untouched gvesster pack icons - Golden Leaf, Blue House,
Torch - copied into assets/PackIcons; Denis found the drawn ones looked AI-made. Their
functions stay below but are no longer saved.)

Codex icons in the gvesster pack style (flat cel fills + thick navy outline), drawn with Pillow.

One icon per wild zone (Zones page mastery cards) and one per relic family (Rewards page family
sets), so the cards stop sharing a single torii / star (Dec 9 review, Denis).
Output: 256 px transparent PNGs in assets/PackIcons. Upload with tools/ui/upload_ui_images.py.
Usage: python -I tools/draw_codex_icons.py
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from PIL import ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from draw_hud_icons import add_outline, darken, ellipse, lighten, new_layer, poly, rgba, round_rect, save  # noqa: E402


def sparkle(d: ImageDraw.ImageDraw, cx: float, cy: float, s: float, color):
	poly(d, [(cx, cy - s), (cx + s * 0.35, cy - s * 0.35), (cx + s, cy), (cx + s * 0.35, cy + s * 0.35), (cx, cy + s), (cx - s * 0.35, cy + s * 0.35), (cx - s, cy), (cx - s * 0.35, cy - s * 0.35)], color)


# ---------- Haunted Forest: a twisted dead tree with glowing eyes in its hollow ----------
def zone_forest():
	layer = new_layer()
	d = ImageDraw.Draw(layer)
	# Ground mound
	poly(d, [(26, 214), (60, 190), (128, 182), (196, 190), (230, 214), (230, 236), (26, 236)], rgba(70, 150, 70))
	poly(d, [(60, 190), (128, 182), (196, 190), (170, 198), (128, 194), (86, 198)], rgba(100, 185, 90))
	bark = (110, 74, 64)
	# Branches (drawn under the trunk so the joins hide)
	for pts in (
		[(112, 112), (60, 70), (40, 38), (52, 34), (72, 62), (118, 96)],
		[(140, 104), (190, 62), (204, 30), (216, 36), (204, 70), (146, 122)],
		[(116, 140), (66, 128), (40, 138), (38, 126), (68, 114), (118, 124)],
		[(144, 136), (196, 118), (222, 126), (220, 138), (194, 132), (146, 150)],
	):
		poly(d, pts, rgba(*bark))
	# Trunk, flaring at the roots
	poly(d, [(104, 96), (152, 96), (150, 160), (168, 196), (88, 196), (106, 160)], rgba(*bark))
	poly(d, [(104, 96), (122, 96), (120, 160), (104, 196), (88, 196), (106, 160)], lighten(bark, 22))
	# Hollow with two glowing eyes
	ellipse(d, (108, 120, 148, 168), rgba(36, 22, 44))
	ellipse(d, (114, 134, 127, 147), rgba(150, 255, 110))
	ellipse(d, (130, 134, 143, 147), rgba(150, 255, 110))
	# Ghost wisps drifting around
	for cx, cy, r in ((52, 92, 12), (204, 96, 10), (186, 160, 8)):
		ellipse(d, (cx - r, cy - r, cx + r, cy + r), rgba(180, 255, 200))
		poly(d, [(cx - r + 2, cy + 2), (cx + r - 2, cy + 2), (cx + r * 0.2, cy + r * 2.2)], rgba(180, 255, 200))
	sparkle(d, 92, 46, 9, rgba(170, 255, 95))
	sparkle(d, 168, 46, 7, rgba(170, 255, 95))
	return add_outline(layer)


# ---------- Abandoned Village: a crooked house with one lit window ----------
def zone_village():
	layer = new_layer()
	d = ImageDraw.Draw(layer)
	wall = (232, 176, 110)
	roof = (176, 60, 52)
	# Chimney (behind the roof), tilted
	poly(d, [(160, 46), (184, 50), (180, 96), (156, 92)], rgba(150, 130, 140))
	poly(d, [(156, 40), (188, 44), (186, 54), (154, 50)], rgba(180, 160, 170))
	# Walls, leaning a little
	poly(d, [(58, 116), (196, 110), (204, 220), (52, 224)], rgba(*wall))
	poly(d, [(58, 116), (86, 115), (82, 223), (52, 224)], lighten(wall, 22))
	# Roof, crooked
	poly(d, [(30, 124), (122, 36), (224, 116), (206, 130), (122, 58), (46, 138)], rgba(*roof))
	poly(d, [(30, 124), (122, 36), (130, 46), (40, 132)], lighten(roof, 40))
	# Lit window (warm) and a boarded one
	round_rect(d, (78, 140, 116, 178), 5, rgba(255, 214, 80))
	round_rect(d, (84, 146, 110, 172), 3, rgba(255, 240, 160))
	d.line([(97, 140), (97, 178)], fill=rgba(120, 70, 50), width=5)
	d.line([(78, 159), (116, 159)], fill=rgba(120, 70, 50), width=5)
	round_rect(d, (142, 138, 180, 174), 4, rgba(60, 40, 58))
	d.line([(138, 146), (184, 166)], fill=rgba(170, 120, 80), width=9)
	d.line([(138, 166), (184, 148)], fill=rgba(170, 120, 80), width=9)
	# Door
	round_rect(d, (110, 186, 142, 222), 6, rgba(120, 72, 52))
	ellipse(d, (132, 202, 138, 208), rgba(255, 214, 80))
	# Bats
	for cx, cy, s in ((54, 62, 1.0), (206, 70, 0.8)):
		poly(d, [(cx - 18 * s, cy), (cx - 8 * s, cy - 6 * s), (cx, cy + 2 * s), (cx + 8 * s, cy - 6 * s), (cx + 18 * s, cy), (cx, cy + 8 * s)], rgba(70, 50, 90))
	return add_outline(layer)


# ---------- Ancient Ruins: broken stone columns around a glowing crystal ----------
def zone_ruins():
	layer = new_layer()
	d = ImageDraw.Draw(layer)
	stone = (196, 190, 210)
	shade = (150, 142, 172)
	# Base slab
	poly(d, [(24, 206), (232, 206), (222, 236), (34, 236)], rgba(*shade))
	poly(d, [(24, 206), (232, 206), (228, 216), (28, 216)], lighten(shade, 25))
	# Left column, whole, with a capital
	round_rect(d, (40, 58, 96, 74), 4, rgba(*stone))
	round_rect(d, (48, 72, 88, 206), 6, rgba(*stone))
	for x in (56, 68, 80):
		d.line([(x, 78), (x, 200)], fill=rgba(*shade), width=3)
	# Right column, broken off with a jagged top
	poly(d, [(168, 206), (168, 108), (180, 96), (188, 112), (198, 100), (208, 116), (208, 206)], rgba(*stone))
	for x in (178, 190, 200):
		d.line([(x, 120), (x, 200)], fill=rgba(*shade), width=3)
	# Fallen block
	poly(d, [(176, 180), (226, 172), (232, 200), (182, 208)], rgba(*shade))
	poly(d, [(176, 180), (226, 172), (228, 182), (178, 190)], lighten(shade, 25))
	# Crystal in the middle, glowing violet
	ellipse(d, (98, 92, 158, 152), rgba(190, 150, 255, 120))
	poly(d, [(128, 70), (152, 120), (128, 196), (104, 120)], rgba(140, 100, 245))
	poly(d, [(128, 70), (128, 196), (104, 120)], rgba(180, 150, 255))
	poly(d, [(128, 70), (140, 110), (128, 120)], rgba(230, 215, 255))
	sparkle(d, 158, 70, 10, rgba(230, 210, 255))
	sparkle(d, 104, 172, 7, rgba(230, 210, 255))
	return add_outline(layer)


# ---------- Demonic: a red oni mask ----------
def family_demonic():
	layer = new_layer()
	d = ImageDraw.Draw(layer)
	red = (220, 56, 56)
	# Horns
	poly(d, [(70, 92), (46, 30), (62, 28), (98, 80)], rgba(250, 236, 200))
	poly(d, [(186, 92), (210, 30), (194, 28), (158, 80)], rgba(250, 236, 200))
	poly(d, [(70, 92), (52, 42), (60, 40), (84, 86)], rgba(255, 250, 230))
	# Face
	ellipse(d, (50, 64, 206, 226), rgba(*red))
	ellipse(d, (62, 72, 150, 150), lighten(red, 30))
	# Angry brows and yellow eyes
	poly(d, [(70, 112), (118, 126), (116, 138), (68, 124)], darken(red, 90))
	poly(d, [(186, 112), (138, 126), (140, 138), (188, 124)], darken(red, 90))
	ellipse(d, (80, 128, 114, 156), rgba(255, 220, 60))
	ellipse(d, (142, 128, 176, 156), rgba(255, 220, 60))
	ellipse(d, (92, 136, 104, 150), rgba(40, 20, 30))
	ellipse(d, (154, 136, 166, 150), rgba(40, 20, 30))
	# Grin with fangs
	round_rect(d, (82, 172, 174, 206), 14, rgba(70, 20, 30))
	poly(d, [(92, 174), (104, 174), (98, 196)], rgba(255, 250, 240))
	poly(d, [(152, 174), (164, 174), (158, 196)], rgba(255, 250, 240))
	return add_outline(layer)


# ---------- Spiritual: a friendly ghost with spirit flames ----------
def family_spiritual():
	layer = new_layer()
	d = ImageDraw.Draw(layer)
	body = (226, 246, 255)
	# Flames (behind)
	for cx, cy, s, col in ((52, 96, 1.0, (110, 220, 255)), (204, 120, 0.85, (110, 220, 255))):
		poly(d, [(cx, cy - 34 * s), (cx + 16 * s, cy), (cx + 10 * s, cy + 18 * s), (cx - 10 * s, cy + 18 * s), (cx - 16 * s, cy)], rgba(*col))
		poly(d, [(cx, cy - 14 * s), (cx + 8 * s, cy + 4 * s), (cx, cy + 14 * s), (cx - 8 * s, cy + 4 * s)], rgba(220, 250, 255))
	# Ghost body with a wavy tail
	ellipse(d, (68, 40, 188, 160), rgba(*body))
	poly(d, [(68, 100), (188, 100), (190, 206), (168, 190), (148, 214), (128, 192), (108, 214), (88, 190), (66, 206)], rgba(*body))
	ellipse(d, (80, 52, 130, 100), rgba(255, 255, 255))
	# Face
	ellipse(d, (98, 92, 120, 120), rgba(40, 60, 100))
	ellipse(d, (136, 92, 158, 120), rgba(40, 60, 100))
	ellipse(d, (103, 96, 111, 104), rgba(255, 255, 255))
	ellipse(d, (141, 96, 149, 104), rgba(255, 255, 255))
	ellipse(d, (116, 128, 140, 146), rgba(40, 60, 100))
	ellipse(d, (84, 118, 98, 130), rgba(255, 170, 200))
	ellipse(d, (158, 118, 172, 130), rgba(255, 170, 200))
	return add_outline(layer)


# ---------- Arcane: a crystal ball on a gold stand ----------
def family_arcane():
	layer = new_layer()
	d = ImageDraw.Draw(layer)
	gold = (236, 176, 50)
	# Stand
	poly(d, [(78, 184), (178, 184), (196, 226), (60, 226)], rgba(*gold))
	poly(d, [(78, 184), (178, 184), (182, 196), (74, 196)], lighten(gold, 40))
	# Ball
	ellipse(d, (54, 36, 202, 184), rgba(150, 90, 240))
	ellipse(d, (66, 48, 190, 172), rgba(176, 120, 255))
	# Swirl inside
	d.arc((88, 70, 168, 150), start=200, end=470, fill=rgba(230, 200, 255), width=10)
	d.arc((108, 90, 148, 130), start=20, end=290, fill=rgba(230, 200, 255), width=8)
	# Shine
	ellipse(d, (82, 58, 118, 88), rgba(255, 255, 255, 220))
	sparkle(d, 206, 50, 12, rgba(255, 230, 120))
	sparkle(d, 44, 160, 8, rgba(255, 230, 120))
	return add_outline(layer)


# ---------- Astral: a star with a ringed planet ----------
def family_astral():
	layer = new_layer()
	d = ImageDraw.Draw(layer)
	# Planet behind, top right
	ellipse(d, (138, 34, 214, 110), rgba(80, 150, 255))
	ellipse(d, (146, 42, 186, 78), rgba(130, 190, 255))
	d.arc((120, 56, 232, 90), start=-20, end=200, fill=rgba(255, 220, 120), width=8)
	# Big star
	cx, cy, outer, inner = 112, 148, 84, 38
	pts = []
	for i in range(10):
		r = outer if i % 2 == 0 else inner
		a = -math.pi / 2 + i * math.pi / 5
		pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
	poly(d, pts, rgba(255, 206, 60))
	poly(d, [pts[0], pts[1], (cx, cy), pts[9]], rgba(255, 236, 140))
	poly(d, [pts[8], pts[9], (cx, cy), pts[7]], rgba(255, 224, 100))
	# Face on the star
	ellipse(d, (92, 136, 104, 150), rgba(90, 50, 30))
	ellipse(d, (120, 136, 132, 150), rgba(90, 50, 30))
	d.arc((100, 148, 124, 168), start=20, end=160, fill=rgba(90, 50, 30), width=4)
	sparkle(d, 214, 168, 12, rgba(200, 230, 255))
	sparkle(d, 40, 60, 9, rgba(200, 230, 255))
	return add_outline(layer)


def main():
	icons = {
		# "ZoneForest": zone_forest(),
		# "ZoneVillage": zone_village(),
		# "ZoneRuins": zone_ruins(),
		"FamilyDemonic": family_demonic(),
		"FamilySpiritual": family_spiritual(),
		"FamilyArcane": family_arcane(),
		"FamilyAstral": family_astral(),
	}
	for name, im in icons.items():
		save(name, im)


if __name__ == "__main__":
	main()
