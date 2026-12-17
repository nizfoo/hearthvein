"""Composite a Blender concept render (transparent) over a painted-style nebula and star backdrop.
python tools/blender/concept_backdrop.py in.png out.png"""
import sys, random
import numpy as np
from PIL import Image, ImageFilter
src = Image.open(sys.argv[1]).convert("RGBA")
w, h = src.size
rng = np.random.default_rng(4)
yy, xx = np.mgrid[0:h, 0:w] / max(w, h)
bg = np.zeros((h, w, 3)) + np.array([6, 7, 11]) / 255
for cx, cy, r, col, a in [(0.15, 0.25, 0.45, (40, 110, 140), 0.55), (0.75, 0.6, 0.5, (90, 40, 150), 0.5), (0.4, 1.3, 0.5, (150, 60, 20), 0.6)]:
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / r
    k = np.clip(np.exp(-d * d * 3) * a, 0, 1)[..., None]
    bg = bg * (1 - k * 0.5) + np.array(col) / 255 * k * 0.5
noise = Image.fromarray((rng.random((h // 8, w // 8)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(12))
bg *= (0.75 + 0.5 * np.asarray(noise)[..., None] / 255)
img = Image.fromarray(np.clip(bg * 255, 0, 255).astype(np.uint8)).convert("RGBA")
px = img.load()
for i in range(int(w * h / 2500)):
    x, y = rng.integers(0, w), rng.integers(0, h)
    v = int(rng.uniform(90, 230))
    px[x, y] = (v, v, int(v * 1.05), 255)
glow = src.filter(ImageFilter.GaussianBlur(14))
img.alpha_composite(Image.eval(glow, lambda v: v))
img.alpha_composite(src)
img.convert("RGB").save(sys.argv[2])
