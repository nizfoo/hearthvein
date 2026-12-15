"""Synthesises Hearthvein's two music layers into audio/music_calm.ogg and audio/music_tense.ogg.

Both layers share one 40 s timeline (72 BPM, 12 bars, D minor: Dm, Bb, Gm, A),
so the game plays them together and fades the tense layer in when things get dangerous.
Reverb tails are wrapped round to the start so each file loops without a seam.
Needs numpy, scipy and ffmpeg (libvorbis).  Run:  python3 tools/gen_music.py
"""
import os
import subprocess
import tempfile
import wave
import numpy as np
from scipy.signal import butter, lfilter, fftconvolve

SR = 32000
BPM = 72
BEAT = 60 / BPM
BAR = BEAT * 4
BARS = 12
L = int(round(BAR * BARS * SR))
TAIL = int(6 * SR)
N = L + TAIL
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
rng = np.random.default_rng(11)

# (pad voicing, bass root) per chord, three bars each
CHORDS = [
    ([50, 53, 57, 62], 38),  # Dm
    ([50, 53, 58, 62], 46),  # Bb
    ([50, 55, 58, 62], 43),  # Gm
    ([52, 57, 61, 64], 45),  # A
]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def lp(x, fc, order=2):
    b, a = butter(order, fc / (SR / 2), "low")
    return lfilter(b, a, x)


def hp(x, fc, order=2):
    b, a = butter(order, fc / (SR / 2), "high")
    return lfilter(b, a, x)


def tt(n):
    return np.arange(n) / SR


def saw(f, n, ph=0.0):
    p = (f * tt(n) + ph) % 1.0
    return 2 * p - 1


def place(buf, x, at, pan=0.0):
    """Add mono x into stereo buf at time `at` (s), equal-power pan -1..1."""
    i = int(at * SR)
    x = x[: max(0, N - i)]
    gl = np.cos((pan + 1) * np.pi / 4)
    gr = np.sin((pan + 1) * np.pi / 4)
    buf[0, i:i + len(x)] += x * gl
    buf[1, i:i + len(x)] += x * gr


def env(n, a, r, sustain_n):
    e = np.ones(n)
    na = int(a * SR)
    nr = int(r * SR)
    e[:na] = np.linspace(0, 1, na)
    e[sustain_n:sustain_n + nr] = np.linspace(1, 0, nr)[: max(0, n - sustain_n)]
    e[sustain_n + nr:] = 0
    return e


def reverb(buf, seconds, wet, tone=3500):
    out = buf.copy()
    n = int(seconds * SR)
    for ch in range(2):
        ir = rng.uniform(-1, 1, n) * np.exp(-tt(n) / (seconds / 5))
        ir = lp(ir, tone)
        ir[: int(0.012 * SR)] = 0
        ir /= np.sqrt(np.sum(ir ** 2))
        out[ch] += fftconvolve(buf[ch], ir)[:N] * wet
    return out


def fold(buf):
    x = buf[:, :L].copy()
    x[:, :TAIL] += buf[:, L:L + TAIL]
    return x


def master(x, peak=0.85):
    x = np.tanh(x / np.max(np.abs(x)) * 1.4)
    return x / np.max(np.abs(x)) * peak


def fm_bell(f, dur, vel):
    n = int(dur * SR)
    t = tt(n)
    idx = 1.1 * np.exp(-t / 0.25)
    mod = np.sin(2 * np.pi * f * 1.4 * t) * idx
    # a slow pitch wobble, like sound bending through water
    wob = 1 + 0.004 * np.sin(2 * np.pi * 0.9 * t + rng.uniform(0, 6.28))
    car = np.sin(2 * np.pi * np.cumsum(f * wob) / SR + mod)
    # higher notes ring quieter, so no single bell stands out
    return car * np.exp(-t / (dur / 4)) * np.clip(t / 0.02, 0, 1) * vel * min(1.0, (440.0 / f) ** 0.8)


