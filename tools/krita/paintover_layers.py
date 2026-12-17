"""Comic paint-over layers for the ship concept renders, packed as OpenRaster (.ora) files Krita opens with every
layer intact (and can re-save as .kra).

From the Blender passes (beauty, normals, part ids, depth) it works out, per image:
  Render          the Cycles beauty render
  Shadow shapes   hard comic shadows where the surface turns from the key light        (multiply)
  Hatching        diagonal hatching in the deepest shadows                              (multiply)
  Paint texture   directional brush grain                                               (overlay)
  Edge highlights painted cream catch-lights on edges facing the key light              (screen)
  Rim light       cyan rim on the silhouette edges facing the back light                (screen)
  Ink             outlines                                                              (normal)
  Glow            bloom from hot parts                                                  (screen)
Each layer is its own PNG, so it can be erased, repainted or re-weighted by hand.

  python3 paintover_layers.py <pass folder> <out folder>
"""
import sys, os, zipfile, io
import numpy as np
import cv2

SRC, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
KEY = np.array([0.55, 0.75, 0.9]); KEY /= np.linalg.norm(KEY)       # towards the key light (world)
RIM = np.array([-0.9, -0.6, 0.25]); RIM /= np.linalg.norm(RIM)      # towards the rim light


def srgb_to_lin(c):
    c = c.astype(np.float32) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def ss(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def grad(im, thr):
    im = im.astype(np.float32)
    k = np.ones((3, 3), np.uint8)
    g = cv2.dilate(im, k) - cv2.erode(im, k)
    if g.ndim == 3:
        g = g.max(axis=2)
    return (g > thr).astype(np.uint8)


def rgba(color_bgr, a):
    h, w = a.shape
    out = np.zeros((h, w, 4), np.uint8)
    out[:, :, :3] = color_bgr
    out[:, :, 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
    return out


def layers_for(base):
    beauty = cv2.imread(base + "beauty.png", cv2.IMREAD_UNCHANGED)
    h, w = beauty.shape[:2]
    s = w / 1200.0
    alpha = beauty[:, :, 3].astype(np.float32) / 255
    solid = alpha > 0.5
    nrm = srgb_to_lin(cv2.imread(base + "norm.png")[:, :, ::-1]) * 2 - 1      # RGB -> xyz
    nrm /= np.maximum(np.linalg.norm(nrm, axis=2, keepdims=True), 1e-4)
    idp = cv2.imread(base + "id.png")
    dep = cv2.imread(base + "depth.png")[:, :, 0]
    ndl = (nrm @ KEY)
    ndr = (nrm @ RIM)
    lum = cv2.cvtColor(beauty[:, :, :3], cv2.COLOR_BGR2GRAY).astype(np.float32)
    rng = np.random.default_rng(5)
    L = {}
    L["Render"] = (beauty, "svg:src-over", 1.0)
    # --- shadow shapes: a hard terminator on the form, plus what the render already darkened (cast shadow)
    sh = np.maximum(ss(0.32, 0.16, ndl), ss(26, 10, lum) * 0.85) * alpha
    sh = cv2.GaussianBlur(sh, (0, 0), 0.8 * s)
    L["Shadow shapes"] = (rgba((70, 34, 46), sh), "svg:multiply", 0.6)
    # --- hatching in the deepest shadow
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    per = 7.0 * s
    hatch1 = (np.mod(xx + yy, per) < 1.4 * s).astype(np.float32)
    hatch2 = (np.mod(xx - yy, per) < 1.4 * s).astype(np.float32)
    deep = ss(0.05, -0.25, ndl) * alpha
    deeper = ss(-0.25, -0.55, ndl) * alpha
    hat = np.clip(hatch1 * deep + hatch2 * deeper, 0, 1)
    hat *= (rng.random((h, w)) > 0.12)                                   # broken, hand-drawn lines
    hat = cv2.GaussianBlur(hat.astype(np.float32), (0, 0), 0.5 * s)
    L["Hatching"] = (rgba((20, 16, 22), hat), "svg:multiply", 0.5)
    # --- paint texture: grain smeared along 35 degrees, like dry-brush strokes
    def streaks(angle, length):
        nz = rng.random((h // 2, w // 2)).astype(np.float32)
        k = np.zeros((length, length), np.float32)
        c = length // 2
        dx, dy = np.cos(angle) * c, np.sin(angle) * c
        cv2.line(k, (int(c - dx), int(c - dy)), (int(c + dx), int(c + dy)), 1.0, 1)
        k /= k.sum()
        nz = cv2.filter2D(nz, -1, k)
        nz = cv2.GaussianBlur(nz, (0, 0), 0.6)
        return cv2.resize(cv2.normalize(nz, None, 0, 1, cv2.NORM_MINMAX), (w, h))
    a1, a2 = streaks(0.6, 13), streaks(-1.0, 13)
    wsel = ss(0.3, 0.7, np.abs(nrm[:, :, 0]) / (np.abs(nrm[:, :, 0]) + np.abs(nrm[:, :, 1]) + 1e-3))
    nz = a1 * (1 - wsel) + a2 * wsel
    blot = cv2.resize(rng.random((h // 24, w // 24)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC)
    nz = 0.6 * nz + 0.4 * blot
    tex = np.zeros((h, w, 4), np.uint8)
    tex[:, :, :3] = (np.clip((nz - 0.5) * 1.8 + 0.5, 0, 1) * 255)[:, :, None]
    tex[:, :, 3] = (alpha * 255).astype(np.uint8)
    L["Paint texture"] = (tex, "svg:overlay", 0.2)
    # --- edge highlights: on edges (part or form breaks) whose surface faces the key light
    edges = (grad(idp, 10) | grad((nrm * 127 + 128).astype(np.uint8), 60)) & solid
    lit = ss(0.45, 0.75, ndl)
    breaks = cv2.GaussianBlur(rng.random((h, w)).astype(np.float32), (0, 0), 3 * s)
    breaks = ss(0.47, 0.53, breaks)                                           # long dashes, not speckle
    eh = edges.astype(np.float32) * lit * breaks
    eh = cv2.GaussianBlur(eh, (0, 0), 0.7 * s)
    L["Edge highlights"] = (rgba((210, 240, 255), np.clip(eh * 1.4, 0, 1)), "svg:screen", 0.8)
    # --- rim light: a band just inside the silhouette, facing the back light
    dist = cv2.distanceTransform(solid.astype(np.uint8), cv2.DIST_L2, 3)
    band = ss(5.0 * s, 1.0 * s, dist) * solid
    rim = band * ss(0.05, 0.45, ndr)
    rim = cv2.GaussianBlur(rim.astype(np.float32), (0, 0), 0.8 * s)
    L["Rim light"] = (rgba((255, 214, 96), np.clip(rim * 1.2, 0, 1)), "svg:screen", 0.85)
    # --- ink
    inner = (grad(idp, 10) | grad(cv2.imread(base + "norm.png"), 110) | grad(dep, 8)) & solid.astype(np.uint8)
    sil = grad((alpha * 255).astype(np.uint8), 120)
    inner = cv2.dilate(inner, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (max(1, int(round(1.3 * s))),) * 2))
    outer = cv2.dilate(sil, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (max(2, int(round(3.6 * s))),) * 2))
    lines = cv2.GaussianBlur(np.maximum(inner * 0.92, outer * 1.0).astype(np.float32), (0, 0), 0.6 * s)
    L["Ink"] = (rgba((16, 22, 34), lines), "svg:src-over", 1.0)
    # --- glow
    hsv = cv2.cvtColor(beauty[:, :, :3], cv2.COLOR_BGR2HSV).astype(np.float32)
    hot = ((hsv[:, :, 2] > 200) & (hsv[:, :, 1] > 90)).astype(np.float32)[:, :, None] * beauty[:, :, :3].astype(np.float32)
    sm = cv2.resize(hot, (w // 4, h // 4), interpolation=cv2.INTER_AREA)
    bl = cv2.resize(cv2.GaussianBlur(sm, (0, 0), 6 * s) * 1.6 + cv2.GaussianBlur(sm, (0, 0), 2 * s) * 0.8, (w, h))
    ga = np.clip(bl.max(axis=2) / 255, 0, 1)
    gl = np.zeros((h, w, 4), np.uint8)
    gl[:, :, :3] = np.clip(bl / np.maximum(ga[:, :, None], 1e-3), 0, 255).astype(np.uint8)
    gl[:, :, 3] = (ga * 255).astype(np.uint8)
    L["Glow"] = (gl, "svg:screen", 1.0)
    return L, (w, h)


# ---------------------------------------------------------------- flatten (for previews), same maths Krita uses
def flatten(L, size, bg=(14, 10, 8)):
    w, h = size
    dst = np.zeros((h, w, 3), np.float32)
    dst[:] = bg
    dst /= 255
    for name, (im, op, op_a) in L.items():
        src = im[:, :, :3].astype(np.float32) / 255
        a = im[:, :, 3:].astype(np.float32) / 255 * op_a
        if op == "svg:multiply":
            res = dst * src
        elif op == "svg:screen":
            res = 1 - (1 - dst) * (1 - src)
        elif op == "svg:overlay":
            res = np.where(dst < 0.5, 2 * dst * src, 1 - 2 * (1 - dst) * (1 - src))
        else:
            res = src
        dst = dst * (1 - a) + res * a
    return (np.clip(dst, 0, 1) * 255).astype(np.uint8)


def write_ora(path, L, size):
    w, h = size
    stack = [f'<?xml version="1.0" encoding="UTF-8"?>\n<image w="{w}" h="{h}" version="0.0.1"><stack>']
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("mimetype", "image/openraster", compress_type=zipfile.ZIP_STORED)
        names = list(L.keys())
        for i, name in enumerate(reversed(names)):           # ORA lists top layer first
            im, op, op_a = L[name]
            fn = f"data/layer{len(names) - 1 - i}.png"
            z.writestr(fn, cv2.imencode(".png", im)[1].tobytes())
            stack.append(f'<layer name="{name}" src="{fn}" x="0" y="0" opacity="{op_a:.2f}" composite-op="{op}" visibility="visible"/>')
        stack.append("</stack></image>")
        z.writestr("stack.xml", "\n".join(stack))
        flat = flatten(L, size)
        z.writestr("mergedimage.png", cv2.imencode(".png", flat)[1].tobytes())
        th = cv2.resize(flat, (256, int(256 * h / w)), interpolation=cv2.INTER_AREA)
        z.writestr("Thumbnails/thumbnail.png", cv2.imencode(".png", th)[1].tobytes())
    return flat


if __name__ == "__main__":
    for t in "0123":
        for v in ("top", "q"):
            base = os.path.join(SRC, f"t{t}_{v}_")
            if not os.path.exists(base + "beauty.png"):
                continue
            L, size = layers_for(base)
            # a transparent-background flattened PNG for sheets: composite over black, then key by hull+glow alpha
            flat = write_ora(os.path.join(OUT, f"ship_t{t}_{v}.ora"), L, size)
            cv2.imwrite(os.path.join(OUT, f"ship_t{t}_{v}_painted.png"), flat)
            print("wrote", t, v)
