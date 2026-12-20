"""Synthesises every Hearthvein sound effect into audio/*.wav (22.05 kHz, 16-bit mono).

No samples, no licences: everything is built from sines and filtered noise.
Run:  python3 tools/gen_audio.py
"""
import os
import wave
import numpy as np
from scipy.signal import butter, lfilter

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
rng = np.random.default_rng(7)


def t_axis(dur):
    return np.arange(int(SR * dur)) / SR


def noise(dur):
    return rng.uniform(-1, 1, int(SR * dur))


def lp(x, fc, order=2):
    b, a = butter(order, fc / (SR / 2), "low")
    return lfilter(b, a, x)


def hp(x, fc, order=2):
    b, a = butter(order, fc / (SR / 2), "high")
    return lfilter(b, a, x)


def bp(x, lo, hi, order=2):
    b, a = butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return lfilter(b, a, x)


def decay(dur, tau, attack=0.004):
    t = t_axis(dur)
    e = np.exp(-t / tau)
    a = np.clip(t / attack, 0, 1)
    return e * a


def sine(f, dur, phase=0.0):
    t = t_axis(dur)
    if callable(f):
        ph = 2 * np.pi * np.cumsum(f(t)) / SR
        return np.sin(ph + phase)
    return np.sin(2 * np.pi * f * t + phase)


def mix(*parts):
    """Sum arrays of slightly different lengths (rounding), padding the short ones."""
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def loopify(x, fade=0.25):
    """Crossfade the tail into the head so a noise loop has no click."""
    n = int(SR * fade)
    head = x[:n].copy()
    tail = x[-n:].copy()
    w = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = head * w + tail * (1 - w)
    return x


def save(name, x, gain=0.9):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) or 1.0
    x = x / peak * gain
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print(f"{name}.wav  {len(x) / SR:.2f}s")


# ---------------------------------------------------------------- loops
def ambient():
    d = 8.0
    t = t_axis(d)
    lfo = 0.6 + 0.4 * np.sin(2 * np.pi * 0.25 * t)
    pad = (sine(55, d) * 0.5 + sine(82.5, d) * 0.3 + sine(110, d) * 0.18 + sine(165, d) * 0.06) * lfo
    air = lp(noise(d + 0.25), 350) * 0.25
    air = loopify(air)
    return pad + air[: len(pad)]


def laser():
    d = 1.0
    x = np.zeros(int(SR * d))
    for n in range(1, 7):
        x += sine(220 * n, d) / n + sine(223 * n, d) / (n * 1.5)
    crackle = bp(noise(d + 0.25), 2000, 5000) * 0.25
    return x * 0.5 + loopify(crackle)[: len(x)]


def scrape():
    d = 1.0
    t = t_axis(d)
    grit = bp(noise(d + 0.25), 700, 3200)
    grit = loopify(grit)[: int(SR * d)] * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t))
    return grit + sine(60, d) * 0.35


def engine():
    d = 2.0
    rum = loopify(lp(noise(d + 0.25), 180, 3))[: int(SR * d)]
    return rum + sine(40, d) * 0.4


def warn():
    d = 0.5
    t = t_axis(d)
    f = np.where(t < 0.25, 880, 660)
    tone = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.5
    gate = np.where((t % 0.25) < 0.16, 1.0, 0.0)
    return lp(tone * gate, 3000)


# ---------------------------------------------------------------- one-shots
def scan_tick():
    return sine(1800, 0.08) * decay(0.08, 0.02)


def scan_done():
    d = 0.35
    chirp = sine(lambda t: 600 + 2400 * t, d) * decay(d, 0.12)
    blip = np.concatenate([np.zeros(int(SR * 0.12)), sine(1600, 0.2) * decay(0.2, 0.06)])
    return mix(chirp, blip * 0.7)


def pickup():
    d = 0.5
    return (sine(1320, d) + 0.35 * sine(2640, d) + 0.15 * sine(3960 * 1.01, d)) * decay(d, 0.12)


