#!/usr/bin/env python3
"""Gritty original 2D art for Shreveport Zombie Survival."""
from __future__ import annotations

import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..")
ART = os.path.join(ROOT, "art")
rng = random.Random(13)


def save(img: Image.Image, rel: str) -> None:
    path = os.path.join(ART, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("wrote", path)


def dirt(img: Image.Image, amount: int = 800) -> None:
    px = img.load()
    w, h = img.size
    for _ in range(amount):
        x, y = rng.randrange(w), rng.randrange(h)
        r, g, b, a = px[x, y]
        d = rng.randint(-12, 8)
        px[x, y] = (max(0, r + d), max(0, g + d), max(0, b + d), a)


def night_bg(name: str, commercial: bool = False) -> Image.Image:
    w, h = 1600, 720
    img = Image.new("RGBA", (w, h), (10, 8, 12, 255))
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / h
        if commercial:
            col = (
                int(8 + t * 18),
                int(7 + t * 12),
                int(12 + t * 10),
            )
        else:
            col = (
                int(9 + t * 22),
                int(8 + t * 10),
                int(14 + t * 8),
            )
        d.line([(0, y), (w, y)], fill=col + (255,))
    # distant roofs
    for i, x in enumerate([40, 220, 620, 780, 960, 1180]):
        hh = 140 + (i * 17) % 50
        d.rectangle([x, 560 - hh, x + 140, 560], fill=(38, 28, 22, 255))
        d.polygon([(x - 8, 560 - hh), (x + 70, 560 - hh - 28), (x + 148, 560 - hh)], fill=(22, 18, 16, 255))
        for wx in range(2):
            bx, by = x + 18 + wx * 48, 560 - hh + 36
            d.rectangle([bx, by, bx + 18, by + 22], fill=(12, 10, 9, 255))
            d.rectangle([bx, by + 8, bx + 18, by + 12], fill=(70, 48, 22, 255))
    # street
    d.rectangle([0, 560, w, h], fill=(22, 20, 18, 255))
    d.rectangle([0, 556, w, 564], fill=(40, 36, 30, 255))
    # yard
    d.rectangle([0, 548, 540, 564], fill=(24, 34, 18, 255))
    # cars
    for cx, col in ((590, (48, 52, 40)), (890, (30, 34, 44)), (1100, (40, 28, 24))):
        d.rectangle([cx, 532, cx + 86, 560], fill=col)
        d.rectangle([cx + 22, 516, cx + 58, 534], fill=(18, 18, 20, 255))
        d.ellipse([cx + 8, 552, cx + 22, 566], fill=(8, 8, 8, 255))
        d.ellipse([cx + 64, 552, cx + 78, 566], fill=(8, 8, 8, 255))
    # streetlight glows
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for lx, ly, rad in ((170, 410, 110), (520, 390, 130), (920, 400, 100)):
        gd.ellipse([lx - rad, ly - rad, lx + rad, ly + rad], fill=(255, 186, 90, 38))
        d.rectangle([lx - 2, ly, lx + 2, 560], fill=(28, 26, 22, 255))
    img = Image.alpha_composite(img, glow)
    if commercial:
        d.rectangle([40, 400, 330, 560], fill=(32, 30, 32, 255))
        d.rectangle([40, 478, 330, 492], fill=(90, 32, 28, 255))
        d.text((60, 420), "LINE AVE", fill=(140, 110, 70, 255))
    dirt(img, 1800)
    return img.filter(ImageFilter.SMOOTH)


def scavenge_map() -> Image.Image:
    w, h = 1280, 720
    img = Image.new("RGBA", (w, h), (18, 16, 14, 255))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, h], fill=(22, 20, 17, 255))
    # streets
    d.rectangle([0, 340, w, 390], fill=(40, 36, 30, 255))
    d.rectangle([600, 80, 650, 640], fill=(40, 36, 30, 255))
    d.text((40, 24), "HIGHLAND / LINE AVE  —  daylight search", fill=(210, 170, 90, 255))
    blocks = [
        (80, 120, 300, 220, "Caddo Corner\nGrocery"),
        (700, 100, 980, 230, "Highland\nShotgun Houses"),
        (120, 430, 380, 560, "Side-Lot\nGarage"),
        (820, 400, 1120, 560, "Closed\nTax Office"),
    ]
    for x0, y0, x1, y1, label in blocks:
        d.rectangle([x0, y0, x1, y1], fill=(48, 38, 30, 255), outline=(120, 90, 50, 255))
        d.multiline_text((x0 + 16, y0 + 20), label, fill=(220, 200, 160, 255), spacing=4)
    dirt(img, 900)
    return img


