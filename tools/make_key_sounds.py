"""Synthesise the key sounds in Calculator/Resources/KeySounds.

    python3 tools/make_key_sounds.py

Each sound is a short burst of filtered noise (the key hitting the plate)
followed by two quickly damped resonances (the body of the key). Nothing is
sampled from a recording. Standard library only, and the output is repeatable.
"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 48_000
OUT = Path(__file__).resolve().parent.parent / "Calculator/Resources/KeySounds"


def click(seed, pitch, length, body, snap, peak):
    """pitch: main resonance in Hz. body, snap: how much resonance and noise."""
    rng, n, ys = random.Random(seed), int(RATE * length), []
    low = high = 0.0
    for i in range(n):
        t = i / RATE
        noise = rng.uniform(-1, 1)
        low += 0.42 * (noise - low)          # take the hiss off the top
        high += 0.06 * (low - high)          # and the rumble off the bottom
        hit = (low - high) * math.exp(-t / 0.0022)
        ring = math.sin(2 * math.pi * pitch * t) * math.exp(-t / 0.0075)
        ring += 0.45 * math.sin(2 * math.pi * pitch * 2.31 * t + 0.6) * math.exp(-t / 0.0038)
        back = (low - high) * math.exp(-abs(t - 0.017) / 0.0016) * 0.22   # the key coming to rest
        edge = min(1, i / 24, (n - 1 - i) / (n * 0.35))
        ys.append((snap * hit + body * ring + back) * edge)
    k = peak / max(map(abs, ys))
    return [round(max(-1, min(1, y * k)) * 32767) for y in ys]


def save(name, ys):
    with wave.open(str(OUT / f"key-{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(struct.pack(f"<{len(ys)}h", *ys))


OUT.mkdir(parents=True, exist_ok=True)
sounds = {str(i): (100 + i, 1180 + 28 * i, 0.055, 0.5, 1.0, 0.30) for i in range(10)}
sounds |= {
    "dot": (120, 1500, 0.050, 0.5, 1.0, 0.27),
    "operator": (121, 980, 0.060, 0.6, 1.0, 0.31),
    "function": (122, 1320, 0.050, 0.4, 1.0, 0.27),
    "move": (123, 1650, 0.042, 0.35, 1.0, 0.22),
    "shift": (124, 1420, 0.052, 0.45, 1.0, 0.26),
    "delete": (125, 860, 0.060, 0.6, 1.0, 0.30),
    "clear": (126, 700, 0.070, 0.7, 1.0, 0.33),
    "equals": (127, 760, 0.075, 0.8, 1.0, 0.36),
}
for name, spec in sounds.items():
    save(name, click(*spec))
print(len(sounds), "sounds in", OUT.name)
