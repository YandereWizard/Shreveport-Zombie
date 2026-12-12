#!/usr/bin/env python3
"""Master CC0 firearm / melee recordings into game-ready WAVs.

Sources live in WEAPON_SFX_SRC (default /tmp/weapon_sfx_src). This script is
idempotent for the committed outputs under audio/sfx/; run_all_tests.py does
not need the raw library. Peak target is -1.0 dBFS (0.891) with no sample at
or above 0.90.
"""
from __future__ import annotations

import math
import os
import struct
import subprocess
import sys
import zipfile

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.environ.get("WEAPON_SFX_SRC", "/tmp/weapon_sfx_src")
OUT = os.path.join(ROOT, "audio", "sfx")
SR = 44100
PEAK = 0.891250938  # -1.0 dBFS
ABS_CAP = 0.889


def ffmpeg_mono(path: str, sr: int = SR) -> np.ndarray:
    raw = subprocess.check_output(
        [
            "ffmpeg",
            "-hide_banner",
            "-loglevel",
            "error",
            "-i",
            path,
            "-ac",
            "1",
            "-ar",
            str(sr),
            "-f",
            "f32le",
            "-",
        ]
    )
    x = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    if x.size == 0:
        raise RuntimeError(f"empty decode: {path}")
    return x


def env(x: np.ndarray, ms: float = 6.0) -> np.ndarray:
    w = max(3, int(SR * ms / 1000.0))
    kernel = np.ones(w, dtype=np.float64) / w
    return np.convolve(np.abs(x), kernel, mode="same")


def first_onset(x: np.ndarray, rel: float = 0.08) -> int:
    e = env(x, 4.0)
    peak = float(np.max(e))
    thr = max(peak * rel, 1e-4)
    idx = int(np.argmax(e > thr))
    return max(0, idx)


def extract_shot(
    x: np.ndarray,
    body_s: float,
    fade_s: float,
    pre_ms: float = 2.5,
    onset_rel: float = 0.10,
) -> np.ndarray:
    onset = first_onset(x, onset_rel)
    pre = int(SR * pre_ms / 1000.0)
    start = max(0, onset - pre)
    n = int(SR * (body_s + fade_s))
    y = x[start : start + n].copy()
    if y.size < int(SR * 0.06):
        y = np.pad(y, (0, int(SR * 0.08) - y.size))
    return apply_fades(y, fade_s, attack_ms=min(pre_ms, 2.0))


def extract_event(x: np.ndarray, dur_s: float, pre_ms: float = 8.0, rel: float = 0.12) -> np.ndarray:
    onset = first_onset(x, rel)
    start = max(0, onset - int(SR * pre_ms / 1000.0))
    n = int(SR * dur_s)
    y = x[start : start + n].copy()
    if y.size < n:
        y = np.pad(y, (0, n - y.size))
    return apply_fades(y, min(0.04, dur_s * 0.25), attack_ms=2.0)


def apply_fades(x: np.ndarray, fade_s: float, attack_ms: float = 1.5) -> np.ndarray:
    y = x.copy()
    a = max(1, int(SR * attack_ms / 1000.0))
    if a < y.size:
        y[:a] *= np.linspace(0.0, 1.0, a)
    f = max(1, int(SR * fade_s))
    if f < y.size:
        y[-f:] *= np.linspace(1.0, 0.0, f)
    else:
        y *= np.linspace(1.0, 0.0, y.size)
    return y


def highpass(x: np.ndarray, hz: float = 45.0) -> np.ndarray:
    """One-pole highpass."""
    rc = 1.0 / (2.0 * math.pi * hz)
    dt = 1.0 / SR
    a = rc / (rc + dt)
    y = np.zeros_like(x)
    prev_x = 0.0
    prev_y = 0.0
    for i, s in enumerate(x):
        prev_y = a * (prev_y + s - prev_x)
        y[i] = prev_y
        prev_x = s
    return y


def low_shelf(x: np.ndarray, gain: float, hz: float = 140.0) -> np.ndarray:
    """Simple low-shelf via one-pole lowpass mix."""
    dt = 1.0 / SR
    rc = 1.0 / (2.0 * math.pi * hz)
    a = dt / (rc + dt)
    lp = np.zeros_like(x)
    acc = 0.0
    for i, s in enumerate(x):
        acc += a * (s - acc)
        lp[i] = acc
    return x + lp * (gain - 1.0)


def pitch_shift(x: np.ndarray, semitones: float) -> np.ndarray:
    if abs(semitones) < 0.01:
        return x
    ratio = 2.0 ** (semitones / 12.0)
    n = max(8, int(round(x.size / ratio)))
    t = np.linspace(0, x.size - 1, n)
    return np.interp(t, np.arange(x.size), x)


