#!/usr/bin/env python3
"""Dark-bg verification: skinny sheet, legless crawl + matching leg, dog vs convict."""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = Path("/opt/cursor/artifacts")
SKINNY_PNG = ROOT / "assets/sprites/zombies/skinny_zombie_sheet.png"
SKINNY_JSON = ROOT / "assets/sprites/zombies/skinny_zombie_sheet.json"
LEG_PNG = ROOT / "assets/sprites/zombies/skinny_zombie_leg_gib.png"
DOG_PNG = ROOT / "assets/sprites/zombies/zombie_dog_sheet.png"
DOG_JSON = ROOT / "assets/sprites/zombies/zombie_dog_sheet.json"
CONVICT_PNG = ROOT / "assets/sprites/survivors/survivor_base_sheet.png"
CONVICT_META = ROOT / "assets/sprites/survivors/metadata.json"

DOG_RELATIVE = 0.54
HUMAN = 96.0


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def cell_from(sheet: Image.Image, meta: dict, anim: str, frame: int) -> Image.Image:
    info = meta["animations"][anim] if "animations" in meta and isinstance(meta["animations"], dict) else None
    if info is None:
        # survivor metadata uses a list
        rec = next(a for a in meta["animations"] if a["name"] == anim)
        cw, ch = int(meta["cell_width"]), int(meta["cell_height"])
        row, col = int(rec["row"]), frame
    else:
        cw, ch = int(meta["cell_width"]), int(meta["cell_height"])
        row, col = int(info["row"]), int(info["col"]) + frame
    return sheet.crop((col * cw, row * ch, (col + 1) * cw, (row + 1) * ch)).convert("RGBA")


def paste_on(bg: Image.Image, sprite: Image.Image, x: int, y: int) -> None:
    bg.alpha_composite(sprite, (x, y))


def main() -> int:
    skinny_sheet = Image.open(SKINNY_PNG).convert("RGBA")
    skinny = json.loads(SKINNY_JSON.read_text())
    dog_sheet = Image.open(DOG_PNG).convert("RGBA")
    dog = json.loads(DOG_JSON.read_text())
    convict_sheet = Image.open(CONVICT_PNG).convert("RGBA")
    convict = json.loads(CONVICT_META.read_text())
    leg = Image.open(LEG_PNG).convert("RGBA")

    # --- (a) sheet already written by the packer; also dump a compact strip ---
    dark = Image.new("RGBA", skinny_sheet.size, (14, 10, 12, 255))
    dark.alpha_composite(skinny_sheet)
    dark.save(OUT / "skinny_zombie_sheet_on_dark.png")

    # --- (b) standing / legless crawl / matching leg ---
    idle = cell_from(skinny_sheet, skinny, "idle", 0)
    crawl = cell_from(skinny_sheet, skinny, "crawl_left", 2)
    fall = cell_from(skinny_sheet, skinny, "fall_down", 2)
    scale = 4
    tiles = [("Standing idle", idle), ("Fall down (legless)", fall), ("Crawl (legless)", crawl)]
    pad = 16
    cw, ch = idle.size[0] * scale, idle.size[1] * scale
    b = Image.new("RGBA", (pad + 4 * (cw + pad), ch + 56), (16, 12, 14, 255))
    d = ImageDraw.Draw(b)
    font = _font(16)
    for i, (lab, im) in enumerate(tiles):
        card = Image.new("RGBA", idle.size, (22, 18, 20, 255))
        card.alpha_composite(im)
        zoom = card.resize((cw, ch), Image.Resampling.NEAREST)
        x = pad + i * (cw + pad)
        b.paste(zoom, (x, 32))
        d.text((x + 8, 8), lab, fill=(230, 210, 160, 255), font=font)
    # leg gib, nearest-zoomed
    lg = Image.new("RGBA", idle.size, (22, 18, 20, 255))
    lx = (idle.size[0] - leg.size[0]) // 2
    ly = (idle.size[1] - leg.size[1]) // 2
    lg.alpha_composite(leg, (lx, ly))
    b.paste(lg.resize((cw, ch), Image.Resampling.NEAREST), (pad + 3 * (cw + pad), 32))
    d.text((pad + 3 * (cw + pad) + 8, 8), "Matching severed-leg gib", fill=(230, 210, 160, 255), font=font)
    b.save(OUT / "skinny_standing_crawl_leg.png")

    # --- (c) convict vs skinny vs enlarged dog, identity scale ---
    conv = cell_from(convict_sheet, convict, "idle", 0)
    dog_idle = cell_from(dog_sheet, dog, "idle", 0)
    dog_run = cell_from(dog_sheet, dog, "run_right", 2)
    conv_h = float(convict.get("character_height_px", 136))
    dog_h = float(dog.get("target_standing", 111))
    skinny_h = float(skinny.get("target_standing", 96))
    # Render at 2.4× identity pixels so withers/feet share a baseline.
    mag = 2.4
    conv_s = mag * (HUMAN / conv_h)
    sk_s = mag * (HUMAN / skinny_h)
    dog_s = mag * (HUMAN * DOG_RELATIVE / dog_h)
    conv_r = conv.resize((max(8, int(conv.size[0] * conv_s)), max(8, int(conv.size[1] * conv_s))), Image.Resampling.NEAREST)
    sk_r = idle.resize((max(8, int(idle.size[0] * sk_s)), max(8, int(idle.size[1] * sk_s))), Image.Resampling.NEAREST)
    dog_r = dog_idle.resize((max(8, int(dog_idle.size[0] * dog_s)), max(8, int(dog_idle.size[1] * dog_s))), Image.Resampling.NEAREST)
    dog_rr = dog_run.resize((max(8, int(dog_run.size[0] * dog_s)), max(8, int(dog_run.size[1] * dog_s))), Image.Resampling.NEAREST)
    W = 80 + conv_r.size[0] + sk_r.size[0] + dog_r.size[0] + dog_rr.size[0] + 120
    H = 80 + max(conv_r.size[1], sk_r.size[1], dog_r.size[1], dog_rr.size[1])
    cimg = Image.new("RGBA", (W, H), (16, 12, 14, 255))
    draw = ImageDraw.Draw(cimg)
    baseline = H - 28
    x = 28
    paste_on(cimg, conv_r, x, baseline - conv_r.size[1])
    draw.text((x, 12), "Convict", fill=(210, 200, 170, 255), font=_font(18))
    x += conv_r.size[0] + 24
    paste_on(cimg, sk_r, x, baseline - sk_r.size[1])
    draw.text((x, 12), "Skinny zombie", fill=(210, 200, 170, 255), font=_font(18))
    x += sk_r.size[0] + 24
    paste_on(cimg, dog_r, x, baseline - dog_r.size[1])
    draw.text((x, 12), f"Zombie dog  {DOG_RELATIVE:.2f}x", fill=(230, 180, 130, 255), font=_font(18))
    x += dog_r.size[0] + 24
    paste_on(cimg, dog_rr, x, baseline - dog_rr.size[1])
    draw.text((x, 12), "Dog sprint", fill=(230, 180, 130, 255), font=_font(18))
    draw.line([(16, baseline), (W - 16, baseline)], fill=(70, 160, 80, 180), width=1)
    cimg.save(OUT / "dog_vs_convict_skinny.png")
    print("wrote", OUT / "skinny_zombie_sheet_on_dark.png")
    print("wrote", OUT / "skinny_standing_crawl_leg.png")
    print("wrote", OUT / "dog_vs_convict_skinny.png")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
