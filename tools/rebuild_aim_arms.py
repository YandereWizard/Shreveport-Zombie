#!/usr/bin/env python3
"""Keep Caleb's painted aim-arm sleeves, strip only the baked guns."""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ARM_DIR = ROOT / "assets" / "sprites" / "survivors"
NAMES = ("caleb_arm_small.png", "caleb_arm_large.png", "caleb_arm_melee.png")


def git_show(rel: str) -> Image.Image:
    data = subprocess.check_output(["git", "show", f"HEAD:{rel}"], cwd=ROOT)
    from io import BytesIO

    return Image.open(BytesIO(data)).convert("RGBA")


def is_skin(r: int, g: int, b: int) -> bool:
    return r > 130 and g > 80 and b > 50 and r > b + 20 and g > b


def is_plaid(r: int, g: int, b: int) -> bool:
    if r < 35 and g < 30:
        return False
    return r > 40 and g > 20 and r >= g >= b - 8 and (r - b) > 8


def strip_baked_gun(src: Image.Image) -> Image.Image:
    """Erase gunmetal / barrel pixels left of the palm; keep sleeve + hand."""
    img = src.copy()
    px = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 16:
                continue
            if is_skin(r, g, b):
                continue
            # Distal reach is the baked pistol. Keep only skin there.
            if x < 16:
                px[x, y] = (0, 0, 0, 0)
                continue
            if is_plaid(r, g, b) and r > 70:
                continue
            mx = max(r, g, b)
            mn = min(r, g, b)
            gunmetal = mx < 92 and (mx - mn) < 36
            dark_steel = mx < 70 and b >= g - 6
            if x <= 34 and y <= 17:
                px[x, y] = (0, 0, 0, 0)
            elif x <= 26 and (gunmetal or dark_steel or y <= 19):
                px[x, y] = (0, 0, 0, 0)
    return img


def paint_fallback(kind: str) -> Image.Image:
    """Tapered sleeve + palm if git restore fails."""
    img = Image.new("RGBA", (96, 56), (0, 0, 0, 0))
    draw = Image.ImageDraw.Draw if False else None
    from PIL import ImageDraw

    d = ImageDraw.Draw(img)
    outline = (46, 24, 20, 255)
    plaid = (124, 88, 58, 255)
    plaid_d = (88, 60, 40, 255)
    plaid_h = (148, 110, 74, 255)
    skin = (172, 122, 92, 255)
    skin_d = (132, 86, 64, 255)
    d.polygon([(74, 16), (78, 34), (42, 32), (40, 18)], fill=outline)
    d.polygon([(72, 18), (76, 32), (44, 30), (42, 20)], fill=plaid)
    d.rectangle((46, 20, 70, 24), fill=plaid_h)
    d.rectangle((48, 28, 68, 31), fill=plaid_d)
    d.polygon([(44, 18), (42, 32), (18, 30), (16, 20)], fill=outline)
    d.polygon([(42, 20), (40, 30), (20, 28), (18, 22)], fill=plaid)
    if kind == "large":
        d.ellipse((10, 18, 24, 34), fill=outline)
        d.ellipse((12, 20, 22, 32), fill=plaid)
    elif kind == "melee":
        d.ellipse((10, 16, 24, 36), fill=outline)
        d.ellipse((12, 18, 22, 34), fill=plaid)
    d.ellipse((4, 18, 18, 32), fill=outline)
    d.ellipse((6, 20, 16, 30), fill=skin)
    d.rectangle((7, 21, 12, 25), fill=skin_d)
    return img


def main() -> int:
    ARM_DIR.mkdir(parents=True, exist_ok=True)
    paths = [ARM_DIR / name for name in NAMES]
    if all(p.exists() for p in paths):
        # Authored painted overlays (rebuild_player_gunless_sheet.py) must stay
        # distinct. Never copy one sleeve onto small/large/melee.
        print("keeping authored painted arms (distinct small/large/melee)")
        return 0
    try:
        small_src = git_show("assets/sprites/survivors/caleb_arm_small.png")
    except (subprocess.CalledProcessError, OSError):
        small_src = None
    kinds = ("small", "large", "melee")
    for kind, name in zip(kinds, NAMES):
        dest = ARM_DIR / name
        if small_src is not None:
            img = strip_baked_gun(small_src)
        else:
            img = paint_fallback(kind)
        img.save(dest)
        opaque = sum(img.getchannel("A").histogram()[21:])
        print("wrote", dest, "opaque", opaque)
    _recolor_variant_arms()
    return 0


def _recolor_variant_arms() -> None:
    try:
        from survivor_sheet_ops import recolor_arm, write_import_if_missing
    except ImportError:
        sys.path.insert(0, str(ROOT / "tools"))
        from survivor_sheet_ops import recolor_arm, write_import_if_missing
    jackets = {
        "dee": (0.52, 0.48, 0.38),
        "roland": (0.22, 0.46, 0.36),
        "mike": (0.02, 0.42, 0.26),
    }
    for prefix, hsv in jackets.items():
        for kind in ("small", "large", "melee"):
            src_path = ARM_DIR / f"caleb_arm_{kind}.png"
            if not src_path.exists():
                continue
            dest = ARM_DIR / f"{prefix}_arm_{kind}.png"
            recolor_arm(Image.open(src_path).convert("RGBA"), hsv).save(dest)
            write_import_if_missing(dest, f"uid://{prefix}arm{kind}xx")
            print("wrote", dest)


if __name__ == "__main__":
    raise SystemExit(main())
