"""Hearthvein cast portraits: comic-style vector busts, rendered to art/portraits/<who>.png.

Each portrait is hand-built SVG: flat base colours, one hard shadow shape on the side away from the key light
(light from the upper left, as in every game asset), a rim light in the character's colour on the right,
heavy warm-black ink outlines, and a halftone-dotted backdrop. A light grain pass is added after rasterising.

  python3 portraits.py <out dir> [size=256] [only=<who>]
"""
import sys, os, io, math
import numpy as np
import cairosvg
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "/tmp/portraits"
SIZE = int(next((a[5:] for a in sys.argv if a.startswith("size=")), 256))
ONLY = next((a[5:] for a in sys.argv if a.startswith("only=")), None)
os.makedirs(OUT, exist_ok=True)
INK = "#1d130c"


def svg(body, bg_a, bg_b, rim):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
<defs>
 <radialGradient id="bg" cx="35%" cy="30%" r="85%"><stop offset="0" stop-color="{bg_a}"/><stop offset="1" stop-color="{bg_b}"/></radialGradient>
 <pattern id="dots" width="14" height="14" patternUnits="userSpaceOnUse" patternTransform="rotate(30)"><circle cx="7" cy="7" r="2.6" fill="#000" opacity="0.28"/></pattern>
 <linearGradient id="fade" x1="0" y1="0" x2="1" y2="1"><stop offset="0.35" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#fff" stop-opacity="1"/></linearGradient>
 <mask id="dotmask"><rect width="512" height="512" fill="url(#fade)"/></mask>
 <filter id="soft"><feGaussianBlur stdDeviation="14"/></filter>
