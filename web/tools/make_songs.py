"""Makes the demo songs for the web preview (original music, no copyright).

Run from the repo root: python3 web/tools/make_songs.py   (needs numpy and ffmpeg)
"""
import os
import subprocess
import sys

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "songs")


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def lowpass(x, cut):
    """Gentle FFT low-pass."""
    f = np.fft.rfft(x, axis=0)
    freqs = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / np.sqrt(1 + (freqs / cut) ** 4)
    return np.fft.irfft(f * (g[:, None] if x.ndim == 2 else g), len(x), axis=0)


def highpass(x, cut):
    return x - lowpass(x, cut)


def env(n, a, d, s, r):
    """ADSR over n samples; the release happens inside n."""
    a, d, r = (max(1, int(v * SR)) for v in (a, d, r))
    e = np.full(n, s, dtype=float)
    k = min(a, n)
    e[:k] = np.linspace(0, 1, a)[:k]
    if n > a:
        k = min(d, n - a)
        e[a:a + k] = np.linspace(1, s, d)[:k]
    k = min(r, n)
    e[-k:] *= np.linspace(1, 0, k)
    return e


def harm(freq, n, partials, detune=0.0):
    """Band-limited tone from (number, level) partials."""
    t = np.arange(n) / SR
    y = np.zeros(n)
    for k, lvl in partials:
        f = freq * k * (1 + detune)
        if f < SR * 0.42:
            y += lvl * np.sin(2 * np.pi * f * t + k * 1.3)
    return y


SAW = [(k, 1 / k) for k in range(1, 15)]
SOFT = [(1, 1), (2, 0.35), (3, 0.12), (4, 0.05)]
SQUARE = [(k, 1 / k) for k in range(1, 14, 2)]


def pluck(freq, n, bright=0.5, seed=0):
    """Plucked string: every partial fades at its own speed."""
    t = np.arange(n) / SR
    rng = np.random.default_rng(seed)
    y = np.zeros(n)
    for k in range(1, 16):
        f = freq * k * np.sqrt(1 + 0.00012 * k * k)
        if f > SR * 0.42:
            break
        y += (bright ** (k - 1) + 0.05 / k) * np.sin(2 * np.pi * f * t + rng.random() * 6.28) * np.exp(-t * (1.6 + k * 0.9))
    y[:90] *= np.linspace(0, 1, 90)
    k = min(n, 900)
    y[-k:] *= np.linspace(1, 0, k)
    return y


def epiano(freq, n):
    t = np.arange(n) / SR
    mod = np.sin(2 * np.pi * freq * 2 * t) * np.exp(-t * 5) * 1.1
    bell = np.sin(2 * np.pi * freq * 7 * t) * np.exp(-t * 16) * 0.06
    y = (np.sin(2 * np.pi * freq * t + mod) + bell) * np.exp(-t * 1.1)
    return y * (1 + 0.12 * np.sin(2 * np.pi * 4.2 * t)) * env(n, 0.004, 0.1, 1, 0.12)


def kick(hard=1.0):
    n = int(SR * 0.42)
    t = np.arange(n) / SR
    phase = 2 * np.pi * np.cumsum(46 + 130 * np.exp(-t * 34)) / SR
    return np.tanh(np.sin(phase) * np.exp(-t * 8) * 1.7 * hard)


def snare(rng, soft=False):
    n = int(SR * 0.26)
    t = np.arange(n) / SR
    noise = highpass(rng.standard_normal(n), 1300 if not soft else 700)
    y = noise * np.exp(-t * (20 if not soft else 26)) * 0.5 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 26) * 0.5
    return lowpass(y, 9000 if not soft else 4200)


def clap(rng):
    n = int(SR * 0.25)
    t = np.arange(n) / SR
    noise = highpass(rng.standard_normal(n), 900)
    e = np.exp(-t * 22) * 0.7
    for d in (0.0, 0.011, 0.023):
        k = int(d * SR)
        e[k:] += np.exp(-(t[: n - k]) * 170)
    return lowpass(noise * e * 0.35, 8000)


