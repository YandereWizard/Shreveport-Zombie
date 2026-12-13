#!/usr/bin/env python3
"""Rebuild the shared aim-arm overlays (Caleb geometry, per-character color).

Every character uses the same 96×56 left-pointing sleeve: pivot (72, 24),
palm (34, 25). Variant arms are a recolor of that geometry sampled from
each body sheet — adding a character is an art swap, not a new pipeline.
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ARM_DIR = ROOT / "assets" / "sprites" / "survivors"
NAMES = ("caleb_arm_small.png", "caleb_arm_large.png", "caleb_arm_melee.png")


def _drop_magenta(img: Image.Image) -> Image.Image:
    sys.path.insert(0, str(ROOT / "tools"))
    import numpy as np
    from survivor_sheet_ops import drop_chroma_magenta

    arr = drop_chroma_magenta(np.array(img.convert("RGBA"), dtype=np.uint8))
    arr[arr[:, :, 3] < 18] = (0, 0, 0, 0)
    return Image.fromarray(arr, "RGBA")


def _paint_kind(kind: str) -> Image.Image:
    sys.path.insert(0, str(ROOT / "tools"))
    from rebuild_player_gunless_sheet import paint_arm

    return _drop_magenta(paint_arm(kind))


def main() -> int:
    illustrated = ROOT / "tools" / "refs" / "survivor_illustrated" / "body_sheet.jpg"
    if illustrated.exists():
        print("illustrated Convict template present — skip procedural aim-arm paint")
        return 0
    ARM_DIR.mkdir(parents=True, exist_ok=True)
    kinds = ("small", "large", "melee")
    for kind, name in zip(kinds, NAMES):
        dest = ARM_DIR / name
        img = _paint_kind(kind)
        img.save(dest)
        opaque = sum(img.getchannel("A").histogram()[21:])
        print("wrote", dest, "opaque", opaque)
    _recolor_variant_arms()
    return 0


def _recolor_variant_arms() -> None:
    sys.path.insert(0, str(ROOT / "tools"))
    import numpy as np
    from PIL import Image as PILImage
    import survivor_sheet_ops as ops

    sheets = {
        "dee": ARM_DIR / "survivor_dee_sheet.png",
        "roland": ARM_DIR / "survivor_roland_sheet.png",
        "mike": ARM_DIR / "survivor_mike_sheet.png",
    }
    fallback_hsv = {
        "dee": (0.52, 0.48, 0.38),
        "roland": (0.28, 0.46, 0.36),
        "mike": (0.60, 0.42, 0.40),
    }
    for prefix, sheet_path in sheets.items():
        jacket_rgb = skin_rgb = None
        if sheet_path.exists():
            arr = np.array(PILImage.open(sheet_path).convert("RGBA"), dtype=np.uint8)
            idle = ops.cell(arr, 0, 0)
            jacket_rgb, skin_rgb = ops.sample_jacket_and_skin(idle)
            print(f"{prefix} arm samples jacket={jacket_rgb} skin={skin_rgb}")
        for kind in ("small", "large", "melee"):
            src_path = ARM_DIR / f"caleb_arm_{kind}.png"
            if not src_path.exists():
                continue
            src = PILImage.open(src_path).convert("RGBA")
            dest = ARM_DIR / f"{prefix}_arm_{kind}.png"
            if jacket_rgb is not None and skin_rgb is not None:
                ops.recolor_arm_from_body(src, jacket_rgb, skin_rgb).save(dest)
            else:
                ops.recolor_arm(src, fallback_hsv[prefix]).save(dest)
            ops.write_import_if_missing(dest, f"uid://{prefix}arm{kind}xx")
            print("wrote", dest)


if __name__ == "__main__":
    raise SystemExit(main())
