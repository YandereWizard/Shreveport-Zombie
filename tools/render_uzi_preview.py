#!/usr/bin/env python3
"""Clean visual verification of the one-handed Uzi sprite + branching tree."""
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


def px(img: Image.Image, x: int, y: int, w: int, h: int, col: tuple[int, int, int, int]) -> None:
    d = ImageDraw.Draw(img)
    d.rectangle([x, y, x + w - 1, y + h - 1], fill=col)


def draw_uzi(scale: int = 8) -> Image.Image:
    src = Image.new("RGBA", (64, 30), (0, 0, 0, 0))

    def r(x, y, w, h, col):
        px(src, x, y, w, h, col)

    outline = (15, 15, 18, 255)
    steel = (71, 76, 82, 255)
    steel_h = (158, 163, 168, 255)
    steel_d = (36, 38, 41, 255)
    poly = (46, 46, 48, 255)
    mag = (41, 41, 43, 255)
    mag_h = (82, 82, 87, 255)
    r(1, 10, 8, 8, outline)
    r(2, 11, 6, 3, steel_d)
    r(2, 14, 3, 3, poly)
    r(8, 6, 32, 14, outline)
    r(9, 7, 30, 12, steel)
    r(9, 7, 30, 3, steel_h)
    r(11, 11, 20, 2, steel_d)
    for i in range(7):
        r(12 + i * 3, 10, 1, 6, steel_d)
    r(12, 4, 8, 4, outline)
    r(13, 5, 6, 3, steel_d)
    r(14, 4, 3, 2, steel_h)
    r(34, 5, 4, 3, steel_h)
    r(14, 18, 14, 12, outline)
    r(15, 19, 12, 10, mag)
    r(16, 20, 10, 2, mag_h)
    r(16, 24, 10, 2, steel_d)
    r(17, 27, 8, 2, (35, 35, 36, 255))
    r(26, 17, 10, 8, outline)
    r(27, 18, 8, 6, steel_d)
    r(30, 18, 2, 5, steel)
    r(38, 8, 18, 8, outline)
    r(39, 9, 16, 6, steel_d)
    r(39, 9, 16, 2, steel)
    r(48, 8, 3, 2, (20, 20, 23, 255))
    r(52, 8, 3, 2, (20, 20, 23, 255))
    r(56, 9, 6, 5, steel)
    r(58, 10, 4, 3, (20, 20, 23, 255))
    r(42, 7, 3, 2, steel_h)
    ART.mkdir(parents=True, exist_ok=True)
    src.save(ART / "uzi.png")
    return src.resize((64 * scale, 30 * scale), Image.NEAREST)


def card() -> Image.Image:
    img = Image.new("RGB", (1280, 720), (18, 14, 16))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, 1280, 72], fill=(28, 20, 16))
    d.text((36, 18), "ONE-HANDED UZI", font=font(28), fill=(240, 196, 110))
    d.text((36, 48), "Shreveport Zombie  ·  small_weapon  ·  Weapons bus  ·  auto-reload", font=font(14), fill=(180, 160, 120))
    gun = draw_uzi(10)
    gx, gy = 72, 140
    img.paste(gun, (gx, gy), gun)
    d.ellipse([gx + gun.width - 18, gy + 88, gx + gun.width + 70, gy + 148], fill=(255, 210, 90))
    d.polygon(
        [(gx + gun.width - 8, gy + 108), (gx + gun.width + 96, gy + 92), (gx + gun.width + 110, gy + 132), (gx + gun.width - 8, gy + 128)],
        fill=(255, 160, 40),
    )
    stats = [
        ("Hold", "One-handed (small_weapon aim / fire / reload)"),
        ("RPM", "1250  (faster than MP5 800)"),
        ("Recoil / spread", "5.2° kick  ·  8.0° spread  ·  1.65 climb / shot"),
        ("Reload", "0.55 s snappy mag-swap  (MP5 1.55 s)"),
        ("Mag / dmg", "25 rounds  ·  10 dmg  ·  ammo_pistol"),
        ("Range", "540 px  ·  falloff 170 → 0.30"),
    ]
    y = 140
    for k, v in stats:
        d.text((720, y), k, font=font(13), fill=(160, 140, 110))
        d.text((720, y + 18), v, font=font(16), fill=(230, 214, 180))
        y += 52
    d.rectangle([48, 500, 1232, 688], fill=(26, 20, 18))
    d.text((64, 512), "BRANCHING UPGRADES  (Bloons-style 2-1 cap — never 2-2)", font=font(16), fill=(240, 196, 110))
    d.text((64, 548), "CTRL  T1 Compensator", font=font(15), fill=(200, 220, 170))
    d.text((64, 572), "Muzzle brake: spread ×0.55, recoil ×0.65, climb ×0.62", font=font(13), fill=(190, 180, 150))
    d.text((64, 600), "CTRL  T2 Folding Stock", font=font(15), fill=(200, 220, 170))
    d.text((64, 624), "Shoulder the stub stock: recoil almost tamed, RPM ×0.86 tax", font=font(13), fill=(190, 180, 150))
    d.text((640, 548), "SPRAY  T1 Extended Drum", font=font(15), fill=(220, 170, 140))
    d.text((640, 572), "40-round drum, reload ×1.18 — still one hand", font=font(13), fill=(190, 180, 150))
    d.text((640, 600), "SPRAY  T2 Overclocked Bolt", font=font(15), fill=(220, 170, 140))
    d.text((640, 624), "RPM ×1.18, climb ×1.45 — muzzle walks the ceiling", font=font(13), fill=(190, 180, 150))
    d.text((64, 656), "Crosspath: 2-1 or 1-2. Spend career XP (10 / 20). Host syncs ranks over ENet.", font=font(13), fill=(170, 150, 120))
    return img


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    img = card()
    dest = OUT / "one_handed_uzi.png"
    img.save(dest)
    print("wrote", dest)


if __name__ == "__main__":
    main()
