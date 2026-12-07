from __future__ import annotations

import math
import random
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "audio"
RATE = 22050
random.seed(7419)


def save(name: str, duration: float, sample) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    frames = bytearray()
    for i in range(int(duration * RATE)):
        t = i / RATE
        value = max(-0.98, min(0.98, sample(t, i)))
        frames.extend(int(value * 32767).to_bytes(2, "little", signed=True))
    with wave.open(str(OUT / f"{name}.wav"), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(frames)


def noise() -> float:
    return random.uniform(-1, 1)


save("pistol", 0.32, lambda t, i: (noise() * 0.8 + math.sin(t * 900) * 0.2) * math.exp(-t * 18))
save("shotgun", 0.65, lambda t, i: (noise() * 0.9 + math.sin(t * 420) * 0.25) * math.exp(-t * 9))
save("rifle", 0.55, lambda t, i: (noise() * 0.72 + math.sin(t * 1250) * 0.2) * math.exp(-t * 12))
save("melee", 0.24, lambda t, i: noise() * 0.45 * math.sin(math.pi * t / 0.24) ** 2)
save("hit", 0.25, lambda t, i: (noise() * 0.4 + math.sin(t * 160 * math.tau) * 0.5) * math.exp(-t * 16))
save("pickup", 0.35, lambda t, i: math.sin((520 + t * 900) * t * math.tau) * 0.22 * math.sin(math.pi * t / 0.35))
save("heal", 0.65, lambda t, i: (math.sin(t * 440 * math.tau) + math.sin(t * 660 * math.tau)) * 0.13 * math.sin(math.pi * t / 0.65))
save("click", 0.08, lambda t, i: math.sin(t * 900 * math.tau) * 0.2 * math.exp(-t * 35))
save("death", 1.2, lambda t, i: (math.sin((180 - t * 80) * t * math.tau) * 0.35 + noise() * 0.08) * math.exp(-t * 2.8))
save("thunder", 3.5, lambda t, i: (noise() * 0.55 + math.sin(t * 52 * math.tau) * 0.3) * (1 - math.exp(-t * 20)) * math.exp(-t * 1.2))
save("rain", 6.0, lambda t, i: noise() * 0.16 + math.sin(t * 340 * math.tau) * 0.012)
save("wind", 12.0, lambda t, i: (noise() * 0.12 + math.sin(t * 74 * math.tau) * 0.06) * (0.65 + math.sin(t * 0.37) * 0.25))
save("engine", 2.0, lambda t, i: (math.sin(t * 74 * math.tau) * 0.18 + math.sin(t * 148 * math.tau) * 0.08 + noise() * 0.025) * (0.9 + math.sin(t * 3) * 0.1))
save("ambient", 24.0, lambda t, i: (math.sin(t * 55 * math.tau) * 0.12 + math.sin(t * 82.5 * math.tau) * 0.08 + math.sin(t * 110 * math.tau) * 0.035) * (0.75 + math.sin(t * math.tau / 12) * 0.2))
save("music", 24.0, lambda t, i: (math.sin(t * 110 * math.tau) * 0.10 + math.sin(t * 130.81 * math.tau) * 0.07 + math.sin(t * 164.81 * math.tau) * 0.045 + math.sin(t * 220 * math.tau) * 0.025) * (0.55 + 0.35 * math.sin(t * math.tau / 6)))
print("Generated", len(list(OUT.glob('*.wav'))), "original WAV files")
