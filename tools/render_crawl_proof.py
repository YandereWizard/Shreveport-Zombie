#!/usr/bin/env python3
"""Labeled proof strips of the leg-shot knockdown and crawl-death clips."""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
META = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
OUT = Path("/opt/cursor/artifacts")


def font(size: int = 16) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def cell(sheet: Image.Image, row: int, col: int, cw: int, ch: int) -> Image.Image:
    return sheet.crop((col * cw, row * ch, (col + 1) * cw, (row + 1) * ch))


def strip(sheet: Image.Image, packed: dict, names: list[str], cw: int, ch: int, title: str, dest: Path) -> None:
    frames: list[tuple[str, Image.Image]] = []
    for name in names:
        spec = packed[name]
        row = int(spec["row"])
        n = int(spec["frames"])
        for i in range(n):
            frames.append((f"{name} {i + 1}", cell(sheet, row, i, cw, ch)))
    pad = 12
    label_h = 28
    w = len(frames) * (cw + pad) + pad
    h = ch + label_h + 48
    img = Image.new("RGBA", (w, h), (18, 14, 16, 255))
    d = ImageDraw.Draw(img)
    d.text((pad, 6), title, fill=(240, 210, 140, 255), font=font(18))
    x = pad
    fnt = font(12)
    for label, fr in frames:
        y = 36
        img.paste(fr, (x, y), fr)
        d.text((x + 4, y + ch + 4), label, fill=(210, 190, 160, 255), font=fnt)
        x += cw + pad
    dest.parent.mkdir(parents=True, exist_ok=True)
    img.save(dest, "PNG")
    print("wrote", dest, img.size)


def main() -> int:
    meta = json.loads(META.read_text())
    packed = meta["animations"]
    cw = int(meta["cell_width"])
    ch = int(meta["cell_height"])
    sheet = Image.open(SHEET).convert("RGBA")
    strip(
        sheet,
        packed,
        ["idle", "leg_stun", "fall_down", "crawl_right"],
        cw,
        ch,
        "Standing → leg-stun → fall down → crawl",
        OUT / "legshot_standing_fall_crawl.png",
    )
    strip(
        sheet,
        packed,
        ["death", "crawl_death"],
        cw,
        ch,
        "Standing death (row 13) vs unique crawl-death (appended row)",
        OUT / "crawl_death_vs_standing_death.png",
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