def location_art() -> Image.Image:
    img = Image.new("RGBA", (1280, 720), (12, 10, 12, 255))
    d = ImageDraw.Draw(img)
    d.rectangle([40, 140, 600, 560], fill=(36, 28, 22, 255), outline=(140, 110, 60, 255))
    d.rectangle([680, 140, 1240, 560], fill=(28, 26, 30, 255), outline=(140, 90, 70, 255))
    d.text((70, 160), "RESIDENTIAL HOUSE", fill=(210, 170, 90, 255))
    d.text((710, 160), "SMALL COMMERCIAL", fill=(210, 140, 90, 255))
    dirt(img, 600)
    return img


def main_menu_bg() -> Image.Image:
    img = night_bg("menu")
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, 1600, 720], fill=(0, 0, 0, 80))
    return img


def char_sheet(kind: str) -> Image.Image:
    img = Image.new("RGBA", (192, 80), (0, 0, 0, 0))
    for f in range(4):
        frame = _char_frame(kind, f)
        img.paste(frame, (f * 48, 0), frame)
    return img


def _char_frame(kind: str, frame: int) -> Image.Image:
    im = Image.new("RGBA", (48, 80), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    lean = [0, 1, 0, -1][frame]
    cx = 24 + lean
    if kind == "big_mike":
        d.rectangle([cx - 10, 28, cx + 10, 58], fill=(48, 36, 32, 255))
        d.rectangle([cx - 9, 14, cx + 9, 30], fill=(90, 64, 48, 255))
        d.rectangle([cx - 11, 12, cx + 11, 18], fill=(18, 16, 16, 255))
        d.rectangle([cx - 10, 54, cx + 10, 78], fill=(28, 24, 22, 255))
        d.rectangle([cx - 12, 26, cx + 12, 34], fill=(120, 40, 32, 255))
    elif kind.startswith("z"):
        col = (48, 58, 40, 255)
        if kind == "z_armored":
            col = (40, 44, 48, 255)
        d.rectangle([cx - 8, 26, cx + 8, 58], fill=col)
        d.rectangle([cx - 7, 12, cx + 7, 28], fill=(70, 82, 58, 255))
        d.rectangle([cx - 12, 32, cx - 4, 38], fill=(60, 70, 50, 255))
        d.rectangle([cx + 4, 34, cx + 16, 38], fill=(60, 70, 50, 255))
        d.rectangle([cx - 3, 18, cx - 1, 20], fill=(180, 30, 20, 255))
        d.rectangle([cx + 2, 18, cx + 4, 20], fill=(180, 30, 20, 255))
        if kind == "z_armored":
            d.rectangle([cx - 8, 10, cx + 8, 20], fill=(22, 24, 26, 255))
        if kind == "z_armed":
            d.rectangle([cx + 8, 34, cx + 22, 37], fill=(20, 20, 20, 255))
    else:
        d.rectangle([cx - 7, 28, cx + 7, 56], fill=(92, 58, 36, 255))
        d.rectangle([cx - 6, 14, cx + 6, 30], fill=(140, 108, 84, 255))
        d.rectangle([cx - 7, 54, cx + 7, 78], fill=(28, 30, 36, 255))
        d.rectangle([cx + 6, 40, cx + 11, 44], fill=(40, 48, 36, 255))  # pager
    return im


def barricade_sheet() -> Image.Image:
    img = Image.new("RGBA", (400, 100), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    heights = [86, 78, 64, 42, 16]
    cols = [(96, 70, 44), (90, 60, 36), (80, 46, 26), (70, 32, 20), (30, 20, 16)]
    for i, (hh, col) in enumerate(zip(heights, cols)):
        x = i * 80 + 8
        d.rectangle([x, 100 - hh, x + 64, 100], fill=col + (240,))
        d.rectangle([x + 6, 100 - hh + 8, x + 58, 100 - hh + 14], fill=(40, 28, 16, 255))
    return img


def draw_pistol_icon(steel=(110, 114, 122), long_barrel: bool = False) -> Image.Image:
    w, h = (72, 32) if long_barrel else (56, 28)
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    hi = tuple(min(255, c + 70) for c in steel)
    lo = tuple(max(0, c - 50) for c in steel)
    d.rectangle([10, 4, w - 8, 14], fill=steel + (255,))
    d.rectangle([10, 4, w - 8, 7], fill=hi + (255,))
    d.rectangle([w - 12, 7, w - 4, 13], fill=lo + (255,))
    d.rectangle([w - 7, 5, w - 4, 8], fill=hi + (255,))
    d.rectangle([4, 12, 18, 26], fill=(82, 50, 30, 255))
    d.rectangle([6, 14, 10, 24], fill=(118, 76, 42, 255))
    d.rectangle([16, 14, 28, 22], outline=(28, 28, 32, 255))
    d.rectangle([20, 16, 22, 21], fill=lo + (255,))
    return img


def draw_mosin_nagant_icon() -> Image.Image:
    """HUD-sized 91/30 silhouette. In-hand overlay is the illustrated chroma PNG."""
    img = Image.new("RGBA", (124, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([1, 13, 34, 30], fill=(86, 48, 18, 255))
    d.rectangle([1, 13, 5, 30], fill=(40, 20, 10, 255))
    d.rectangle([18, 12, 48, 24], fill=(128, 76, 34, 255))
    d.rectangle([32, 9, 58, 18], fill=(70, 70, 66, 255))
    d.rectangle([46, 5, 56, 8], fill=(150, 146, 130, 255))
    d.rectangle([38, 7, 44, 9], fill=(40, 38, 34, 255))
    d.rectangle([56, 13, 98, 22], fill=(128, 76, 34, 255))
    d.rectangle([56, 9, 120, 13], fill=(36, 34, 32, 255))
    d.rectangle([116, 6, 118, 10], fill=(180, 176, 160, 255))
    d.rectangle([118, 8, 122, 14], fill=(22, 22, 20, 255))
    return img


def draw_hunting_rifle_icon(short: bool = False) -> Image.Image:
    w = 88 if short else 108
    img = Image.new("RGBA", (w, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([2, 13, 28, 28], fill=(82, 48, 20, 255))
    d.rectangle([2, 13, 5, 28], fill=(46, 26, 16, 255))
    d.rectangle([14, 14, 26, 17], fill=(150, 96, 48, 255))
    d.rectangle([28, 9, 50, 17], fill=(56, 58, 64, 255))
    d.rectangle([38, 2, 62, 8], fill=(32, 34, 38, 255))
    d.rectangle([40, 3, 45, 7], fill=(40, 80, 70, 255))
    d.rectangle([55, 3, 60, 7], fill=(36, 74, 66, 255))
    d.rectangle([48, 9, w - 4, 14], fill=(28, 30, 34, 255))
    d.rectangle([48, 14, 78, 21], fill=(122, 76, 36, 255))
    d.rectangle([w - 8, 8, w - 3, 15], fill=(20, 20, 24, 255))
    return img


def draw_bat_icon() -> Image.Image:
    img = Image.new("RGBA", (72, 20), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([4, 7, 66, 13], fill=(140, 96, 50, 255))
    d.rectangle([4, 8, 18, 12], fill=(82, 56, 34, 255))
    return img


def copy_illustrated_double_barrel() -> None:
    """HUD/icon copy of the chroma-keyed coach gun — never a blocky toy."""
    src = os.path.join(ROOT, "assets", "sprites", "weapons", "double_barrel.png")
    if not os.path.isfile(src):
        print("skip weapons/double_barrel.png — run tools/extract_double_barrel.py first")
        return
    save(Image.open(src).convert("RGBA"), "weapons/double_barrel.png")


def draw_shotgun_icon() -> Image.Image:
    img = Image.new("RGBA", (108, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([2, 13, 24, 30], fill=(82, 48, 20, 255))
    d.rectangle([24, 11, 46, 22], fill=(70, 74, 78, 255))
    d.rectangle([44, 15, 72, 26], fill=(122, 76, 36, 255))
    d.rectangle([46, 9, 104, 15], fill=(36, 38, 42, 255))
    d.rectangle([100, 8, 106, 16], fill=(22, 22, 26, 255))
    d.rectangle([96, 7, 99, 10], fill=(160, 118, 48, 255))
    return img


def draw_luger_icon() -> Image.Image:
    img = Image.new("RGBA", (64, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([2, 14, 16, 30], fill=(96, 54, 24, 255))
    d.rectangle([4, 16, 10, 28], fill=(140, 86, 42, 255))
    d.rectangle([16, 4, 30, 16], fill=(48, 54, 64, 255))
    d.rectangle([18, 5, 28, 9], fill=(150, 164, 176, 255))
    d.rectangle([30, 8, 60, 14], fill=(36, 42, 50, 255))
    d.rectangle([56, 6, 62, 12], fill=(72, 80, 88, 255))
    return img


def draw_revolver_icon() -> Image.Image:
    img = Image.new("RGBA", (58, 30), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([3, 13, 16, 28], fill=(92, 54, 28, 255))
    d.rectangle([20, 7, 38, 20], fill=(110, 90, 48, 255))
    d.rectangle([24, 9, 34, 18], fill=(70, 56, 28, 255))
    d.rectangle([36, 9, 54, 16], fill=(58, 48, 30, 255))
    d.rectangle([16, 6, 22, 11], fill=(80, 68, 40, 255))
    return img


def draw_mp5_icon() -> Image.Image:
    img = Image.new("RGBA", (84, 28), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([2, 11, 16, 18], fill=(40, 42, 46, 255))
    d.rectangle([16, 7, 52, 18], fill=(56, 58, 62, 255))
    d.rectangle([30, 18, 44, 27], fill=(36, 36, 38, 255))
    d.rectangle([52, 8, 80, 16], fill=(44, 46, 50, 255))
    d.rectangle([76, 9, 82, 14], fill=(24, 24, 26, 255))
    return img


def draw_m14_icon() -> Image.Image:
    img = Image.new("RGBA", (104, 34), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Wood stock + pistol-grip wrist.
    d.rectangle([2, 13, 22, 32], fill=(128, 76, 32, 255))
    d.rectangle([2, 13, 7, 32], fill=(42, 22, 14, 255))
    d.rectangle([14, 21, 26, 33], fill=(82, 44, 18, 255))
    # Steel receiver.
    d.rectangle([22, 8, 56, 20], fill=(76, 80, 82, 255))
    d.rectangle([22, 8, 56, 11], fill=(148, 152, 152, 255))
    # Box magazine.
    d.rectangle([36, 18, 52, 33], fill=(40, 40, 38, 255))
    d.rectangle([38, 20, 50, 22], fill=(72, 74, 70, 255))
    # Wood handguard + gas cylinder.
    d.rectangle([54, 14, 84, 24], fill=(128, 76, 36, 255))
    d.rectangle([54, 6, 82, 12], fill=(70, 74, 76, 255))
    # Barrel + birdcage.
    d.rectangle([80, 9, 100, 15], fill=(36, 38, 40, 255))
    d.rectangle([96, 7, 103, 16], fill=(56, 58, 58, 255))
    return img


def draw_chainsaw_icon() -> Image.Image:
    img = Image.new("RGBA", (92, 34), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([3, 17, 16, 30], fill=(36, 36, 38, 255))
    d.rectangle([14, 9, 42, 28], fill=(200, 108, 28, 255))
    d.rectangle([22, 5, 44, 10], fill=(36, 36, 38, 255))
    d.rectangle([42, 11, 88, 20], fill=(56, 56, 60, 255))
    for i in range(8):
        d.rectangle([46 + i * 5, 10, 48 + i * 5, 12], fill=(180, 182, 186, 255))
    return img


def main() -> None:
    save(night_bg("res"), "world/neighborhood_night.png")
    save(night_bg("com", True), "world/commercial_night.png")
    save(scavenge_map(), "ui/scavenge_map.png")
    save(location_art(), "ui/location_select.png")
    save(main_menu_bg(), "ui/main_menu_bg.png")
    save(char_sheet("convict"), "characters/convict.png")
    save(char_sheet("big_mike"), "characters/big_mike.png")
    save(char_sheet("z_standard"), "zombies/standard.png")
    save(char_sheet("z_armored"), "zombies/armored.png")
    save(char_sheet("z_armed"), "zombies/armed.png")
    save(barricade_sheet(), "world/barricade_states.png")
    save(draw_pistol_icon(), "weapons/pistol.png")
    illustrated = os.path.join(ROOT, "assets", "sprites", "weapons", "luger_p08.png")
    if os.path.isfile(illustrated):
        save(Image.open(illustrated).convert("RGBA"), "weapons/luger_p08.png")
    else:
        save(draw_luger_icon(), "weapons/luger_p08.png")
    save(draw_hunting_rifle_icon(), "weapons/hunting_rifle.png")
    save(draw_mosin_nagant_icon(), "weapons/mosin_nagant.png")
    save(draw_revolver_icon(), "weapons/revolver.png")
    save(draw_shotgun_icon(), "weapons/shotgun.png")
    copy_illustrated_double_barrel()
    save(draw_pistol_icon((70, 74, 68), long_barrel=True), "weapons/assault_rifle.png")
    save(draw_bat_icon(), "weapons/baseball_bat.png")
    save(draw_mp5_icon(), "weapons/mp5.png")
    try:
        tools_dir = os.path.dirname(os.path.abspath(__file__))
        if tools_dir not in sys.path:
            sys.path.insert(0, tools_dir)
        from extract_m14_sprite import extract as extract_m14
        extract_m14()
    except Exception as exc:
        print("m14 illustrated extract failed, falling back to icon:", exc)
        save(draw_m14_icon(), "weapons/m14.png")
    save(draw_chainsaw_icon(), "weapons/chainsaw.png")


if __name__ == "__main__":
    main()
