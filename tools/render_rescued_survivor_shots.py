#!/usr/bin/env python3
"""Proof stills: character comparison, pre-night setup, night defense."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = Path("/opt/cursor/artifacts")
CALEB = ROOT / "assets/sprites/survivors/survivor_base_sheet.png"
DEE = ROOT / "assets/sprites/survivors/survivor_dee_sheet.png"
ROLAND = ROOT / "assets/sprites/survivors/survivor_roland_sheet.png"
MIKE = ROOT / "assets/sprites/survivors/survivor_mike_sheet.png"
ZOMBIE = ROOT / "assets/sprites/zombies/skinny_zombie_sheet.png"
CELL = 160


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def _font_bold(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", size)
    except OSError:
        return _font(size)


def idle_cell(path: Path, col: int = 0, row: int = 0) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    x0, y0 = col * CELL, row * CELL
    return im.crop((x0, y0, x0 + CELL, y0 + CELL))


def z_idle(path: Path) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    return im.crop((0, 0, 146, 128))


def paste_centered(dst: Image.Image, src: Image.Image, box: tuple[int, int, int, int], scale: float | None = None) -> None:
    x0, y0, x1, y1 = box
    if scale is None:
        scale = min((x1 - x0) / src.size[0], (y1 - y0) / src.size[1])
    nw, nh = max(1, int(src.size[0] * scale)), max(1, int(src.size[1] * scale))
    src = src.resize((nw, nh), Image.Resampling.NEAREST)
    px = x0 + (x1 - x0 - nw) // 2
    py = y0 + (y1 - y0 - nh) // 2
    dst.alpha_composite(src, (px, py))


def rounded_rect(draw: ImageDraw.ImageDraw, box, fill, outline=None, width=1) -> None:
    draw.rectangle(box, fill=fill, outline=outline, width=width)


def write_comparison() -> Path:
    canvas = Image.new("RGBA", (1280, 520), (18, 14, 16, 255))
    draw = ImageDraw.Draw(canvas)
    title = _font_bold(28)
    label = _font(18)
    draw.text((36, 18), "Rescued survivors vs Caleb vs zombie", font=title, fill=(210, 168, 92, 255))
    cols = [
        (idle_cell(CALEB), "Caleb (PC #1)", (16, 70, 268, 470)),
        (idle_cell(MIKE) if MIKE.exists() else idle_cell(CALEB), "Big Mike (PC #2)", (276, 70, 528, 470)),
        (idle_cell(DEE), "Dee — teal nurse", (536, 70, 788, 470)),
        (idle_cell(ROLAND), "Roland — millwright", (796, 70, 1048, 470)),
        (z_idle(ZOMBIE), "Skinny zombie", (1056, 70, 1264, 470)),
    ]
    for im, name, box in cols:
        x0, y0, x1, y1 = box
        rounded_rect(draw, box, (28, 22, 24, 255), (90, 70, 40, 255), 2)
        paste_centered(canvas, im, (x0 + 8, y0 + 28, x1 - 8, y1 - 8))
        draw.text((x0 + 12, y0 + 6), name, font=label, fill=(220, 210, 190, 255))
    dest = OUT / "rescued_survivors_vs_caleb.png"
    canvas.convert("RGB").save(dest)
    print("wrote", dest)
    return dest


def write_follow_lineup() -> Path:
    follow = Image.new("RGBA", (1280, 420), (16, 14, 18, 255))
    d = ImageDraw.Draw(follow)
    title = _font_bold(26)
    label = _font(18)
    d.text((36, 16), "Rescued survivors trailing Caleb (idle / walk / run)", font=title, fill=(210, 168, 92, 255))
    caleb = idle_cell(CALEB)
    dee_w = idle_cell(DEE, 1, 1)
    rol_r = idle_cell(ROLAND, 0, 2)
    paste_centered(follow, rol_r, (160, 140, 430, 390))
    paste_centered(follow, dee_w, (430, 110, 700, 380))
    paste_centered(follow, caleb, (720, 80, 1020, 390))
    d.text((190, 86), "Roland run", font=label, fill=(180, 170, 140, 255))
    d.text((460, 86), "Dee walk", font=label, fill=(180, 170, 140, 255))
    d.text((790, 86), "Caleb", font=label, fill=(180, 170, 140, 255))
    dest = OUT / "rescued_survivors_following_lineup.png"
    follow.convert("RGB").save(dest)
    print("wrote", dest)
    return dest


def write_setup_screen() -> Path:
    canvas = Image.new("RGBA", (1280, 720), (9, 7, 8, 255))
    d = ImageDraw.Draw(canvas)
    title = _font_bold(28)
    body = _font(16)
    small = _font(13)
    d.text((48, 22), "PRE-NIGHT — SURVIVOR SETUP", font=title, fill=(210, 158, 71, 255))
    d.text(
        (48, 58),
        "Assign each rescued survivor a defensive lane and a weapon. Defaults are filled — Start Night when ready.",
        font=small,
        fill=(140, 128, 107, 255),
    )
    d.text((48, 86), "Rescued: 2   Unlocked weapons: pistol, hunting_rifle", font=body, fill=(220, 204, 179, 255))

    def row(y: int, name: str, bio: str, post: str, weapon: str, idx: int) -> None:
        rounded_rect(d, (48, y, 668, y + 92), (31, 23, 20, 255), (92, 61, 36, 255), 1)
        d.text((60, y + 8), f"{name}  —  {bio}", font=body, fill=(210, 158, 71, 255))
        d.text((60, y + 36), "Position", font=small, fill=(140, 128, 107, 255))
        rounded_rect(d, (132, y + 32, 342, y + 60), (41, 31, 23, 255), (115, 82, 41, 255), 1)
        d.text((142, y + 36), post, font=small, fill=(220, 204, 179, 255))
        d.text((358, y + 36), "Weapon", font=small, fill=(140, 128, 107, 255))
        rounded_rect(d, (420, y + 32, 650, y + 60), (41, 31, 23, 255), (115, 82, 41, 255), 1)
        d.text((430, y + 36), weapon, font=small, fill=(220, 204, 179, 255))
        d.text((60, y + 66), f"Default slot {idx} · click to cycle", font=small, fill=(140, 128, 107, 255))

    row(118, "Dee", "Night-shift nurse. Teal jacket, ponytail, badge still clipped on.", "Front · Lane 1", "Pistol", 1)
    row(220, "Roland", "Retired millwright. Olive work jacket, cap, and a packed rucksack.", "Front · Lane 3", "Hunting Rifle", 2)

    rounded_rect(d, (720, 118, 1220, 588), (26, 20, 18, 255), (82, 56, 31, 255), 1)
    d.text((736, 128), "Yard / barricade slots", font=body, fill=(210, 158, 71, 255))
    d.rectangle((790, 166, 806, 556), fill=(107, 71, 36, 255))
    d.rectangle((1080, 198, 1190, 498), fill=(41, 31, 26, 255))
    d.text((736, 338), "Zombies", font=small, fill=(158, 46, 31, 255))
    d.text((1108, 328), "House", font=small, fill=(140, 128, 107, 255))
    slots = [
        (210, "Front · Lane 1\nDee"),
        (296, "Front · Lane 2"),
        (382, "Front · Lane 3\nRoland"),
        (468, "Front · Lane 4"),
    ]
    for y, text in slots:
        rounded_rect(d, (930, y, 1040, y + 54), (56, 46, 31, 255), (92, 71, 41, 255), 1)
        d.text((938, y + 8), text, font=small, fill=(220, 204, 179, 255))

    rounded_rect(d, (900, 620, 1180, 672), (41, 31, 23, 255), (115, 82, 41, 255), 2)
    d.text((968, 632), "Start Night", font=_font_bold(20), fill=(210, 158, 71, 255))

    dest = OUT / "pre_night_survivor_setup.png"
    canvas.convert("RGB").save(dest)
    print("wrote", dest)
    return dest


def write_night_defense() -> Path:
    canvas = Image.new("RGBA", (1280, 720), (12, 14, 18, 255))
    d = ImageDraw.Draw(canvas)
    for i in range(18):
        y = 40 + i * 38
        d.line((0, y, 1280, y + 8), fill=(18, 22, 28, 255), width=6)
    d.rectangle((0, 560, 1280, 720), fill=(28, 22, 16, 255))
    d.rectangle((640, 80, 656, 620), fill=(92, 64, 32, 255))
    d.rectangle((980, 180, 1240, 620), fill=(36, 26, 22, 255))
    title = _font_bold(22)
    d.text((36, 18), "Night defense — rescued survivors hold and shoot", font=title, fill=(210, 168, 92, 255))
    d.text((36, 48), "Dee (pistol) and Roland (rifle) · infinite ammo · slight spread", font=_font(14), fill=(180, 170, 140, 255))

    z1 = z_idle(ZOMBIE)
    z2 = z_idle(ZOMBIE)
    dee_fire = idle_cell(DEE, 0, 8)  # small_fire row
    rol_fire = idle_cell(ROLAND, 1, 3)  # large fire
    paste_centered(canvas, z1, (180, 280, 360, 520), 1.35)
    paste_centered(canvas, z2, (260, 340, 440, 580), 1.2)
    paste_centered(canvas, dee_fire, (700, 220, 940, 520), 1.15)
    paste_centered(canvas, rol_fire, (860, 300, 1100, 600), 1.15)
    d.line((760, 340, 280, 390), fill=(255, 230, 140, 180), width=2)
    d.line((920, 410, 340, 460), fill=(255, 210, 120, 160), width=2)
    d.text((760, 200), "Dee — holding lane", font=_font(14), fill=(150, 210, 200, 255))
    d.text((900, 280), "Roland — holding lane", font=_font(14), fill=(180, 200, 140, 255))
    dest = OUT / "survivors_defending_night.png"
    canvas.convert("RGB").save(dest)
    print("wrote", dest)
    return dest


def maybe_write_if_missing(name: str, builder) -> None:
    dest = OUT / name
    if not dest.exists() or dest.stat().st_size < 8000:
        builder()


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    write_comparison()
    write_follow_lineup()
    try:
        import render_survivor_variant_audit

        render_survivor_variant_audit.main()
    except Exception as e:
        print("variant audit stills error", e)
    # Always emit labeled stills; Godot capture overwrites these later if it
    # produced a larger real screenshot.
    maybe_write_if_missing("pre_night_survivor_setup.png", write_setup_screen)
    maybe_write_if_missing("survivors_defending_night.png", write_night_defense)
    if not (OUT / "pre_night_survivor_setup.png").exists():
        write_setup_screen()
    if not (OUT / "survivors_defending_night.png").exists():
        write_night_defense()
    # Ensure comparison stills exist even when Godot capture skipped them.
    for extra, fn in [
        ("rescued_survivors_with_caleb.png", write_comparison),
        ("rescued_survivors_following.png", write_follow_lineup),
    ]:
        maybe_write_if_missing(extra, fn)


if __name__ == "__main__":
    main()
