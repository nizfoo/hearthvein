"""Wreck hull plates: painted outer plates and exposed inner framing, a few variants of each.

Wrecks are grids of square plates the player cuts away; the game picks a variant per plate.
  python3 wreck_plates.py <art/wrecks dir> [size=64]
Writes plate_outer_0..3.png and plate_inner_0..3.png (light from the upper left, inked edges).
"""
import sys, os
import numpy as np
import cv2

OUT = sys.argv[1]
S = int(next((a[5:] for a in sys.argv if a.startswith("size=")), 64))
K = 4                                   # supersample, then shrink
W = S * K
os.makedirs(OUT, exist_ok=True)
INK = (34, 22, 16)
PAINTS = ["#5b6470", "#8a6a3a", "#5a2a20", "#4a5a52"]


def hexc(h, k=1.0):
    return tuple(int(min(255, int(h[i:i + 2], 16) * k)) for i in (5, 3, 1))


def noise(seed, s):
    rng = np.random.default_rng(seed)
    n = rng.random((W // s + 2, W // s + 2)).astype(np.float32)
    return cv2.resize(n, (W, W), interpolation=cv2.INTER_CUBIC)[:W, :W]


def finish(img, seed):
    img = img.astype(np.float32)
    img *= (0.85 + 0.3 * noise(seed, 8))[:, :, None]
    soot = np.clip((noise(seed + 1, 40) - 0.55) * 3, 0, 1)[:, :, None]
    img = img * (1 - soot * 0.6)
    img = np.clip(img, 0, 255).astype(np.uint8)
    cv2.rectangle(img, (2, 2), (W - 3, W - 3), INK, 3 * K, cv2.LINE_AA)
    small = cv2.resize(img, (S, S), interpolation=cv2.INTER_AREA)
    return np.dstack([small, np.full((S, S), 255, np.uint8)])


def outer(i):
    rng = np.random.default_rng(10 + i)
    base = hexc(PAINTS[i])
    img = np.zeros((W, W, 3), np.uint8)
    img[:] = base
    b = 5 * K
    # bevel: lit top-left edge, shaded bottom-right
    cv2.fillPoly(img, [np.array([(0, 0), (W, 0), (W - b, b), (b, b), (b, W - b), (0, W)])], hexc(PAINTS[i], 1.35))
    cv2.fillPoly(img, [np.array([(W, W), (0, W), (b, W - b), (W - b, W - b), (W - b, b), (W, 0)])], hexc(PAINTS[i], 0.6))
    # panel seam and rivets
    if i % 2 == 0:
        cv2.line(img, (b, W // 2), (W - b, W // 2), INK, 2 * K, cv2.LINE_AA)
    for (x, y) in ((b * 2, b * 2), (W - b * 2, b * 2), (b * 2, W - b * 2), (W - b * 2, W - b * 2)):
        cv2.circle(img, (x, y), int(1.8 * K), hexc("#c8913f"), -1, cv2.LINE_AA)
        cv2.circle(img, (x, y), int(1.8 * K), INK, K, cv2.LINE_AA)
    # chipped paint to bare steel, scratches
    chips = (noise(20 + i, 10) > 0.9).astype(np.uint8)
    img[chips > 0] = (img[chips > 0] * 0.4 + np.array(hexc("#9aa3ad")) * 0.6).astype(np.uint8)
    for _ in range(4):
        x0, y0 = rng.integers(0, W, 2)
        cv2.line(img, (int(x0), int(y0)), (int(x0 + rng.integers(-60, 60)), int(y0 + rng.integers(-20, 20))), hexc("#b0b8c0"), K, cv2.LINE_AA)
    if i == 1:   # a hazard stripe on one variant
        for k in range(-2, 6):
            x = k * 12 * K
            cv2.fillPoly(img, [np.array([(x, W - 10 * K), (x + 6 * K, W - 10 * K), (x + 12 * K, W - 4 * K), (x + 6 * K, W - 4 * K)])], (30, 160, 220))
    return finish(img, 30 + i)


def inner(i):
    rng = np.random.default_rng(50 + i)
    img = np.zeros((W, W, 3), np.uint8)
    img[:] = hexc("#22252a")
    # girders: a frame and a cross member, lit on their upper-left faces
    g = 6 * K
    for (p0, p1) in (((0, 0), (W, g)), ((0, 0), (g, W)), ((0, W - g), (W, W)), ((W - g, 0), (W, W))):
        cv2.rectangle(img, p0, p1, hexc("#4d535b"), -1)
    if i % 2:
        cv2.rectangle(img, (W // 2 - g // 2, 0), (W // 2 + g // 2, W), hexc("#5a616a"), -1)
        cv2.line(img, (W // 2 - g // 2, 0), (W // 2 - g // 2, W), hexc("#7a838d"), K)
    else:
        cv2.line(img, (g, g), (W - g, W - g), hexc("#5a616a"), 4 * K, cv2.LINE_AA)
    # pipes and a cable
    y = int(rng.integers(W // 4, 3 * W // 4))
    cv2.line(img, (0, y), (W, y + int(rng.integers(-10, 10))), hexc("#c8913f", 0.8), 3 * K, cv2.LINE_AA)
    cv2.line(img, (0, y - 2 * K), (W, y - 2 * K), hexc("#f0c070"), K, cv2.LINE_AA)
    pts = np.array([(0, int(W * 0.2)), (W // 3, int(W * 0.35)), (2 * W // 3, int(W * 0.15)), (W, int(W * 0.3))], np.int32)
    cv2.polylines(img, [pts], False, hexc("#141416"), 2 * K, cv2.LINE_AA)
    return finish(img, 70 + i)


for i in range(4):
    cv2.imwrite(os.path.join(OUT, f"plate_outer_{i}.png"), outer(i))
    cv2.imwrite(os.path.join(OUT, f"plate_inner_{i}.png"), inner(i))
print("wreck plates ->", OUT)
