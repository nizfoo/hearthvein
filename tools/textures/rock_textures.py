"""Seamless painted rock surfaces for the six rock classes, plus their vein glow maps.

The game maps these onto each rock's facets (256 world units per tile) and lights the facets itself, so the
surfaces carry colour and texture but no directional light. Everything is built from periodic noise and
wrap-around Voronoi cracks, so the tiles repeat without seams.

  python3 rock_textures.py <art/rocks dir> [size=512]
Writes <class>.png and <class>_glow.png for fe, co, vg, lu, th, ri.
"""
import sys, os
import numpy as np
import cv2

OUT = sys.argv[1]
N = int(next((a[5:] for a in sys.argv if a.startswith("size=")), 512))
os.makedirs(OUT, exist_ok=True)


def pnoise(seed, beta=2.2, lo=2, hi=None):
    """Periodic 1/f^beta noise in [0, 1]: filtered white noise in Fourier space."""
    rng = np.random.default_rng(seed)
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f, f)
    r = np.sqrt(fx ** 2 + fy ** 2)
    amp = np.where(r < lo, 0, 1.0 / np.maximum(r, 1) ** (beta / 2))
    if hi:
        amp *= np.exp(-(r / hi) ** 2)
    spec = amp * np.exp(2j * np.pi * rng.random((N, N)))
    n = np.real(np.fft.ifft2(spec))
    n -= n.min()
    return n / n.max()


def voronoi(seed, count):
    """Wrap-around Voronoi: returns F2 - F1 (small on the cracks between cells) in pixels."""
    rng = np.random.default_rng(seed)
    pts = rng.random((count, 2)) * N
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    f1 = np.full((N, N), 1e9, np.float32)
    f2 = np.full((N, N), 1e9, np.float32)
    for (px, py) in pts:
        dx = np.abs(xx - px)
        dy = np.abs(yy - py)
        dx = np.minimum(dx, N - dx)
        dy = np.minimum(dy, N - dy)
        d = np.sqrt(dx * dx + dy * dy)
        f2 = np.where(d < f1, f1, np.minimum(f2, d))
        f1 = np.minimum(f1, d)
    return f2 - f1


def ramp(x, stops):
    """Piecewise colour ramp: stops = [(pos, '#rrggbb'), ...] -> float RGB."""
    ps = np.array([p for p, _ in stops])
    cs = np.array([[int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)] for _, c in stops])
    out = np.zeros(x.shape + (3,), np.float32)
    for k in range(3):
        out[..., k] = np.interp(x, ps, cs[:, k])
    return out


def wrap_blur(img, s):
    pad = int(s * 4) + 2
    big = np.pad(img, ((pad, pad), (pad, pad)) + ((0, 0),) * (img.ndim - 2), mode="wrap")
    return cv2.GaussianBlur(big, (0, 0), s)[pad:-pad, pad:-pad]


def specks(seed, count, rmin, rmax):
    rng = np.random.default_rng(seed)
    m = np.zeros((N, N), np.float32)
    for _ in range(count):
        x, y, r = rng.random() * N, rng.random() * N, rng.uniform(rmin, rmax)
        k = rng.integers(3, 6)
        pts = []
        for i in range(k):
            a = i / k * 2 * np.pi + rng.uniform(-0.3, 0.3)
            rr = r * rng.uniform(0.6, 1.0)
            pts.append((x + np.cos(a) * rr, y + np.sin(a) * rr))
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                cv2.fillPoly(m, [np.array([(px + ox, py + oy) for px, py in pts], np.int32)], 1.0, cv2.LINE_AA)
    return m