def hat(rng, length=0.05):
    n = int(SR * (length * 4))
    t = np.arange(n) / SR
    return highpass(rng.standard_normal(n), 7500) * np.exp(-t / length) * 0.35


def bass808(freq, n):
    t = np.arange(n) / SR
    glide = freq * (1 + 0.9 * np.exp(-t * 38))
    return np.tanh(np.sin(2 * np.pi * np.cumsum(glide) / SR) * 1.9) * env(n, 0.003, 0.3, 0.85, 0.09)


class Mix:
    def __init__(self, seconds):
        self.n = int(seconds * SR)
        self.dry = np.zeros((self.n, 2))
        self.wet = np.zeros((self.n, 2))
        self.duck = np.ones(self.n)

    def add(self, at, y, gain=1.0, pan=0.0, send=0.0):
        i = int(at * SR)
        if i >= self.n or i < 0:
            return
        y = y[: self.n - i] * gain
        st = np.stack([y * np.cos((pan + 1) * np.pi / 4), y * np.sin((pan + 1) * np.pi / 4)], axis=1) * 1.2
        self.dry[i:i + len(y)] += st
        if send:
            self.wet[i:i + len(y)] += st * send

    def sidechain(self, at, depth=0.6):
        i = int(at * SR)
        m = min(int(0.28 * SR), self.n - i)
        if m > 0:
            self.duck[i:i + m] = np.minimum(self.duck[i:i + m], 1 - depth * (1 - np.linspace(0, 1, m) ** 1.4))


def reverb(x, seconds, rng, tone=5000):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = lowpass(rng.standard_normal((n, 2)), tone) * np.exp(-t * 6.2 / seconds)[:, None]
    ir[: int(0.012 * SR)] = 0
    ir /= np.sqrt((ir ** 2).sum(axis=0))
    size = 1 << int(np.ceil(np.log2(len(x) + n)))
    return np.fft.irfft(np.fft.rfft(x, size, axis=0) * np.fft.rfft(ir, size, axis=0), size, axis=0)[: len(x)]


def chord_notes(root, kind):
    shape = {"m": (0, 3, 7), "M": (0, 4, 7), "m7": (0, 3, 7, 10), "M7": (0, 4, 7, 11), "m9": (0, 3, 7, 10, 14),
             "M9": (0, 4, 7, 11, 14), "7": (0, 4, 7, 10), "s2": (0, 2, 7)}[kind]
    return [root + s for s in shape]


