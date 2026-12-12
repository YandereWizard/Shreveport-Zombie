#!/usr/bin/env python3
"""2-panel Riverfront Casino preview (intact vs mixed damage stages)."""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = Path("/opt/cursor/artifacts/casino_map_preview.png")
KIT = ROOT / "data" / "barricade_kits" / "casino.json"


def _font(size: int):
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    ):
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def _place_wall(scene: Image.Image, kit: dict, stages: list[int]) -> Image.Image:
    play = scene.convert("RGBA").copy()
    sprite_dir = ROOT / str(kit.get("sprite_dir", "assets/sprites/barricade_casino"))
    span = 656.0 - 72.0
    segs = kit.get("segments") or []
    n = max(1, int(kit.get("segment_count", len(segs) or 6)))
    sample = sprite_dir / "section_0_stage_1.png"
    if not sample.exists():
        return play
    spr0 = Image.open(sample).convert("RGBA")
    s = span / max(1, spr0.height)
    tw, th = max(8, int(spr0.width * s)), max(8, int(spr0.height * s))
    fu = float(kit.get("front_u", 0.22))
    front_x = 1008.0 - 52.0 * 0.5
    x = int(front_x - fu * tw)
    y = 72
    for i, stage in enumerate(stages):
        name = f"section_{i}_rubble.png" if stage <= 0 else f"section_{i}_stage_{stage}.png"
        p = sprite_dir / name
        if not p.exists():
            continue
        sl = Image.open(p).convert("RGBA").resize((tw, th), Image.LANCZOS)
        play.alpha_composite(sl, (x, y))
    return play


def _caption(img: Image.Image, text: str) -> None:
    d = ImageDraw.Draw(img)
    f = _font(22)
    d.text((24, 14), text, font=f, fill=(255, 214, 120, 255), stroke_width=4, stroke_fill=(0, 0, 0, 220))


def _silhouette(img: Image.Image, x: float, y: float, scale: float, color: tuple[int, int, int, int], survivor: bool = False) -> None:
    """Simple Y-depth stand-in so the fallback preview shows perspective."""
    d = ImageDraw.Draw(img)
    s = scale
    hx, hy = x, y - 38 * s
    d.ellipse([hx - 9 * s, hy - 11 * s, hx + 9 * s, hy + 11 * s], fill=color)
    d.rounded_rectangle([hx - 11 * s, hy + 10 * s, hx + 11 * s, y + 4 * s], radius=max(2, int(4 * s)), fill=color)
    d.ellipse([hx - 7 * s, y - 2 * s, hx - 1 * s, y + 8 * s], fill=color)
    d.ellipse([hx + 1 * s, y - 2 * s, hx + 7 * s, y + 8 * s], fill=color)
    if survivor:
        d.rectangle([hx - 18 * s, hy + 6 * s, hx - 8 * s, hy + 10 * s], fill=(210, 190, 120, 230))


def _actors(img: Image.Image) -> None:
    # Far (top) → near (bottom). PerspectiveScale FAR 0.76 … NEAR 1.24.
    zs = [
        (160, 110, 0.78, (92, 122, 70, 230), False),
        (260, 190, 0.88, (86, 110, 64, 230), False),
        (390, 270, 0.98, (80, 104, 58, 230), False),
        (520, 360, 1.08, (74, 96, 52, 230), False),
        (180, 520, 1.18, (70, 90, 48, 230), False),
        (340, 580, 1.22, (66, 84, 44, 230), False),
        (1088, 360, 1.06, (196, 150, 92, 240), True),
    ]
    for x, y, s, c, surv in zs:
        _silhouette(img, x, y, s, c, survivor=surv)


def main() -> None:
    if OUT.exists() and OUT.stat().st_size > 40000:
        ## Prefer the Godot 2-panel capture (survivor + live Y-depth).
        print("keep existing", OUT, OUT.stat().st_size)
        return
    kit = json.loads(KIT.read_text()) if KIT.exists() else {}
    scene_path = ROOT / "assets" / "sprites" / "world" / "casino_scene.png"
    if not scene_path.exists():
        print("missing casino scene")
        return
    scene = Image.open(scene_path).convert("RGBA")
    if scene.size != (1280, 720):
        scene = scene.resize((1280, 720), Image.LANCZOS)
    left = _place_wall(scene, kit, [1, 1, 1, 1, 1, 1])
    _actors(left)
    _caption(left, "RIVERFRONT CASINO  —  intact slot wall, Red River")
    right = _place_wall(scene, kit, [1, 2, 3, 0, 2, 1])
    _actors(right)
    _caption(right, "SLOT STAGES  —  100% / 60% / 30% / 0% rubble")
    combo = Image.new("RGBA", (2560, 720), (0, 0, 0, 255))
    combo.paste(left, (0, 0))
    combo.paste(right, (1280, 0))
    d = ImageDraw.Draw(combo)
    d.line([(1279, 0), (1279, 719)], fill=(255, 184, 96, 255), width=2)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    combo.convert("RGB").save(OUT)
    print("wrote", OUT, combo.size)


if __name__ == "__main__":
    main()