ROCKS = {
    "fe": dict(stops=[(0, "#1d1915"), (0.45, "#3b332b"), (0.75, "#5a4f44"), (1, "#7a6d5f")], cells=26, crack=0.85, pits=420,
               streak="#7a4a2a", glow="#cfc8b8", glow_amt=0.45, specks=None),
    "co": dict(stops=[(0, "#2a1b12"), (0.45, "#4f3220"), (0.75, "#7a4a2a"), (1, "#a06a3c")], cells=22, crack=0.8, pits=260,
               streak="#b0702e", glow="#ffa63a", glow_amt=0.9, specks=("#f0a040", 70, 2, 5)),
    "vg": dict(stops=[(0, "#0b0910"), (0.5, "#1b1626"), (0.8, "#2e2440"), (1, "#433660")], cells=30, crack=0.9, pits=120,
               streak=None, glow="#b77bff", glow_amt=1.0, specks=("#c9a2ff", 50, 2, 6)),
    "lu": dict(stops=[(0, "#0b1a22"), (0.45, "#163240"), (0.75, "#23506a"), (1, "#3a7890")], cells=34, crack=0.8, pits=160,
               streak=None, glow="#6ef0ff", glow_amt=0.95, specks=("#9ff4ff", 90, 2, 7)),
    "th": dict(stops=[(0, "#1a0e17"), (0.45, "#33192d"), (0.75, "#552640"), (1, "#7a3a5c")], cells=20, crack=0.75, pits=200,
               streak=None, glow="#ff5fb0", glow_amt=0.95, specks=None, strata=True),
    "ri": dict(stops=[(0, "#40556a"), (0.45, "#6b8299"), (0.75, "#9fb6c8"), (1, "#dbe9f2")], cells=28, crack=0.6, pits=140,
               streak=None, glow="#eaf7ff", glow_amt=0.8, specks=("#ffffff", 120, 1.5, 4)),
}

for i, (k, R) in enumerate(ROCKS.items()):
    sd = 100 + i * 17
    big = pnoise(sd, 2.6, 2)
    mid = pnoise(sd + 1, 2.0, 6)
    fine = pnoise(sd + 2, 1.2, 40)
    h = 0.55 * big + 0.3 * mid + 0.15 * fine
    if R.get("strata"):
        yy = np.mgrid[0:N, 0:N][0].astype(np.float32)
        bands = 0.5 + 0.5 * np.sin(yy / N * 2 * np.pi * 7 + big * 9)
        h = 0.6 * h + 0.4 * bands
    h = (h - h.min()) / (h.max() - h.min())
    col = ramp(h, R["stops"])
    # painterly: pull tones toward a few flat steps, keep a little of the gradient
    q = np.floor(h * 5) / 5
    col = col * 0.55 + ramp(q + 0.1, R["stops"]) * 0.45
    # weathering streaks
    if R["streak"]:
        st = pnoise(sd + 3, 2.4, 3)
        st = np.clip((st - 0.62) * 4, 0, 1)[:, :, None] * 0.35
        sc = np.array([int(R["streak"][j:j + 2], 16) / 255 for j in (1, 3, 5)])
        col = col * (1 - st) + sc * st
    # crystal flecks
    if R["specks"]:
        c, n, a, b = R["specks"]
        m = specks(sd + 4, n, a, b)[:, :, None]
        sc = np.array([int(c[j:j + 2], 16) / 255 for j in (1, 3, 5)])
        col = col * (1 - m * 0.8) + sc * m * 0.8
    # pits
    pm = specks(sd + 5, R["pits"], 0.8, 2.6)
    col *= (1 - 0.55 * pm)[:, :, None]
    # cracks: inked fault lines between Voronoi cells, each cell lit a touch differently
    v = voronoi(sd + 6, R["cells"])
    crack = np.clip(1 - v / 2.2, 0, 1) * R["crack"]
    col = col * (1 - crack)[:, :, None] + np.array([0.04, 0.03, 0.025]) * crack[:, :, None]
    # grain
    col = np.clip(col + (pnoise(sd + 7, 0.3, 1) - 0.5)[:, :, None] * 0.06, 0, 1)
    bgr = (col[:, :, ::-1] * 255).astype(np.uint8)
    out = np.dstack([bgr, np.full((N, N), 255, np.uint8)])
    cv2.imwrite(os.path.join(OUT, k + ".png"), out)
    # vein glow: a finer crack network, thinned by noise so only some seams carry ore light
    vg = voronoi(sd + 8, R["cells"] * 2)
    vein = np.clip(1 - vg / 1.6, 0, 1) * np.clip((pnoise(sd + 9, 2.2, 3) - 0.45) * 3.5, 0, 1)
    vein = np.maximum(vein, (specks(sd + 10, 40, 1.5, 3.5) * np.clip((pnoise(sd + 9, 2.2, 3) - 0.4) * 3, 0, 1)))
    soft = wrap_blur(vein, 3.0)
    gl = np.clip(vein + soft * 0.9, 0, 1) * R["glow_amt"]
    gc = np.array([int(R["glow"][j:j + 2], 16) for j in (5, 3, 1)], np.float32)
    g = np.dstack([np.full((N, N), gc[0]), np.full((N, N), gc[1]), np.full((N, N), gc[2]), gl * 255]).astype(np.uint8)
    cv2.imwrite(os.path.join(OUT, k + "_glow.png"), g)
    print("rock", k)
