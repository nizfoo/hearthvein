"""Concept renders for the six biome backgrounds, in a flat vector style.

Not game assets yet: these are for choosing a direction. Each frame is a phone-shaped plate:
stepped nebula bands with crisp edges (warped noise, posterised), a few distant inked Forebear
silhouettes per biome, sparse stars, and the player's ship for scale.

  python3 biome_concepts.py <out dir> [ship sprite png]
"""
import sys, os, math
import numpy as np
import cv2
import cairocffi as cairo

OUT = sys.argv[1]
SHIP = sys.argv[2] if len(sys.argv) > 2 else None
os.makedirs(OUT, exist_ok=True)
W, H = 900, 1950
SS = 2                       # fields are built at 2x and shrunk, for clean band edges
INK = (0.07, 0.05, 0.04)


def hexf(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def field(seed, beta=3.0, w=W * SS, h=H * SS, lo=1.5):
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(h)[:, None] * h
    fx = np.fft.fftfreq(w)[None, :] * w
    r = np.sqrt((fx * h / w) ** 2 + fy ** 2)
    amp = np.where(r < lo, 0, 1 / np.maximum(r, 1) ** (beta / 2))
    n = np.real(np.fft.ifft2(amp * np.exp(2j * np.pi * rng.random((h, w)))))
    n -= n.min()
    return (n / n.max()).astype(np.float32)


def warp(f, seed, amt):
    h, w = f.shape
    dx = (field(seed, 3.2, w, h) - 0.5) * amt
    dy = (field(seed + 1, 3.2, w, h) - 0.5) * amt
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    return cv2.remap(f, xx + dx, yy + dy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)


def bands(f, stops):
    """Posterise a 0..1 field into flat colour bands, with a thin ink seam where bands meet."""
    f = cv2.GaussianBlur(f, (0, 0), 6)
    f = (f - f.min()) / (f.max() - f.min())
    out = np.zeros(f.shape + (3,), np.float32)
    out[:] = hexf(stops[0][1])
    edges = np.zeros(f.shape, np.float32)
    for t, c in stops[1:]:
        m = (f >= t).astype(np.float32)
        out = out * (1 - m[:, :, None]) + np.array(hexf(c)) * m[:, :, None]
        e = cv2.morphologyEx(m, cv2.MORPH_GRADIENT, np.ones((3, 3), np.uint8))
        edges = np.maximum(edges, e)
    out = out * (1 - 0.45 * edges[:, :, None])
    return out


def shrink(img):
    return cv2.resize(img, (W, H), interpolation=cv2.INTER_AREA)


def halftone(img, mask, col=(0, 0, 0), op=0.35, step=10):
    yy, xx = np.mgrid[0:H, 0:W]
    u, v = (xx + yy) / step, (xx - yy) / step
    d = np.sqrt((u - np.round(u)) ** 2 + (v - np.round(v)) ** 2)
    dots = (d < 0.22 * mask).astype(np.float32) * op
    return img * (1 - dots[:, :, None]) + np.array(col) * dots[:, :, None]


def stars(img, seed, n=260, tint=(1, 0.97, 0.9)):
    rng = np.random.default_rng(seed)
    for _ in range(n):
        x, y = rng.integers(0, W), rng.integers(0, H)
        r = rng.choice([1, 1, 1, 2, 2, 3])
        b = rng.uniform(0.4, 1.0)
        cv2.circle(img, (int(x), int(y)), int(r), tuple(float(c * b) for c in tint), -1, cv2.LINE_AA)
        if r == 3:
            cv2.line(img, (int(x) - 8, int(y)), (int(x) + 8, int(y)), tuple(float(c * b * 0.6) for c in tint), 1, cv2.LINE_AA)
            cv2.line(img, (int(x), int(y) - 8), (int(x), int(y) + 8), tuple(float(c * b * 0.6) for c in tint), 1, cv2.LINE_AA)
    return img


# ------------------------------------------------------------------ cairo helpers over a float RGB image
class Ctx:
    def __init__(self, img):
        self.img = img
        self.s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
        self.c = cairo.Context(self.s)
        self.c.set_line_join(cairo.LINE_JOIN_ROUND)
        self.c.set_line_cap(cairo.LINE_CAP_ROUND)

    def shape(self, pts, fill, ink=3.0, op=1.0, close=True):
        c = self.c
        c.new_path()
        c.move_to(*pts[0])
        for p in pts[1:]:
            c.line_to(*p)
        if close:
            c.close_path()
        if fill is not None:
            c.set_source_rgba(*fill, op)
            c.fill_preserve()
        if ink:
            c.set_source_rgba(*INK, min(1.0, op + 0.3))
            c.set_line_width(ink)
            c.stroke()
        c.new_path()

    def line(self, pts, col, w, op=1.0):
        c = self.c
        c.new_path()
        c.move_to(*pts[0])
        for p in pts[1:]:
            c.line_to(*p)
        c.set_source_rgba(*col, op)
        c.set_line_width(w)
        c.stroke()

    def circle(self, x, y, r, fill, ink=3.0, op=1.0):
        c = self.c
        c.new_path()
        c.arc(x, y, r, 0, math.tau)
        if fill is not None:
            c.set_source_rgba(*fill, op)
            c.fill_preserve()
        if ink:
            c.set_source_rgba(*INK, op)
            c.set_line_width(ink)
            c.stroke()
        c.new_path()

    def glow(self, x, y, r, col, op=0.6):
        g = cairo.RadialGradient(x, y, 0, x, y, r)
        g.add_color_stop_rgba(0, *col, op)
        g.add_color_stop_rgba(1, *col, 0)
        self.c.set_source(g)
        self.c.arc(x, y, r, 0, math.tau)
        self.c.fill()

    def flush(self):
        self.s.flush()
        a = np.ndarray((H, W, 4), np.uint8, self.s.get_data()).astype(np.float32) / 255
        # cairo is premultiplied BGRA
        rgb = a[:, :, 2::-1]
        al = a[:, :, 3:]
        self.img[:] = self.img * (1 - al) + rgb
        self.c.set_operator(cairo.OPERATOR_CLEAR)
        self.c.paint()
        self.c.set_operator(cairo.OPERATOR_OVER)
        return self.img


def shade_of(c, k):
    return tuple(min(1, x * k) for x in c)


# ------------------------------------------------------------------ Forebear silhouettes
def monolith(cx, cy, s, col, ink=3, rune=None):
    w, h = 26 * s, 90 * s
    return [(cx - w * 0.7, cy - h / 2), (cx + w * 0.7, cy - h / 2), (cx + w, cy - h * 0.38), (cx + w, cy + h * 0.4),
            (cx + w * 0.5, cy + h / 2), (cx - w * 0.5, cy + h / 2), (cx - w, cy + h * 0.4), (cx - w, cy - h * 0.38)]


def ancestor_head(x, y, s):
    """A colossal carved head, seen from far off: helm crest, brow, great beard."""
    return [(x - 60 * s, y - 40 * s), (x - 40 * s, y - 92 * s), (x, y - 118 * s), (x + 40 * s, y - 92 * s), (x + 60 * s, y - 40 * s),
            (x + 62 * s, y + 10 * s), (x + 48 * s, y + 70 * s), (x + 22 * s, y + 130 * s), (x, y + 160 * s), (x - 22 * s, y + 130 * s),
            (x - 48 * s, y + 70 * s), (x - 62 * s, y + 10 * s)]


def ship_hull(x, y, s, a):
    pts = [(60, 0), (30, -14), (-10, -16), (-50, -22), (-60, -8), (-60, 8), (-50, 22), (-10, 16), (30, 14)]
    ca, sa = math.cos(a), math.sin(a)
    return [(x + (px * ca - py * sa) * s, y + (px * sa + py * ca) * s) for px, py in pts]


def spire(x, y, s, lean=0.0):
    return [(x - 14 * s, y), (x - 6 * s + lean * s, y - 160 * s), (x + 2 * s + lean * 1.2 * s, y - 230 * s), (x + 10 * s + lean * s, y - 150 * s), (x + 16 * s, y)]


# ------------------------------------------------------------------ the six biomes
def hearth():
    f = warp(field(11, 4.0), 12, 260)
    img = shrink(bands(f, [(0, "#090a10"), (0.45, "#0d1420"), (0.58, "#11222e"), (0.7, "#173a44"), (0.8, "#3e1e16"), (0.9, "#6a2e18")]))
    img = halftone(img, np.clip(1 - f[::SS, ::SS] * 1.6, 0, 1))
    img = stars(img, 1)
    cx = Ctx(img)
    # far forge-towers on a broken ridge, and the Hold's warm haze rising from below
    cx.glow(W * 0.5, H * 1.02, 900, hexf("#ff9a3a"), 0.45)
    for i, (x, h) in enumerate(((120, 380), (210, 520), (300, 300), (640, 460), (760, 340))):
        y0 = H * 0.36
        w = 46 + (i % 2) * 20
        h *= 0.6
        y0 = H * 0.22
        cx.shape([(x - w, y0), (x - w * 0.6, y0 - h * 0.6), (x - w * 0.3, y0 - h), (x + w * 0.3, y0 - h), (x + w * 0.6, y0 - h * 0.6), (x + w, y0)], hexf("#1a1d26"), 2, 0.7)
        cx.line([(x + w * 0.3, y0 - h), (x + w * 0.6, y0 - h * 0.6), (x + w, y0)], hexf("#ffab2e"), 2, 0.35)
        for k in range(3):
            cx.line([(x - 8, y0 - h * (0.3 + 0.2 * k)), (x + 8, y0 - h * (0.3 + 0.2 * k))], hexf("#ffab2e"), 2.5, 0.6)
    cx.shape([(-10, H * 0.22), (W + 10, H * 0.22), (W + 10, H * 0.235), (-10, H * 0.24)], hexf("#1a1d26"), 2, 0.7)
    return cx.flush()


def rime():
    f = warp(field(21, 4.0), 22, 200)
    img = shrink(bands(f, [(0, "#090f18"), (0.45, "#101c2c"), (0.6, "#1a3350"), (0.72, "#2c5274"), (0.84, "#4f7898"), (0.93, "#86a8c2")]))
    img = halftone(img, np.clip(f[::SS, ::SS] * 1.4 - 0.4, 0, 1), (1, 1, 1), 0.18, 9)
    img = stars(img, 2, 180, (0.85, 0.95, 1))
    cx = Ctx(img)
    rng = np.random.default_rng(5)
    # drifting ice floes, with a frozen echo-stone glowing inside the largest
    for k in range(9):
        x, y, s = rng.uniform(0, W), rng.uniform(0, H), rng.uniform(0.6, 2.2)
        n = rng.integers(5, 8)
        pts = [(x + math.cos(i / n * math.tau + rng.uniform(-0.3, 0.3)) * 60 * s * rng.uniform(0.6, 1.2),
                y + math.sin(i / n * math.tau + rng.uniform(-0.3, 0.3)) * 40 * s * rng.uniform(0.6, 1.2)) for i in range(n)]
        cx.shape(pts, hexf("#6f8faa") if s > 1.5 else hexf("#3c5a76"), 2.5, 0.5 if s > 1.5 else 0.4)
    x, y = W * 0.68, H * 0.24
    cx.shape([(x - 140, y + 60), (x - 90, y - 120), (x + 30, y - 160), (x + 150, y - 60), (x + 120, y + 110), (x - 20, y + 150)], hexf("#7f9fba"), 3, 0.5)
    cx.glow(x, y, 120, hexf("#4dffb5"), 0.35)
    cx.shape(monolith(x, y, 0.9, None), hexf("#2b3a46"), 3, 0.9)
    cx.line([(x, y - 34), (x, y + 34)], hexf("#4dffb5"), 4, 0.9)
    return cx.flush()


def thrum():
    f = warp(field(31, 4.0), 32, 240)
    img = shrink(bands(f, [(0, "#0a0610"), (0.48, "#160a1c"), (0.62, "#2a1238"), (0.74, "#4a1648"), (0.86, "#7a1f5a"), (0.94, "#b0306e")]))
    img = halftone(img, np.clip(1 - f[::SS, ::SS] * 1.5, 0, 1))
    img = stars(img, 3, 200, (1, 0.85, 0.95))
    cx = Ctx(img)
    # resonance: concentric rings rolling out from a distant source, and Forebear tuning masts
    sx, sy = W * 0.2, H * 0.18
    for k in range(9):
        r = 160 + k * 170
        cx.c.new_path()
        cx.c.arc(sx, sy, r, -0.2, 2.2)
        cx.c.set_source_rgba(*hexf("#ff5fb0"), 0.32 - k * 0.025)
        cx.c.set_line_width(10 - k * 0.6)
        cx.c.stroke()
    for (x, y, s) in ((W * 0.8, H * 0.32, 1.2), (W * 0.62, H * 0.7, 0.8), (W * 0.15, H * 0.62, 0.7)):
        cx.shape([(x - 8 * s, y + 120 * s), (x - 8 * s, y - 60 * s), (x - 40 * s, y - 120 * s), (x - 30 * s, y - 124 * s), (x, y - 76 * s),
                  (x + 30 * s, y - 124 * s), (x + 40 * s, y - 120 * s), (x + 8 * s, y - 60 * s), (x + 8 * s, y + 120 * s)], hexf("#1e0f22"), 3, 0.9)
        cx.glow(x, y - 70 * s, 60 * s, hexf("#ff4fa3"), 0.5)
    return cx.flush()


def glass():
    f = warp(field(41, 4.0), 42, 180)
    img = shrink(bands(f, [(0, "#050c12"), (0.48, "#08161f"), (0.62, "#0e2a3c"), (0.74, "#144a5e"), (0.86, "#1e7488"), (0.94, "#46b4c8")]))
    img = stars(img, 4, 220, (0.8, 1, 1))
    cx = Ctx(img)
    # refracted light: a few hard prismatic rays across the field
    for (a, op, w) in ((0.35, 0.10, 220), (0.42, 0.07, 120), (0.28, 0.06, 80)):
        x0 = -200
        cx.shape([(x0, 0), (x0 + w, 0), (x0 + w + H * a * 2, H), (x0 + H * a * 2, H)], hexf("#bff8ff"), 0, op)
    # grown Lumenite spires, near and far
    for (x, y, s, l) in ((140, H * 0.3, 1.4, -6), (230, H * 0.3, 0.9, 4), (720, H * 0.45, 1.8, 8), (610, H * 0.45, 1.0, -4), (420, H * 0.86, 1.2, 0)):
        pts = spire(x, y, s, l)
        cx.shape(pts, hexf("#1d5a70"), 3, 0.9)
        cx.shape([pts[1], pts[2], pts[3], (pts[2][0], pts[1][1] + 20 * s)], hexf("#7ae8ff"), 2, 0.85)
    return cx.flush()


def grave():
    f = warp(field(51, 4.0), 52, 220)
    img = shrink(bands(f, [(0, "#050807"), (0.48, "#09120f"), (0.62, "#10241e"), (0.74, "#174034"), (0.86, "#3a2e16"), (0.94, "#5e4a20")]))
    img = halftone(img, np.clip(1 - f[::SS, ::SS] * 1.4, 0, 1))
    img = stars(img, 5, 160, (0.85, 1, 0.92))
    cx = Ctx(img)
    # the dead fleet, parked in perfect rows; an ancestor head watches over it; warden sweeps
    for row in range(4):
        y = H * (0.18 + row * 0.2)
        s = 0.7 + row * 0.25
        for k in range(5):
            x = W * (0.1 + k * 0.2) + (row % 2) * 60
            cx.shape(ship_hull(x, y, s, -0.6), hexf("#16201c"), 3, 0.85)
            cx.circle(x + 10 * s, y - 8 * s, 4 * s, hexf("#4dffb5"), 0, 0.5)
    hx, hy = W * 0.74, H * 0.1
    cx.glow(hx, hy, 260, hexf("#4dffb5"), 0.18)
    cx.shape(ancestor_head(hx, hy, 1.4), hexf("#1a2621"), 4, 0.95)
    cx.line([(hx - 40, hy - 6), (hx - 12, hy - 2)], hexf("#4dffb5"), 5, 0.9)
    cx.line([(hx + 12, hy - 2), (hx + 40, hy - 6)], hexf("#4dffb5"), 5, 0.9)
    for (x, y, a) in ((W * 0.2, H * 0.55, 0.4), (W * 0.85, H * 0.78, 2.6)):
        cx.shape([(x, y), (x + math.cos(a - 0.12) * 1400, y + math.sin(a - 0.12) * 1400), (x + math.cos(a + 0.12) * 1400, y + math.sin(a + 0.12) * 1400)], hexf("#ff5a3c"), 0, 0.10)
        cx.circle(x, y, 10, hexf("#ff5a3c"), 3, 0.9)
    return cx.flush()


def maw():
    yy, xx = np.mgrid[0:H * SS, 0:W * SS].astype(np.float32)
    cxp, cyp = W * SS * 0.55, H * SS * 0.42
    dx, dy = xx - cxp, yy - cyp
    r = np.sqrt(dx * dx + dy * dy) / (W * SS)
    a = np.arctan2(dy, dx)
    spiral = 0.5 + 0.5 * np.sin(a * 3 + np.log(r + 0.02) * 6)
    n = warp(field(61, 4.0), 62, 160)
    f = np.clip(0.55 * spiral * np.exp(-r * 1.4) + 0.45 * n * np.exp(-r * 0.6), 0, 1)
    f = (f - f.min()) / (f.max() - f.min())
    img = shrink(bands(f, [(0, "#05030a"), (0.3, "#0d0818"), (0.45, "#1d1238"), (0.58, "#3a1f6b"), (0.7, "#6a3cb0"), (0.82, "#a46bff"), (0.92, "#e0c8ff")]))
    img = stars(img, 6, 140, (0.9, 0.85, 1))
    cx = Ctx(img)
    x, y = W * 0.55, H * 0.42
    for k in range(4):
        cx.c.new_path()
        cx.c.arc(x, y, 70 + k * 26, 0, math.tau)
        cx.c.set_source_rgba(*hexf("#e0c8ff"), 0.35 - k * 0.07)
        cx.c.set_line_width(4)
        cx.c.stroke()
    cx.circle(x, y, 62, (0, 0, 0), 5, 1.0)
    # broken Forebear ring-gate hanging at the lip of the well
    for i in range(7):
        a0 = i * math.tau / 7 + 0.2
        pts = []
        for j in range(6):
            aa = a0 + j * 0.09
            pts.append((x + math.cos(aa) * 300, y + math.sin(aa) * 300))
        for j in range(5, -1, -1):
            aa = a0 + j * 0.09
            pts.append((x + math.cos(aa) * 270, y + math.sin(aa) * 270))
        cx.shape(pts, hexf("#1a1426"), 3, 0.9)
    return cx.flush()


BIOMES = [("hearth", "The Hearthward", hearth), ("rime", "Rimeveil", rime), ("thrum", "Thrumfield", thrum),
          ("glass", "Glasswaste", glass), ("grave", "The Ancestor Grave", grave), ("maw", "The Voidmaw", maw)]


def add_ship(img):
    if not SHIP or not os.path.exists(SHIP):
        return img
    sp = cv2.imread(SHIP, cv2.IMREAD_UNCHANGED).astype(np.float32) / 255
    k = (225 * 76 / 60) / sp.shape[1]
    sp = cv2.resize(sp, (int(sp.shape[1] * k), int(sp.shape[0] * k)), interpolation=cv2.INTER_AREA)
    sp = cv2.rotate(sp, cv2.ROTATE_90_COUNTERCLOCKWISE)
    h, w = sp.shape[:2]
    x0, y0 = W // 2 - w // 2, int(H * 0.62) - h // 2
    a = sp[:, :, 3:]
    img[y0:y0 + h, x0:x0 + w] = img[y0:y0 + h, x0:x0 + w] * (1 - a) + sp[:, :, 2::-1] * a
    return img


if __name__ == "__main__":
    frames = []
    for key, name, fn in BIOMES:
        img = add_ship(fn())
        out = (np.clip(img, 0, 1)[:, :, ::-1] * 255).astype(np.uint8)
        cv2.imwrite(os.path.join(OUT, f"bg_{key}.png"), out)
        frames.append((name, out))
        print("biome", key)
    np.save(os.path.join(OUT, "_names.npy"), np.array([n for n, _ in frames]))