def master(x: np.ndarray, peak: float = PEAK) -> np.ndarray:
    y = highpass(x, 40.0)
    # tiny DC block already handled by HP
    p = float(np.max(np.abs(y)))
    if p > 1e-9:
        y = y / p * min(peak, ABS_CAP)
    # hard safety cap — never emit a clipped sample
    y = np.clip(y, -ABS_CAP, ABS_CAP)
    return y.astype(np.float64)


def concat(parts: list[np.ndarray], gap_s: float = 0.035) -> np.ndarray:
    gap = np.zeros(int(SR * gap_s), dtype=np.float64)
    out: list[np.ndarray] = []
    for i, p in enumerate(parts):
        if i:
            out.append(gap)
        out.append(p)
    return np.concatenate(out) if out else np.zeros(int(SR * 0.1))


def write_wav(path: str, samples: np.ndarray, sr: int = SR) -> dict:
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
        f"({20*math.log10(max(peak,1e-9)):6.2f} dBFS)  rms={20*math.log10(max(rms,1e-9)):6.1f} dB  clip={clipped}"
    )
    return {"path": path, "dur": n / sr, "peak": peak, "rms": rms, "clipped": clipped}


def loop_crossfade(x: np.ndarray, fade_s: float = 0.08) -> np.ndarray:
    n = x.size
    f = min(int(SR * fade_s), n // 4)
    y = x.copy()
    ramp = np.linspace(0.0, 1.0, f)
    y[:f] = y[:f] * ramp + y[-f:] * (1.0 - ramp)
    y = y[:-f]
    return y


def need(name: str) -> str:
    path = os.path.join(SRC, name)
    if not os.path.isfile(path):
        raise FileNotFoundError(path)
    return path


def unzip_if_needed() -> None:
    sw = os.path.join(SRC, "swishes.zip")
    if os.path.isfile(sw) and not os.path.isdir(os.path.join(SRC, "swishes")):
        with zipfile.ZipFile(sw) as z:
            z.extractall(SRC)
    wm = os.path.join(SRC, "wood_metal.zip")
    if os.path.isfile(wm) and not os.path.isdir(os.path.join(SRC, "wood_and_metal_vol.2")):
        with zipfile.ZipFile(wm) as z:
            z.extractall(SRC)


def main() -> int:
    unzip_if_needed()
    os.makedirs(OUT, exist_ok=True)

    pistol = extract_shot(ffmpeg_mono(need("X_39P.wav")), 0.28, 0.14, pre_ms=2.0)
    pistol = low_shelf(pistol, 0.92, 90.0)  # keep 9mm crack, not boom

    revolver = extract_shot(ffmpeg_mono(need("V_27P.wav")), 0.42, 0.22, pre_ms=2.0)
    magnum_body = extract_shot(ffmpeg_mono(need("A_42P.wav")), 0.38, 0.20, pre_ms=2.0)
    revolver = pitch_shift(revolver, -2.5)
    revolver = low_shelf(revolver, 1.55, 120.0)
    n = min(revolver.size, magnum_body.size)
    revolver[:n] += magnum_body[:n] * 0.28

    shotgun = extract_shot(ffmpeg_mono(need("O_21P.wav")), 0.55, 0.28, pre_ms=2.0)
    winch = extract_shot(ffmpeg_mono(need("K_22P.wav")), 0.40, 0.22, pre_ms=2.0)
    n = min(shotgun.size, winch.size)
    shotgun[:n] += winch[:n] * 0.22
    shotgun = low_shelf(shotgun, 1.35, 90.0)

    ar = extract_shot(ffmpeg_mono(need("D_32P.wav")), 0.09, 0.07, pre_ms=1.8, onset_rel=0.14)
    ar = low_shelf(ar, 0.85, 110.0)

    rifle = extract_shot(ffmpeg_mono(need("W_29P.wav")), 0.70, 0.32, pre_ms=2.2)
    thirty_ought = extract_shot(ffmpeg_mono(need("B_24P.wav")), 0.55, 0.28, pre_ms=2.0)
    n = min(rifle.size, thirty_ought.size)
    rifle[:n] += thirty_ought[:n] * 0.18
    rifle = low_shelf(rifle, 1.45, 100.0)

    mp5 = extract_shot(ffmpeg_mono(need("G_31P.wav")), 0.07, 0.05, pre_ms=1.6, onset_rel=0.16)
    mp5 = low_shelf(mp5, 0.80, 130.0)

    # Reloads — real mechanical recordings, concatenated.
    pistol_reload = concat(
        [
            extract_event(ffmpeg_mono(need("X_5.wav")), 0.28),
            extract_event(ffmpeg_mono(need("X_4.wav")), 0.32),
            extract_event(ffmpeg_mono(need("X_23.wav")), 0.30),
        ],
        0.04,
    )
    revolver_reload = concat(
        [
            extract_event(ffmpeg_mono(need("V_0.wav")), 0.28, rel=0.18),
            extract_event(ffmpeg_mono(need("V_2.wav")), 0.42, rel=0.10),
            extract_event(ffmpeg_mono(need("V_1.wav")), 0.26, rel=0.16),
        ],
        0.05,
    )
    shotgun_reload = concat(
        [
            extract_event(ffmpeg_mono(need("O_3.wav")), 0.38, rel=0.10),
            extract_event(ffmpeg_mono(need("O_6.wav")), 0.36, rel=0.10),
        ],
        0.05,
    )
    ar_reload = concat(
        [
            extract_event(ffmpeg_mono(need("D_5.wav")), 0.28),
            extract_event(ffmpeg_mono(need("D_4.wav")), 0.32),
            extract_event(ffmpeg_mono(need("D_14.wav")), 0.26),
        ],
        0.04,
    )
    rifle_reload = concat(
        [
            extract_event(ffmpeg_mono(need("W_4.wav")), 0.32, rel=0.10),
            extract_event(ffmpeg_mono(need("W_16.wav")), 0.55, rel=0.10),
        ],
        0.05,
    )
    mp5_reload = concat(
        [
            extract_event(ffmpeg_mono(need("G_9.wav")), 0.26, rel=0.10),
            extract_event(ffmpeg_mono(need("G_8.wav")), 0.30, rel=0.10),
            extract_event(ffmpeg_mono(need("G_2.wav")), 0.28, rel=0.12),
        ],
        0.04,
    )

    unzip_if_needed()
    swish_path = os.path.join(SRC, "swishes", "swish-9.wav")
    if not os.path.isfile(swish_path):
        swish_path = os.path.join(SRC, "swishes", "swish-7.wav")
    wood_path = os.path.join(SRC, "wood_and_metal_vol.2", "wood8.aif")
    if not os.path.isfile(wood_path):
        wood_path = os.path.join(SRC, "wood_and_metal_vol.2", "wood4.aif")
    swing = extract_shot(ffmpeg_mono(swish_path), 0.14, 0.08, pre_ms=4.0, onset_rel=0.12)
    impact = extract_shot(ffmpeg_mono(wood_path), 0.12, 0.10, pre_ms=2.0, onset_rel=0.15)
    bat = np.zeros(int(SR * 0.28), dtype=np.float64)
    bat[: swing.size] += swing
    off = int(SR * 0.055)
    bat[off : off + impact.size] += impact * 0.95

    saw3 = ffmpeg_mono(need("Chainsaw_3.ogg"))
    saw6 = ffmpeg_mono(need("Chainsaw_6.ogg"))
    # Stable mid-section buzz; mix both field recordings.
    a = saw3[int(SR * 3.5) : int(SR * 5.4)]
    b = saw6[int(SR * 4.0) : int(SR * 5.9)]
    n = min(a.size, b.size)
    buzz = a[:n] * 0.62 + b[:n] * 0.55
    buzz = loop_crossfade(low_shelf(buzz, 1.15, 90.0), 0.09)

    jobs = {
        "gun_pistol": (pistol, 0.86),
        "gun_revolver": (revolver, 0.889),
        "gun_shotgun": (shotgun, 0.889),
        "gun_ar": (ar, 0.78),
        "gun_rifle": (rifle, 0.889),
        "gun_mp5": (mp5, 0.70),
        "reload_pistol": (pistol_reload, 0.72),
        "reload_revolver": (revolver_reload, 0.70),
        "reload_shotgun": (shotgun_reload, 0.74),
        "reload_ar": (ar_reload, 0.72),
        "reload_rifle": (rifle_reload, 0.74),
        "reload_mp5": (mp5_reload, 0.70),
        "bat_swing": (bat, 0.58),
        "chainsaw_buzz": (buzz, 0.52),
    }
    stats = {}
    for name, (sig, peak) in jobs.items():
        stats[name] = write_wav(os.path.join(OUT, f"{name}.wav"), master(sig, peak))
    # Generic reload fallback = pistol mag (keeps existing play("reload") working).
    stats["reload"] = write_wav(os.path.join(OUT, "reload.wav"), master(pistol_reload, 0.70))

    bad = [k for k, v in stats.items() if v["clipped"] or v["peak"] >= 0.90 or v["dur"] < 0.05]
    if bad:
        print("FAILED quality gate", bad, file=sys.stderr)
        return 1
    print("weapon audio master ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
