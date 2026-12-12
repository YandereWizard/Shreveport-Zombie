#!/usr/bin/env python3
"""Side-by-side Fat vs standard skinny zombie preview.

Writes /opt/cursor/artifacts/fat_zombie_preview.png comparing silhouette,
scale, body HP bars, and shared animation frames.
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = Path("/opt/cursor/artifacts/fat_zombie_preview.png")
SKINNY_PNG = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
SKINNY_JSON = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
FAT_PNG = ROOT / "assets" / "sprites" / "zombies" / "fat_zombie_sheet.png"
FAT_JSON = ROOT / "assets" / "sprites" / "zombies" / "fat_zombie_sheet.json"

CLIPS = [
    ("idle", 0, "Idle"),
    ("walk_right", 0, "Walk 1"),
    ("walk_right", 2, "Walk 3"),
    ("attack_right", 2, "Attack"),
    ("leg_stun", 1, "Leg stun"),
    ("fall_down", 3, "Fall"),
    ("crawl_right", 1, "Crawl"),
    ("crawl_attack_right", 1, "Crawl atk"),
    ("death", 5, "Death"),
    ("headshot_death", 0, "Headless >=16"),
    ("headshot_death_partial", 0, "Partial <16"),
]


def _font(size: int) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def cell(sheet: Image.Image, meta: dict, anim: str, frame: int) -> Image.Image:
    info = meta["animations"][anim]
    cw, ch = int(meta["cell_width"]), int(meta["cell_height"])
    row, col = int(info["row"]), int(info["col"]) + frame
    box = (col * cw, row * ch, (col + 1) * cw, (row + 1) * ch)
    return sheet.crop(box).convert("RGBA")


def paste_on(bg: Image.Image, sprite: Image.Image, x: int, y: int) -> None:
    bg.alpha_composite(sprite, (x, y))


def hp_bar(draw: ImageDraw.ImageDraw, x: int, y: int, w: int, hp: float, max_hp: float, label: str, font) -> None:
    h = 10
    draw.rectangle([x, y, x + w, y + h], fill=(22, 16, 16, 255), outline=(70, 50, 40, 255))
    fill = max(1, int(round(w * hp / max_hp)))
    col = (168, 42, 32, 255) if max_hp >= 160 else (110, 38, 32, 255)
    draw.rectangle([x + 1, y + 1, x + fill - 1, y + h - 1], fill=col)
    draw.text((x, y - 16), label, fill=(230, 210, 170, 255), font=font)


def main() -> int:
    skinny_sheet = Image.open(SKINNY_PNG).convert("RGBA")
    fat_sheet = Image.open(FAT_PNG).convert("RGBA")
    skinny_meta = json.loads(SKINNY_JSON.read_text())
    fat_meta = json.loads(FAT_JSON.read_text())

    cols = len(CLIPS)
    cell_w, cell_h = 146, 128
    pad_x = 18
    header = 92
    footer = 36
    col_w = cell_w + pad_x
    row_h = cell_h + 36
    stand_h = 220
    W = max(1100, 40 + cols * col_w)
    H = header + stand_h + 24 + 2 * row_h + footer
    bg = Image.new("RGBA", (W, H), (16, 12, 14, 255))
    draw = ImageDraw.Draw(bg)
    title = _font(28)
    sub = _font(16)
    small = _font(13)
    tiny = _font(11)

    draw.text((24, 16), "Shreveport Zombie Survival  —  Fat Black vs Standard", fill=(236, 214, 160, 255), font=title)
    draw.text(
        (24, 52),
        "Airline Dr. prototype tank-top walker  |  Fat body HP 180 (2×)  |  Shared walk/run/attack/crawl/death timings",
        fill=(170, 150, 120, 255),
        font=sub,
    )

    skinny_idle = cell(skinny_sheet, skinny_meta, "idle", 0)
    fat_idle = cell(fat_sheet, fat_meta, "idle", 0)
    scale = 1.6
    skinny_big = skinny_idle.resize((int(cell_w * scale), int(cell_h * scale)), Image.Resampling.NEAREST)
    fat_big = fat_idle.resize((int(cell_w * scale * 1.12), int(cell_h * scale * 1.12)), Image.Resampling.NEAREST)
    stand_y = header
    sx = 70
    hx = 70 + int(cell_w * scale) + 80
    paste_on(bg, skinny_big, sx, stand_y)
    paste_on(bg, fat_big, hx, stand_y - 10)
    hp_bar(draw, sx + 40, stand_y + 18, 90, 90, 90, "Standard  HP 90 / 90", small)
    hp_bar(draw, hx + 48, stand_y + 10, 130, 180, 180, "Fat  HP 180 / 180", small)
    draw.text((sx + 36, stand_y + int(cell_h * scale) - 8), "Standard / skinny", fill=(200, 190, 170, 255), font=small)
    draw.text((hx + 48, stand_y + int(cell_h * scale * 1.12) - 4), "Fat  (1.12×, tank top)", fill=(220, 180, 140, 255), font=small)

    gy = stand_y + int(cell_h * scale) + 8
    draw.line([(40, gy), (hx + int(cell_w * scale * 1.12) + 20, gy)], fill=(90, 70, 50, 255), width=2)

    strip_y = header + stand_h + 18
    draw.text((24, strip_y - 4), "Shared animation layout (skinny top, fat bottom)", fill=(200, 180, 140, 255), font=sub)
    for i, (anim, frame, label) in enumerate(CLIPS):
        x = 20 + i * col_w
        y0 = strip_y + 18
        y1 = y0 + row_h
        sk = cell(skinny_sheet, skinny_meta, anim, frame)
        ft = cell(fat_sheet, fat_meta, anim, frame)
        paste_on(bg, sk, x, y0)
        paste_on(bg, ft, x, y1)
        draw.text((x + 8, y0 - 2), label, fill=(210, 195, 150, 255), font=tiny)

    draw.text(
        (24, H - 28),
        "Prototype Airline Dr. far-left walker. Green-screen keyed (0 chroma fringe). Headless clip = overkill >= 16.",
        fill=(140, 128, 110, 255),
        font=tiny,
    )
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(OUT, "PNG")
    print("wrote", OUT, bg.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