def clean_break():
    d = 1.6
    x = np.zeros(int(SR * d))
    for f, a, tau in [(880, 1.0, 0.6), (1333, 0.7, 0.5), (1812, 0.5, 0.4), (2650, 0.35, 0.3), (3530, 0.2, 0.2)]:
        x += sine(f, d) * a * decay(d, tau)
    dust = lp(noise(d), 1200) * decay(d, 0.25) * 0.5
    return x + dust


def rough_break():
    d = 0.7
    crunch = lp(noise(d), 900) * decay(d, 0.12)
    thump = sine(lambda t: 90 - 50 * t, d) * decay(d, 0.15)
    return crunch + thump * 0.9


def fracture():
    d = 0.6
    click = hp(noise(0.03), 3000) * decay(0.03, 0.006)
    body = bp(noise(d), 300, 1500) * decay(d, 0.14)
    thump = sine(70, d) * decay(d, 0.12)
    out = body + thump
    out[: len(click)] += click * 1.5
    return out


def detonation():
    d = 2.4
    boom = lp(noise(d), 500, 3) * decay(d, 0.6)
    sub = sine(lambda t: 80 * np.exp(-t * 1.2) + 25, d) * decay(d, 0.8)
    shimmer = np.zeros(int(SR * d))
    for f in [2050, 2310, 2580, 2890]:
        shimmer += sine(f, d) * decay(d, 0.5)
    return boom * 1.2 + sub * 1.1 + shimmer * 0.12


def fuel_blast():
    d = 1.6
    boom = lp(noise(d), 700, 3) * decay(d, 0.4)
    sub = sine(lambda t: 70 * np.exp(-t) + 30, d) * decay(d, 0.5)
    hiss = hp(noise(d), 2500) * decay(d, 0.3) * 0.3
    return boom + sub + hiss


def clunk():
    d = 0.9
    t1 = sine(120, d) * decay(d, 0.08)
    t2 = np.concatenate([np.zeros(int(SR * 0.12)), sine(105, d - 0.12) * decay(d - 0.12, 0.08)])
    ping = sine(440, d) * decay(d, 0.25) * 0.4 + sine(1170, d) * decay(d, 0.15) * 0.15
    hiss = np.concatenate([np.zeros(int(SR * 0.25)), hp(noise(d - 0.25), 2000) * decay(d - 0.25, 0.18) * 0.35])
    return mix(t1, t2, ping, hiss)


def collision():
    d = 0.3
    return sine(90, d) * decay(d, 0.07) + lp(noise(d), 1500) * decay(d, 0.04) * 0.6


def contract():
    d = 1.4
    x = np.zeros(int(SR * d))
    for i, f in enumerate([523.25, 659.25, 783.99, 1046.5]):
        off = int(SR * 0.09 * i)
        tone = (sine(f, d) + 0.3 * sine(f * 2, d)) * decay(d, 0.45)
        x[off:] += tone[: len(x) - off]
    return x


def click():
    return sine(2000, 0.02) * decay(0.02, 0.004)


def overheat():
    d = 0.8
    return hp(noise(d), 1800) * decay(d, 0.3) + sine(110, d) * decay(d, 0.25) * 0.4


def spike():
    d = 0.4
    return bp(noise(d), 400, 2000) * decay(d, 0.08) + sine(lambda t: 300 + 900 * t, d) * decay(d, 0.1) * 0.5


def craze():
    """Glass ticking under strain: a few bright inharmonic tinks."""
    d = 0.5
    x = np.zeros(int(SR * d))
    for i, (f, off) in enumerate([(3100, 0.0), (4470, 0.035), (2650, 0.08)]):
        n0 = int(off * SR)
        seg = (sine(f, d - off) + 0.4 * sine(f * 2.71, d - off)) * decay(d - off, 0.05)
        x[n0:n0 + len(seg)] += seg * (1.0 - 0.25 * i)
    x += hp(noise(d), 4000) * decay(d, 0.02) * 0.6
    return x


