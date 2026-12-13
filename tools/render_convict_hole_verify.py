#!/usr/bin/env python3
"""Verification stills for The Convict interior-hole fix."""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / "assets" / "sprites" / "survivors" / "survivor_base_sheet.png"
META = ROOT / "assets" / "sprites" / "survivors" / "metadata.json"
BEFORE = Path("/tmp/convict_before/survivor_base_sheet.png")
PLATE = ROOT / "tools" / "refs" / "airline_dr_plate.png"
RES_SCENE = ROOT / "assets" / "sprites" / "world" / "residential_scene.png"
OUT = Path("/opt/cursor/artifacts")
CW = CH = 160

ROW_LABELS = [
    (0, 4, "idle / large_idle"),
    (1, 6, "walk (shared)"),
    (2, 6, "run (shared)"),
    (3, 4, "large aim / fire"),
    (4, 4, "large reload"),
    (5, 3, "hurt (shared)"),
    (6, 5, "death (shared)"),
    (7, 4, "small idle"),
    (8, 4, "small aim / fire"),
    (9, 4, "small reload"),
    (10, 4, "melee idle"),
    (11, 5, "melee attack"),
]


def _font(size: int) -> ImageFont.ImageFont:
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ):
        try:
            return ImageFont.truetype(p, size)
        except OSError:
            continue
    return ImageFont.load_default()


def _cell(arr: np.ndarray, row: int, col: int) -> np.ndarray:
    return arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW]


def _on_bg(cell: np.ndarray, rgb: tuple[int, int, int]) -> Image.Image:
    bg = np.zeros_like(cell)
    bg[:, :, 0] = rgb[0]
    bg[:, :, 1] = rgb[1]
    bg[:, :, 2] = rgb[2]
    bg[:, :, 3] = 255
    a = cell[:, :, 3:4].astype(np.float32) / 255.0
    out = (cell[:, :, :3].astype(np.float32) * a + bg[:, :, :3].astype(np.float32) * (1.0 - a)).astype(
        np.uint8
    )
    return Image.fromarray(out)


def _zoom(im: Image.Image, scale: int) -> Image.Image:
    return im.resize((im.width * scale, im.height * scale), Image.NEAREST)


def before_after_closeup(after: np.ndarray) -> None:
    before_arr = np.array(Image.open(BEFORE).convert("RGBA")) if BEFORE.exists() else after
    y0, y1, x0, x1 = 4, 108, 48, 128
    yellow = (255, 214, 48)
    left = _zoom(_on_bg(_cell(before_arr, 0, 0)[y0:y1, x0:x1], yellow), 5)
    right = _zoom(_on_bg(_cell(after, 0, 0)[y0:y1, x0:x1], yellow), 5)
    pad, label_h, gap = 16, 42, 18
    w = pad * 2 + left.width + gap + right.width
    h = pad * 2 + label_h + left.height + 28
    canvas = Image.new("RGB", (w, h), (18, 16, 14))
    d = ImageDraw.Draw(canvas)
    title = _font(22)
    sub = _font(16)
    d.text((pad, 10), "The Convict  —  head / torso close-up  (idle f0 on yellow)", fill=(240, 220, 170), font=title)
    d.text((pad, label_h - 4), "BEFORE  global magenta key", fill=(220, 90, 80), font=sub)
    d.text((pad + left.width + gap, label_h - 4), "AFTER  flood-fill + interior fill", fill=(120, 210, 130), font=sub)
    canvas.paste(left, (pad, label_h + 18))
    canvas.paste(right, (pad + left.width + gap, label_h + 18))
    dest = OUT / "convict_before_after_closeup.png"
    canvas.save(dest)
    review = OUT / "convict_review_before_after_closeup.png"
    canvas.save(review)
    print("wrote", dest, canvas.size)
    print("wrote", review)


def animation_contact_sheet(after: np.ndarray) -> None:
    scale = 2
    pad = 10
    label_h = 22
    title_h = 40
    max_frames = max(n for _r, n, _l in ROW_LABELS)
    tile = CW * scale
    width = pad + max_frames * (tile + pad) + 210
    height = title_h + len(ROW_LABELS) * (CH * scale + label_h + pad) + pad
    canvas = Image.new("RGB", (width, height), (16, 14, 14))
    d = ImageDraw.Draw(canvas)
    d.text(
        (pad, 10),
        "The Convict  —  every animation row  (yellow cell fill makes any hole obvious)",
        fill=(240, 214, 150),
        font=_font(18),
    )
    y = title_h
    fnt = _font(14)
    small = _font(11)
    yellow = (236, 196, 42)
    for row, n, label in ROW_LABELS:
        d.text((pad, y), label, fill=(210, 196, 170), font=fnt)
        y += 18
        x = pad
        for i in range(n):
            fr = _zoom(_on_bg(_cell(after, row, i), yellow), scale)
            canvas.paste(fr, (x, y))
            d.text((x + 4, y + fr.height - 14), f"{i}", fill=(30, 24, 16), font=small)
            x += fr.width + pad
        y += CH * scale + pad
    dest = OUT / "convict_animation_contact_sheet.png"
    canvas.save(dest)
    review = OUT / "convict_review_contact_sheet.png"
    canvas.save(review)
    print("wrote", dest, canvas.size)
    print("wrote", review)


def _load_plate() -> Image.Image:
    for p in (PLATE, RES_SCENE, ROOT / "assets" / "sprites" / "world" / "residential_native.png"):
        if p.exists():
            im = Image.open(p).convert("RGBA")
            if im.size != (1280, 720):
                im = im.resize((1280, 720), Image.BICUBIC)
            return im
    return Image.new("RGBA", (1280, 720), (32, 28, 24, 255))


def airline_dr_verify(after: np.ndarray) -> None:
    """Composite idle Convict onto Airline Dr. yellow porch siding (fallback still).

    Godot capture overwrites this file when --capture-convict-holes runs.
    """
    plate = _load_plate()
    idle = Image.fromarray(_cell(after, 0, 0), "RGBA")
    # Nearest-neighbor 3× so face holes would be obvious against yellow siding.
    scale = 3
    body = idle.resize((CW * scale, CH * scale), Image.NEAREST)
    canvas = plate.copy()
    # Plant on the lit porch, facing left, in front of the yellow siding.
    x, y = 742, 198
    canvas.alpha_composite(body, (x, y))
    rgb = canvas.convert("RGB")
    d = ImageDraw.Draw(rgb)
    d.text((24, 18), "Airline Dr.  —  The Convict  (zero interior holes)", fill=(245, 236, 210), font=_font(22))
    d.text((x + 40, y + 8), "The Convict", fill=(245, 245, 245), font=_font(28))
    dest = OUT / "convict_airline_dr_verify.png"
    review = OUT / "convict_review_airline_dr.png"
    ## Do not clobber a live Godot porch capture with this sprite composite.
    if dest.exists() and dest.stat().st_size > 200_000:
        print("keep existing Godot", dest)
        if not review.exists():
            rgb.save(review)
            print("wrote", review)
        return
    rgb.save(dest)
    rgb.save(review)
    print("wrote", dest, rgb.size)
    print("wrote", review)


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    after = np.array(Image.open(SHEET).convert("RGBA"))
    before_after_closeup(after)
    animation_contact_sheet(after)
    airline_dr_verify(after)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
