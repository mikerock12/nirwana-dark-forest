"""Original procedural soundtrack and sound effects for Nirwana: Dark Forest.

Everything here is synthesised from oscillators, filtered noise and simple physical
models; no samples or third-party recordings are used. Output: Ogg Vorbis files in
assets/audio (music and ambience in stereo, positional effects in mono).

Run:  python tools/generate_audio.py            (all)
      python tools/generate_audio.py music      (only music)
      python tools/generate_audio.py sfx        (only effects/ambience)
Requires numpy, scipy and ffmpeg with libvorbis.
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np
from scipy import signal

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "audio"
SR = 44100
TAU = 2.0 * np.pi
rng = np.random.default_rng(20261207)


# ----------------------------------------------------------------------------- basics

def secs(duration: float) -> np.ndarray:
    return np.arange(int(duration * SR)) / SR


def noise(n: int) -> np.ndarray:
    return rng.standard_normal(n)


def _sos(kind: str, freq, order: int):
    nyq = SR * 0.5
    if isinstance(freq, (list, tuple)):
        freq = [min(max(f, 10.0), nyq * 0.95) for f in freq]
    else:
        freq = min(max(freq, 10.0), nyq * 0.95)
    return signal.butter(order, freq, kind, fs=SR, output="sos")


def lp(x, fc, order=2):
    return signal.sosfilt(_sos("lowpass", fc, order), x, axis=-1)


def hp(x, fc, order=2):
    return signal.sosfilt(_sos("highpass", fc, order), x, axis=-1)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("bandpass", [lo, hi], order), x, axis=-1)


def saw(phase):
    return 2.0 * ((phase / TAU) % 1.0) - 1.0


def phase_of(freq):
    return TAU * np.cumsum(freq) / SR


def note(name: str) -> float:
    steps = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    value = steps[name[0]]
    i = 1
    if name[i:i + 1] == "#":
        value += 1
        i += 1
    elif name[i:i + 1] == "b":
        value -= 1
        i += 1
    midi = 12 * (int(name[i:]) + 1) + value
    return 440.0 * 2 ** ((midi - 69) / 12)


def hold_env(n_total: int, sustain: float, attack: float, release: float) -> np.ndarray:
    t = np.arange(n_total) / SR
    rise = np.minimum(1.0, t / max(attack, 1e-4))
    level_at_release = min(1.0, sustain / max(attack, 1e-4))
    fall = level_at_release * np.clip(1.0 - (t - sustain) / max(release, 1e-4), 0.0, 1.0)
    shape = np.where(t < sustain, rise, fall)
    return shape * shape * (3 - 2 * shape) if attack > 0.3 else shape


def decay(n: int, rate: float) -> np.ndarray:
    return np.exp(-np.arange(n) / SR * rate)


def pan_stereo(x: np.ndarray, pan: float) -> np.ndarray:
    angle = (np.clip(pan, -1, 1) + 1) * np.pi / 4
    return np.vstack([x * np.cos(angle), x * np.sin(angle)])


def normalize(x: np.ndarray, peak: float = 0.89) -> np.ndarray:
    m = np.max(np.abs(x)) or 1.0
    return x * (peak / m)


def mix(*parts: np.ndarray) -> np.ndarray:
    length = max(len(part) for part in parts)
    out = np.zeros(length)
    for part in parts:
        out[: len(part)] += part
    return out


def offset(x: np.ndarray, seconds: float) -> np.ndarray:
    return np.concatenate([np.zeros(int(seconds * SR)), x])


def soft_limit(x: np.ndarray, drive: float = 1.0) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def reverb_ir(seconds: float, t60: float, stereo: bool = True, damp: float = 4000.0) -> np.ndarray:
    n = int(seconds * SR)
    t = np.arange(n) / SR
    chans = []
    for _ in range(2 if stereo else 1):
        raw = noise(n)
        low = lp(raw, damp) * np.exp(-t * 6.9 / t60)
        high = hp(raw, damp) * np.exp(-t * 6.9 / (t60 * 0.35))
        ir = (low + high * 0.5)
        for delay, gain in ((0.011, 0.55), (0.019, 0.4), (0.027, 0.33), (0.041, 0.25)):
            idx = int(delay * SR * rng.uniform(0.85, 1.15))
            if idx < n:
                ir[idx] += gain * 6
        ir[: int(0.006 * SR)] *= np.linspace(0, 1, int(0.006 * SR))
        chans.append(ir / np.sqrt(np.sum(ir ** 2)))
    return np.vstack(chans)


def add_reverb(x: np.ndarray, t60: float = 2.5, wet: float = 0.3, damp: float = 4000.0) -> np.ndarray:
    stereo_in = x.ndim == 2
    ir = reverb_ir(min(t60 * 1.3, 6.0), t60, True, damp)
    src = x if stereo_in else np.vstack([x, x])
    out = np.zeros((2, src.shape[1] + ir.shape[1] - 1))
    for c in range(2):
        out[c] = signal.fftconvolve(src[c], ir[c])
    out = out[:, : src.shape[1]]
    return src * (1 - wet) + out * wet * 1.6


def fold_loop(buffer: np.ndarray, length: int) -> np.ndarray:
    """Make a loop seamless: whatever rang past the loop end is added to its start."""
    out = buffer[..., :length].copy()
    tail = buffer[..., length:]
    pos = 0
    while pos < tail.shape[-1]:
        chunk = tail[..., pos:pos + length]
        out[..., : chunk.shape[-1]] += chunk
        pos += length
    return out


def crossfade_loop(x: np.ndarray, length: int, fade: float = 1.5) -> np.ndarray:
    f = int(fade * SR)
    out = x[..., :length].copy()
    w = np.sin(np.linspace(0, np.pi / 2, f))
    out[..., :f] = out[..., :f] * w + x[..., length:length + f] * np.cos(np.linspace(0, np.pi / 2, f))
    return out


def write(name: str, x: np.ndarray, quality: float = 4.0) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    data = np.asarray(x, dtype=np.float64)
    if data.ndim == 1:
        data = data[None, :]
    data = np.clip(data, -0.999, 0.999)
    pcm = (data.T * 32767).astype("<i2")
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = Path(tmp) / "src.wav"
        with wave.open(str(wav_path), "wb") as stream:
            stream.setnchannels(data.shape[0])
            stream.setsampwidth(2)
            stream.setframerate(SR)
            stream.writeframes(pcm.tobytes())
        target = OUT / f"{name}.ogg"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(wav_path), "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1", "-fflags", "+bitexact", str(target)], check=True)
    print(f"  {name}.ogg  {data.shape[1] / SR:5.1f}s  {target.stat().st_size // 1024} KiB")


# ----------------------------------------------------------------------------- instruments

def pad(freq: float, dur: float, cutoff: float = 1100, attack: float = 1.6, release: float = 2.4, detune: float = 0.006, voices: int = 3) -> np.ndarray:
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    sig = np.zeros(n)
    for v in range(voices):
        d = (v - (voices - 1) / 2) * detune
        sig += saw(TAU * freq * (1 + d) * t + rng.uniform(0, TAU))
    sig = lp(lp(sig / voices, cutoff), cutoff * 1.4, 1)
    return sig * hold_env(n, dur, attack, release)


def strings(freq: float, dur: float, cutoff: float = 1800, attack: float = 0.25, release: float = 0.6, tremolo: float = 0.0) -> np.ndarray:
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    vib = 1 + 0.0045 * np.sin(TAU * 5.3 * t + rng.uniform(0, TAU)) * np.minimum(1, t / 0.6)
    sig = sum(saw(phase_of(freq * (1 + d) * vib) + rng.uniform(0, TAU)) for d in (-0.004, 0.0, 0.0045)) / 3
    sig = lp(sig, cutoff)
    if tremolo:
        sig *= 0.65 + 0.35 * np.sin(TAU * tremolo * t)
    return sig * hold_env(n, dur, attack, release)


FORMANTS = {
    "a": ((800, 1.0), (1150, 0.5), (2900, 0.22)),
    "o": ((450, 1.0), (800, 0.45), (2830, 0.12)),
    "u": ((325, 1.0), (700, 0.3), (2530, 0.08)),
    "e": ((400, 1.0), (1600, 0.45), (2700, 0.2)),
    "i": ((300, 0.8), (2200, 0.5), (3000, 0.3)),
}


def choir(freq: float, dur: float, vowel: str = "a", attack: float = 1.4, release: float = 2.0) -> np.ndarray:
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for d in (-0.005, 0.0, 0.006):
        vib = 1 + 0.007 * np.sin(TAU * rng.uniform(4.6, 5.6) * t + rng.uniform(0, TAU)) * np.minimum(1, t / 1.2)
        out += saw(phase_of(freq * (1 + d) * vib) + rng.uniform(0, TAU))
    out = out / 3 + noise(n) * 0.04
    voiced = sum(g * bp(out, f * 0.86, f * 1.14) for f, g in FORMANTS[vowel])
    return voiced * hold_env(n, dur, attack, release) * 2.2


def piano(freq: float, dur: float = 3.0, velocity: float = 0.8) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    base_tau = 2.6 * (110.0 / freq) ** 0.28
    for k in range(1, 12):
        fk = freq * k * np.sqrt(1 + 0.00035 * k * k)
        if fk > SR * 0.42:
            break
        amp = (1.0 / k ** 1.15) * (0.55 + 0.45 * velocity) ** (k * 0.4)
        out += amp * np.sin(TAU * fk * t + rng.uniform(0, TAU)) * np.exp(-t / (base_tau / (1 + 0.45 * (k - 1))))
    hammer = lp(noise(n), 2600) * np.exp(-t * 220) * 0.12
    attack = np.minimum(1.0, t / 0.004)
    release = np.clip((dur - t) / 0.25, 0, 1)
    return (out + hammer) * attack * release * velocity


def harp(freq: float, dur: float = 2.5, velocity: float = 0.8) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k in range(1, 9):
        fk = freq * k
        if fk > SR * 0.42:
            break
        out += (1.0 / k ** 1.6) * np.sin(TAU * fk * t) * np.exp(-t * (1.3 + 1.6 * k) * (freq / 330) ** 0.3)
    pluck = bp(noise(n), freq, min(freq * 6, 9000)) * np.exp(-t * 90) * 0.15
    return (out + pluck) * np.minimum(1, t / 0.002) * velocity


def bell(freq: float, dur: float = 4.0, ratio: float = 3.5, index: float = 2.5, velocity: float = 0.6) -> np.ndarray:
    t = secs(dur)
    mod_index = index * np.exp(-t * 1.6)
    sig = np.sin(TAU * freq * t + mod_index * np.sin(TAU * freq * ratio * t))
    sig += 0.3 * np.sin(TAU * freq * 2.01 * t) * np.exp(-t * 2.5)
    return sig * np.exp(-t * 1.0) * np.minimum(1, t / 0.003) * velocity


def flute(freq: float, dur: float, velocity: float = 0.6) -> np.ndarray:
    n = int((dur + 0.25) * SR)
    t = np.arange(n) / SR
    vib = 1 + 0.006 * np.sin(TAU * 5.0 * t) * np.clip((t - 0.35) / 0.4, 0, 1)
    ph = phase_of(freq * vib)
    tone = np.sin(ph) + 0.22 * np.sin(2 * ph) + 0.07 * np.sin(3 * ph)
    breath = bp(noise(n), freq * 0.8, freq * 2.5) * 0.12
    return (tone + breath) * hold_env(n, dur, 0.09, 0.25) * velocity


def brass(freq: float, dur: float, velocity: float = 0.8) -> np.ndarray:
    n = int((dur + 0.3) * SR)
    t = np.arange(n) / SR
    sig = sum(saw(TAU * freq * (1 + d) * t) for d in (-0.003, 0.003)) / 2
    bright = lp(sig, 3200)
    dark = lp(sig, 700)
    blend = np.exp(-t * 5)
    return (bright * blend + dark * (1 - blend)) * hold_env(n, dur, 0.03, 0.3) * velocity


def drum(dur: float = 1.4, f0: float = 120, f1: float = 46, rate: float = 4.5, noise_amount: float = 0.45, sweep: float = 28) -> np.ndarray:
    t = secs(dur)
    freq = f1 + (f0 - f1) * np.exp(-t * sweep)
    body = np.sin(phase_of(freq)) * np.exp(-t * rate)
    hit = lp(noise(len(t)), 1800) * np.exp(-t * 38) * noise_amount
    return body + hit


def tick(dur: float = 0.08, lo: float = 3500, hi: float = 9000, rate: float = 70) -> np.ndarray:
    t = secs(dur)
    return bp(noise(len(t)), lo, hi) * np.exp(-t * rate)


def riser(dur: float = 3.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    segments = 24
    for i in range(segments):
        a, b = i * n // segments, (i + 1) * n // segments + int(0.05 * SR)
        b = min(b, n)
        center = 300 * (12 ** (i / segments))
        seg = bp(noise(b - a), center * 0.7, center * 1.4)
        out[a:b] += seg * np.hanning(b - a)
    sweep = np.sin(phase_of(80 * (8 ** (t / dur)))) * 0.25
    return (out + sweep) * (t / dur) ** 2


def gong(freq: float = 55, dur: float = 7.0) -> np.ndarray:
    t = secs(dur)
    out = np.zeros(len(t))
    for ratio, amp, rate in ((1.0, 1.0, 0.5), (2.76, 0.6, 0.9), (5.40, 0.35, 1.4), (8.93, 0.2, 2.3), (13.3, 0.1, 3.5)):
        out += amp * np.sin(TAU * freq * ratio * t + rng.uniform(0, TAU)) * np.exp(-t * rate)
    swell = np.minimum(1, t / 0.02)
    return out * swell + lp(noise(len(t)), 900) * np.exp(-t * 18) * 0.3


# ----------------------------------------------------------------------------- song builder

class Song:
    def __init__(self, bpm: float, beats: int, tail: float = 7.0):
        self.beat = 60.0 / bpm
        self.length = int(round(beats * self.beat * SR))
        self.buffer = np.zeros((2, self.length + int(tail * SR)))

    def at(self, beat: float) -> int:
        return int(round(beat * self.beat * SR))

    def place(self, sig: np.ndarray, beat: float, gain: float = 1.0, pan: float = 0.0) -> None:
        start = self.at(beat)
        stereo = pan_stereo(sig * gain, pan) if sig.ndim == 1 else sig * gain
        end = min(start + stereo.shape[1], self.buffer.shape[1])
        self.buffer[:, start:end] += stereo[:, : end - start]

    def render(self, t60: float, wet: float, damp: float = 4200, target_rms: float = 0.12) -> np.ndarray:
        mixed = add_reverb(self.buffer, t60, wet, damp)
        looped = fold_loop(mixed, self.length)
        looped -= np.mean(looped, axis=1, keepdims=True)
        rms = np.sqrt(np.mean(looped ** 2)) or 1.0
        return soft_limit(looped * (target_rms / rms), 1.2) * 0.92


CHORDS = {
    "Dm": ["D3", "A3", "D4", "F4"], "Bb": ["Bb2", "F3", "Bb3", "D4"], "Gm": ["G2", "D3", "G3", "Bb3"],
    "A": ["A2", "E3", "A3", "C#4"], "F": ["F2", "C3", "F3", "A3"], "Asus": ["A2", "E3", "A3", "D4"],
    "Am": ["A2", "E3", "A3", "C4"], "C": ["C3", "G3", "C4", "E4"], "G": ["G2", "D3", "G3", "B3"],
    "Em": ["E2", "B2", "E3", "G3"], "E": ["E2", "B2", "E3", "G#3"], "Dm9": ["D3", "A3", "E4", "F4"],
    "Bbmaj7": ["Bb2", "F3", "A3", "D4"], "Fmaj7": ["F2", "C3", "E3", "A3"], "Cadd9": ["C3", "G3", "D4", "E4"],
    "Cm": ["C3", "G3", "C4", "Eb4"], "Ab": ["Ab2", "Eb3", "Ab3", "C4"], "Fm": ["F2", "C3", "F3", "Ab3"],
    "Gb9": ["G2", "D3", "F3", "Ab3"], "Em_low": ["E2", "B2", "E3", "G3"], "Cmaj": ["C2", "G2", "C3", "E3"],
    "B": ["B1", "F#2", "B2", "D#3"],
}


def octave(name: str, shift: int) -> str:
    return name[:-1] + str(int(name[-1]) + shift)


def menu_theme() -> np.ndarray:
    song = Song(60, 64)
    progression = ["Dm", "Bb", "Gm", "A", "Dm", "F", "Bb", "Asus"]
    for i, chord in enumerate(progression):
        start = i * 8
        for j, n in enumerate(CHORDS[chord]):
            song.place(pad(note(n), 8.2, cutoff=950 if i < 4 else 1300), start, 0.16, -0.5 + j * 0.33)
        root = CHORDS[chord][0]
        song.place(strings(note(octave(root, -1)), 7.8, cutoff=500, attack=1.0, release=1.5), start, 0.30, 0)
        if i >= 4:
            for j, n in enumerate(CHORDS[chord][1:]):
                song.place(choir(note(octave(n, 1)), 7.6, "o"), start, 0.09, -0.4 + j * 0.4)
            song.place(bell(note(octave(root, 2)), 5.0, velocity=0.5), start, 0.07, 0.35)
    song.place(drum(3.0, 70, 34, 1.6, 0.7), 0, 0.5)
    song.place(drum(3.0, 70, 34, 1.6, 0.7), 32, 0.5)
    song.place(riser(4.0) * 0.5, 28, 0.25)
    melody = [
        (0, "D5", 2), (2, "C5", 1), (3, "A4", 3), (6, "F4", 2),
        (8, "D5", 2), (10, "F5", 1.5), (11.5, "E5", 0.5), (12, "D5", 4),
        (16, "Bb4", 2), (18, "A4", 1), (19, "G4", 3), (22, "D4", 2),
        (24, "E4", 2), (26, "C#5", 2), (28, "A4", 4),
        (32, "A5", 2), (34, "F5", 1), (35, "E5", 1), (36, "D5", 4),
        (40, "C5", 2), (42, "A4", 1), (43, "C5", 1), (44, "F5", 4),
        (48, "D5", 2), (50, "Bb4", 2), (52, "G4", 2), (54, "F4", 2),
        (56, "E5", 3), (59, "C#5", 1), (60, "A4", 4),
    ]
    for beat, n, dur in melody:
        song.place(piano(note(n), dur + 2.5, 0.7), beat, 0.34, 0.15)
        song.place(piano(note(octave(n, -1)), dur + 2.0, 0.4), beat, 0.10, -0.2)
    return song.render(3.6, 0.42)


def generate_phrase(scale: list[str], chord: list[str], beats: float, seed: int, step_choices=(1, 1, 2, 0.5, 1.5)) -> list[tuple[float, str, float]]:
    local = np.random.default_rng(seed)
    tones = [octave(n, 2) for n in chord[1:]]
    pool = [n for n in scale]
    out = []
    beat = 0.0
    current = local.choice(tones)
    while beat < beats - 0.5:
        dur = float(local.choice(step_choices))
        dur = min(dur, beats - beat)
        out.append((beat, current, dur))
        beat += dur
        idx = pool.index(current) if current in pool else len(pool) // 2
        idx = int(np.clip(idx + local.choice([-2, -1, -1, 1, 1, 2, 0]), 0, len(pool) - 1))
        current = pool[idx]
    if out:
        out[-1] = (out[-1][0], local.choice(tones), out[-1][2])
    return out


def explore_day() -> np.ndarray:
    song = Song(76, 96)
    progression = ["Am", "F", "C", "G", "Am", "Em", "F", "E", "Dm", "Am", "F", "E"]
    scale = ["E4", "F4", "G4", "A4", "B4", "C5", "D5", "E5", "F5", "G5", "A5"]
    pattern = [0, 1, 2, 3, 4, 3, 2, 1]
    for i, chord in enumerate(progression):
        start = i * 8
        tones = CHORDS[chord]
        arp = [tones[1], tones[2], tones[3], octave(tones[2], 1), octave(tones[3], 1)]
        for bar in range(2):
            for k, p in enumerate(pattern):
                song.place(harp(note(arp[p]), 2.2, 0.55 + 0.1 * (k == 0)), start + bar * 4 + k * 0.5, 0.20, -0.35 + p * 0.15)
        for j, n in enumerate(tones[1:]):
            song.place(pad(note(n), 8 * song.beat + 0.3, cutoff=850, attack=1.2), start, 0.09, -0.3 + j * 0.3)
        song.place(harp(note(octave(tones[0], -1)), 3.0, 0.9), start, 0.32, 0)
        song.place(harp(note(octave(tones[0], -1)), 3.0, 0.7), start + 4, 0.26, 0)
        if i % 4 in (1, 2) or i >= 8:
            for beat, n, dur in generate_phrase(scale, tones, 8, 100 + i):
                song.place(flute(note(n), dur * song.beat * 0.95, 0.55), start + beat, 0.20, 0.2)
    for b in range(0, 96, 2):
        song.place(tick(0.05, 6000, 12000, 120), b + 1, 0.03, 0.4)
    return song.render(2.4, 0.3, target_rms=0.105)


def explore_night() -> np.ndarray:
    song = Song(52, 64)
    progression = ["Cm", "Ab", "Fm", "Gb9", "Cm", "Ab", "Fm", "Gb9"]
    total = song.length / SR
    drone_t = secs(total + 3)
    drone = (np.sin(TAU * note("C2") * drone_t) * 0.6 + np.sin(TAU * note("G2") * drone_t) * 0.25)
    drone += lp(noise(len(drone_t)), 160) * 0.8
    drone *= 0.8 + 0.2 * np.sin(TAU * drone_t / 9.0)
    song.place(drone, 0, 0.22)
    pent = ["C5", "Db5", "Eb5", "G5", "Ab5", "C6", "Eb6"]
    local = np.random.default_rng(77)
    for i, chord in enumerate(progression):
        start = i * 8
        for j, n in enumerate(CHORDS[chord]):
            song.place(pad(note(n), 8 * song.beat + 0.5, cutoff=620, attack=2.5, release=3.0), start, 0.15, -0.5 + j * 0.33)
        for k in range(3):
            beat = start + local.uniform(0, 7)
            song.place(piano(note(str(local.choice(pent))), 4.0, 0.5), beat, 0.18, local.uniform(-0.7, 0.7))
        if 2 <= i <= 5:
            for b in range(0, 8, 2):
                song.place(drum(0.5, 70, 40, 12, 0.15), start + b, 0.22)
                song.place(drum(0.5, 65, 38, 14, 0.1), start + b + 0.28, 0.14)
        if i >= 4:
            top = note(octave(CHORDS[chord][3], 1))
            song.place(choir(top, 8 * song.beat, "u", 2.5, 3.0), start, 0.07, -0.3)
            song.place(choir(top * 2 ** (1 / 12), 8 * song.beat, "u", 3.0, 3.0), start + 2, 0.045, 0.3)
        song.place(bell(note(octave(CHORDS[chord][0], 3)), 6, ratio=2.76, index=3.5, velocity=0.4), start + 4, 0.06, 0.5)
    song.place(riser(6.0) * 0.6, 26, 0.18)
    return song.render(4.5, 0.5, damp=2600, target_rms=0.095)


def explore_winter() -> np.ndarray:
    song = Song(66, 64)
    progression = ["Dm9", "Bbmaj7", "Fmaj7", "Cadd9", "Dm9", "Bbmaj7", "Gm", "A"]
    t_total = secs(song.length / SR + 2)
    wind = bp(noise(len(t_total)), 500, 2400) * (0.5 + 0.5 * np.sin(TAU * t_total / 11.0) ** 2)
    song.place(wind, 0, 0.05)
    local = np.random.default_rng(31)
    for i, chord in enumerate(progression):
        start = i * 8
        tones = CHORDS[chord]
        for j, n in enumerate(tones[1:]):
            song.place(choir(note(octave(n, 1)), 8 * song.beat, "u", 2.0, 2.5), start, 0.07, -0.4 + j * 0.4)
            song.place(pad(note(n), 8 * song.beat, cutoff=1500, attack=2.0), start, 0.06, 0.4 - j * 0.4)
        celesta = [octave(n, 2) for n in tones[1:]] + [octave(tones[1], 3)]
        for k in range(8):
            n = celesta[(k * 3 + i) % len(celesta)]
            song.place(mix(bell(note(n), 3.0, ratio=1.0, index=1.2, velocity=0.5), piano(note(n), 2.5, 0.3) * 0.3), start + k + local.uniform(-0.02, 0.02), 0.2, local.uniform(-0.6, 0.6))
        song.place(strings(note(octave(tones[0], -1)), 8 * song.beat, cutoff=420, attack=1.5, release=2.0), start, 0.25)
    return song.render(4.0, 0.45, damp=6000, target_rms=0.1)


def combat() -> np.ndarray:
    song = Song(132, 128, tail=4.0)
    progression = ["Em_low", "Cmaj", "Am", "B"]
    ostinato = [0, 0, 12, 0, 3, 0, 2, 0, 0, 0, 12, 0, 7, 5, 3, 2]
    for bar in range(32):
        chord = progression[(bar // 2) % 4]
        root = note(CHORDS[chord][0])
        start = bar * 4
        for k, semis in enumerate(ostinato):
            f = root * 2 ** (semis / 12)
            song.place(strings(f, song.beat * 0.22, cutoff=1400, attack=0.005, release=0.08), start + k * 0.25, 0.20, -0.2)
        song.place(drum(1.2, 110, 45, 4.0, 0.6), start, 0.65)
        song.place(drum(1.2, 110, 45, 4.0, 0.6), start + 2, 0.55)
        song.place(drum(0.5, 180, 90, 10, 0.5), start + 1.5, 0.3, 0.3)
        if bar % 2 == 1:
            song.place(drum(0.4, 200, 110, 12, 0.6), start + 3.25, 0.28, -0.3)
            song.place(drum(0.4, 200, 110, 12, 0.6), start + 3.75, 0.3, 0.3)
        for b in range(8):
            song.place(tick(0.06, 5000, 11000, 90), start + b * 0.5, 0.06 if b % 2 else 0.1, 0.5)
        if bar % 2 == 0:
            for j, n in enumerate(CHORDS[chord][1:]):
                song.place(brass(note(octave(n, 1)), song.beat * (1.5 if bar % 4 == 0 else 0.6)), start, 0.12, -0.3 + j * 0.3)
        if bar >= 16:
            for j, n in enumerate(CHORDS[chord][1:]):
                song.place(strings(note(octave(n, 2)), 4 * song.beat, cutoff=3000, attack=0.05, release=0.2, tremolo=13), start, 0.05, -0.4 + j * 0.4)
            if bar % 2 == 0:
                song.place(choir(note(octave(CHORDS[chord][2], 1)), 8 * song.beat, "a", 0.4, 1.0), start, 0.08)
    song.place(riser(song.beat * 8) * 0.8, 56, 0.25)
    song.place(riser(song.beat * 8) * 0.8, 120, 0.25)
    song.place(gong(41, 5.0), 64, 0.35)
    return song.render(1.8, 0.22, target_rms=0.14)


def results_theme() -> np.ndarray:
    song = Song(56, 48)
    progression = ["Dm", "Bb", "Gm", "A", "Dm", "Gm"]
    melody = [(0, "A4", 3), (3, "F4", 1), (4, "D4", 4), (8, "F4", 2), (10, "G4", 2), (12, "D4", 4),
              (16, "Bb4", 3), (19, "A4", 1), (20, "G4", 4), (24, "E4", 2), (26, "C#5", 2), (28, "A4", 4),
              (32, "F5", 3), (35, "E5", 1), (36, "D5", 4), (40, "Bb4", 2), (42, "A4", 2), (44, "G4", 4)]
    for i, chord in enumerate(progression):
        start = i * 8
        for j, n in enumerate(CHORDS[chord]):
            song.place(strings(note(n), 8 * song.beat, cutoff=900, attack=1.2, release=1.8), start, 0.11, -0.4 + j * 0.27)
        song.place(piano(note(octave(CHORDS[chord][0], -1)), 6.0, 0.6), start, 0.22)
    for beat, n, dur in melody:
        song.place(piano(note(n), dur * song.beat + 2.0, 0.65), beat, 0.3, 0.15)
        song.place(strings(note(octave(n, -1)), dur * song.beat, cutoff=1100, attack=0.4, release=0.8), beat, 0.06, -0.15)
    return song.render(3.2, 0.4, target_rms=0.1)


# ----------------------------------------------------------------------------- sound design helpers

def voice(dur: float, f_points: list[tuple[float, float]], vowel_points: list[tuple[float, str]] | str = "o",
          rough: float = 0.3, breath: float = 0.15, jitter: float = 0.03, attack: float = 0.05, release: float = 0.2) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    times, freqs = zip(*f_points)
    contour = np.exp(np.interp(t, np.array(times) * dur, np.log(freqs)))
    wobble = 1 + jitter * lp(noise(n), 12) * 3 + 0.02 * np.sin(TAU * 6 * t)
    ph = phase_of(contour * wobble)
    src = saw(ph) * (1 + rough * lp(noise(n), 60) * 3)
    src += breath * noise(n)
    if isinstance(vowel_points, str):
        out = sum(g * bp(src, f * 0.85, f * 1.15) for f, g in FORMANTS[vowel_points])
    else:
        out = np.zeros(n)
        weights = []
        for idx, (pos, v) in enumerate(vowel_points):
            center = pos * dur
            w = np.exp(-((t - center) / max(dur / len(vowel_points), 0.05)) ** 2)
            weights.append(w)
            out += w * sum(g * bp(src, f * 0.85, f * 1.15) for f, g in FORMANTS[v])
        out /= np.maximum(sum(weights), 1e-3)
    return out * hold_env(n, dur - release, attack, release)


def gurgle(dur: float) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    bubbles = bp(noise(n), 250, 900) * (0.5 + 0.5 * np.sign(np.sin(TAU * (9 + 4 * np.sin(TAU * 0.7 * t)) * t)))
    return lp(bubbles, 1100) * hold_env(n, dur * 0.7, 0.05, dur * 0.3)


def whoosh(dur: float = 0.3, lo: float = 500, hi: float = 2600) -> np.ndarray:
    n = int(dur * SR)
    env = np.sin(np.linspace(0, np.pi, n)) ** 2
    return bp(noise(n), lo, hi) * env


def thud(dur: float = 0.25, f0: float = 110, f1: float = 55) -> np.ndarray:
    return drum(dur, f0, f1, 18, 0.5, 40)


def gunshot(body_cut: float, body_rate: float, thump_freq: float, tail: float, crack: float = 1.0, echo: bool = True) -> np.ndarray:
    n = int(tail * SR)
    t = np.arange(n) / SR
    crack_sig = hp(noise(n), 2500) * np.exp(-t * 380) * crack
    body = lp(noise(n), body_cut) * np.exp(-t * body_rate)
    boom = np.sin(phase_of(thump_freq * (1 + 1.2 * np.exp(-t * 35)))) * np.exp(-t * 14)
    rumble = lp(noise(n), 700) * np.exp(-t * 4.0) * 0.35
    out = crack_sig * 0.9 + body * 0.9 + boom * 0.9 + rumble
    if echo:
        for delay, gain in ((0.21, 0.22), (0.47, 0.12), (0.83, 0.06)):
            d = int(delay * SR)
            out[d:] += lp(out[:-d], 1500) * gain
    return normalize(out, 0.95)


def clicks(times_gains: list[tuple[float, float]], dur: float, lo: float = 2500, hi: float = 9000, ring: float = 2400) -> np.ndarray:
    n = int(dur * SR)
    out = np.zeros(n)
    for at, gain in times_gains:
        c = tick(0.05, lo, hi, 110) + np.sin(TAU * ring * secs(0.05)) * np.exp(-secs(0.05) * 70) * 0.4
        s = int(at * SR)
        e = min(n, s + len(c))
        out[s:e] += c[: e - s] * gain
    return out


def footstep(surface: str, seed: int) -> np.ndarray:
    local = np.random.default_rng(seed)
    dur = 0.26 if surface != "snow" else 0.32
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = thud(dur, 95 + local.uniform(-10, 10), 50) * (0.5 if surface == "grass" else 0.7)
    if surface == "grass":
        grains = 14
        for _ in range(grains):
            s = int(local.uniform(0.0, 0.09) * SR)
            g = bp(noise(int(0.03 * SR)), 1200, 5500) * np.exp(-secs(0.03) * 120) * local.uniform(0.2, 0.6)
            out[s:s + len(g)] += g[: n - s]
        out += bp(noise(n), 300, 2500) * np.exp(-t * 28) * 0.4
    elif surface == "road":
        out += bp(noise(n), 1800, 6500) * np.exp(-t * 90) * 0.9
        out += bp(noise(n), 400, 1500) * np.exp(-t * 40) * 0.5
    else:
        for _ in range(26):
            s = int(local.uniform(0.0, 0.16) * SR)
            g = lp(noise(int(0.02 * SR)), 3500) * np.exp(-secs(0.02) * 160) * local.uniform(0.2, 0.55)
            out[s:s + len(g)] += g[: n - s]
        out += lp(noise(n), 1200) * np.exp(-t * 18) * 0.35
    return normalize(out, 0.8)


def chirp_bird(base: float, count: int, local) -> np.ndarray:
    pieces = []
    for _ in range(count):
        d = local.uniform(0.05, 0.11)
        tt = secs(d)
        f = base * (1 + local.uniform(0.2, 0.6) * np.sin(np.pi * tt / d)) * (1 + 0.04 * np.sin(TAU * 40 * tt))
        pieces.append(np.sin(phase_of(f)) * np.sin(np.pi * tt / d) ** 2)
        pieces.append(np.zeros(int(local.uniform(0.03, 0.09) * SR)))
    return np.concatenate(pieces)


def owl_hoot() -> np.ndarray:
    parts = []
    for d, f in ((0.35, 390), (0.15, 0), (0.22, 380), (0.06, 0), (0.55, 372)):
        if f == 0:
            parts.append(np.zeros(int(d * SR)))
            continue
        tt = secs(d)
        tone = np.sin(TAU * f * tt) + 0.2 * np.sin(TAU * 2 * f * tt) + bp(noise(len(tt)), f * 0.8, f * 2) * 0.15
        parts.append(tone * np.sin(np.pi * tt / d) ** 1.5)
    return np.concatenate(parts)


# ----------------------------------------------------------------------------- effects

def make_sfx() -> None:
    print("Effects")
    write("pistol", gunshot(3500, 30, 130, 1.1, 1.0))
    write("shotgun", gunshot(2200, 16, 85, 1.6, 0.8))
    write("rifle", gunshot(4500, 26, 110, 1.8, 1.3))
    write("dry_fire", normalize(clicks([(0.0, 1.0)], 0.12, 3000, 9000, 3100), 0.6))
    write("reload", normalize(clicks([(0.0, 0.8), (0.05, 0.4), (0.55, 1.0), (0.6, 0.5), (1.05, 0.7), (1.12, 1.0)], 1.35) + whoosh(1.35, 1500, 5000) * 0.08, 0.8))
    write("reload_shotgun", normalize(mix(clicks([(0.0, 0.9), (0.35, 0.9), (0.7, 0.9), (1.2, 1.0), (1.42, 1.0)], 1.7, 1500, 6000, 1300), np.concatenate([np.zeros(int(1.15 * SR)), whoosh(0.5, 800, 3000) * 0.4])), 0.8))
    swing = whoosh(0.28, 700, 3200)
    write("melee", normalize(swing, 0.7))
    for i in range(3):
        n = int(0.35 * SR)
        hit = thud(0.35, 120 + i * 15, 60) + bp(noise(n), 250, 1400) * decay(n, 22) * 0.6 + gurgle(0.35) * 0.3
        write(f"hit_{i + 1}", normalize(hit, 0.8))
    for surface in ("grass", "road", "snow"):
        for i in range(4):
            write(f"step_{surface}_{i + 1}", footstep(surface, 40 + i + len(surface) * 10), 3)
    # creatures
    for i, (f0, f1, dur) in enumerate(((78, 62, 1.6), (92, 70, 1.9), (70, 84, 1.4))):
        g = voice(dur, [(0, f0), (0.5, f0 * 1.15), (1, f1)], [(0.1, "u"), (0.5, "o"), (0.9, "a")], rough=0.55, breath=0.25, jitter=0.05, attack=0.15, release=0.4)
        write(f"zombie_growl_{i + 1}", normalize(g, 0.85))
    write("zombie_alert", normalize(voice(1.3, [(0, 110), (0.3, 175), (0.7, 150), (1, 95)], [(0.2, "o"), (0.6, "a")], rough=0.7, breath=0.35, attack=0.05), 0.95))
    write("zombie_death", normalize(voice(1.9, [(0, 120), (0.4, 90), (1, 42)], [(0.2, "a"), (0.8, "u")], rough=0.6, breath=0.3, release=0.6) + gurgle(1.9) * 0.5, 0.9))
    hiss = hp(noise(int(1.0 * SR)), 2600) * np.sin(np.linspace(0, np.pi, int(SR))) ** 0.6
    write("vampire_hiss", normalize(hiss, 0.6))
    write("vampire_screech", normalize(voice(1.1, [(0, 620), (0.4, 900), (1, 700)], "i", rough=0.5, breath=0.6, attack=0.02) + np.pad(hiss[: int(0.8 * SR)], (int(0.3 * SR), 0)) * 0.4, 0.9))
    write("vampire_death", normalize(voice(1.6, [(0, 900), (0.3, 700), (1, 220)], [(0.1, "i"), (0.9, "a")], rough=0.4, breath=0.5, release=0.5), 0.9))
    cackle = np.concatenate([np.concatenate([voice(0.13, [(0, 470 - k * 18), (1, 430 - k * 18)], "a", rough=0.2, breath=0.4, attack=0.01, release=0.05), np.zeros(int(0.05 * SR))]) for k in range(8)])
    write("witch_cackle", normalize(cackle, 0.85))
    write("witch_death", normalize(voice(1.8, [(0, 560), (0.3, 620), (1, 190)], [(0.2, "a"), (0.8, "o")], rough=0.25, breath=0.35, release=0.6), 0.85))
    spell_t = secs(1.0)
    spell = np.sin(TAU * (400 + 900 * spell_t) * spell_t + 3 * np.sin(TAU * 7 * spell_t)) * np.sin(np.pi * spell_t) * 0.5 + whoosh(1.0, 900, 5000) * 0.5
    write("spell", normalize(spell, 0.7))
    write("werewolf_howl", normalize(voice(2.8, [(0, 280), (0.25, 520), (0.7, 470), (1, 300)], [(0.1, "u"), (0.5, "o"), (0.95, "u")], rough=0.08, breath=0.12, jitter=0.01, attack=0.25, release=0.8), 0.9))
    write("werewolf_growl", normalize(voice(1.3, [(0, 58), (0.5, 66), (1, 54)], "o", rough=0.9, breath=0.4, jitter=0.08, attack=0.1, release=0.3), 0.9))
    write("werewolf_death", normalize(voice(1.7, [(0, 420), (0.4, 330), (1, 120)], [(0.2, "o"), (0.9, "u")], rough=0.35, breath=0.3, release=0.6), 0.9))
    for i, f in enumerate((130, 160)):
        write(f"enemy_hurt_{i + 1}", normalize(voice(0.32, [(0, f), (1, f * 0.7)], "a", rough=0.6, breath=0.3, attack=0.01, release=0.12), 0.85))
    write("animal_death", normalize(voice(0.45, [(0, 950), (0.3, 1200), (1, 600)], "i", rough=0.25, breath=0.3, attack=0.01, release=0.15), 0.8))
    write("animal_flee", normalize(np.concatenate([footstep("grass", 300 + k) * 0.6 for k in range(5)]), 0.6))
    # player
    write("player_hurt_male", normalize(voice(0.3, [(0, 150), (1, 110)], "a", rough=0.3, breath=0.4, attack=0.01, release=0.12), 0.8))
    write("player_hurt_female", normalize(voice(0.3, [(0, 290), (1, 230)], "a", rough=0.25, breath=0.45, attack=0.01, release=0.12), 0.8))
    write("player_death_male", normalize(voice(1.3, [(0, 160), (0.3, 140), (1, 80)], [(0.2, "a"), (0.9, "o")], rough=0.35, breath=0.4, release=0.5), 0.85))
    write("player_death_female", normalize(voice(1.3, [(0, 320), (0.3, 280), (1, 160)], [(0.2, "a"), (0.9, "o")], rough=0.3, breath=0.45, release=0.5), 0.85))
    heart = np.zeros(int(1.0 * SR))
    for at in (0.0, 0.26):
        h = drum(0.35, 62, 38, 14, 0.15)
        heart[int(at * SR):int(at * SR) + len(h)] += h * (1.0 if at == 0 else 0.7)
    write("heartbeat", normalize(heart, 0.9))
    respawn_t = secs(1.6)
    respawn = mix(whoosh(1.6, 300, 4000) * 0.4, *[bell(note(n), 1.6, 1.0, 0.8) * 0.3 for n in ("D5", "A5", "D6")])
    write("respawn", normalize(add_reverb(respawn, 2.0, 0.35), 0.8))
    # items
    eat = np.zeros(int(1.0 * SR))
    for k in range(4):
        c = bp(noise(int(0.09 * SR)), 900, 6000) * decay(int(0.09 * SR), 45) * (0.6 + 0.4 * rng.random())
        s = int((0.05 + k * 0.22) * SR)
        eat[s:s + len(c)] += c
    write("eat", normalize(eat + lp(noise(len(eat)), 300) * 0.1, 0.8))
    drink = np.zeros(int(1.1 * SR))
    for k in range(3):
        g = np.sin(phase_of(np.linspace(230, 140, int(0.14 * SR)))) * np.sin(np.linspace(0, np.pi, int(0.14 * SR))) + lp(noise(int(0.14 * SR)), 500) * 0.3
        s = int((0.1 + k * 0.3) * SR)
        drink[s:s + len(g)] += g
    write("drink", normalize(drink, 0.8))
    rip_t = secs(0.6)
    rip = bp(noise(len(rip_t)), 1800, 7000) * (0.6 + 0.4 * np.sign(np.sin(TAU * 95 * rip_t))) * np.minimum(1, rip_t / 0.05) * np.exp(-np.maximum(0, rip_t - 0.45) * 30)
    write("bandage", normalize(rip, 0.75))
    zipper = clicks([(k * 0.022, 0.5) for k in range(18)], 0.5, 3000, 9000, 4000)
    spray = np.concatenate([np.zeros(int(0.55 * SR)), hp(noise(int(0.35 * SR)), 3000) * np.hanning(int(0.35 * SR))])
    write("medkit", normalize(mix(zipper, spray * 0.5), 0.75))
    chime = mix(*[offset(bell(note(n), 1.6, 1.0, 1.0, 0.6), i * 0.09) for i, n in enumerate(("C6", "E6", "G6", "C7"))])
    write("heal", normalize(add_reverb(chime, 1.6, 0.3)[0], 0.65))
    pick = np.concatenate([harp(note("E6"), 0.12, 1.0), harp(note("B6"), 0.5, 1.0)])
    write("pickup", normalize(pick, 0.6))
    write("pickup_weapon", normalize(clicks([(0.0, 1.0), (0.12, 0.8)], 0.5, 1200, 5000, 900), 0.75))
    write("pickup_ammo", normalize(clicks([(k * 0.04 + rng.uniform(0, 0.01), rng.uniform(0.4, 0.9)) for k in range(7)], 0.5, 3000, 10000, 5200), 0.7))
    write("drop", normalize(thud(0.3, 140, 70) + bp(noise(int(0.3 * SR)), 300, 2000) * decay(int(0.3 * SR), 30) * 0.4, 0.7))
    sizzle_t = secs(1.8)
    sizzle = hp(noise(len(sizzle_t)), 2500) * (0.6 + 0.4 * (rng.random(len(sizzle_t)) > 0.996)) * np.minimum(1, sizzle_t / 0.1) * np.minimum(1, (1.8 - sizzle_t) / 0.4)
    write("cook", normalize(sizzle, 0.6))
    write("flashlight", normalize(clicks([(0.0, 1.0)], 0.08, 2000, 7000, 1800), 0.5))
    write("ping", normalize(bell(note("A5"), 1.2, 2.0, 1.5) + bell(note("E6"), 1.2, 2.0, 1.0) * 0.5, 0.6))
    # vehicles, weather, ui
    pass_t = secs(4.0)
    doppler = 1 + 0.12 * np.tanh((2.0 - pass_t) * 2.2)
    engine = lp(saw(phase_of(62 * doppler)) + saw(phase_of(124.5 * doppler)) * 0.5, 900)
    tires = bp(noise(len(pass_t)), 400, 2200) * 0.6
    write("car_pass", normalize((engine + tires) * np.exp(-((pass_t - 2.0) / 0.9) ** 2), 0.85))
    eng_t = secs(2.0)
    eng = lp(saw(TAU * 58 * eng_t) + saw(TAU * 116 * eng_t) * 0.5 + saw(TAU * 87 * eng_t) * 0.2, 700) * (0.85 + 0.15 * np.sin(TAU * 6 * eng_t))
    write("engine", normalize(eng, 0.6))
    horn_t = secs(0.8)
    horn = lp(np.sign(np.sin(TAU * 410 * horn_t)) + np.sign(np.sin(TAU * 515 * horn_t)), 2500) * hold_env(len(horn_t), 0.65, 0.02, 0.15)
    write("car_horn", normalize(horn, 0.7))
    for i in range(2):
        th_t = secs(5.5)
        crack = hp(noise(len(th_t)), 1500) * np.exp(-th_t * 9) * (1.0 if i == 0 else 0.4)
        rumble = lp(noise(len(th_t)), 180 + i * 60) * (np.exp(-th_t * 0.7) * np.minimum(1, th_t / 0.15)) * (1 + 0.5 * lp(noise(len(th_t)), 3) * 10)
        write(f"thunder_{i + 1}", normalize(add_reverb(crack * 0.6 + rumble * 2.0, 3.0, 0.4, 2000), 0.95))
    write("ui_hover", normalize(np.sin(TAU * 1700 * secs(0.06)) * decay(int(0.06 * SR), 70), 0.22))
    write("ui_click", normalize(clicks([(0.0, 1.0)], 0.12, 1500, 6000, 900) + np.sin(TAU * 660 * secs(0.12)) * decay(int(0.12 * SR), 45) * 0.5, 0.5))
    write("ui_back", normalize(clicks([(0.0, 1.0)], 0.12, 800, 4000, 520) + np.sin(TAU * 440 * secs(0.12)) * decay(int(0.12 * SR), 45) * 0.5, 0.45))
    start = mix(drum(3.5, 75, 33, 1.3, 0.9), gong(55, 3.5) * 0.6)
    write("ui_start", normalize(add_reverb(start, 3.0, 0.4), 0.9))
    night_sting = gong(49, 7.0)
    night_choir = choir(note("C4"), 3.5, "u", 1.5, 2.0)
    night_sting[: len(night_choir)] += night_choir * 0.25
    write("sting_night", normalize(add_reverb(night_sting, 4.0, 0.4), 0.85))
    write("sting_day", normalize(add_reverb(mix(*[offset(bell(note(n), 3.0, 1.0, 1.0, 0.6), i * 0.25) for i, n in enumerate(("D5", "F#5", "A5", "D6"))]), 2.5, 0.35), 0.7))
    lost = np.zeros(int(4.5 * SR))
    for n in ("D3", "Eb3", "A3"):
        s = strings(note(n), 2.5, 1400, 0.01, 1.5)
        lost[: len(s)] += s
    lost = mix(lost, drum(4.5, 80, 30, 1.5, 0.8))
    write("sting_life_lost", normalize(add_reverb(lost, 3.0, 0.4), 0.9))
    over = np.zeros(int(7.0 * SR))
    for i, n in enumerate(("D4", "Bb3", "G3", "D3")):
        s = strings(note(n), 1.4, 1200, 0.1, 1.5)
        st = int(i * 1.3 * SR)
        over[st:st + len(s)] += s[: len(over) - st]
    over = mix(over, offset(gong(41, 4.5), 2.5) * 0.7)
    write("sting_gameover", normalize(add_reverb(over, 3.5, 0.45), 0.9))


def make_ambience() -> None:
    print("Ambience loops")
    L = 24.0
    n = int((L + 2.0) * SR)
    t = np.arange(n) / SR

    # forest by day: gentle leaves + birds
    leaves = np.vstack([hp(lp(noise(n), 5000), 700) for _ in range(2)]) * (0.06 + 0.04 * np.sin(TAU * t / 7.0) ** 2)
    birds = np.zeros((2, n))
    local = np.random.default_rng(5)
    for _ in range(26):
        b = chirp_bird(local.uniform(2600, 5200), int(local.integers(2, 6)), local)
        s = int(local.uniform(0, L) * SR)
        stereo = pan_stereo(b * local.uniform(0.08, 0.2), local.uniform(-0.9, 0.9))
        e = min(n, s + stereo.shape[1])
        birds[:, s:e] += stereo[:, : e - s]
    day = add_reverb(leaves + birds, 1.4, 0.25)
    write("forest_day", crossfade_loop(normalize(day, 0.5), int(L * SR), 1.5), 3)

    # forest by night: crickets + owl + low wind
    night = np.vstack([lp(noise(n), 300) for _ in range(2)]) * 0.05
    for _ in range(5):
        carrier = local.uniform(4200, 5600)
        rate = local.uniform(0.45, 0.8)
        pulses = (np.sin(TAU * 32 * t) > 0.2) * (np.sin(TAU * t / rate * 2) > 0.35) * (np.sin(TAU * t / rate) > 0)
        cricket = np.sin(TAU * carrier * t) * lp(pulses.astype(float), 200) * local.uniform(0.03, 0.06)
        night += pan_stereo(cricket, local.uniform(-0.9, 0.9))
    for at in (5.0, 16.5):
        o = owl_hoot()
        s = int(at * SR)
        night[:, s:s + len(o)] += pan_stereo(o * 0.12, local.uniform(-0.6, 0.6))
    write("forest_night", crossfade_loop(normalize(add_reverb(night, 2.2, 0.35), 0.5), int(L * SR), 1.5), 3)

    # wind
    gust = sum(np.vstack([bp(noise(n), lo, lo * 2.2) for _ in range(2)]) * (0.4 + 0.6 * np.sin(TAU * t / period + phase) ** 2)
               for lo, period, phase in ((150, 9.0, 0.0), (420, 6.5, 1.3), (900, 12.0, 2.1)))
    write("wind", crossfade_loop(normalize(gust, 0.5), int(L * SR), 2.0), 3)

    # snow: soft airy wind with a faint ice shimmer
    snow = np.vstack([bp(noise(n), 900, 3500) for _ in range(2)]) * (0.3 + 0.7 * np.sin(TAU * t / 8.0) ** 2) * 0.5
    snow += np.vstack([hp(noise(n), 7000) for _ in range(2)]) * 0.04
    write("snow", crossfade_loop(normalize(snow, 0.45), int(L * SR), 2.0), 3)

    # rain: wash + individual droplets
    rain = np.vstack([bp(noise(n), 300, 7000) for _ in range(2)]) * 0.25
    drops = np.zeros((2, n))
    for _ in range(1400):
        d = int(0.012 * SR)
        s = int(local.uniform(0, L + 1.9) * SR)
        f = local.uniform(1500, 6000)
        drop = np.sin(TAU * f * np.arange(d) / SR) * np.exp(-np.arange(d) / SR * 400) * local.uniform(0.05, 0.25)
        e = min(n, s + d)
        drops[:, s:e] += pan_stereo(drop[: e - s], local.uniform(-1, 1))
    write("rain", crossfade_loop(normalize(rain + drops, 0.6), int(L * SR), 1.5), 3)

    # fire: roar + pops + hiss (mono, positional)
    Lf = 8.0
    nf = int((Lf + 1.0) * SR)
    tf = np.arange(nf) / SR
    roar = lp(noise(nf), 900) * (0.6 + 0.4 * lp(noise(nf), 4) * 8)
    fire = roar * 0.5 + hp(noise(nf), 4000) * 0.05
    for _ in range(140):
        d = int(local.uniform(0.004, 0.02) * SR)
        s = int(local.uniform(0, Lf + 0.9) * SR)
        pop = bp(noise(d), 1500, 9000) * np.exp(-np.arange(d) / SR * 300) * local.uniform(0.3, 1.2)
        fire[s:s + d] += pop[: nf - s]
    write("fire", crossfade_loop(normalize(fire, 0.7)[None, :], int(Lf * SR), 0.8)[0], 3)


def make_music() -> None:
    print("Music")
    write("music_menu", menu_theme(), 4)
    write("music_day", explore_day(), 4)
    write("music_night", explore_night(), 4)
    write("music_winter", explore_winter(), 4)
    write("music_combat", combat(), 4)
    write("music_results", results_theme(), 4)


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    if which in ("all", "music"):
        make_music()
    if which in ("all", "sfx"):
        make_sfx()
        make_ambience()
    print("Done:", len(list(OUT.glob("*.ogg"))), "Ogg files in", OUT)