# ---------------------------------------------------------------- calm layer
def calm():
    buf = np.zeros((2, N))
    t = tt(N)
    # forge drone: deep D, slowly breathing
    drone = (np.sin(2 * np.pi * hz(26) * t) + 0.5 * np.sin(2 * np.pi * hz(38) * t)) * (0.7 + 0.3 * np.sin(2 * np.pi * t / 20))
    drone += lp(saw(hz(38), N), 180) * 0.25
    buf += drone * 0.22
    # pads: detuned saws, filter swelling with each chord
    seg = int(BAR * 3 * SR)
    for ci, (notes, _) in enumerate(CHORDS):
        n = seg + int(3.0 * SR)
        e = env(n, 2.2, 3.0, seg)
        for m in notes:
            for side, det in ((-1, -7), (1, 7)):
                v = saw(hz(m) * 2 ** (det / 1200), n, rng.uniform()) + saw(hz(m), n, rng.uniform())
                cut = 650 + 350 * np.sin(np.pi * np.arange(n) / n)
                v = lp(v, 900) * 0.5 + lp(v, 450) * 0.5 * (cut / 1000)
                place(buf, v * e * 0.07, ci * BAR * 3, side * 0.55)
    # bells: a falling motif every two bars, plus sparse chord tones. They go to their own bus,
    # muffled and drowned in reverb so they sit far behind the pads.
    pad_bus = buf
    buf = np.zeros((2, N))
    motif = [(0.0, 3, 0.7), (0.75, 2, 0.65), (1.5, 1, 0.7), (3.0, 0, 0.55)]
    for bar in range(BARS):
        notes = CHORDS[bar // 3][0]
        # one octave above the pads, nothing higher: the top notes were the ones that cut through
        tones = sorted(set(x + 12 for x in notes))
        if bar % 2 == 0:
            for beat, k, vel in motif:
                place(buf, fm_bell(hz(tones[k]), 3.0, vel * 0.22), bar * BAR + beat * BEAT, rng.uniform(-0.6, 0.6))
        else:
            for e8 in range(8):
                if rng.uniform() < 0.18:
                    place(buf, fm_bell(hz(rng.choice(tones)), 2.5, rng.uniform(0.3, 0.6) * 0.2),
                          bar * BAR + e8 * BEAT / 2, rng.uniform(-0.8, 0.8))
    bells = buf
    for ch in range(2):
        bells[ch] = lp(lp(bells[ch], 900, 2), 1400, 2)
    bells = reverb(bells, 5.0, 1.4, 1200) * 0.3
    buf = pad_bus + bells
    # distant wind
    wind = lp(hp(rng.uniform(-1, 1, N), 150), 600) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 13.3))
    buf[0] += wind * 0.03
    buf[1] += np.roll(wind, 4000) * 0.03
    return master(fold(reverb(buf, 4.0, 0.45)), 0.8)


# ---------------------------------------------------------------- tense layer
def kick():
    n = int(0.45 * SR)
    t = tt(n)
    f = 45 + 55 * np.exp(-t / 0.05)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t / 0.18) + hp(rng.uniform(-1, 1, n), 2000) * np.exp(-t / 0.004) * 0.3


def anvil():
    n = int(1.6 * SR)
    t = tt(n)
    x = np.zeros(n)
    for r, a, tau in [(1, 1.0, 0.7), (2.76, 0.6, 0.45), (5.40, 0.4, 0.3), (8.93, 0.25, 0.18)]:
        x += np.sin(2 * np.pi * 300 * r * t) * a * np.exp(-t / (tau * 0.6))
    x = lp(x, 1800)
    return x * np.clip(t / 0.002, 0, 1) + lp(hp(rng.uniform(-1, 1, n), 1500), 4000) * np.exp(-t / 0.008) * 0.3


def tense():
    buf = np.zeros((2, N))
    k = kick()
    an = anvil()
    for bar in range(BARS):
        notes, root = CHORDS[bar // 3]
        b0 = bar * BAR
        # driving eighth-note bass, accents on the beat
        for e8 in range(8):
            n = int(BEAT / 2 * SR)
            tn = tt(n)
            v = lp(saw(hz(root), n) + 0.5 * saw(hz(root) * 1.005, n), 420 if e8 % 2 == 0 else 300)
            v *= np.exp(-tn / 0.16) * (1.0 if e8 % 2 == 0 else 0.6)
            place(buf, v * 0.35, b0 + e8 * BEAT / 2, 0.0)
        for beat in (0, 2):
            place(buf, k * 0.9, b0 + beat * BEAT, 0.0)
        if bar % 4 == 3:
            place(buf, k * 0.6, b0 + 3.5 * BEAT, 0.0)
        if bar % 2 == 1:
            place(buf, an * 0.18, b0 + 3 * BEAT, 0.35)
        # tremolo strings on the fifth and the root, in sixteenths
        n = int(BAR * SR)
        tn = tt(n)
        trem = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * (4 / BEAT) * tn))
        trem = lp(trem, 60)
        for m, pan in ((notes[2] + 12, -0.5), (notes[0] + 24, 0.5)):
            v = lp(saw(hz(m), n) + saw(hz(m) * 1.004, n, 0.3), 1800) * trem
            place(buf, v * 0.05, b0, pan)
    return master(fold(reverb(buf, 2.2, 0.25, 5000)), 0.8)


def save_ogg(name, x):
    os.makedirs(OUT, exist_ok=True)
    data = (np.clip(x.T, -1, 1) * 32767).astype("<i2")
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "3", dst], check=True)
    os.remove(tmp)
    print(f"{name}.ogg  {x.shape[1] / SR:.1f}s  {os.path.getsize(dst) // 1024} KB")


if __name__ == "__main__":
    save_ogg("music_calm", calm())
    save_ogg("music_tense", tense())