def shatter():
    """A crystal bursting: a sharp crack, then a long shower of glassy tinkles."""
    d = 2.2
    x = hp(noise(d), 2500) * decay(d, 0.04) * 1.2
    x += sine(lambda t: 160 - 80 * t, d) * decay(d, 0.12) * 0.7
    for i in range(45):
        off = rng.uniform(0.02, 1.4) ** 1.6
        f = rng.uniform(2200, 6500)
        n0 = int(off * SR)
        dd = d - off
        if dd <= 0.05:
            continue
        seg = (sine(f, dd) + 0.3 * sine(f * 2.4, dd)) * decay(dd, rng.uniform(0.04, 0.15))
        x[n0:n0 + len(seg)] += seg * rng.uniform(0.15, 0.4) * (1 - off / d)
    return x


# ---------------------------------------------------------------- station
def install():
    """An upgrade bolted on: a quick rising ratchet, a heavy seat, and a warm brass ring as it settles."""
    d = 1.3
    x = np.zeros(int(SR * d))
    for i in range(4):
        off = int(SR * (0.045 * i))
        dd = 0.05
        tick = (bp(noise(dd), 1800 + 500 * i, 5200) * 0.8 + sine(900 + 180 * i, dd) * 0.4) * decay(dd, 0.008)
        x[off:off + len(tick)] += tick * (0.45 + 0.12 * i)
    seat = int(SR * 0.21)
    dd = d - 0.21
    thud = sine(lambda t: 95 - 30 * t, dd) * decay(dd, 0.09) * 1.1 + lp(noise(dd), 900) * decay(dd, 0.03) * 0.6
    ring = (sine(392, dd) * 0.35 + sine(587.3, dd) * 0.22 + sine(1174.7, dd) * 0.08) * decay(dd, 0.42)
    x[seat:seat + len(thud)] += thud + ring
    return x


def coins():
    """Selling: a short shower of small metal chits dropped on a counter."""
    d = 0.7
    x = np.zeros(int(SR * d))
    for i in range(7):
        off = 0.02 + 0.055 * i + rng.uniform(0, 0.02)
        dd = d - off
        f = rng.uniform(2600, 4200)
        seg = (sine(f, dd) + 0.45 * sine(f * 2.76, dd) + 0.2 * sine(f * 5.4, dd)) * decay(dd, rng.uniform(0.05, 0.09))
        n0 = int(off * SR)
        x[n0:n0 + len(seg)] += seg * (0.55 - 0.05 * i)
    x += lp(noise(d), 700) * decay(d, 0.02) * 0.3
    return x


def smelt():
    """Charging the furnace: a deep rush of air and a rumble that swells, then settles."""
    d = 1.6
    t = t_axis(d)
    env = np.clip(t / 0.35, 0, 1) * np.exp(-np.maximum(t - 0.35, 0) / 0.45)
    rush = lp(noise(d), 600) * env * 0.9 + bp(noise(d), 900, 2600) * env * 0.15
    rumble = (sine(48, d) * 0.6 + sine(72, d) * 0.3) * env
    return rush + rumble
# ---------------------------------------------------------------- biome beds
# Quiet loops layered over the shared ambient loop while you fly in a biome. 8 s each; every sine and LFO
# completes whole cycles in 8 s (frequencies are multiples of 1/8 Hz) and the noise is crossfaded, so they loop clean.
def _bed_noise(d, shape):
    x = shape(noise(d + 0.25))
    return loopify(x)[: int(SR * d)]


def bed_rime():
    """Rimeveil: thin cold wind in slow gusts, and now and then the tick of ice settling."""
    d = 8.0
    t = t_axis(d)
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * 0.25 * t) * np.sin(2 * np.pi * 0.375 * t + 1.0)
    wind = _bed_noise(d, lambda x: bp(x, 900, 3200)) * gust * 0.5
    whistle = (sine(1250, d) * 0.04 + sine(1875, d) * 0.02) * gust
    x = wind + whistle
    for off in (0.7, 2.9, 4.1, 6.6):
        dd = 0.25
        tick = (sine(rng.uniform(3000, 5200), dd) + 0.4 * sine(rng.uniform(6000, 7500), dd)) * decay(dd, 0.03)
        n0 = int(off * SR)
        x[n0:n0 + len(tick)] += tick * 0.12
    return x


