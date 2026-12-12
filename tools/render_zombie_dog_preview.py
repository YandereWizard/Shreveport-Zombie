#!/usr/bin/env python3
"""Zombie dog vs standard skinny preview.

Writes /opt/cursor/artifacts/zombie_dog_preview.png comparing quadruped scale,
exposed-rib silhouette, bark frames, and HP-bar placement vs a human walker.
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = Path("/opt/cursor/artifacts/zombie_dog_preview.png")
SKINNY_PNG = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
SKINNY_JSON = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
DOG_PNG = ROOT / "assets" / "sprites" / "zombies" / "zombie_dog_sheet.png"
DOG_JSON = ROOT / "assets" / "sprites" / "zombies" / "zombie_dog_sheet.json"

CLIPS = [
    ("idle", 0, "Idle"),
    ("walk_right", 2, "Trot"),
    ("run_right", 2, "Sprint"),
    ("bark_right", 1, "Bark"),
    ("attack_right", 2, "Bite"),
    ("hit_recoil", 1, "Hurt"),
    ("death", 5, "Death"),
    ("headshot_death", 0, "Headless"),
]


def _font(size: int) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def cell(sheet: Image.Image, meta: dict, anim: str, frame: int) -> Image.Image:
    if anim not in meta["animations"]:
        return Image.new("RGBA", (int(meta["cell_width"]), int(meta["cell_height"])), (0, 0, 0, 0))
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
    col = (110, 38, 32, 255) if max_hp < 80 else (168, 42, 32, 255)
    draw.rectangle([x + 1, y + 1, x + fill - 1, y + h - 1], fill=col)
    draw.text((x, y - 16), label, fill=(230, 210, 170, 255), font=font)


def main() -> int:
    skinny_sheet = Image.open(SKINNY_PNG).convert("RGBA")
    dog_sheet = Image.open(DOG_PNG).convert("RGBA")
    skinny_meta = json.loads(SKINNY_JSON.read_text())
    dog_meta = json.loads(DOG_JSON.read_text())

    cols = len(CLIPS)
    cell_w, cell_h = 160, 128
    pad_x = 14
    header = 92
    footer = 36
    col_w = cell_w + pad_x
    row_h = cell_h + 28
    stand_h = 230
    W = max(1180, 40 + cols * col_w)
    H = header + stand_h + 24 + 2 * row_h + footer
    bg = Image.new("RGBA", (W, H), (16, 12, 14, 255))
    draw = ImageDraw.Draw(bg)
    title = _font(28)
    sub = _font(16)
    small = _font(13)
    tiny = _font(11)

    draw.text((24, 16), "Shreveport Zombie Survival  —  Zombie Dog vs Standard", fill=(236, 214, 160, 255), font=title)
    draw.text(
        (24, 52),
        "Fastest roster threat  |  HP 48  |  Speed 82  |  Exposed flank ribs  |  Bark / sprint / bite",
        fill=(170, 150, 120, 255),
        font=sub,
    )

    skinny_idle = cell(skinny_sheet, skinny_meta, "idle", 0)
    dog_idle = cell(dog_sheet, dog_meta, "idle", 0)
    dog_bark = cell(dog_sheet, dog_meta, "bark_right", 1)
    scale = 1.45
    skinny_big = skinny_idle.resize(
        (int(int(skinny_meta["cell_width"]) * scale), int(int(skinny_meta["cell_height"]) * scale)),
        Image.Resampling.NEAREST,
    )
    dog_big = dog_idle.resize((int(cell_w * scale * 0.9), int(cell_h * scale * 0.9)), Image.Resampling.NEAREST)
    bark_big = dog_bark.resize((int(cell_w * scale * 0.9), int(cell_h * scale * 0.9)), Image.Resampling.NEAREST)
    stand_y = header
    sx = 50
    hx = 50 + skinny_big.size[0] + 36
    bx = hx + dog_big.size[0] + 28
    paste_on(bg, skinny_big, sx, stand_y)
    paste_on(bg, dog_big, hx, stand_y + 36)
    paste_on(bg, bark_big, bx, stand_y + 36)
    hp_bar(draw, sx + 28, stand_y + 14, 90, 90, 90, "Standard  HP 90", small)
    hp_bar(draw, hx + 36, stand_y + 22, 86, 48, 48, "Dog  HP 48  (above withers)", small)
    hp_bar(draw, bx + 36, stand_y + 22, 86, 48, 48, "Bark (open jaw)", small)
    draw.text((sx + 24, stand_y + skinny_big.size[1] - 6), "Standard / skinny", fill=(200, 190, 170, 255), font=small)
    draw.text((hx + 28, stand_y + dog_big.size[1] + 30), "Zombie dog  (0.56×, quadruped)", fill=(220, 180, 140, 255), font=small)
    draw.text((bx + 28, stand_y + bark_big.size[1] + 30), "Head-back bark", fill=(220, 160, 120, 255), font=small)

    strip_y = header + stand_h + 12
    draw.text((24, strip_y - 4), "Clips (skinny top where present, dog bottom — ribs on every frame)", fill=(200, 180, 140, 255), font=sub)
    for i, (anim, frame, label) in enumerate(CLIPS):
        x = 16 + i * col_w
        y0 = strip_y + 18
        y1 = y0 + row_h
        sk = cell(skinny_sheet, skinny_meta, anim if anim != "bark_right" else "idle", frame if anim != "bark_right" else 0)
        dg = cell(dog_sheet, dog_meta, anim, frame)
        paste_on(bg, sk.resize((cell_w, cell_h), Image.Resampling.NEAREST) if sk.size != (cell_w, cell_h) else sk, x, y0)
        paste_on(bg, dg, x, y1)
        draw.text((x + 8, y0 - 2), label, fill=(210, 195, 150, 255), font=tiny)

    draw.text(
        (24, H - 28),
        "Always-sprinting hound. dog_bark SFX on spawn / charge / bite. Green-screen keyed (0 chroma fringe).",
        fill=(140, 128, 110, 255),
        font=tiny,
    )
    OUT.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(OUT, "PNG")
    print("wrote", OUT, bg.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
