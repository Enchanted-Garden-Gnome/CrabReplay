"""The trailer's soundtrack, synthesised from scratch (no samples, nothing copyrighted): one continuous piece in
D minor (a pad and a string-like ostinato that never stop, taiko-style drums that build, braams, booms, risers and a
cartoon boing) placed on timeline.py's parts. Writes out/music.wav (44.1 kHz stereo).

    python music.py
"""
import os
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
import timeline as tl

SR = 44100
N = int(tl.TOTAL * SR)
rng = np.random.default_rng(7)
mix = np.zeros((2, N))


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def lp(x, cutoff, order=2):
    return sosfilt(butter(order, min(cutoff, SR / 2 - 100), "low", fs=SR, output="sos"), x)


def hp(x, cutoff, order=2):
    return sosfilt(butter(order, cutoff, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x)


def saw(freq, t):
    return 2 * ((freq * t) % 1.0) - 1


def place(sig, at, gain=1.0, pan=0.0):
    """Adds a mono or stereo signal at `at` seconds."""
    i = int(at * SR)
    if i >= N:
        return
    if sig.ndim == 1:
        l, r = np.sqrt(0.5 * (1 - pan)), np.sqrt(0.5 * (1 + pan))
        sig = np.vstack([sig * l, sig * r]) * np.sqrt(2)
    n = min(sig.shape[1], N - i)
    mix[:, i:i + n] += sig[:, :n] * gain


def adsr(n, a, d, s=0.0, r=0.0):
    e = np.ones(n)
    na = max(1, int(a * SR))
    e[:na] = np.linspace(0, 1, na)
    rest = n - na
    e[na:] = s + (1 - s) * np.exp(-np.arange(rest) / max(1, d * SR))
    if r > 0:
        nr = min(n, int(r * SR))
        e[-nr:] *= np.linspace(1, 0, nr)
    return e


def note(name):
    names = {"C": 0, "C#": 1, "D": 2, "Eb": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "Ab": 8, "A": 9, "Bb": 10, "B": 11}
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((names[pitch] + 12 * (octave + 1) - 69) / 12)


# ---------------------------------------------------------------- instruments

def drone(dur, root=note("D1")):
    t = t_(dur)
    lfo = 0.6 + 0.4 * np.sin(2 * np.pi * 0.15 * t)
    x = (np.sin(2 * np.pi * root * t) + 0.6 * np.sin(2 * np.pi * root * 2 * t) + 0.3 * lp(saw(root * 1.5, t), 300)) * lfo
    wind = lp(rng.standard_normal(len(t)), 500) * 0.25
    x = x + wind
    x *= np.minimum(1, np.minimum(t / 1.5, (dur - t) / 1.0))
    return x


def braam(dur=4.0, root=note("D1")):
    t = t_(dur)
    x = np.zeros_like(t)
    for f, g in [(root, 1.0), (root * 2, 0.8), (root * 3, 0.5), (root * 4.0, 0.3)]:
        for det in (-0.6, 0.0, 0.7):
            x += g * saw(f + det, t)
    x = np.tanh(x * 0.9)
    # the brass "opening" then closing
    cut = 200 + 2200 * np.exp(-t / 0.9)
    out = np.zeros_like(x)
    seg = int(0.05 * SR)
    for i in range(0, len(x), seg):
        out[i:i + seg] = lp(x[max(0, i - seg):i + seg], cut[i])[-len(x[i:i + seg]):]
    return out * adsr(len(t), 0.03, 1.6, 0.25, 1.2)


def boom(dur=2.5):
    t = t_(dur)
    f = 35 + 120 * np.exp(-t / 0.12)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t / 0.9)
    click = lp(rng.standard_normal(len(t)), 3000) * np.exp(-t / 0.03) * 0.6
    return np.tanh((body + click) * 1.5)


def taiko(vel=1.0):
    t = t_(0.9)
    f = 55 + 60 * np.exp(-t / 0.04)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.28)
    skin = bp(rng.standard_normal(len(t)), 150, 1500) * np.exp(-t / 0.04) * 0.5
    return np.tanh((body + skin) * 1.3) * vel


def snare(vel=1.0):
    t = t_(0.35)
    noise = bp(rng.standard_normal(len(t)), 1200, 8000) * np.exp(-t / 0.09)
    tone = np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.05)
    return (noise * 0.8 + tone * 0.5) * vel


def crash(dur=3.0):
    t = t_(dur)
    return hp(rng.standard_normal(len(t)), 4000) * np.exp(-t / 0.9) * 0.5


def pluck(freq, dur=0.22):
    t = t_(dur)
    x = saw(freq, t) + 0.5 * saw(freq * 1.005, t)
    x = lp(x, 2200)
    return x * adsr(len(t), 0.004, 0.09, 0.0, 0.03)


def pad(freqs, dur):
    t = t_(dur)
    x = np.zeros_like(t)
    for f in freqs:
        for det in (-0.25, 0.3):
            x += saw(f + det, t)
    x = lp(x / len(freqs), 900)
    return x * np.minimum(1, np.minimum(t / 0.6, (dur - t) / 0.4))


def riser(dur):
    t = t_(dur)
    noise = rng.standard_normal(len(t))
    out = np.zeros_like(t)
    seg = int(0.05 * SR)
    for i in range(0, len(t), seg):
        k = i / len(t)
        lo = 300 + 5000 * k ** 2
        out[i:i + seg] = bp(noise[max(0, i - seg):i + seg], lo, lo * 1.8)[-len(noise[i:i + seg]):]
    glide = np.sin(2 * np.pi * np.cumsum(150 + 900 * (t / dur) ** 2) / SR) * 0.4
    return (out * 0.8 + glide) * (t / dur) ** 2


