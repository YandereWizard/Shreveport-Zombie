#!/usr/bin/env python3
"""Derive one-handed Uzi SFX from the committed CC0 MP5 masters.

Pitch-shifts and shortens the Carl Gustav M45 9mm SMG shot / mag cycle into a
snappier Micro-Uzi one-shot + mag-swap. Peak-capped like master_weapon_audio.py.
"""
from __future__ import annotations

import math
import os
import struct
import wave

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SFX = os.path.join(ROOT, "audio", "sfx")
ABS_CAP = 0.889
SR_OUT = 44100


def read_wav(path: str) -> tuple[np.ndarray, int]:
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        sw = w.getsampwidth()
        n = w.getnframes()
        raw = w.readframes(n)
    if sw != 2:
        raise RuntimeError(f"expected 16-bit PCM: {path}")
    x = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    return x, sr


def resample(x: np.ndarray, src: int, dst: int) -> np.ndarray:
    if src == dst:
        return x
    n = max(8, int(round(x.size * dst / src)))
    t = np.linspace(0, x.size - 1, n)
    return np.interp(t, np.arange(x.size), x)


def pitch_shift(x: np.ndarray, semitones: float) -> np.ndarray:
    ratio = 2.0 ** (semitones / 12.0)
    n = max(8, int(round(x.size / ratio)))
    t = np.linspace(0, x.size - 1, n)
    return np.interp(t, np.arange(x.size), x)


def highpass(x: np.ndarray, hz: float, sr: int) -> np.ndarray:
    rc = 1.0 / (2.0 * math.pi * hz)
    dt = 1.0 / sr
    a = rc / (rc + dt)
    y = np.zeros_like(x)
    prev_x = 0.0
    prev_y = 0.0
    for i, s in enumerate(x):
        prev_y = a * (prev_y + s - prev_x)
        y[i] = prev_y
        prev_x = s
    return y


def apply_fades(x: np.ndarray, fade_s: float, attack_ms: float, sr: int) -> np.ndarray:
    y = x.copy()
    a = max(1, int(sr * attack_ms / 1000.0))
    if a < y.size:
        y[:a] *= np.linspace(0.0, 1.0, a)
    f = max(1, int(sr * fade_s))
    if f < y.size:
        y[-f:] *= np.linspace(1.0, 0.0, f)
    return y


def master(x: np.ndarray, peak: float, sr: int) -> np.ndarray:
    y = highpass(x, 55.0, sr)
    p = float(np.max(np.abs(y)))
    if p > 1e-9:
        y = y / p * min(peak, ABS_CAP)
    return np.clip(y, -ABS_CAP, ABS_CAP)


def write_wav(path: str, samples: np.ndarray, sr: int = SR_OUT) -> dict:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    y = np.clip(samples, -ABS_CAP, ABS_CAP)
    peak = float(np.max(np.abs(y)))
    rms = float(np.sqrt(np.mean(y * y)))
    clipped = int(np.sum(np.abs(y) >= 0.98))
    pcm = np.clip(np.round(y * 32767.0), -32767, 32767).astype(np.int16)
    with open(path, "wb") as f:
        n = pcm.size
        f.write(b"RIFF")
        f.write(struct.pack("<I", 36 + n * 2))
        f.write(b"WAVEfmt ")
        f.write(struct.pack("<IHHIIHH", 16, 1, 1, sr, sr * 2, 2, 16))
        f.write(b"data")
        f.write(struct.pack("<I", n * 2))
        f.write(pcm.tobytes())
    print(
        f"wrote {os.path.basename(path):22s}  dur={n/sr:5.3f}s  peak={peak:.3f} "
        f"({20*math.log10(max(peak,1e-9)):6.2f} dBFS)  clip={clipped}"
    )
    return {"dur": n / sr, "peak": peak, "clipped": clipped}


def trim_onset(x: np.ndarray, sr: int, pre_ms: float = 1.8) -> np.ndarray:
    e = np.convolve(np.abs(x), np.ones(max(3, int(sr * 0.004))) / max(3, int(sr * 0.004)), mode="same")
    thr = float(np.max(e)) * 0.10
    idx = int(np.argmax(e > thr))
    start = max(0, idx - int(sr * pre_ms / 1000.0))
    return x[start:]


def synth_uzi_shot(sr: int = SR_OUT) -> np.ndarray:
    """Fallback if the MP5 master is missing: snappy 9mm open-bolt pop."""
    rng = np.random.RandomState(41)
    n = int(sr * 0.095)
    t = np.arange(n) / sr
    noise = rng.randn(n)
    acc = 0.0
    lp = np.zeros(n)
    for i, s in enumerate(noise):
        acc += 0.38 * (s - acc)
        lp[i] = acc
    e = np.exp(-t * 62.0)
    crack = np.sin(2 * math.pi * 2350 * t) * np.exp(-t * 140)
    rumble = np.sin(2 * math.pi * 165 * t) * e
    click = np.sin(2 * math.pi * 4200 * t) * np.exp(-t * 220)
    return (lp * 0.50 + rumble * 0.32 + crack * 0.42 + click * 0.18) * e


def synth_uzi_reload(sr: int = SR_OUT) -> np.ndarray:
    rng = np.random.RandomState(7)
    parts = []
    for hz, ms, gap in ((980, 55, 0.03), (420, 70, 0.028), (1350, 45, 0.0)):
        n = int(sr * ms / 1000.0)
        t = np.arange(n) / sr
        click = np.sin(2 * math.pi * hz * t) * np.exp(-t * 38)
        nse = rng.randn(n) * 0.18 * np.exp(-t * 40)
        parts.append(click * 0.45 + nse)
        if gap:
            parts.append(np.zeros(int(sr * gap)))
    return np.concatenate(parts)


def main() -> int:
    mp5_path = os.path.join(SFX, "gun_mp5.wav")
    reload_path = os.path.join(SFX, "reload_mp5.wav")
    if os.path.isfile(mp5_path):
        shot, sr = read_wav(mp5_path)
        shot = resample(shot, sr, SR_OUT)
        shot = trim_onset(shot, SR_OUT, 1.6)
        shot = pitch_shift(shot, 3.5)
        n = int(SR_OUT * 0.11)
        if shot.size > n:
            shot = shot[:n]
        shot = apply_fades(shot, 0.045, 1.4, SR_OUT)
    else:
        shot = apply_fades(synth_uzi_shot(), 0.04, 1.4, SR_OUT)
    if os.path.isfile(reload_path):
        rel, sr = read_wav(reload_path)
        rel = resample(rel, sr, SR_OUT)
        rel = trim_onset(rel, SR_OUT, 4.0)
        rel = pitch_shift(rel, 2.0)
        # Snappy mag-swap: keep the mechanical phrase, drop the long tail.
        keep = min(rel.size, int(SR_OUT * 0.48))
        rel = rel[:keep]
        rel = apply_fades(rel, 0.04, 2.0, SR_OUT)
    else:
        rel = apply_fades(synth_uzi_reload(), 0.03, 2.0, SR_OUT)
    s1 = write_wav(os.path.join(SFX, "gun_uzi.wav"), master(shot, 0.70, SR_OUT))
    s2 = write_wav(os.path.join(SFX, "reload_uzi.wav"), master(rel, 0.72, SR_OUT))
    bad = [k for k, v in (("gun_uzi", s1), ("reload_uzi", s2)) if v["clipped"] or v["peak"] >= 0.90 or v["dur"] < 0.05]
    if bad:
        print("FAILED quality gate", bad)
        return 1
    print("uzi audio ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
