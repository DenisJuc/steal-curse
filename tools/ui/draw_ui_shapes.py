"""UI shape images for the Dec 9 restyle (Heroes RNG / PS99 look), drawn with Pillow.

Outputs transparent PNGs in assets/UI:
  hex_tile.png    flat-top hexagon: thick near-black outline, white-to-grey fill (tint it with
                  ImageColor3: the fill takes the colour, the outline stays dark), soft top shine.
  hex_glow.png    blurred white hexagon for "buy now" / selected glows (tint gold/white).
  pattern.png     faint tileable sparkle pattern for light panel bodies (ScaleType Tile).
  rays.png        white sunburst fading out from the centre, behind shop icons (spin it slowly).
Usage: python -I tools/ui/draw_ui_shapes.py
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "assets" / "UI"
SS = 4  # supersampling


def hex_points(cx: float, cy: float, r: float) -> list[tuple[float, float]]:
	# Flat-top: vertices at 0, 60, ... degrees.
	return [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in range(0, 360, 60)]


def hex_tile() -> Image.Image:
	w = 256
	r = w / 2
	h = round(math.sqrt(3) * r)
	big = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
	d = ImageDraw.Draw(big)
	cx, cy = w * SS / 2, h * SS / 2
	R = r * SS
	outline = 13 * SS
	d.polygon(hex_points(cx, cy, R - 1), fill=(18, 14, 30, 255))
	# Fill: vertical gradient white -> grey, inside the outline.
	inner = R - outline / math.cos(math.radians(30))
	mask = Image.new("L", big.size, 0)
	ImageDraw.Draw(mask).polygon(hex_points(cx, cy, inner), fill=255)
	grad = Image.new("RGBA", big.size)
	gd = ImageDraw.Draw(grad)
	top, bottom = cy - inner * math.sqrt(3) / 2, cy + inner * math.sqrt(3) / 2
	for y in range(big.size[1]):
		t = min(1, max(0, (y - top) / (bottom - top)))
		v = round(255 - 62 * t)
		gd.line([(0, y), (big.size[0], y)], fill=(v, v, v, 255))
	big.paste(grad, (0, 0), mask)
	# Shine: a lighter band across the top third, clipped to the fill.
	shine = Image.new("L", big.size, 0)
	sd = ImageDraw.Draw(shine)
	shine_r = inner * 0.86
	sd.polygon(hex_points(cx, cy - inner * 0.08, shine_r), fill=70)
	cut = Image.new("L", big.size, 0)
	ImageDraw.Draw(cut).rectangle([0, cy - inner * 0.1, big.size[0], big.size[1]], fill=255)
	shine.paste(0, (0, 0), cut)
	shine = shine.filter(ImageFilter.GaussianBlur(3 * SS))
	white = Image.new("RGBA", big.size, (255, 255, 255, 255))
	shine_mask = Image.composite(shine, Image.new("L", big.size, 0), mask)
	big.paste(white, (0, 0), shine_mask)
	return big.resize((w, h), Image.LANCZOS)


def hex_glow() -> Image.Image:
	w = 256
	h = round(math.sqrt(3) * w / 2)
	pad = 40
	img = Image.new("L", (w + pad * 2, h + pad * 2), 0)
	ImageDraw.Draw(img).polygon(hex_points(img.size[0] / 2, img.size[1] / 2, w / 2 - 4), fill=255)
	img = img.filter(ImageFilter.GaussianBlur(16))
	out = Image.new("RGBA", img.size, (255, 255, 255, 0))
	out.putalpha(img)
	return out


def sparkle(d: ImageDraw.ImageDraw, x: float, y: float, s: float, a: int):
	pts = [(x, y - s), (x + s * 0.28, y - s * 0.28), (x + s, y), (x + s * 0.28, y + s * 0.28),
		(x, y + s), (x - s * 0.28, y + s * 0.28), (x - s, y), (x - s * 0.28, y - s * 0.28)]
	d.polygon(pts, fill=(60, 40, 110, a))


def pattern() -> Image.Image:
	size = 160
	big = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
	d = ImageDraw.Draw(big)
	for x, y, s in ((40, 40, 12), (120, 120, 12)):
		sparkle(d, x * SS, y * SS, s * SS, 255)
	for x, y in ((120, 40), (40, 120)):
		r = 4 * SS
		d.ellipse([x * SS - r, y * SS - r, x * SS + r, y * SS + r], fill=(60, 40, 110, 255))
	return big.resize((size, size), Image.LANCZOS)


def rays() -> Image.Image:
	size = 512
	big = Image.new("L", (size * SS, size * SS), 0)
	d = ImageDraw.Draw(big)
	c = size * SS / 2
	count = 14
	for i in range(count):
		a = math.radians(i * 360 / count)
		half = math.radians(360 / count / 4)
		far = c * 1.5
		d.polygon([(c, c), (c + far * math.cos(a - half), c + far * math.sin(a - half)),
			(c + far * math.cos(a + half), c + far * math.sin(a + half))], fill=255)
	img = big.resize((size, size), Image.LANCZOS)
	# Fade out toward the edge so the burst has no hard rim.
	fade = Image.new("L", (size, size), 0)
	fd = ImageDraw.Draw(fade)
	steps = 64
	for s in range(steps, 0, -1):
		r = size / 2 * s / steps
		fd.ellipse([size / 2 - r, size / 2 - r, size / 2 + r, size / 2 + r], fill=round(255 * (1 - s / steps) ** 1.7))
	alpha = Image.composite(img, Image.new("L", img.size, 0), fade)
	out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
	out.putalpha(alpha)
	return out


def main():
	OUT.mkdir(parents=True, exist_ok=True)
	hex_tile().save(OUT / "hex_tile.png")
	hex_glow().save(OUT / "hex_glow.png")
	pattern().save(OUT / "pattern.png")
	rays().save(OUT / "rays.png")
	print("wrote", *(p.name for p in sorted(OUT.glob("*.png"))))


if __name__ == "__main__":
	main()
