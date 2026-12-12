#!/usr/bin/env python3
"""Procedural horror WAV generator for Shreveport Zombie Survival.

Weapon fire/reload/bat/chainsaw files are recorded CC0/PD assets. This script
leaves them alone when they already exist (see tools/master_weapon_audio.py and
docs/AUDIO_CREDITS.md).
"""
from __future__ import annotations

import math
import os
import random
import struct
import wave

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "audio", "sfx")
SR = 22050


def write_wav(path: str, samples: list[float], sr: int = SR) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        frames = b"".join(
            struct.pack("<h", max(-32767, min(32767, int(s * 32767)))) for s in samples
        )
        w.writeframes(frames)


def env(i: int, n: int, attack: float = 0.01) -> float:
    a = int(n * attack)
    if i < a:
        return i / max(a, 1)
    return 1.0 - (i - a) / max(n - a, 1)


def noise(n: int, amp: float = 1.0, rng: random.Random | None = None) -> list[float]:
    r = rng or random.Random(1)
    return [(r.random() * 2 - 1) * amp for _ in range(n)]


def lowpass(x: list[float], alpha: float) -> list[float]:
    y = []
    acc = 0.0
    for s in x:
        acc = acc + alpha * (s - acc)
        y.append(acc)
    return y


def gun(seed: int, ms: int, rumble: float, crack: float) -> list[float]:
    rng = random.Random(seed)
    n = int(SR * ms / 1000)
    s = noise(n, 1.0, rng)
    s = lowpass(s, 0.35)
    out = []
    for i, v in enumerate(s):
        t = i / SR
        e = math.exp(-t * 28)
        tone = math.sin(2 * math.pi * rumble * t) * e
        click = math.sin(2 * math.pi * crack * t) * math.exp(-t * 90)
        out.append((v * 0.7 + tone * 0.5 + click * 0.35) * e)
    peak = max(1e-6, max(abs(v) for v in out))
    return [v / peak * 0.85 for v in out]


def groan(seed: int, ms: int = 700, base_hz: float = 70.0) -> list[float]:
    rng = random.Random(seed)
    n = int(SR * ms / 1000)
    s = lowpass(noise(n, 1.0, rng), 0.08)
    out = []
    for i, v in enumerate(s):
        t = i / SR
        wobble = base_hz + 18 * math.sin(2 * math.pi * 2.2 * t)
        tone = math.sin(2 * math.pi * wobble * t) * 0.5
        e = env(i, n, 0.12)
        out.append((v * 0.55 + tone) * e * 0.7)
    return out


def groan_fat(seed: int = 12) -> list[float]:
    """Lower, slower rumble for the fat / heavyset walker."""
    return groan(seed, ms=920, base_hz=46.0)


def scream(seed: int) -> list[float]:
    rng = random.Random(seed)
    n = int(SR * 0.45)
    out = []
    for i in range(n):
        t = i / SR
        f = 380 + 90 * math.sin(2 * math.pi * 7 * t)
        v = math.sin(2 * math.pi * f * t) + 0.3 * (rng.random() * 2 - 1)
        out.append(v * math.exp(-t * 4) * 0.55)
    return out


def bang() -> list[float]:
    n = int(SR * 0.18)
    rng = random.Random(3)
    s = lowpass(noise(n, 1, rng), 0.2)
    return [s[i] * math.exp(-i / SR * 22) * 0.9 for i in range(n)]


def pager() -> list[float]:
    out: list[float] = []
    for hz in (1200, 900, 1200):
        n = int(SR * 0.07)
        for i in range(n):
            t = i / SR
            out.append(math.sin(2 * math.pi * hz * t) * math.exp(-t * 18) * 0.45)
        out.extend([0.0] * int(SR * 0.05))
    return out


def radio_static() -> list[float]:
    rng = random.Random(11)
    n = int(SR * 0.8)
    s = lowpass(noise(n, 0.5, rng), 0.45)
    for i in range(n):
        if rng.random() < 0.01:
            s[i] += (rng.random() * 2 - 1) * 0.4
    return s


def reload() -> list[float]:
    out: list[float] = []
    rng = random.Random(4)
    for hz, ms in ((900, 40), (400, 60), (1200, 30)):
        n = int(SR * ms / 1000)
        for i in range(n):
            t = i / SR
            out.append(
                (math.sin(2 * math.pi * hz * t) * 0.3 + (rng.random() * 2 - 1) * 0.15)
                * math.exp(-t * 40)
            )
        out.extend([0.0] * int(SR * 0.04))
    return out


def smg() -> list[float]:
    rng = random.Random(17)
    n = int(SR * 0.055)
    s = lowpass(noise(n, 1.0, rng), 0.42)
    out = []
    for i, v in enumerate(s):
        t = i / SR
        e = math.exp(-t * 55)
        crack = math.sin(2 * math.pi * 2100 * t) * math.exp(-t * 120)
        rumble = math.sin(2 * math.pi * 140 * t) * e
        out.append((v * 0.55 + rumble * 0.35 + crack * 0.4) * e)
    peak = max(1e-6, max(abs(v) for v in out))
    return [v / peak * 0.78 for v in out]


