#!/usr/bin/env python3
"""Clean visual verification of the chroma-keyed One-Handed Uzi + upgrade tree."""
from __future__ import annotations

import os
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "art" / "weapons"
OUT = Path("/opt/cursor/artifacts")


def font(size: int) -> ImageFont.ImageFont:
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    ):
        if os.path.isfile(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def load_uzi() -> Image.Image:
    path = ART / "uzi.png"
    if not path.exists():
        raise SystemExit("missing art/weapons/uzi.png — run tools/extract_uzi_sprite.py first")
    return Image.open(path).convert("RGBA")


def card() -> Image.Image:
    img = Image.new("RGB", (1280, 720), (18, 14, 16))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, 1280, 72], fill=(28, 20, 16))
    d.text((36, 18), "ONE-HANDED UZI", font=font(28), fill=(240, 196, 110))
    d.text(
        (36, 48),
        "Chroma-keyed illustrated plate  ·  #00FF00 despilled  ·  small_weapon  ·  Weapons bus",
        font=font(14),
        fill=(180, 160, 120),
    )
    gun = load_uzi()
    # Fit the plate into the left panel without crushing the mag.
    box = (680, 400)
    gun.thumbnail(box, Image.Resampling.LANCZOS)
    gx, gy = 36, 100
    img.paste(gun, (gx, gy), gun)
    # Muzzle flash cue at the barrel.
    mx = gx + gun.width - 8
    my = gy + int(gun.height * 0.20)
    d.ellipse([mx, my - 18, mx + 70, my + 22], fill=(255, 210, 90))
    d.polygon(
        [(mx, my - 8), (mx + 96, my - 22), (mx + 110, my + 12), (mx, my + 10)],
        fill=(255, 160, 40),
    )
    stats = [
        ("Hold", "One-handed (small_weapon aim / fire / reload)"),
        ("Art", "Hand-illustrated, 717×559, linear filter"),
        ("RPM", "1250  (faster than MP5 800)"),
        ("Recoil / spread", "5.2° kick  ·  8.0° spread  ·  1.65 climb / shot"),
        ("Reload", "0.55 s snappy mag-swap  (MP5 1.55 s)"),
        ("Mag / scale", "25 rounds  ·  50 px on-screen (compact SMG presence)"),
    ]
    y = 108
    for k, v in stats:
        d.text((760, y), k, font=font(13), fill=(160, 140, 110))
        d.text((760, y + 18), v, font=font(16), fill=(230, 214, 180))
        y += 48
    d.rectangle([48, 520, 1232, 700], fill=(26, 20, 18))
    d.text((64, 532), "BRANCHING UPGRADES  (Bloons-style 2-1 cap — never 2-2)", font=font(16), fill=(240, 196, 110))
    d.text((64, 568), "CTRL  T1 Compensator", font=font(15), fill=(200, 220, 170))
    d.text((64, 592), "Muzzle brake: spread ×0.55, recoil ×0.65, climb ×0.62", font=font(13), fill=(190, 180, 150))
    d.text((64, 620), "CTRL  T2 Folding Stock", font=font(15), fill=(200, 220, 170))
    d.text((64, 644), "Shoulder the stub stock: recoil almost tamed, RPM ×0.86 tax", font=font(13), fill=(190, 180, 150))
    d.text((640, 568), "SPRAY  T1 Extended Drum", font=font(15), fill=(220, 170, 140))
    d.text((640, 592), "40-round drum, reload ×1.18 — still one hand", font=font(13), fill=(190, 180, 150))
    d.text((640, 620), "SPRAY  T2 Overclocked Bolt", font=font(15), fill=(220, 170, 140))
    d.text((640, 644), "RPM ×1.18, climb ×1.45 — muzzle walks the ceiling", font=font(13), fill=(190, 180, 150))
    d.text((64, 672), "Crosspath: 2-1 or 1-2. Spend career XP (10 / 20). Host syncs ranks over ENet.", font=font(13), fill=(170, 150, 120))
    return img


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    img = card()
    dest = OUT / "one_handed_uzi.png"
    img.save(dest)
    print("wrote", dest)


if __name__ == "__main__":
    main()