def whoosh(dur=0.6):
    t = t_(dur)
    noise = rng.standard_normal(len(t))
    x = bp(noise, 400, 3000)
    return x * np.sin(np.pi * t / dur) ** 2 * 0.6


def heartbeat():
    t = t_(0.5)
    f = 45 + 25 * np.exp(-t / 0.05)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.12)


def boing(dur=0.9):
    t = t_(dur)
    f = 260 + 180 * np.exp(-t / 0.25) * (1 + 0.35 * np.sin(2 * np.pi * 14 * t))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * adsr(len(t), 0.005, 0.35, 0.0, 0.2) * 0.8


# ---------------------------------------------------------------- the score

def beats(start, end, step):
    x = start
    while x < end - 1e-6:
        yield x
        x += step


B = tl.BEAT
OSTINATO = ["D3", "D3", "F3", "D3", "A3", "D3", "F3", "E3", "D3", "D3", "F3", "D3", "Bb3", "A3", "F3", "E3"]
CHORDS = [["D2", "A2", "D3", "F3"], ["Bb1", "F2", "Bb2", "D3"], ["F2", "C3", "F3", "A3"], ["C2", "G2", "C3", "E3"]]


def ostinato(start, end, gain):
    for i, at in enumerate(beats(start, end, B / 4)):
        place(pluck(note(OSTINATO[i % len(OSTINATO)])), at, gain, pan=0.25 if i % 2 else -0.25)


def chords(start, end, gain):
    i = 0
    for at in beats(start, end, B * 4):
        dur = min(B * 4, end - at)
        place(pad([note(n) for n in CHORDS[i % 4]], dur + 0.3), at, gain)
        i += 1


# One continuous piece: the pad and the ostinato never stop; hits mark the parts.
def hit(at, big=False):
    place(boom(2.5 if big else 1.6), at, 0.8 if big else 0.45)
    place(braam(3.5 if big else 1.6), at, 0.8 if big else 0.3)
    if big:
        place(crash(3.0), at, 0.4)


def drums(start, end, every, gain, snares=True):
    for i, at in enumerate(beats(start, end, every)):
        place(taiko(0.95 if i % 2 == 0 else 0.75), at, gain)
        if snares and i % 2 == 1:
            place(snare(0.8), at, gain * 0.55)


T1 = tl.TOTAL
place(drone(T1, note("D1")), 0, 0.3)
chords(0, tl.LOGO, 0.18)
chords(tl.LOGO, tl.END, 0.2)
chords(tl.END, T1 - 2, 0.2)
# the live fight: drums at once, then everything stops for half a second and is pulled back into the title
ostinato(0, tl.LOGO - 0.5, 0.24)
drums(0, tl.LOGO - 0.5, B, 0.75)
place(riser(1.5)[::-1], tl.LOGO - 1.5, 0.22)
place(whoosh(0.5), tl.LOGO - 0.5, 0.4)
hit(tl.LOGO, big=True)
ostinato(tl.LOGO, tl.SLOW, 0.2)
drums(tl.LOGO + 1, tl.FEATURES, B * 2, 0.5, snares=False)
drums(tl.FEATURES, tl.SLOW - 0.5, B, 0.7)
for a, _, _, _ in tl.SECTIONS:
    place(whoosh(0.5), a - 0.4, 0.35)
    hit(a, big=a == tl.SLOW)
# slow motion: heartbeats instead of drums, and it builds again
for at in beats(tl.SLOW + 1, tl.JUMP - 0.5, B * 2):
    place(heartbeat(), at, 0.6)
ostinato(tl.SLOW + 2, tl.JUMP - 0.5, 0.1)
ostinato(tl.JUMP - 0.5, tl.END, 0.26)
drums(tl.JUMP - 0.5, tl.END - 1, B, 0.75)
drums(tl.END - 1, tl.END, B / 2, 0.75)
place(riser(2.0), tl.END - 2.0, 0.35)
hit(tl.END, big=True)
ostinato(tl.END, T1 - 2.5, 0.16)
drums(tl.END + 1, T1 - 2.5, B * 2, 0.5, snares=False)
place(boom(), T1 - 2.5, 0.5)
place(pad([note(n) for n in ("D2", "A2", "D3", "F3", "A3")], 2.5), T1 - 2.5, 0.3)

# ---------------------------------------------------------------- reverb, level, write
ir_t = t_(1.6)
ir = rng.standard_normal((2, len(ir_t))) * np.exp(-ir_t / 0.45)
ir[:, :int(0.01 * SR)] = 0
wet = np.vstack([fftconvolve(mix[0], ir[0])[:N], fftconvolve(mix[1], ir[1])[:N]])
wet = wet / (np.abs(wet).max() + 1e-9) * np.abs(mix).max()
out = mix + 0.18 * wet
out = np.tanh(out / (np.abs(out).max() + 1e-9) * 1.6) * 0.89
# fade the very end
fade = int(0.4 * SR)
out[:, -fade:] *= np.linspace(1, 0, fade)
os.makedirs(os.path.join(os.path.dirname(__file__), "out"), exist_ok=True)
import wave
pcm = (np.clip(out.T, -1, 1) * 32767).astype("<i2")
with wave.open(os.path.join(os.path.dirname(__file__), "out", "music.wav"), "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print("wrote out/music.wav", out.shape[1] / SR, "s")