def song(name, bpm, bars, chords, drums, bass, keys, lead, seed, wet=2.2, tone=5000, crackle=0.0, swing=0.0):
    """chords: [(midi root, kind)] one per bar. lead: {bar in loop: [(step, midi, steps)]} in 16ths."""
    rng = np.random.default_rng(seed)
    beat = 60 / bpm
    step = beat / 4
    m = Mix(bars * 4 * beat + 3.0)
    tonal = Mix(bars * 4 * beat + 3.0)      # everything that ducks under the kick
    k, s, c, h, oh = kick(), snare(rng), clap(rng), hat(rng), hat(rng, 0.16)
    soft = snare(rng, True)
    intro, outro = 4, 4

    for bar in range(bars):
        t0 = bar * 4 * beat
        root, kind = chords[bar % len(chords)]
        notes = chord_notes(root, kind)
        full = intro <= bar < bars - outro
        middle = bars // 2 <= bar < bars // 2 + 4      # breakdown: drums out
        at = lambda st: t0 + st * step + (swing * step if st % 2 else 0)

        # --- drums
        if (full and not middle) or (bar == intro - 1 and drums != "none"):
            if drums == "house":
                for b in range(4):
                    m.add(t0 + b * beat, k, 0.8)
                    tonal.sidechain(t0 + b * beat, 0.65)
                    m.add(t0 + (b + 0.5) * beat, oh, 0.34, 0.15)
                for b in (1, 3):
                    m.add(t0 + b * beat, c, 0.55, 0, 0.12)
                for st in range(16):
                    m.add(at(st), h, 0.16 + 0.1 * (st % 4 == 2), -0.2)
            elif drums == "trap":
                for st in ((0, 6, 10) if bar % 2 == 0 else (0, 3, 10, 13)):
                    m.add(at(st), k, 0.82)
                    tonal.sidechain(at(st), 0.35)
                m.add(at(8), s, 0.6, 0, 0.12)
                m.add(at(8), c, 0.42)
                for st in range(0, 16, 2):
                    m.add(at(st), h, 0.36, 0.2)
                if bar % 2:
                    for r in range(6):
                        m.add(at(12) + r * step * 2 / 3, h, 0.18 + r * 0.03, -0.3)
            elif drums == "retro":
                for b in (0, 2):
                    m.add(t0 + b * beat, k, 0.82)
                    tonal.sidechain(t0 + b * beat, 0.45)
                if bar % 2:
                    m.add(at(10), k, 0.6)
                for b in (1, 3):
                    m.add(t0 + b * beat, s, 0.62, 0, 0.5)
                for st in range(0, 16, 2):
                    m.add(at(st), h, 0.24, 0.25)
            elif drums == "lofi":
                for st in (0, 7, 10):
                    m.add(at(st), lowpass(k, 2500), 0.62)
                    tonal.sidechain(at(st), 0.25)
                for st in (4, 12):
                    m.add(at(st), soft, 0.62, 0.05, 0.12)
                for st in range(0, 16, 2):
                    m.add(at(st), lowpass(h, 9000), 0.2 + 0.08 * rng.random(), 0.2)

        # --- bass
        low = root - 24 if root >= 57 else root - 12
        if full or bar >= bars - outro:
            if bass == "808":
                for st, ln in ((0, 6), (6, 4), (10, 6)):
                    tonal.add(at(st), bass808(hz(low + (0 if st != 10 else (7 if bar % 4 == 3 else 0))), int(ln * step * SR)), 0.5)
            elif bass == "off":
                for b in range(4):
                    n = int(0.45 * beat * SR)
                    tonal.add(t0 + (b + 0.5) * beat, lowpass(harm(hz(low), n, SAW) * env(n, 0.004, 0.12, 0.6, 0.04), 700), 0.55)
            elif bass == "eighths":
                for st in range(0, 16, 2):
                    n = int(1.7 * step * SR)
                    tonal.add(at(st), lowpass(harm(hz(low), n, SAW) * env(n, 0.004, 0.1, 0.55, 0.03), 620), 0.46)
            elif bass == "round":
                for st, ln, iv in ((0, 6, 0), (7, 3, 0), (10, 5, 7)):
                    n = int(ln * step * SR)
                    tonal.add(at(st), harm(hz(low + iv), n, SOFT) * env(n, 0.012, 0.2, 0.7, 0.08), 0.42)

        # --- chords
        if keys == "pad" or keys == "pad+arp":
            n = int(4 * beat * SR * 1.06)
            for i, note in enumerate(notes):
                y = sum(harm(hz(note), n, SAW, d) for d in (-0.0035, 0.0, 0.004))
                y = lowpass(y * env(n, 0.35, 0.3, 0.8, 0.5), 900 + 1500 * min(1, bar / (intro + 4)))
                tonal.add(t0, y, 0.05, (i / max(1, len(notes) - 1) - 0.5) * 1.2, 0.5)
        if keys == "pad+arp" and bar >= 2:
            seq = notes + [notes[0] + 12, notes[-1], notes[1]]
            for st in range(16):
                n = int(step * SR * 1.6)
                y = lowpass(harm(hz(seq[st % len(seq)] + 12), n, SQUARE) * env(n, 0.003, 0.09, 0.15, 0.03), 2600)
                tonal.add(at(st), y, 0.075, 0.5 * (-1) ** st, 0.55)
        if keys == "ep":
            for st, ln in ((0, 7), (7, 9)) if bar % 2 == 0 else ((0, 10), (10, 6)):
                for i, note in enumerate(notes):
                    n = int(ln * step * SR * 1.05)
                    tonal.add(at(st) + i * 0.012, epiano(hz(note), n), 0.12, (i - 1.5) * 0.25, 0.4)
        if keys == "guitar":
            order = [notes[0] - 12, notes[0], notes[1], notes[2], notes[1] + 12, notes[2], notes[1], notes[2]]
            for i in range(8):
                n = int(step * SR * 7)
                tonal.add(at(i * 2), pluck(hz(order[i]), n, 0.52, i + bar), 0.21, 0.3 * (-1) ** i, 0.45)
        if keys == "stab":
            for st in (2, 6, 10, 14) if full else (0, 8):
                n = int(step * SR * 1.8)
                for i, note in enumerate(notes):
                    tonal.add(at(st), lowpass(harm(hz(note), n, SAW) * env(n, 0.004, 0.1, 0.4, 0.05), 2200), 0.085, (i - 1) * 0.5, 0.35)

        # --- melody
        voice, loop = lead
        play = bar >= intro + (0 if voice != "synth" else 4) and bar < bars - 2
        for st, note, ln in loop.get(bar % 8, []) if play else []:
            n = int(ln * step * SR)
            if voice == "synth":
                t = np.arange(n) / SR
                vib = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * t) * np.minimum(1, t / 0.25)
                ph = 2 * np.pi * np.cumsum(hz(note) * vib) / SR
                y = sum(np.sin(ph * q) / q for q in range(1, 9)) * env(n, 0.012, 0.2, 0.7, 0.09)
                tonal.add(at(st), lowpass(y, 3200), 0.17, 0.05, 0.6)
            elif voice == "saz":
                for r in range(0, max(1, ln // 2)):
                    k2 = int(step * SR * (3 if ln <= 2 else 4))
                    tonal.add(at(st) + r * 2 * step, pluck(hz(note), k2, 0.76, st + r), 0.27, -0.1, 0.4)
                    tonal.add(at(st) + r * 2 * step + 0.006, pluck(hz(note - 12), k2, 0.7, st + r + 9), 0.12, 0.2, 0.3)
            elif voice == "bell":
                n = int(n + 1.2 * SR)
                t = np.arange(n) / SR
                f = hz(note)
                y = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t * 5)) * np.exp(-t * 2.4) * env(n, 0.003, 0.05, 1, 0.2)
                tonal.add(at(st), y, 0.19, 0.2, 0.8)
            elif voice == "ep":
                tonal.add(at(st), epiano(hz(note), int(n * 1.4)), 0.23, 0.1, 0.55)

    duck = tonal.duck[:, None]
    dry = m.dry + tonal.dry * duck
    out = dry + reverb(m.wet + tonal.wet * duck, wet, rng, tone) * 0.9
    if crackle:
        noise = np.zeros(m.n)
        idx = rng.integers(0, m.n, int(m.n / SR * 14))
        noise[idx] = rng.standard_normal(len(idx))
        out += (lowpass(noise, 6000) * crackle * 2.2 + lowpass(rng.standard_normal(m.n), 2500) * crackle * 0.018)[:, None]
        out = lowpass(out, 7800)
    out = highpass(out, 28)
    out /= np.sqrt((out ** 2).mean()) / 0.17
    out = np.tanh(out * 1.05)
    out *= 0.93 / np.abs(out).max()
    fade = int(2.6 * SR)
    out[-fade:] *= (np.linspace(1, 0, fade) ** 1.3)[:, None]
    pcm = (out * 32767).astype("<i2").tobytes()
    path = os.path.join(OUT, name + ".mp3")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                    "-map_metadata", "-1", "-codec:a", "libmp3lame", "-b:a", "112k", path], input=pcm, check=True)
    print(f"{name}: {m.n / SR:.1f} s, {os.path.getsize(path) // 1024} KB")


