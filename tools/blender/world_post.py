"""Finish world sprite renders (from world_assets.py): ink lines, halve to final size, and pull out a glow layer.

  python3 world_post.py <render dir> <game art dir>
Writes <art>/<name>.png and, where the sprite has lit parts, <art>/<name>_glow.png (additive in game).
"""
import sys, os, json
import numpy as np
import cv2

SRC, ART = sys.argv[1], sys.argv[2]
RAW = os.path.join(SRC, "raw")
meta = json.load(open(os.path.join(SRC, "world_meta.json")))
INK = np.array([16, 22, 34], np.float32)
GLOW_FOR = ("stations/hold", "stations/smelter", "stations/hold_ring", "stations/smelter_ring", "drill/stage_1", "drill/stage_3")


def grad(im, thr):
    im = im.astype(np.float32)
    k = np.ones((3, 3), np.uint8)
    g = cv2.dilate(im, k) - cv2.erode(im, k)
    return ((g.max(axis=2) if g.ndim == 3 else g) > thr).astype(np.uint8)


def half(rgba):
    f = rgba.astype(np.float32) / 255
    a = f[:, :, 3:]
    pre = np.dstack([f[:, :, :3] * a, a])
    h, w = pre.shape[:2]
    pre = cv2.resize(pre, (w // 2, h // 2), interpolation=cv2.INTER_AREA)
    a = pre[:, :, 3:]
    rgb = np.where(a > 1e-4, pre[:, :, :3] / np.maximum(a, 1e-4), 0)
    return (np.clip(np.dstack([rgb, a]), 0, 1) * 255 + 0.5).astype(np.uint8)


for name, m in meta.items():
    key = os.path.join(RAW, name.replace("/", "__") + "_")
    beauty = cv2.imread(key + "beauty.png", cv2.IMREAD_UNCHANGED)
    h, w = beauty.shape[:2]
    s = max(0.5, (m["ppu"] / 2) / 3.4)          # ink weight relative to the station scale
    alpha = beauty[:, :, 3].astype(np.float32) / 255
    solid = (alpha > 0.5).astype(np.uint8)
    inner = (grad(cv2.imread(key + "id.png"), 10) | grad(cv2.imread(key + "norm.png"), 110) | grad(cv2.imread(key + "depth.png")[:, :, 0], 6)) & solid
    sil = grad((alpha * 255).astype(np.uint8), 120)
    inner = cv2.dilate(inner, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (max(2, int(round(2.4 * s))),) * 2))
    outer = cv2.dilate(sil, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (max(3, int(round(5.0 * s))),) * 2))
    lines = cv2.GaussianBlur(np.maximum(inner * 0.9, outer * 1.0).astype(np.float32), (0, 0), 0.7)
    a_out = np.maximum(alpha, lines)
    rgb = beauty[:, :, :3].astype(np.float32)
    col = (rgb * alpha[:, :, None] * (1 - lines[:, :, None]) + INK * lines[:, :, None]) / np.maximum(a_out[:, :, None], 1e-3)
    out = np.dstack([np.clip(col, 0, 255), a_out * 255]).astype(np.uint8)
    os.makedirs(os.path.dirname(os.path.join(ART, name)), exist_ok=True)
    cv2.imwrite(os.path.join(ART, name + ".png"), half(out))
    if name in GLOW_FOR:
        hsv = cv2.cvtColor(beauty[:, :, :3], cv2.COLOR_BGR2HSV).astype(np.float32)
        hot = ((hsv[:, :, 2] > 190) & (hsv[:, :, 1] > 80)).astype(np.float32) * alpha
        g = rgb * hot[:, :, None]
        g = cv2.GaussianBlur(g, (0, 0), 3) * 1.4 + cv2.GaussianBlur(g, (0, 0), 10) * 1.2
        ga = np.clip(g.max(axis=2) / 255, 0, 1)
        gl = np.dstack([np.clip(g / np.maximum(ga[:, :, None], 1e-3), 0, 255), ga * 255]).astype(np.uint8)
        cv2.imwrite(os.path.join(ART, name + "_glow.png"), half(gl))
    print("sprite", name)