def chainsaw_buzz() -> list[float]:
    rng = random.Random(23)
    n = int(SR * 0.36)
    s = lowpass(noise(n, 0.9, rng), 0.18)
    out = []
    for i, v in enumerate(s):
        t = i / SR
        grind = math.sin(2 * math.pi * (88 + 12 * math.sin(2 * math.pi * 28 * t)) * t)
        teeth = math.sin(2 * math.pi * 340 * t) * 0.35
        out.append((v * 0.55 + grind * 0.5 + teeth) * 0.55)
    peak = max(1e-6, max(abs(v) for v in out))
    return [v / peak * 0.62 for v in out]


def bat() -> list[float]:
    n = int(SR * 0.16)
    out = []
    for i in range(n):
        t = i / SR
        out.append(math.sin(2 * math.pi * (180 + t * 400) * t) * math.exp(-t * 16) * 0.5)
    return out


def hit(high: bool) -> list[float]:
    n = int(SR * 0.08)
    hz = 1100 if high else 220
    return [math.sin(2 * math.pi * hz * i / SR) * math.exp(-i / SR * 50) * 0.6 for i in range(n)]


def helmet() -> list[float]:
    n = int(SR * 0.2)
    rng = random.Random(8)
    s = noise(n, 0.5, rng)
    out = []
    for i, v in enumerate(s):
        t = i / SR
        out.append((v + math.sin(2 * math.pi * 640 * t) * 0.4) * math.exp(-t * 12) * 0.7)
    return out


def vest_ricochet() -> list[float]:
    """Metallic / kevlar thud with a bright spark click — no wet flesh."""
    n = int(SR * 0.14)
    rng = random.Random(11)
    s = noise(n, 0.55, rng)
    out = []
    for i, v in enumerate(s):
        t = i / SR
        ping = math.sin(2 * math.pi * 1840 * t) * math.exp(-t * 38)
        thud = math.sin(2 * math.pi * 140 * t) * math.exp(-t * 22)
        out.append((v * 0.35 + ping * 0.55 + thud * 0.45) * 0.8)
    peak = max(1e-6, max(abs(v) for v in out))
    return [v / peak * 0.72 for v in out]


def breach() -> list[float]:
    n = int(SR * 0.7)
    rng = random.Random(9)
    s = lowpass(noise(n, 1, rng), 0.12)
    return [s[i] * math.exp(-i / SR * 5) * 0.85 for i in range(n)]


def reel_spin() -> list[float]:
    """Subtle mechanical slot-reel click — no coin cascade."""
    rng = random.Random(17)
    n = int(SR * 0.32)
    out = []
    for i in range(n):
        t = i / SR
        e = math.exp(-t * 9.0)
        tick = math.sin(2 * math.pi * (18 + 4 * math.sin(2 * math.pi * 12 * t)) * t)
        click = math.sin(2 * math.pi * 920 * t) * math.exp(-t * 40)
        rumble = math.sin(2 * math.pi * 140 * t) * 0.22
        nse = (rng.random() * 2 - 1) * 0.12 * e
        out.append((tick * 0.28 + click * 0.22 + rumble + nse) * e * 0.55)
    peak = max(1e-6, max(abs(v) for v in out))
    return [v / peak * 0.7 for v in out]


def ambience() -> list[float]:
    rng = random.Random(21)
    n = int(SR * 2.4)
    s = lowpass(noise(n, 0.35, rng), 0.04)
    out = []
    for i, v in enumerate(s):
        t = i / SR
        drone = math.sin(2 * math.pi * 48 * t) * 0.12
        out.append((v + drone) * 0.5)
    return out


# Recorded CC0/PD weapon assets — never overwrite with the synth fallback.
RECORDED_SFX = {
    "gun_pistol",
    "gun_revolver",
    "gun_rifle",
    "gun_mosin",
    "gun_shotgun",
    "gun_ar",
    "gun_mp5",
    "chainsaw_buzz",
    "bat_swing",
    "reload",
    "reload_pistol",
    "reload_revolver",
    "reload_shotgun",
    "reload_rifle",
    "reload_mosin",
    "bolt_mosin",
    "reload_ar",
    "reload_mp5",
}


def read_wav(path: str) -> tuple[list[float], int]:
    with wave.open(path, "r") as w:
        sr = w.getframerate()
        nch = w.getnchannels()
        sw = w.getsampwidth()
        raw = w.readframes(w.getnframes())
    samples: list[float] = []
    if sw == 2:
        step = 2 * nch
        for i in range(0, len(raw) - 1, step):
            v = int.from_bytes(raw[i : i + 2], "little", signed=True)
            samples.append(v / 32768.0)
    else:
        samples = [0.0]
    return samples, sr


def resample(samples: list[float], ratio: float) -> list[float]:
    if ratio <= 0.01 or not samples:
        return samples
    n = max(8, int(round(len(samples) / ratio)))
    out: list[float] = []
    last = len(samples) - 1
    for i in range(n):
        src = i * ratio
        a = int(src)
        b = min(a + 1, last)
        t = src - a
        out.append(samples[a] * (1.0 - t) + samples[b] * t)
    return out


