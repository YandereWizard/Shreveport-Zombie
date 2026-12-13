#!/usr/bin/env python3
"""Contact sheets for the player/zombie animation polish pass."""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
ZSHEET = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
ZMETA = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
OUT = Path("/opt/cursor/artifacts")


def font(size: int = 16) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def cell(sheet: Image.Image, row: int, col: int, cw: int, ch: int) -> Image.Image:
    return sheet.crop((col * cw, row * ch, (col + 1) * cw, (row + 1) * ch))


def zoom(im: Image.Image, scale: int = 2) -> Image.Image:
    return im.resize((im.width * scale, im.height * scale), Image.NEAREST)


def main() -> int:
    meta = json.loads(ZMETA.read_text())
    packed = meta["animations"]
    cw = int(meta["cell_width"])
    ch = int(meta["cell_height"])
    sheet = Image.open(ZSHEET).convert("RGBA")
    rows = [
        ("walk", "walk_left", 6),
        ("run (walk row, 13 fps)", "run_left", 6),
        ("attack", "attack_left", 4),
        ("leg_stun", "leg_stun", 4),
        ("fall_down (buckle / catch / land)", "fall_down", 6),
        ("crawl (hand-over-hand)", "crawl_left", 6),
        ("crawl_attack", "crawl_attack_left", 4),
        ("death (body)", "death", 6),
        ("headshot high overkill (>=16, headless)", "headshot_death", 6),
        ("headshot low overkill (<16, partial head)", "headshot_death_partial", 6),
    ]
    scale = 2
    pad = 10
    label_h = 22
    title_h = 36
    row_h = ch * scale + label_h + pad
    max_frames = max(n for _t, _n, n in rows)
    width = pad + max_frames * (cw * scale + pad)
    height = title_h + len(rows) * row_h + pad
    out = Image.new("RGBA", (width, height), (28, 24, 26, 255))
    draw = ImageDraw.Draw(out)
    draw.text(
        (pad, 8),
        "Zombie animation audit  —  walk / attack / fall_down / crawl / crawl_attack / headshot overkill",
        fill=(240, 214, 150, 255),
        font=font(18),
    )
    y = title_h
    fnt = font(13)
    bg = (48, 44, 46, 255)
    for title, name, n in rows:
        spec = packed[name]
        row = int(spec["row"])
        draw.text((pad, y), title, fill=(210, 196, 170, 255), font=fnt)
        y += 18
        x = pad
        for i in range(n):
            fr = zoom(cell(sheet, row, i, cw, ch), scale)
            tile = Image.new("RGBA", fr.size, bg)
            tile.alpha_composite(fr)
            out.alpha_composite(tile, (x, y))
            draw.text((x + 4, y + fr.height + 2), f"{i}", fill=(170, 160, 150, 255), font=font(11))
            x += fr.width + pad
        y += ch * scale + pad + 4
    OUT.mkdir(parents=True, exist_ok=True)
    dest = OUT / "zombie_animation_audit.png"
    out.convert("RGB").save(dest, "PNG")
    print("wrote", dest, out.size)
    annotate_player_grid()
    return 0


def annotate_player_grid() -> None:
    dest = OUT / "player_guns_reload_check.png"
    if not dest.exists():
        return
    img = Image.open(dest).convert("RGB")
    draw = ImageDraw.Draw(img)
    labels = []
    for name in (
        "pistol",
        "hunting_rifle",
        "assault_rifle",
        "revolver",
        "shotgun",
        "mp5",
        "m14",
        "baseball_bat",
        "chainsaw",
        "luger_p08",
    ):
        labels.append(f"{name} AIM")
        labels.append(f"{name} RELOAD" if name not in ("baseball_bat", "chainsaw") else f"{name} SWING")
    cols = 4
    rows = max(1, (len(labels) + cols - 1) // cols)
    cell_w = img.width // cols
    cell_h = img.height // rows
    fnt = font(13)
    for i, label in enumerate(labels):
        gx = (i % cols) * cell_w
        gy = (i // cols) * cell_h
        draw.rectangle((gx, gy, gx + cell_w, gy + 18), fill=(12, 10, 10))
        draw.text((gx + 8, gy + 2), label, fill=(240, 214, 150), font=fnt)
    img.save(dest, "PNG")
    print("labeled", dest)


if __name__ == "__main__":
    raise SystemExit(main())