def every2(a, b):
    """Two 2-bar phrases → 8 bars."""
    out = {}
    for i, ph in enumerate((a, b, a, b)):
        for bar, notes in ph.items():
            out[i * 2 + bar] = notes
    return out


SONGS = {
    "extra-scharf": lambda n: song(n, 142, 36, [(50, "m"), (50, "m"), (51, "M"), (48, "m")], "trap", "808", "guitar",
        ("saz", every2({0: [(0, 74, 2), (3, 75, 2), (6, 74, 2), (8, 72, 2), (11, 70, 2), (14, 72, 2)], 1: [(0, 74, 6), (8, 69, 2), (11, 70, 2)]},
                       {0: [(0, 75, 2), (3, 77, 2), (6, 75, 2), (8, 74, 2), (11, 72, 2), (14, 70, 2)], 1: [(0, 72, 2), (3, 70, 2), (6, 69, 4), (12, 67, 2)]})), 1, 1.6),
    "mit-alles": lambda n: song(n, 124, 32, [(57, "m7"), (53, "M7"), (60, "M7"), (55, "7")], "house", "off", "stab",
        ("saz", every2({0: [(0, 76, 2), (3, 79, 2), (6, 81, 4), (12, 79, 2)], 1: [(0, 76, 2), (3, 74, 2), (6, 72, 6)]},
                       {0: [(0, 79, 2), (3, 76, 2), (6, 79, 4), (12, 81, 2)], 1: [(0, 83, 2), (3, 81, 2), (6, 79, 6)]})), 2, 1.8),
    "neon-drive": lambda n: song(n, 104, 28, [(57, "m"), (53, "M"), (60, "M"), (55, "M")], "retro", "eighths", "pad+arp",
        ("synth", every2({0: [(0, 76, 6), (6, 74, 2), (8, 72, 8)], 1: [(0, 69, 6), (6, 72, 2), (8, 74, 8)]},
                         {0: [(0, 79, 6), (6, 76, 2), (8, 74, 8)], 1: [(0, 71, 6), (6, 74, 2), (8, 76, 8)]})), 3, 2.6),
    "last-exit": lambda n: song(n, 88, 24, [(52, "m"), (60, "M"), (55, "M"), (50, "M")], "retro", "eighths", "pad+arp",
        ("bell", every2({0: [(0, 71, 4), (4, 74, 4), (8, 79, 8)], 1: [(0, 76, 6), (8, 74, 8)]},
                        {0: [(0, 71, 4), (4, 74, 4), (8, 83, 8)], 1: [(0, 81, 6), (8, 78, 8)]})), 4, 3.0),
    "3am-window": lambda n: song(n, 78, 20, [(57, "m9"), (50, "m9"), (55, "7"), (48, "M9")], "lofi", "round", "ep",
        ("bell", every2({0: [(2, 76, 2), (4, 79, 4), (10, 76, 4)], 1: [(4, 74, 4), (10, 72, 6)]},
                        {0: [(2, 74, 2), (4, 77, 4), (10, 74, 4)], 1: [(4, 71, 4), (10, 72, 6)]})), 5, 1.8, 3800, 0.5, 0.22),
    "slow-rain": lambda n: song(n, 70, 18, [(53, "M9"), (52, "m7"), (50, "m9"), (48, "M9")], "lofi", "round", "ep",
        ("ep", every2({0: [(4, 72, 4), (8, 76, 6)], 1: [(4, 79, 4), (10, 76, 6)]},
                      {0: [(4, 77, 4), (8, 76, 6)], 1: [(4, 74, 4), (10, 72, 6)]})), 6, 2.6, 3400, 0.7, 0.2),
    "onion-tears": lambda n: song(n, 84, 22, [(52, "m"), (48, "M"), (55, "M"), (50, "M")], "trap", "808", "guitar",
        ("bell", every2({0: [(0, 71, 4), (6, 74, 2), (8, 76, 6)], 1: [(0, 74, 4), (6, 71, 8)]},
                        {0: [(0, 79, 4), (6, 78, 2), (8, 74, 6)], 1: [(0, 76, 4), (6, 71, 8)]})), 7, 2.6),
    "one-more-slice": lambda n: song(n, 112, 30, [(55, "M"), (52, "m"), (60, "M"), (50, "M")], "house", "off", "guitar",
        ("bell", every2({0: [(0, 74, 2), (4, 79, 2), (6, 78, 2), (10, 74, 4)], 1: [(0, 71, 4), (6, 74, 6)]},
                        {0: [(0, 76, 2), (4, 79, 2), (6, 81, 2), (10, 79, 4)], 1: [(0, 78, 4), (6, 74, 6)]})), 8, 1.9),
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for key in sys.argv[1:] or SONGS:
        SONGS[key](key)