def peak_norm(samples: list[float], peak: float = 0.86) -> list[float]:
    p = max((abs(v) for v in samples), default=1e-6)
    scale = peak / p
    return [max(-0.889, min(0.889, v * scale)) for v in samples]


def mosin_from_recorded() -> dict[str, list[float]] | None:
    """Layer/pitch the existing CC0 hunting-rifle recordings into a Mosin set."""
    rifle_path = os.path.join(OUT, "gun_rifle.wav")
    reload_path = os.path.join(OUT, "reload_rifle.wav")
    if not (os.path.isfile(rifle_path) and os.path.isfile(reload_path)):
        return None
    rifle, sr = read_wav(rifle_path)
    reload_s, _sr2 = read_wav(reload_path)
    # Thunderous 7.62×54R: pitch down ~2 st, extra rumble, longer tail.
    body = resample(rifle, 2 ** (-2.2 / 12.0))
    rumble = lowpass(body, 0.12)
    n = max(len(body), int(sr * 1.15))
    fire: list[float] = []
    for i in range(n):
        t = i / sr
        v = body[i] if i < len(body) else 0.0
        r = rumble[i] if i < len(rumble) else 0.0
        tail = math.exp(-t * 2.4)
        boom = math.sin(2 * math.pi * 48 * t) * math.exp(-t * 6.5) * 0.28
        fire.append((v * 0.82 + r * 0.55 + boom) * (0.55 + 0.45 * tail))
    # Mechanical bolt: first click of the Tikka bolt cycle, pitched.
    bolt_src = resample(reload_s[: int(len(reload_s) * 0.42)], 0.92)
    bolt: list[float] = []
    for i, v in enumerate(bolt_src):
        t = i / sr
        click = math.sin(2 * math.pi * 920 * t) * math.exp(-t * 28) * 0.18
        bolt.append(v * 0.9 + click)
    bolt.extend([0.0] * int(sr * 0.04))
    # Stripper-clip: bolt + pause + clip shove + second bolt.
    clip = list(bolt)
    clip.extend([0.0] * int(sr * 0.12))
    shove = resample(reload_s, 1.05)
    clip.extend(shove)
    clip.extend([0.0] * int(sr * 0.08))
    clip.extend(bolt)
    return {
        "gun_mosin": peak_norm(fire, 0.86),
        "bolt_mosin": peak_norm(bolt, 0.74),
        "reload_mosin": peak_norm(clip, 0.76),
    }


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    pairs = {
        "gun_pistol": gun(1, 90, 95, 1800),
        "gun_revolver": gun(2, 130, 70, 1400),
        "gun_rifle": gun(3, 150, 55, 2100),
        "gun_shotgun": gun(4, 180, 48, 900),
        "gun_ar": gun(5, 55, 110, 1900),
        "gun_mp5": smg(),
        "chainsaw_buzz": chainsaw_buzz(),
        "bat_swing": bat(),
        "reload": reload(),
        "groan": groan(6),
        "groan_fat": groan_fat(),
        "scream": scream(7),
        "bang": bang(),
        "pager": pager(),
        "radio_static": radio_static(),
        "hit_body": hit(False),
        "hit_head": hit(True),
        "helmet_break": helmet(),
        "vest_ricochet": vest_ricochet(),
        "breach": breach(),
        "night_ambience": ambience(),
        "reel_spin": reel_spin(),
    }
    for name, samples in pairs.items():
        path = os.path.join(OUT, f"{name}.wav")
        if name in RECORDED_SFX and os.path.isfile(path):
            print("keep recorded", path)
            continue
        write_wav(path, samples)
        print("wrote", path)
    mosin = mosin_from_recorded()
    if mosin:
        for name, samples in mosin.items():
            path = os.path.join(OUT, f"{name}.wav")
            if os.path.isfile(path):
                print("keep recorded", path)
                continue
            write_wav(path, samples, sr=44100)
            print("wrote", path)
    else:
        rng = random.Random(31)
        n = int(SR * 0.22)
        fire = gun(9, 220, 42, 1600)
        bolt: list[float] = []
        for hz, ms in ((620, 50), (280, 70), (980, 40)):
            m = int(SR * ms / 1000)
            for i in range(m):
                t = i / SR
                bolt.append(
                    (math.sin(2 * math.pi * hz * t) * 0.32 + (rng.random() * 2 - 1) * 0.12)
                    * math.exp(-t * 32)
                )
            bolt.extend([0.0] * int(SR * 0.03))
        clip = list(bolt) + [0.0] * int(SR * 0.1) + reload()
        for name, samples in {"gun_mosin": fire, "bolt_mosin": bolt, "reload_mosin": clip}.items():
            path = os.path.join(OUT, f"{name}.wav")
            if os.path.isfile(path):
                print("keep recorded", path)
                continue
            write_wav(path, samples)
            print("wrote", path)


if __name__ == "__main__":
    main()