</defs>
<rect width="512" height="512" fill="url(#bg)"/>
<rect width="512" height="512" fill="url(#dots)" mask="url(#dotmask)"/>
<circle cx="390" cy="150" r="150" fill="{rim}" opacity="0.16" filter="url(#soft)"/>
<g stroke="{INK}" stroke-linejoin="round" stroke-linecap="round">
{body}
</g>
</svg>'''


def P(d, fill, w=7, extra=""):
    return f'<path d="{d}" fill="{fill}" stroke-width="{w}" {extra}/>'


def S(d, fill, op=1.0):
    """A shadow / highlight shape: no outline."""
    return f'<path d="{d}" fill="{fill}" stroke="none" opacity="{op}"/>'


def L(d, w=4, col=INK, op=1.0):
    return f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" opacity="{op}"/>'


_mid = [0]


def shade(d, dx, dy, col, op=1.0):
    """Fill the part of shape d that a copy shifted by (dx, dy) does not cover: a shadow or rim on the far side.
    Clip to the shape, then paint everything except the shifted copy (even-odd around a huge rectangle)."""
    _mid[0] += 1
    c = f"c{_mid[0]}"
    return (f'<clipPath id="{c}"><path d="{d}"/></clipPath>'
            f'<g clip-path="url(#{c})"><path d="M-2000 -2000 H3000 V3000 H-2000 Z {d}" fill-rule="evenodd" fill="{col}" '
            f'stroke="none" opacity="{op}" transform="translate({dx} {dy})"/></g>')


def solid(d, base, sh, rim, w=7, sh_off=(-34, -18), rim_off=(-7, -2), sh_op=0.9):
    """Inked shape with a hard shadow away from the light and a thin rim light on its far edge."""
    return (P(d, base, w).replace("stroke-width", 'stroke="none" stroke-width') + shade(d, *sh_off, sh, sh_op)
            + shade(d, *rim_off, rim, 0.95) + P(d, "none", w))


def braid(pts, r, col, sh):
    """A plaited braid: overlapping lobes along a polyline."""
    out = []
    for i in range(len(pts) - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        n = 4
        for k in range(n):
            t = k / n
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            rr = r * (1 - 0.35 * (i * n + k) / ((len(pts) - 1) * n))
            ang = math.degrees(math.atan2(y1 - y0, x1 - x0)) + (35 if k % 2 else -35)
            out.append(f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="{rr:.1f}" ry="{rr*0.72:.1f}" fill="{col}" stroke-width="4" transform="rotate({ang:.0f} {x:.1f} {y:.1f})"/>')
            out.append(f'<ellipse cx="{x+rr*0.25:.1f}" cy="{y+rr*0.2:.1f}" rx="{rr*0.55:.1f}" ry="{rr*0.3:.1f}" fill="{sh}" stroke="none" opacity="0.7" transform="rotate({ang:.0f} {x:.1f} {y:.1f})"/>')
    return "\n".join(out)


def zoom(body, k, cx, cy, tx, ty):
    return f'<g transform="translate({tx} {ty}) scale({k}) translate({-cx} {-cy})">{body}</g>'


# ============================================================ Hilde Brannock: forewoman, Prospectors' Guild
def hilde():
    skin, skin_sh, skin_hi = "#d99b72", "#8f5039", "#f3c7a0"
    hair, hair_sh, grey = "#b4693a", "#6a3a20", "#ddd5c8"
    ochre, ochre_sh, brass = "#c98a3a", "#6f4519", "#e6b85c"
    rim = "#ffc061"
    b = []
    # shoulders, padded coveralls
    sh = "M0 512 C10 430 80 388 172 372 L342 372 C434 388 502 430 512 512 Z"
    b.append(solid(sh, ochre, ochre_sh, rim, sh_off=(-70, -30)))
    for side in (-1, 1):
        pad = f"M{256+side*96} 382 C{256+side*150} 384 {256+side*196} 410 {256+side*214} 452 L{256+side*170} 470 C{256+side*150} 436 {256+side*126} 418 {256+side*92} 412 Z"
        b.append(solid(pad, "#a86e2c", ochre_sh, rim, w=6, sh_off=(-20, -10)))
    b.append(P("M96 470 L416 470 L424 512 L88 512 Z", "#e2ad2a", 5))
    for i in range(12):
        x = 100 + i * 30
        b.append(S(f"M{x} 470 L{x+15} 470 L{x+5} 512 L{x-10} 512 Z", "#1b1610"))
    # braids, falling forward over the shoulders
    for side in (-1, 1):
        x = 256 + side * 72
        b.append(braid([(x, 250), (x + side * 8, 330), (x + side * 2, 420)], 17, hair, hair_sh))
        b.append(f'<rect x="{x + side*2 - 14}" y="392" width="28" height="13" rx="4" fill="{brass}" stroke-width="5"/>')
    # back hair: volume around the head, behind the face
    back = "M164 262 C140 186 168 84 258 74 C348 66 372 170 350 262 C338 222 330 180 306 156 L206 156 C186 180 176 220 164 262 Z"
    b.append(solid(back, hair, hair_sh, rim, sh_off=(-40, -10)))
    # neck and work collar
    neck = "M214 300 L214 380 C238 398 278 398 300 380 L300 300 Z"
    b.append(solid(neck, skin, skin_sh, rim, sh_off=(-30, -4)))
    collar = "M146 396 C178 362 218 354 257 354 C298 354 338 362 368 396 C342 416 300 408 257 408 C214 408 172 416 146 396 Z"
    b.append(solid(collar, ochre, ochre_sh, rim, sh_off=(-40, -14)))
    for x in (176, 214, 257, 300, 338):
        b.append(f'<circle cx="{x}" cy="{396 - abs(x-257)*0.1:.0f}" r="6" fill="{brass}" stroke-width="4"/>')
    # head
    face = "M212 128 C188 142 178 172 178 212 C178 252 186 286 204 308 C222 332 246 342 266 342 C292 340 312 320 320 292 C328 262 328 228 324 196 C320 160 304 134 278 124 C258 118 232 120 212 128 Z"
    b.append(solid(face, skin, skin_sh, rim, sh_off=(-40, -12), rim_off=(-8, -3)))
    # ear and headset cup
    b.append(P("M184 214 C168 206 162 232 170 252 C176 266 188 266 190 258 Z", skin, 6))
    # hair: swept back, copper with a grey streak; headset band over it
    hr = "M178 220 C170 160 196 106 254 98 C306 92 338 128 336 184 C326 152 304 138 274 138 C242 138 220 150 206 176 C196 194 190 208 186 226 Z"
    b.append(solid(hr, hair, hair_sh, rim, sh_off=(-30, -12)))
    b.append(L("M212 116 C232 106 258 104 284 110", 9, grey, 0.95))
    b.append(L("M196 148 C214 124 242 116 272 118", 4, hair_sh, 0.8))
    b.append(L("M184 180 C190 116 306 86 336 170", 12, INK))
    b.append(L("M184 180 C190 116 306 86 336 170", 6, "#544a3e"))
    b.append(f'<ellipse cx="182" cy="232" rx="20" ry="26" fill="#3b342c" stroke-width="6"/>')
    b.append(f'<circle cx="182" cy="232" r="8" fill="{brass}" stroke-width="3"/>')
    b.append(L("M188 254 C204 302 238 314 266 308", 7))
    b.append(L("M188 254 C204 302 238 314 266 308", 3, "#7a6c5c"))
    b.append(f'<rect x="260" y="300" width="20" height="13" rx="4" fill="#2a2520" stroke-width="4"/>')
    # brows (a scar through the near one), eyes with crow's feet
    b.append(P("M204 192 C218 178 244 178 258 190 L256 199 C242 190 222 190 206 201 Z", hair_sh, 4))
    b.append(P("M284 190 C294 182 308 182 316 188 L314 196 C306 190 294 190 286 198 Z", hair_sh, 4))
    b.append(L("M224 170 L238 208", 4, "#f6d6bc"))
    b.append(P("M212 214 C222 203 246 203 256 214 C246 223 224 223 212 214 Z", "#f4ecdf", 4))
    b.append('<circle cx="236" cy="213" r="7" fill="#3f6a34" stroke="none"/><circle cx="236" cy="213" r="3.2" fill="#120c08" stroke="none"/><circle cx="233" cy="210" r="2" fill="#fff" stroke="none"/>')
    b.append(P("M286 212 C293 205 308 205 314 211 C308 218 293 218 286 212 Z", "#f4ecdf", 4))
    b.append('<circle cx="301" cy="211" r="5.5" fill="#3f6a34" stroke="none"/><circle cx="301" cy="211" r="2.5" fill="#120c08" stroke="none"/>')
    b.append(L("M210 227 C222 233 240 235 254 227", 3, skin_sh))
    b.append(L("M199 210 l-11 -5 M200 219 l-12 2", 3, skin_sh))
    # nose
    b.append(P("M274 210 C281 233 293 252 302 265 C297 276 284 280 273 273", skin, 5))
    b.append(S("M287 238 C296 252 302 263 300 269 C294 276 285 278 278 273 C289 268 293 258 287 238 Z", skin_sh, 0.9))
    # mouth: set and tired, a half smile; cheek lines
    b.append(L("M250 262 C244 281 246 298 254 306", 3, skin_sh))
    b.append(P("M246 302 C263 308 287 306 302 295 C294 312 271 318 250 312 Z", "#8d4a3a", 4))
    b.append(L("M246 302 C265 306 287 304 302 295", 4))
    b.append(S("M208 228 C222 238 230 254 228 272 C215 263 207 247 208 228 Z", skin_hi, 0.35))
    body = zoom("\n".join(b), 1.28, 256, 240, 252, 232)
    return svg(body, "#5a3514", "#130b05", rim)



# ============================================================ Oskar Vell: Smith-Warden of Emberdeep, keeper of Brann's rites
def oskar():
    skin, skin_sh, skin_hi = "#c98b66", "#6e3a27", "#eab48e"
    beard, beard_sh = "#e9e3d6", "#9c9384"
    hood, hood_sh = "#5a2a1c", "#2a120b"
    brass = "#e0a64a"
    rim = "#ff6a3a"
    b = []
    # heavy forge mantle and hood
    sh = "M0 512 C14 420 84 380 168 366 L346 366 C430 380 498 420 512 512 Z"
    b.append(solid(sh, hood, hood_sh, rim, sh_off=(-70, -30)))
    cowl = "M150 300 C130 220 150 110 256 96 C362 86 386 220 362 304 C392 330 402 372 380 400 L134 400 C112 372 120 330 150 300 Z"
    b.append(solid(cowl, hood, hood_sh, rim, sh_off=(-44, -16)))
    b.append(S("M190 300 C186 230 196 150 256 140 C316 132 330 230 322 300 Z", "#140805", 0.9))
    # clasp
    b.append(f'<circle cx="256" cy="430" r="22" fill="{brass}" stroke-width="6"/>')
    b.append(L("M244 430 L268 430 M256 418 L256 442", 4))
    # head: broad, bald, soot smudges
    face = "M206 150 C190 170 186 200 188 236 C190 268 198 292 214 310 L300 310 C316 292 324 266 326 236 C328 196 322 166 304 148 C288 132 228 132 206 150 Z"
    b.append(solid(face, skin, skin_sh, rim, sh_off=(-38, -10), rim_off=(-7, -2)))
    b.append(S("M214 170 C230 160 250 158 266 164 C250 172 232 178 214 170 Z", "#3a2418", 0.35))
    # goggles pushed up on the brow
    b.append(L("M190 176 C230 156 290 154 326 172", 10))
    for x in (230, 286):
        b.append(f'<circle cx="{x}" cy="165" r="17" fill="{brass}" stroke-width="6"/>')
        b.append(f'<circle cx="{x}" cy="165" r="10" fill="#ff8a3a" stroke-width="3"/>')
        b.append(f'<circle cx="{x-4}" cy="161" r="3.5" fill="#ffe0b0" stroke="none"/>')
    # heavy brows, deep-set eyes
    b.append(P("M200 206 C214 192 242 192 256 204 L252 214 C238 206 220 206 204 216 Z", beard_sh, 4))
    b.append(P("M272 204 C286 192 310 192 322 204 L318 214 C304 206 288 206 276 214 Z", beard_sh, 4))
    b.append(S("M206 214 C222 224 244 224 254 216 L254 232 C240 238 220 236 206 226 Z", skin_sh, 0.6))
    b.append(P("M212 224 C222 216 242 216 250 224 C242 231 222 231 212 224 Z", "#f0e6d6", 4))
    b.append('<circle cx="232" cy="224" r="5.5" fill="#5a3a1c" stroke="none"/><circle cx="232" cy="224" r="2.4" fill="#100a06" stroke="none"/><circle cx="230" cy="221" r="1.6" fill="#fff" stroke="none"/>')
    b.append(P("M276 224 C284 217 302 217 310 224 C302 230 284 230 276 224 Z", "#f0e6d6", 4))
    b.append('<circle cx="292" cy="224" r="5" fill="#5a3a1c" stroke="none"/><circle cx="292" cy="224" r="2.2" fill="#100a06" stroke="none"/>')
    b.append(L("M206 240 C216 246 232 248 246 242", 3, skin_sh))
    # big nose
    b.append(P("M260 222 C262 244 272 262 282 272 C278 286 262 290 250 282 C244 288 236 286 232 278", skin, 5))
    b.append(S("M268 246 C278 262 284 272 280 280 C272 288 262 288 256 284 C270 278 274 266 268 246 Z", skin_sh, 0.9))
    # great braided beard to the chest, moustache over it
    bd = "M190 252 C186 300 200 344 222 384 C232 404 240 438 256 470 C272 438 282 404 292 384 C314 344 328 300 324 252 C312 286 296 296 256 298 C216 296 200 286 190 252 Z"
    b.append(solid(bd, beard, beard_sh, rim, sh_off=(-30, -16)))
    for y in (320, 350, 380, 410):
        w = 56 - (y - 320) * 0.32
        b.append(L(f"M{256-w} {y} C{256-w/2} {y+10} {256+w/2} {y+10} {256+w} {y}", 3, beard_sh, 0.8))
    b.append(f'<rect x="242" y="430" width="28" height="16" rx="5" fill="{brass}" stroke-width="5"/>')
    mo = "M214 292 C228 276 248 278 256 286 C264 278 286 276 300 292 C284 296 268 300 256 296 C244 300 228 296 214 292 Z"
    b.append(solid(mo, beard, beard_sh, rim, w=5, sh_off=(-14, -6)))
    # ember light from below on the beard
    b.append(S("M220 380 C236 420 246 446 256 470 C264 448 274 420 290 380 C278 392 266 398 256 398 C244 398 230 392 220 380 Z", "#ff7a3a", 0.25))
    body = zoom("\n".join(b), 1.34, 256, 262, 256, 262)
    return svg(body, "#5a1d0e", "#120604", rim)


# ============================================================ Sela Wyn: Navigator, Starfarers' Lodge
def sela():
    skin, skin_sh, skin_hi = "#b9805c", "#6a3e2a", "#dca47e"
    hair, hair_sh = "#1e1a22", "#0b090c"
    coat, coat_sh = "#4a5f7a", "#1f2a3a"
    brass = "#d8a24c"
    rune = "#7fe4ff"
    rim = "#8fc4ff"
    b = []
    sh = "M0 512 C16 430 84 392 172 378 L340 378 C428 392 496 430 512 512 Z"
    b.append(solid(sh, coat, coat_sh, rim, sh_off=(-70, -30)))
    # high padded collar, open at the front
    for side in (-1, 1):
        col = f"M256 470 C{256+side*40} 430 {256+side*64} 380 {256+side*70} 318 L{256+side*112} 330 C{256+side*110} 400 {256+side*80} 450 {256+side*36} 500 Z"
        b.append(solid(col, "#5d7594", coat_sh, rim, w=6, sh_off=(-22, -10)))
    b.append(P("M226 478 L286 478 L282 512 L230 512 Z", "#22202a", 5))
    for i, y in enumerate((392, 420, 448)):
        b.append(f'<rect x="{318}" y="{y}" width="24" height="9" rx="3" fill="{brass}" stroke-width="4"/>')
    # star-chart badge on the collar
    b.append(f'<circle cx="182" cy="420" r="14" fill="#0e1a2a" stroke-width="5"/>')
    b.append(L("M176 414 L188 426 M188 414 L176 426 M182 408 L182 432", 2, rune))
    neck = "M220 300 L220 372 C240 388 276 388 296 372 L296 300 Z"
    b.append(solid(neck, skin, skin_sh, rim, sh_off=(-28, -4)))
    face = "M216 132 C194 146 186 176 188 214 C190 252 198 284 214 304 C230 324 250 332 266 332 C290 330 306 312 314 286 C322 258 322 226 318 196 C314 162 298 136 274 128 C256 122 234 124 216 132 Z"
    b.append(solid(face, skin, skin_sh, rim, sh_off=(-36, -12), rim_off=(-7, -2)))
    # shaved left side with glowing rune tattoo; hair swept over to the right
    b.append(S("M194 176 C192 196 192 220 196 244 L214 236 C210 214 210 192 214 172 Z", "#2a2026", 0.55))
    b.append(L("M200 186 L200 226 M200 196 L208 190 M200 212 L208 218 M200 204 L194 210", 3, rune))
    b.append(L("M200 186 L200 226", 7, rune, 0.25))
    hr = "M190 178 C186 128 222 96 266 96 C318 96 342 136 338 190 C336 230 330 262 322 286 C318 250 312 214 300 186 C284 162 252 150 216 160 C206 164 198 170 190 178 Z"
    b.append(solid(hr, hair, hair_sh, rim, sh_off=(-30, -12), rim_off=(-6, -2)))
    b.append(L("M222 122 C252 106 292 110 318 136", 3, "#4a4258", 0.8))
    # ear with a brass ring
    b.append(P("M192 222 C178 214 172 238 180 256 C186 268 196 266 198 258 Z", skin, 6))
    b.append(f'<circle cx="186" cy="266" r="6" fill="none" stroke="{brass}" stroke-width="3"/>')
    # brows, eyes; brass monocle over the far eye
    b.append(P("M212 196 C224 186 244 186 256 194 L254 201 C242 195 226 195 214 203 Z", hair, 4))
    b.append(P("M284 194 C294 187 306 187 314 192 L312 199 C304 195 294 195 286 201 Z", hair, 4))
    b.append(P("M216 216 C226 206 246 206 256 216 C246 224 226 224 216 216 Z", "#f4ecdf", 4))
    b.append('<circle cx="238" cy="215" r="6.5" fill="#6b4a2a" stroke="none"/><circle cx="238" cy="215" r="3" fill="#120c08" stroke="none"/><circle cx="235" cy="212" r="2" fill="#fff" stroke="none"/>')
    b.append(f'<circle cx="300" cy="214" r="20" fill="#163050" stroke-width="7"/>')
    b.append(f'<circle cx="300" cy="214" r="20" fill="none" stroke="{brass}" stroke-width="4"/>')
    b.append(f'<circle cx="300" cy="214" r="13" fill="{rune}" stroke="none" opacity="0.55"/>')
    b.append(L("M290 214 L310 214 M300 204 L300 224", 2, "#e8fbff", 0.9))
    b.append(L("M318 206 C330 200 336 190 336 178", 4))
    # nose and mouth: curious, half-open
    b.append(P("M274 214 C279 234 290 250 298 260 C294 270 282 274 272 268", skin, 5))
    b.append(S("M284 236 C292 250 298 258 296 264 C290 270 282 272 276 268 C286 264 290 254 284 236 Z", skin_sh, 0.9))
    b.append(P("M250 292 C264 286 284 286 296 290 C288 304 266 308 252 300 Z", "#7a3a34", 4))
    b.append(S("M212 230 C224 240 232 256 230 272 C218 264 210 248 212 230 Z", skin_hi, 0.35))
    body = zoom("\n".join(b), 1.28, 256, 236, 254, 232)
    stars = "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#cfe8ff" opacity="{o}"/>' for (x, y, r, o) in
                    ((60, 70, 2, 0.7), (120, 40, 1.5, 0.5), (430, 60, 2.2, 0.8), (470, 140, 1.4, 0.5), (40, 200, 1.6, 0.6), (460, 260, 1.8, 0.6), (90, 150, 1.2, 0.4)))
    return svg(stars + body, "#1a2c4a", "#05080f", rim)


# ============================================================ Old Brann: the Hold's hearth-core
def brann():
    brass, brass_sh = "#d9a14a", "#7a4f1c"
    rim = "#fff1cf"
    b = []
    b.append('<circle cx="256" cy="256" r="210" fill="url(#core)" stroke="none"/>')
    # faint ancestor faces in the light: brows, closed eyes, beards
    for (cx, cy, k, op) in ((256, 246, 1.0, 0.32), (176, 280, 0.6, 0.2), (338, 284, 0.6, 0.2)):
        b.append(f'<g transform="translate({cx} {cy}) scale({k})" opacity="{op}" stroke="#7a3a10" stroke-width="7" fill="none">'
                 f'<path d="M-62 -40 C-40 -56 -14 -54 -4 -42 M4 -42 C14 -54 40 -56 62 -40"/>'
                 f'<path d="M-50 -14 C-38 -6 -22 -6 -12 -14 M12 -14 C22 -6 38 -6 50 -14"/>'
                 f'<path d="M0 -30 L-8 20 L8 20"/><path d="M-56 30 C-40 90 -14 120 0 136 C14 120 40 90 56 30"/></g>')
    # cage: brass bars and rings, inked
    for i in range(7):
        a = -math.pi / 2 + (i - 3) * 0.33
        x = 256 + math.sin(a + math.pi / 2) * 0
        b.append(f'<ellipse cx="256" cy="256" rx="{abs(math.cos(a)) * 196 + 4:.0f}" ry="196" fill="none" stroke="{INK}" stroke-width="12"/>')
        b.append(f'<ellipse cx="256" cy="256" rx="{abs(math.cos(a)) * 196 + 4:.0f}" ry="196" fill="none" stroke="{brass}" stroke-width="5"/>')
    for y, rx in ((120, 150), (392, 150)):
        b.append(f'<ellipse cx="256" cy="{y}" rx="{rx}" ry="22" fill="none" stroke="{INK}" stroke-width="14"/>')
        b.append(f'<ellipse cx="256" cy="{y}" rx="{rx}" ry="22" fill="none" stroke="{brass}" stroke-width="6"/>')
    b.append(P("M196 26 L316 26 L332 62 L180 62 Z", brass, 7))
    b.append(P("M180 450 L332 450 L316 492 L196 492 Z", brass, 7))
    b.append(S("M196 26 L316 26 L332 62 L290 62 Z", brass_sh, 0.6))
    defs = '<defs><radialGradient id="core" cx="46%" cy="42%" r="56%"><stop offset="0" stop-color="#fffbe9"/><stop offset="0.35" stop-color="#ffd98a"/><stop offset="0.75" stop-color="#ff9a2e"/><stop offset="1" stop-color="#7a2a08"/></radialGradient></defs>'
    return svg(defs + "\n".join(b), "#3a1c08", "#0a0502", rim)


# ============================================================ The Choir: many voices, one note
def choir():
    mint = "#4dffb5"
    b = []
    b.append('<circle cx="256" cy="256" r="150" fill="url(#cg)" stroke="none"/>')
    # a ring of carved ancestor masks, each turned toward the centre
    for i in range(7):
        a = i / 7 * math.tau - math.pi / 2
        x, y = 256 + math.cos(a) * 162, 256 + math.sin(a) * 162
        rot = math.degrees(a) + 90
        op = 0.95 if i == 0 else 0.55
        b.append(f'<g transform="translate({x:.0f} {y:.0f}) rotate({rot:.0f}) scale(0.62)" opacity="{op}">'
                 f'<path d="M-46 -60 C-30 -78 30 -78 46 -60 L50 10 C40 60 18 86 0 96 C-18 86 -40 60 -50 10 Z" fill="#0f2a22" stroke="{INK}" stroke-width="9"/>'
                 f'<path d="M-46 -60 C-30 -78 30 -78 46 -60 L50 10 C40 60 18 86 0 96 C-18 86 -40 60 -50 10 Z" fill="none" stroke="{mint}" stroke-width="3"/>'
                 f'<path d="M-32 -18 L-10 -14 M10 -14 L32 -18" stroke="{mint}" stroke-width="7"/>'
                 f'<path d="M0 -10 L0 26 M-20 50 C-10 58 10 58 20 50" stroke="{mint}" stroke-width="4" fill="none"/></g>')
    # the one note: a vertical rune spine with glyph strokes
    b.append(L("M256 150 L256 362", 26, mint, 0.18))
    b.append(L("M256 150 L256 362", 8, "#d8fff0"))
    for (y, dx, dy) in ((176, 34, -22), (214, -30, 18), (252, 38, 22), (290, -34, -18), (330, 28, 20)):
        b.append(L(f"M256 {y} l{dx} {dy}", 7, "#d8fff0"))
    defs = f'<defs><radialGradient id="cg" cx="50%" cy="50%" r="50%"><stop offset="0" stop-color="{mint}" stop-opacity="0.55"/><stop offset="1" stop-color="{mint}" stop-opacity="0"/></radialGradient></defs>'
    return svg(defs + "\n".join(b), "#0c2a22", "#020806", mint)


CAST = {"hilde": hilde, "oskar": oskar, "sela": sela, "brann": brann, "choir": choir}


def grain(img, amt=10, seed=3):
    a = np.asarray(img).astype(np.int16)
    rng = np.random.default_rng(seed)
    n = rng.normal(0, amt, a.shape[:2])[:, :, None]
    a[:, :, :3] = np.clip(a[:, :, :3] + n, 0, 255)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


for who, fn in CAST.items():
    if ONLY and who != ONLY:
        continue
    s = fn()
    open(os.path.join(OUT, who + ".svg"), "w").write(s)
    png = cairosvg.svg2png(bytestring=s.encode(), output_width=512, output_height=512)
    im = grain(Image.open(io.BytesIO(png)).convert("RGBA"))
    im.save(os.path.join(OUT, who + "_512.png"))
    im.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, who + ".png"))
    print("portrait", who)
