"""Builds the placeholder sounds in assets/. Standard library only. All of them are to be replaced by recordings.

python tools/build_sounds.py [name ...]
"""
import math, random, struct, sys, wave
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent / "assets"
RATE = 22050
TAU = math.tau


def times(seconds):
    return [i / RATE for i in range(int(RATE * seconds))]


def shape(samples, attack=0.008, release=0.05):
    """Fade both ends, so nothing clicks."""
    n, a, r = len(samples), int(RATE * attack), int(RATE * release)
    return [s * min(1, i / max(a, 1)) * min(1, (n - 1 - i) / max(r, 1)) for i, s in enumerate(samples)]


def noise(seconds, cut, seed=1):
    """Hiss with the highs taken off: the smaller the cut, the darker."""
    rng, low, out = random.Random(seed), 0.0, []
    for _ in times(seconds):
        low += (rng.uniform(-1, 1) - low) * cut
        out.append(low)
    return out


def ring(samples, freq, wide):
    """One resonance of a throat or a wooden box."""
    r = math.exp(-math.pi * wide / RATE)
    a, b, gain, y1, y2, out = 2 * r * math.cos(TAU * freq / RATE), -r * r, 1 - r, 0.0, 0.0, []
    for s in samples:
        y1, y2 = gain * s + a * y1 + b * y2, y1
        out.append(y1)
    return out


def voice(seconds, pitch, throat, breath=0.05):
    """A buzzing throat: pitch(t) in Hz through a few resonances (freq, width, loudness)."""
    phase, buzz, hiss = 0.0, [], noise(seconds, 0.6)
    for t, h in zip(times(seconds), hiss):
        phase += pitch(t) / RATE
        buzz.append(2 * (phase % 1) - 1 + h * breath * 6)
    return mix(*[scaled(ring(buzz, f, w), g) for f, w, g in throat])


def pluck(freq, seconds, seed=3):
    """A plucked string: a burst of noise running round a loop."""
    rng, n = random.Random(seed), int(RATE / freq)
    loop, out = [rng.uniform(-1, 1) for _ in range(n)], []
    for i in range(int(RATE * seconds)):
        loop[i % n] = 0.498 * (loop[i % n] + loop[(i + 1) % n])
        out.append(loop[i % n])
    return out


def scaled(samples, by):
    return [s * by for s in samples]


def late(samples, by):
    return [0.0] * int(RATE * by) + samples


def mix(*tracks):
    return [sum(t[i] for t in tracks if i < len(t)) for i in range(max(map(len, tracks)))]


def tune(notes, gap, last):
    """Notes in semitones above D3, one after the other on a plucked string."""
    return mix(*[late(pluck(146.83 * 2 ** (n / 12), last if i == len(notes) - 1 else gap * 3), i * gap) for i, n in enumerate(notes)])


def seat():
    return mix([math.exp(-t * 28) * math.sin(TAU * (170 - 500 * t) * t) for t in times(0.16)],
               [s * math.exp(-t * 40) for t, s in zip(times(0.16), noise(0.16, 0.12))])


def coin():
    def note(freq, decay):
        return [math.exp(-t * decay) * (math.sin(TAU * freq * t) + 0.4 * math.sin(TAU * freq * 2.01 * t)) for t in times(0.29)]
    return mix(note(880, 12), late(note(1318, 10), 0.06))


def munch():
    return [s * max(0, math.sin(TAU * 10 * t)) * math.exp(-t * 5) for t, s in zip(times(0.3), noise(0.3, 0.5))]


def sail():
    return [s * math.sin(math.pi * t / 0.5) for t, s in zip(times(0.5), noise(0.5, 0.12))]


def splash():
    return [(a * 0.7 + b * 1.5) * math.exp(-t * 4) for t, a, b in zip(times(1.0), noise(1.0, 0.5), noise(1.0, 0.12, 2))]


def goat():
    bleat = voice(0.55, lambda t: 310 * (1 - 0.15 * t) * (1 + 0.05 * math.sin(TAU * 9 * t)), [(720, 130, 1), (1750, 200, 0.7), (2700, 300, 0.4)])
    return [s * (0.45 + 0.55 * abs(math.cos(math.pi * 9 * t))) for t, s in zip(times(0.55), bleat)]


def hen():
    def cluck(seconds, high, low):
        return shape(voice(seconds, lambda t: high + (low - high) * t / seconds, [(1100, 250, 1), (2400, 400, 0.6)], 0.1), 0.004, 0.03)
    return mix(cluck(0.07, 620, 380), late(cluck(0.07, 600, 380), 0.13), late(cluck(0.17, 480, 760), 0.27))


def wolf():
    howl = lambda t: 240 + 190 * math.sin(math.pi * min(t / 0.5, 1) / 2) - 60 * max(0, t - 0.55)
    return [s * math.sin(math.pi * min(t / 0.8, 1)) ** 0.6 for t, s in zip(times(0.8), voice(0.8, howl, [(430, 90, 1), (900, 160, 0.3)], 0.03))]


def buffalo():
    moo = lambda t: 105 + 38 * math.sin(math.pi * t / 0.7)
    return voice(0.7, moo, [(280, 80, 1), (620, 120, 0.7), (1500, 250, 0.15)], 0.06)


def roll():
    return [s * (0.35 + 0.65 * abs(math.sin(TAU * 7 * t))) for t, s in zip(times(0.32), ring(noise(0.32, 0.3), 180, 120))]


def town():
    return tune([0, 4, 5, 7], 0.11, 0.8)


def win():
    return tune([0, 1, 4, 5, 7, 8, 7, 12], 0.15, 1.4)


def tap():
    return [math.exp(-t * 160) * math.sin(TAU * 900 * t) for t in times(0.04)]


def refuse():
    knock = [math.exp(-t * 45) * math.sin(TAU * 130 * t) for t in times(0.09)]
    return mix(knock, late(knock, 0.1))


def wind():
    """One gust. A low rush with a whistle that slides up and down in it."""
    rush, air = noise(2.6, 0.05, 5), noise(2.6, 0.35, 6)
    whistle, phase = [], 0.0
    for t, h in zip(times(2.6), air):
        phase += (420 + 160 * math.sin(math.pi * t / 2.6) + 30 * math.sin(TAU * 1.7 * t)) / RATE
        whistle.append(math.sin(TAU * phase) * abs(h) * 0.5)
    return [(r * 2.2 + a * 0.25 + w) * math.sin(math.pi * t / 2.6) ** 1.5 for t, r, a, w in zip(times(2.6), rush, air, whistle)]


SOUNDS = [seat, coin, munch, sail, splash, goat, hen, wolf, buffalo, roll, town, win, tap, refuse, wind]

if __name__ == "__main__":
    for make in SOUNDS:
        if len(sys.argv) > 1 and make.__name__ not in sys.argv[1:]:
            continue
        samples = shape(make())
        loudest = max(map(abs, samples))
        data = b"".join(struct.pack("<h", int(s / loudest * 20000)) for s in samples)
        with wave.open(str(ASSETS / f"{make.__name__}.wav"), "wb") as f:
            f.setnchannels(1), f.setsampwidth(2), f.setframerate(RATE), f.writeframes(data)
        loud = math.sqrt(sum(s * s for s in samples) / len(samples)) / loudest
        print(f"{make.__name__:8} {len(samples) / RATE:.2f}s  rms/peak {loud:.2f}")
