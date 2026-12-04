"""Pull a model's base colour map toward the art-style palette (docs/ART_STYLE.md: surfaces under
about 60% saturation, matte), in place. For Tripo exports whose colours come out loud; a
SurfaceAppearance.Color tint only multiplies, so it can darken a pure red but not calm it.

usage: python -I tools/models/fit_palette.py <basecolor.png> [--cap 0.6] [--knee 0.35] [--value 1.0]
Saturation above `knee` is squeezed so that 100% lands on `cap` (below it nothing changes);
`value` scales brightness. Alpha is kept. Prints the mean saturation before and after.
"""

import argparse

import numpy as np
from PIL import Image


def rgb_to_hsv(rgb):
    mx, mn = rgb.max(axis=-1), rgb.min(axis=-1)
    delta = mx - mn
    s = np.where(mx > 0, delta / np.maximum(mx, 1e-6), 0.0)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    safe = np.maximum(delta, 1e-6)
    h = np.where(mx == r, ((g - b) / safe) % 6, np.where(mx == g, (b - r) / safe + 2, (r - g) / safe + 4))
    h = np.where(delta > 0, h / 6.0, 0.0)
    return h, s, mx


def hsv_to_rgb(h, s, v):
    i = np.floor(h * 6).astype(int) % 6
    f = h * 6 - np.floor(h * 6)
    p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    choices = [(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]
    out = np.zeros(h.shape + (3,))
    for k, (r, g, b) in enumerate(choices):
        mask = i == k
        out[mask] = np.stack([r[mask], g[mask], b[mask]], axis=-1)
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("png")
    parser.add_argument("--cap", type=float, default=0.6)
    parser.add_argument("--knee", type=float, default=0.35)
    parser.add_argument("--value", type=float, default=1.0)
    args = parser.parse_args()
    if not 0 <= args.knee < args.cap <= 1 or args.value <= 0:
        parser.error("need 0 <= knee < cap <= 1 and value > 0")

    img = Image.open(args.png).convert("RGBA")
    data = np.asarray(img).astype(np.float64) / 255.0
    h, s, v = rgb_to_hsv(data[..., :3])
    before = s.mean()
    squeezed = args.knee + (s - args.knee) * (args.cap - args.knee) / (1 - args.knee)
    s = np.where(s > args.knee, squeezed, s)
    v = np.clip(v * args.value, 0, 1)
    data[..., :3] = hsv_to_rgb(h, s, v)
    Image.fromarray((data * 255 + 0.5).astype(np.uint8), "RGBA").save(args.png)
    print(f"{args.png}: mean saturation {before:.2f} -> {s.mean():.2f}")


if __name__ == "__main__":
    main()