def bed_thrum():
    """Thrumfield: a low resonance beating against itself, breathing in and out like the safe band."""
    d = 8.0
    t = t_axis(d)
    breath = 0.6 + 0.4 * np.sin(2 * np.pi * 0.125 * t)
    hum = (sine(66, d) * 0.5 + sine(67.5, d) * 0.45 + sine(132, d) * 0.15 + sine(198.5, d) * 0.06) * breath
    shimmer = _bed_noise(d, lambda x: bp(x, 250, 700)) * 0.12 * breath
    return hum + shimmer


def bed_glass():
    """Glasswaste: crystal singing, high partials drifting slowly in and out of each other."""
    d = 8.0
    t = t_axis(d)
    x = np.zeros(len(t))
    for f, rate, ph in ((1320, 0.125, 0.0), (1980, 0.25, 1.3), (2640.5, 0.125, 2.1), (1650.25, 0.375, 0.6), (3300, 0.25, 2.8)):
        x += sine(f, d) * (0.5 + 0.5 * np.sin(2 * np.pi * rate * t + ph)) * 0.12
    air = _bed_noise(d, lambda x: hp(x, 4000)) * 0.05
    return x + air


def bed_grave():
    """The Ancestor Grave: a hollow, very low drone and the long groan of old hulls settling far away."""
    d = 8.0
    t = t_axis(d)
    drone = (sine(41.25, d) * 0.5 + sine(82.5, d) * 0.2 + sine(123.75, d) * 0.08) * (0.8 + 0.2 * np.sin(2 * np.pi * 0.125 * t))
    hollow = _bed_noise(d, lambda x: bp(x, 120, 380)) * 0.2
    x = drone + hollow
    for off, f in ((1.5, 70.0), (5.2, 58.0)):
        dd = 2.2
        groan = bp(noise(dd), f * 2, f * 6) * 0.6 + sine(lambda tt: f - 8 * tt, dd) * 0.4
        env = np.sin(np.pi * np.clip(t_axis(dd) / dd, 0, 1)) ** 2
        n0 = int(off * SR)
        seg = groan * env * 0.35
        x[n0:n0 + len(seg)] += seg[: len(x) - n0]
    return x


def bed_maw():
    """Voidmaw: a sub-bass pressure that never resolves, and a slow inward rush, as if the dark were breathing in."""
    d = 8.0
    t = t_axis(d)
    pull = 0.5 + 0.5 * np.sin(2 * np.pi * 0.125 * t - np.pi / 2)
    sub = (sine(30, d) * 0.6 + sine(45.125, d) * 0.3 + sine(60, d) * 0.12) * (0.7 + 0.3 * pull)
    rush = _bed_noise(d, lambda x: lp(x, 500)) * pull * 0.45
    return sub + rush


if __name__ == "__main__":
    save("ambient_loop", ambient(), 0.6)
    save("laser_loop", laser(), 0.7)
    save("scrape_loop", scrape(), 0.7)
    save("engine_loop", engine(), 0.7)
    save("warn_loop", warn(), 0.5)
    save("scan_tick", scan_tick(), 0.5)
    save("scan_done", scan_done(), 0.6)
    save("pickup", pickup(), 0.6)
    save("clean_break", clean_break(), 0.85)
    save("rough_break", rough_break(), 0.9)
    save("fracture", fracture(), 0.9)
    save("detonation", detonation(), 0.95)
    save("fuel_blast", fuel_blast(), 0.95)
    save("clunk", clunk(), 0.8)
    save("collision", collision(), 0.7)
    save("contract", contract(), 0.6)
    save("click", click(), 0.4)
    save("overheat", overheat(), 0.8)
    save("spike", spike(), 0.8)
    save("craze", craze(), 0.55)
    save("shatter", shatter(), 0.9)
    save("install", install(), 0.8)
    save("coins", coins(), 0.6)
    save("smelt", smelt(), 0.75)
    save("bed_rime", bed_rime(), 0.55)
    save("bed_thrum", bed_thrum(), 0.55)
    save("bed_glass", bed_glass(), 0.45)
    save("bed_grave", bed_grave(), 0.6)
    save("bed_maw", bed_maw(), 0.65)
