#!/usr/bin/env python3
"""Composite verification stills of stomach gore and arm dismemberment.

Uses the shipped skinny_zombie_sheet.png so the proof matches in-game art.
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
META = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
OUT = Path("/opt/cursor/artifacts")


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def cell(sheet: Image.Image, meta: dict, anim: str, frame: int = 0) -> Image.Image:
    info = meta["animations"][anim]
    cw, ch = int(meta["cell_width"]), int(meta["cell_height"])
    row, col = int(info["row"]), int(info["col"]) + frame
    box = (col * cw, row * ch, (col + 1) * cw, (row + 1) * ch)
    return sheet.crop(box).convert("RGBA")


def _opaque_bbox(im: Image.Image) -> tuple[int, int, int, int]:
    a = im.split()[-1]
    bb = a.getbbox()
    return bb if bb else (0, 0, im.size[0], im.size[1])


def paint_gore(frame: Image.Image, level: int = 2) -> Image.Image:
    """Stamp missing-flesh cavity + blood onto the torso of a walk frame."""
    out = frame.copy()
    px = out.load()
    w, h = out.size
    x0, y0, x1, y1 = _opaque_bbox(out)
    # Gut is the mid-torso of the standing figure (not the hips/legs).
    cx = (x0 + x1) // 2
    cy = y0 + int((y1 - y0) * 0.38)
    hole = 6 + level * 2
    for y in range(cy - hole, cy + hole + 8):
        for x in range(cx - hole - 2, cx + hole + 3):
            if not (0 <= x < w and 0 <= y < h):
                continue
            src = px[x, y]
            if src[3] < 20:
                continue
            dx, dy = x - cx, y - cy
            r2 = dx * dx + dy * dy * 1.15
            if r2 < (hole - 2) ** 2:
                # Missing flesh: dark viscera cavity.
                px[x, y] = (28, 6, 5, 255)
            elif r2 < hole * hole:
                px[x, y] = (148, 18, 14, 255)
            elif r2 < (hole + 3) ** 2 and 40 < src[0] + src[1] + src[2]:
                # Torn rim / blood on shirt.
                px[x, y] = (
                    min(255, src[0] // 3 + 120),
                    src[1] // 4,
                    src[2] // 4,
                    255,
                )
    # Drips
    for i, (dx, length) in enumerate(((-1, 16 + level * 4), (-5, 11), (4, 14))):
        x = cx + dx
        for y in range(cy + hole - 1, cy + hole + length):
            if 0 <= x < w and 0 <= y < h and px[x, y][3] > 10:
                shade = 90 + (i * 12) % 30
                px[x, y] = (shade, 10, 8, 255)
            elif 0 <= x < w and 0 <= y < h:
                px[x, y] = (110, 12, 10, 210)
    return out


def draw_arm_gib() -> Image.Image:
    """Pixel-art severed arm: bloody shoulder stump, forearm, hanging hand."""
    im = Image.new("RGBA", (40, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    skin = (90, 102, 74, 255)
    skin_d = (58, 68, 48, 255)
    blood = (148, 22, 16, 255)
    cavity = (36, 8, 6, 255)
    d.ellipse([10, 0, 30, 16], fill=blood)
    d.ellipse([14, 4, 26, 12], fill=cavity)
    d.rectangle([13, 12, 27, 36], fill=skin)
    d.polygon([(13, 34), (27, 34), (32, 58), (16, 60)], fill=skin_d)
    d.ellipse([26, 54, 36, 62], fill=skin)
    d.line([(16, 14), (18, 50)], fill=blood, width=2)
    d.line([(22, 16), (24, 40)], fill=(120, 16, 12, 255), width=1)
    return im


def compose_bg(w: int, h: int) -> Image.Image:
    img = Image.new("RGBA", (w, h), (18, 14, 16, 255))
    draw = ImageDraw.Draw(img)
    draw.rectangle([0, int(h * 0.72), w, h], fill=(32, 26, 24, 255))
    draw.rectangle([0, int(h * 0.70), w, int(h * 0.72)], fill=(48, 38, 32, 255))
    return img


def paste_center(bg: Image.Image, spr: Image.Image, xy: tuple[int, int]) -> None:
    x, y = xy
    bg.alpha_composite(spr, (x - spr.size[0] // 2, y - spr.size[1] // 2))


def label(img: Image.Image, text: str, y: int = 12) -> None:
    draw = ImageDraw.Draw(img)
    font = _font(22)
    draw.text((16, y), text, fill=(230, 205, 150, 255), font=font)


def main() -> int:
    sheet = Image.open(SHEET).convert("RGBA")
    meta = json.loads(META.read_text())
    OUT.mkdir(parents=True, exist_ok=True)

    walk = cell(sheet, meta, "walk_right", 2)
    gored = paint_gore(walk, 2)
    canvas = compose_bg(720, 420)
    paste_center(canvas, gored, (240, 230))
    paste_center(canvas, paint_gore(cell(sheet, meta, "walk_right", 4), 2), (480, 230))
    label(canvas, "Stomach-shot gore — missing flesh + blood, still walking")
    p1 = OUT / "zombie_stomach_gore_walking.png"
    canvas.convert("RGB").save(p1)
    print("wrote", p1)

    one = cell(sheet, meta, "injured_arm", 1)
    one_r = one.transpose(Image.FLIP_LEFT_RIGHT)
    arm = draw_arm_gib().rotate(-48, expand=True, resample=Image.NEAREST)
    canvas2 = compose_bg(720, 420)
    paste_center(canvas2, one_r, (250, 235))
    paste_center(canvas2, arm, (470, 118))
    draw = ImageDraw.Draw(canvas2)
    # Directional blood burst from the stump toward the flying arm.
    for i in range(14):
        x = 320 + i * 10
        y = 175 + int((i - 6) * 2.4) + (i % 3) * 4
        r = 3 + (i % 3)
        draw.ellipse([x, y, x + r + 3, y + r + 2], fill=(150, 18, 14, 230))
    label(canvas2, "Severed arm gib + one-armed zombie (bloody stump)")
    p2 = OUT / "zombie_arm_sever_one_armed.png"
    canvas2.convert("RGB").save(p2)
    print("wrote", p2)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
