"""Ink and glow pass for the ship concept renders.

Reads t{tier}_{view}_beauty/norm/id/depth.png from a folder and writes t{tier}_{view}_ink.png:
  - edges where part ids change, normals turn sharply or depth jumps become ink lines
  - the outer silhouette gets a heavier line
  - bright saturated pixels bloom softly
  python3 ink_ship.py <folder> [tiers] [views]
"""
import sys, os
import numpy as np
import cv2

d = sys.argv[1]
tiers = sys.argv[2] if len(sys.argv) > 2 else "0123"
views = (sys.argv[3] if len(sys.argv) > 3 else "top,q").split(",")
INK = np.array([16, 22, 34], np.float32)  # BGR, warm near-black


def load(p, flags=cv2.IMREAD_UNCHANGED):
    im = cv2.imread(p, flags)
    if im is None:
        raise SystemExit("missing " + p)
    return im


def grad(im, thr):
    im = im.astype(np.float32)
    k = np.ones((3, 3), np.uint8)
    mx = cv2.dilate(im, k)
    mn = cv2.erode(im, k)
    g = (mx - mn)
    if g.ndim == 3:
        g = g.max(axis=2)
    return (g > thr).astype(np.uint8)


for t in tiers:
    for v in views:
        b = f"{d}/t{t}_{v}_"
        if not os.path.exists(b + "beauty.png"):
            continue
        beauty = load(b + "beauty.png")
        h, w = beauty.shape[:2]
        s = w / 1200.0
        alpha = beauty[:, :, 3].astype(np.float32) / 255
        rgb = beauty[:, :, :3].astype(np.float32)
        norm = load(b + "norm.png")[:, :, :3]
        idp = load(b + "id.png")[:, :, :3]
        dep = load(b + "depth.png")[:, :, 0]
        inner = grad(idp, 10) | grad(norm, 110) | grad(dep, 8)
        inner &= (alpha > 0.5).astype(np.uint8)
        sil = grad((alpha * 255).astype(np.uint8), 120)
        lw = max(1, int(round(1.3 * s)))
        ow = max(2, int(round(3.6 * s)))
        inner = cv2.dilate(inner, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (lw, lw)))
        outer = cv2.dilate(sil, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (ow, ow)))
        lines = np.maximum(inner * 0.92, outer * 1.0).astype(np.float32)
        lines = cv2.GaussianBlur(lines, (0, 0), 0.6 * s)
        # deepen shadows a touch toward a comic two-tone read, keep the lights
        lum = rgb.mean(axis=2, keepdims=True)
        rgb = rgb * (0.82 + 0.18 * np.clip(lum / 90.0, 0, 1))
        # bloom from hot pixels
        hsv = cv2.cvtColor(beauty[:, :, :3], cv2.COLOR_BGR2HSV).astype(np.float32)
        hot = ((hsv[:, :, 2] > 200) & (hsv[:, :, 1] > 90)).astype(np.float32)[:, :, None] * rgb
        small = cv2.resize(hot, (w // 4, h // 4), interpolation=cv2.INTER_AREA)
        bloom = cv2.resize(cv2.GaussianBlur(small, (0, 0), 6 * s) * 1.6 + cv2.GaussianBlur(small, (0, 0), 2 * s) * 0.8, (w, h))
        a_out = np.maximum(alpha, lines)
        col = rgb * (1 - lines[:, :, None]) + INK * lines[:, :, None]
        # bloom can spill outside the hull
        ba = np.clip(bloom.max(axis=2) / 255.0, 0, 1)
        col = col * a_out[:, :, None] + bloom
        a_fin = np.clip(np.maximum(a_out, ba), 0, 1)
        col = np.where(a_fin[:, :, None] > 0.001, col / np.maximum(a_fin[:, :, None], 1e-3), 0)
        out = np.dstack([np.clip(col, 0, 255), a_fin * 255]).astype(np.uint8)
        cv2.imwrite(b + "ink.png", out)
        print("wrote", b + "ink.png")
