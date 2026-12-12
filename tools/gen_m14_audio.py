#!/usr/bin/env python3
"""Derive punchy 7.62 M14 fire/reload WAVs from in-repo CC0 masters.

Sources are already-mastered excerpts of The Free Firearm Sound Library
(CC0): gun_rifle.wav (.30-06 class) and reload_ar.wav (steel box mag).
Output peaks stay under 0.90 so the Weapons bus limiter stays clean.
"""
from __future__ import annotations

import math
import os
import struct
import wave

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SFX = os.path.join(ROOT, "audio", "sfx")
ABS_CAP = 0.889
PEAK = 0.86


def read_wav(path: str) -> tuple[int, list[float]]:
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        nch = w.getnchannels()
        sw = w.getsampwidth()
        n = w.getnframes()
        raw = w.readframes(n)
    if sw != 2:
        raise RuntimeError(f"need 16-bit pcm: {path}")
    samples: list[float] = []
    for i in range(0, len(raw), 2 * nch):
        v = struct.unpack_from("<h", raw, i)[0] / 32767.0
        samples.append(v)
    return sr, samples


def write_wav(path: str, samples: list[float], sr: int) -> dict:
    peak = max((abs(s) for s in samples), default=0.0)
    clipped = sum(1 for s in samples if abs(s) >= 0.98)
    pcm = b"".join(
        struct.pack("<h", max(-32767, min(32767, int(s * 32767.0)))) for s in samples
    )
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm)
    dur = len(samples) / float(sr)
    print(f"wrote {os.path.basename(path):22s}  dur={dur:5.3f}s  peak={peak:.3f}  clip={clipped}")
    return {"dur": dur, "peak": peak, "clipped": clipped}


def resample(x: list[float], ratio: float) -> list[float]:
    if abs(ratio - 1.0) < 1e-4:
        return list(x)
    n = max(8, int(round(len(x) / ratio)))
    out = []
    last = len(x) - 1
    for i in range(n):
        src = i * ratio
        lo = int(src)
        hi = min(lo + 1, last)
        t = src - lo
        out.append(x[lo] * (1.0 - t) + x[hi] * t)
    return out


def fade(x: list[float], attack_ms: float, fade_ms: float, sr: int) -> list[float]:
    y = list(x)
    a = max(1, int(sr * attack_ms / 1000.0))
    f = max(1, int(sr * fade_ms / 1000.0))
    if a < len(y):
        for i in range(a):
            y[i] *= i / float(a)
    if f < len(y):
        for i in range(f):
            y[-1 - i] *= i / float(f)
    return y


def normalize(x: list[float], peak: float = PEAK) -> list[float]:
    p = max((abs(s) for s in x), default=0.0)
    if p < 1e-9:
        return x
    g = min(peak, ABS_CAP) / p
    return [max(-ABS_CAP, min(ABS_CAP, s * g)) for s in x]


def highpass(x: list[float], sr: int, hz: float = 40.0) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * hz)
    dt = 1.0 / sr
    a = rc / (rc + dt)
    y = []
    prev_x = 0.0
    prev_y = 0.0
    for s in x:
        prev_y = a * (prev_y + s - prev_x)
        y.append(prev_y)
        prev_x = s
    return y


def low_shelf(x: list[float], sr: int, gain: float, hz: float = 110.0) -> list[float]:
    dt = 1.0 / sr
    rc = 1.0 / (2.0 * math.pi * hz)
    a = dt / (rc + dt)
    acc = 0.0
    out = []
    for s in x:
        acc += a * (s - acc)
        out.append(s + acc * (gain - 1.0))
    return out


def main() -> int:
    rifle_sr, rifle = read_wav(os.path.join(SFX, "gun_rifle.wav"))
    ar_sr, ar_reload = read_wav(os.path.join(SFX, "reload_ar.wav"))
    # Shorten the .30-06 boom into a punchy 7.62 semi-auto crack (~0.38s).
    body = int(rifle_sr * 0.38)
    shot = rifle[:body] if len(rifle) > body else rifle + [0.0] * (body - len(rifle))
    shot = resample(shot, 1.06)  # slight pitch up vs hunting rifle
    shot = highpass(shot, rifle_sr, 38.0)
    shot = low_shelf(shot, rifle_sr, 1.28, 95.0)
    shot = fade(shot, 1.6, 80.0, rifle_sr)
    shot = normalize(shot, 0.86)

    # Box-mag cycle: keep AR mag handling, trim a hair so it fits M14 reload_seconds.
    mag = ar_reload
    if ar_sr != rifle_sr:
        mag = resample(mag, ar_sr / float(rifle_sr))
    mag_n = min(len(mag), int(rifle_sr * 1.55))
    mag = mag[:mag_n]
    mag = highpass(mag, rifle_sr, 50.0)
    mag = fade(mag, 4.0, 60.0, rifle_sr)
    mag = normalize(mag, 0.72)

    stats = {
        "gun_m14": write_wav(os.path.join(SFX, "gun_m14.wav"), shot, rifle_sr),
        "reload_m14": write_wav(os.path.join(SFX, "reload_m14.wav"), mag, rifle_sr),
    }
    bad = [k for k, v in stats.items() if v["clipped"] or v["peak"] >= 0.90 or v["dur"] < 0.05]
    if bad:
        print("FAILED quality gate", bad)
        return 1
    print("m14 audio ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
