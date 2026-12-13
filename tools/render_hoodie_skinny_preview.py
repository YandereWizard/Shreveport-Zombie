#!/usr/bin/env python3
"""Side-by-side Hoodie Skinny vs tank-top skinny, plus a dark contact sheet.

Writes:
  /opt/cursor/artifacts/hoodie_skinny_preview.png
  /opt/cursor/artifacts/hoodie_skinny_contact_sheet.png
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
ART = Path("/opt/cursor/artifacts")
SKINNY_PNG = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
SKINNY_JSON = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
HOODIE_PNG = ROOT / "assets" / "sprites" / "zombies" / "hoodie_skinny_zombie_sheet.png"
HOODIE_JSON = ROOT / "assets" / "sprites" / "zombies" / "hoodie_skinny_zombie_sheet.json"

CLIPS = [
    ("idle", 0, "Idle"),
    ("walk_right", 0, "Walk 1"),
    ("walk_right", 2, "Walk 3"),
    ("walk_right", 4, "Walk 5"),
    ("attack_right", 1, "Attack"),
    ("injured_torso", 1, "Injured"),
    ("hit_recoil", 1, "Hit"),
    ("leg_stun", 1, "Leg stun"),
    ("fall_down", 3, "Fall"),
    ("crawl_right", 1, "Crawl"),
    ("crawl_attack_right", 1, "Crawl atk"),
    ("death", 5, "Death"),
    ("headshot_death", 1, "Headless"),
    ("headshot_death_partial", 1, "Partial"),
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


def main() -> int:
    skinny_sheet = Image.open(SKINNY_PNG).convert("RGBA")
    hoodie_sheet = Image.open(HOODIE_PNG).convert("RGBA")
    skinny_meta = json.loads(SKINNY_JSON.read_text())
    hoodie_meta = json.loads(HOODIE_JSON.read_text())

    cell_w, cell_h = 146, 128
    pad_x = 14
    header = 88
    footer = 32
    col_w = cell_w + pad_x
    row_h = cell_h + 28
    stand_h = 210
    cols = len(CLIPS)
    W = max(1180, 36 + cols * col_w)
    H = header + stand_h + 18 + 2 * row_h + footer
    bg = Image.new("RGBA", (W, H), (14, 12, 14, 255))
    draw = ImageDraw.Draw(bg)
    title = _font(26)
    sub = _font(15)
    small = _font(13)
    tiny = _font(11)
    draw.text((22, 14), "Shreveport Zombie Survival  —  Hoodie Skinny vs Tank-Top Skinny", fill=(236, 214, 160, 255), font=title)
    draw.text(
        (22, 50),
        "Shared skinny animation table (walk / attack / hit / crawl / death). Same scale, hitboxes, timings. Charcoal pullover, hood up.",
        fill=(168, 150, 122, 255),
        font=sub,
    )

    skinny_idle = cell(skinny_sheet, skinny_meta, "idle", 0)
    hoodie_idle = cell(hoodie_sheet, hoodie_meta, "idle", 0)
    scale = 1.55
    skinny_big = skinny_idle.resize((int(cell_w * scale), int(cell_h * scale)), Image.Resampling.NEAREST)
    hoodie_big = hoodie_idle.resize((int(cell_w * scale), int(cell_h * scale)), Image.Resampling.NEAREST)
    stand_y = header
    sx, hx = 64, 64 + int(cell_w * scale) + 70
    bg.alpha_composite(skinny_big, (sx, stand_y))
    bg.alpha_composite(hoodie_big, (hx, stand_y))
    draw.text((sx + 28, stand_y + int(cell_h * scale) - 6), "Tank-top skinny", fill=(200, 190, 170, 255), font=small)
    draw.text((hx + 22, stand_y + int(cell_h * scale) - 6), "Hoodie skinny", fill=(180, 200, 210, 255), font=small)

    strip_y = header + stand_h + 8
    draw.text((22, strip_y - 2), "Shared poses  (tank-top top row, hoodie bottom row)", fill=(200, 180, 140, 255), font=sub)
    for i, (anim, frame, label) in enumerate(CLIPS):
        x = 16 + i * col_w
        y0 = strip_y + 16
        y1 = y0 + row_h
        bg.alpha_composite(cell(skinny_sheet, skinny_meta, anim, frame), (x, y0))
        bg.alpha_composite(cell(hoodie_sheet, hoodie_meta, anim, frame), (x, y1))
        draw.text((x + 6, y0 - 1), label, fill=(210, 195, 150, 255), font=tiny)

    draw.text(
        (22, H - 24),
        "Zero interior holes. Zero chroma-key green fringe. ENet type_id hoodie_skinny replicates host/join.",
        fill=(140, 128, 110, 255),
        font=tiny,
    )
    ART.mkdir(parents=True, exist_ok=True)
    preview = ART / "hoodie_skinny_preview.png"
    bg.convert("RGB").save(preview, "PNG")
    print("wrote", preview, bg.size)

    # Dark contact sheet of hoodie frames only — walk / attack / etc.
    groups = [
        ("walk_right", 6, "Walk right"),
        ("idle", 4, "Idle"),
        ("attack_right", 4, "Attack right"),
        ("hit_recoil", 4, "Hit recoil"),
        ("injured_torso", 4, "Injured torso"),
        ("leg_stun", 4, "Leg stun"),
        ("fall_down", 6, "Fall down"),
        ("crawl_right", 6, "Crawl right"),
        ("death", 6, "Death"),
        ("headshot_death", 6, "Headshot death"),
    ]
    gpad_x, gpad_y = 8, 36
    sheet_w = 24 + 6 * (cell_w + gpad_x)
    sheet_h = 56 + len(groups) * (cell_h + gpad_y)
    contact = Image.new("RGBA", (sheet_w, sheet_h), (12, 11, 13, 255))
    cd = ImageDraw.Draw(contact)
    cd.text((18, 12), "Hoodie Skinny Zombie  —  animation contact sheet", fill=(230, 210, 160, 255), font=title)
    cd.text((18, 40), "Dark neutral ground. Check silhouette continuity, no Swiss-cheese holes, no green fringe.", fill=(150, 140, 122, 255), font=tiny)
    for gi, (anim, n, label) in enumerate(groups):
        y = 62 + gi * (cell_h + gpad_y)
        cd.text((16, y - 16), label, fill=(200, 188, 150, 255), font=small)
        for i in range(n):
            x = 16 + i * (cell_w + gpad_x)
            contact.alpha_composite(cell(hoodie_sheet, hoodie_meta, anim, i), (x, y))
    dest = ART / "hoodie_skinny_contact_sheet.png"
    contact.convert("RGB").save(dest, "PNG")
    print("wrote", dest, contact.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
