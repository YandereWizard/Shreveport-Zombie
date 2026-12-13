#!/usr/bin/env python3
"""Number and title the Agent 2 Godot contact sheets."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OUT = Path("/opt/cursor/artifacts")


def font(size: int = 14) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def label_states(path: Path) -> None:
    if not path.exists():
        print("missing", path)
        return
    img = Image.open(path).convert("RGB")
    draw = ImageDraw.Draw(img)
    rows = ["idle", "walk", "run", "hurt", "death"]
    frames = [4, 6, 6, 3, 5]
    cell_h = img.height // len(rows)
    cell_w = img.width // 6
    fnt = font(13)
    for r, (title, n) in enumerate(zip(rows, frames)):
        for c in range(n):
            x = c * cell_w
            y = r * cell_h
            draw.rectangle((x, y, x + cell_w, y + 18), fill=(12, 10, 10))
            draw.text((x + 6, y + 2), f"{title} f{c}", fill=(240, 214, 150), font=fnt)
    img.save(path)
    print("labeled", path, img.size)


def label_weapons(path: Path) -> None:
    if not path.exists():
        print("missing", path)
        return
    img = Image.open(path).convert("RGB")
    draw = ImageDraw.Draw(img)
    weapons = [
        "pistol",
        "hunting_rifle",
        "assault_rifle",
        "revolver",
        "shotgun",
        "mp5",
        "baseball_bat",
        "chainsaw",
        "double_barrel",
    ]
    cols = [
        "AIM",
        "FIRE f0",
        "FIRE f1",
        "FIRE f2",
        "FIRE f3",
        "RELOAD/SWING f0",
        "RELOAD/SWING f1",
        "RELOAD/SWING f2",
        "RELOAD/SWING f3",
    ]
    cell_w = img.width // len(cols)
    cell_h = img.height // len(weapons)
    fnt = font(11)
    melee = {"baseball_bat", "chainsaw"}
    for r, wid in enumerate(weapons):
        for c, col in enumerate(cols):
            label = col.replace("RELOAD/SWING", "SWING" if wid in melee else "RELOAD")
            x = c * cell_w
            y = r * cell_h
            draw.rectangle((x, y, x + cell_w, y + 16), fill=(12, 10, 10))
            draw.text((x + 4, y + 1), f"{wid} {label}", fill=(240, 214, 150), font=fnt)
    img.save(path)
    print("labeled", path, img.size)


def main() -> int:
    label_states(OUT / "agent2_player_states_fixed.png")
    label_weapons(OUT / "agent2_player_weapons_fixed.png")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
