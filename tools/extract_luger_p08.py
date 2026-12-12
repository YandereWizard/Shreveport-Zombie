#!/usr/bin/env python3
"""Slice the top-row WWII Luger P08 from the hand-illustrated #00FF00 plate.

Crops ONLY the pistol on the top row (never the Kar98 / StG plates below),
chroma-keys #00FF00, despills G = min(G, max(R, B)) on fringe pixels, and
writes a game-ready RGBA sprite plus grip / muzzle spec.
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "refs" / "luger_p08_plate.jpg"
OUT_PNG = ROOT / "assets" / "sprites" / "weapons" / "luger_p08.png"
OUT_SPEC = ROOT / "assets" / "sprites" / "weapons" / "luger_p08_spec.json"
ART_PNG = ROOT / "art" / "weapons" / "luger_p08.png"


def chroma_key_despill(src: Image.Image) -> Image.Image:
    """Key #00FF00, despill G=min(G,max(R,B)) along edges. 0 green-fringe pixels."""
    rgb = np.array(src.convert("RGB"), dtype=np.float32)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    excess = g - np.maximum(r, b)
    # JPEG greenscreen ramps from ink/wood (excess~0) to key (excess~200+).
    t0, t1 = 6.0, 38.0
    alpha = np.clip(1.0 - (excess - t0) / (t1 - t0), 0.0, 1.0)
    pure = (g > 190.0) & (r < 100.0) & (b < 100.0)
    alpha = np.where(pure, 0.0, alpha)

    g_despill = np.minimum(g, np.maximum(r, b))
    fringe = alpha < 0.985
    g = np.where(fringe, g_despill, g)

    still_green = (g > np.maximum(r, b) + 10.0) & (alpha < 0.92)
    alpha = np.where(still_green, 0.0, alpha)
    g = np.minimum(g, np.maximum(r, b))

    a8 = (alpha * 255.0).astype(np.uint8)
    am = Image.fromarray(a8, "L")
    eroded = am.filter(ImageFilter.MinFilter(3))
    opened = eroded.filter(ImageFilter.MaxFilter(3))
    closed = opened.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    a_clean = np.array(closed, dtype=np.float32) / 255.0
    alpha = np.where((a_clean < 0.12) & (alpha < 0.55), 0.0, alpha)

    # Final despill on every remaining pixel so no lime halo survives.
    g = np.minimum(g, np.maximum(r, b))
    rgba = np.dstack(
        [
            np.clip(r, 0, 255),
            np.clip(g, 0, 255),
            np.clip(b, 0, 255),
            np.clip(alpha * 255.0, 0, 255),
        ]
    ).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA")


def green_fringe_count(im: Image.Image) -> int:
    arr = np.array(im)
    a = arr[:, :, 3]
    r = arr[:, :, 0].astype(np.int16)
    g = arr[:, :, 1].astype(np.int16)
    b = arr[:, :, 2].astype(np.int16)
    fringe = (a > 20) & (g > np.maximum(r, b) + 12) & (g > 140) & (r < 110) & (b < 110)
    return int(fringe.sum())


def _crop_top_row(plate: Image.Image) -> Image.Image:
    """Keep only the top-row pistol. The Kar98 / StG sit on the rows below."""
    h = plate.height
    # Illustrated plate is 1280×720 with a green gap under the P08.
    y1 = max(8, int(round(h * 0.38)))
    return plate.crop((0, 0, plate.width, y1))


def _bbox(im: Image.Image, thresh: int = 18, pad: int = 4) -> tuple[int, int, int, int]:
    a = np.array(im.split()[-1])
    ys, xs = np.where(a > thresh)
    if xs.size == 0:
        raise RuntimeError("chroma key produced an empty Luger silhouette")
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(im.width, int(xs.max()) + pad + 1)
    y1 = min(im.height, int(ys.max()) + pad + 1)
    return (x0, y0, x1, y1)


def _grip_and_muzzle(im: Image.Image) -> tuple[tuple[float, float], tuple[float, float]]:
    arr = np.array(im)
    a = arr[:, :, 3]
    r = arr[:, :, 0].astype(np.float32)
    g = arr[:, :, 1].astype(np.float32)
    b = arr[:, :, 2].astype(np.float32)
    opaque = a > 40
    h, w = opaque.shape
    yy, xx = np.ogrid[:h, :w]
    # Walnut checkered grip: warm brown, lower-left of the P08.
    wood = opaque & (r > g + 8.0) & (g > b + 4.0) & (r > 70.0) & (r < 210.0)
    wood = wood & (xx < w * 0.48) & (yy > h * 0.32)
    if int(wood.sum()) < 40:
        wood = opaque & (xx < w * 0.42) & (yy > h * 0.40)
    gy, gx = np.where(wood)
    grip = (float(gx.mean()), float(gy.mean())) if gx.size else (w * 0.22, h * 0.72)

    # Muzzle: rightmost ink of the slender barrel (upper half of the sprite).
    barrel = opaque & (xx > w * 0.62) & (yy < h * 0.62)
    by, bx = np.where(barrel)
    if bx.size == 0:
        by, bx = np.where(opaque & (xx > w * 0.70))
    tip_x = float(bx.max())
    tip_band = by[bx >= tip_x - 2.0]
    tip_y = float(np.median(tip_band)) if tip_band.size else float(by.mean())
    muzzle = (tip_x, tip_y)
    return grip, muzzle


def extract() -> dict:
    if not SRC.exists():
        raise SystemExit(f"missing plate {SRC}")
    plate = Image.open(SRC)
    top = _crop_top_row(plate)
    keyed = chroma_key_despill(top)
    box = _bbox(keyed, thresh=18, pad=6)
    sprite = keyed.crop(box)
    fringe = green_fringe_count(sprite)
    if fringe > 0:
        # Last-ditch: drop leftover chroma.
        arr = np.array(sprite)
        a = arr[:, :, 3]
        r = arr[:, :, 0].astype(np.int16)
        g = arr[:, :, 1].astype(np.int16)
        b = arr[:, :, 2].astype(np.int16)
        bad = (a > 0) & (g > np.maximum(r, b) + 12) & (g > 140) & (r < 110) & (b < 110)
        arr[bad] = 0
        sprite = Image.fromarray(arr, "RGBA")
        fringe = green_fringe_count(sprite)
    if fringe > 0:
        raise RuntimeError(f"green fringe remains: {fringe} px")
    if sprite.width < 160 or sprite.height < 80:
        raise RuntimeError(f"Luger crop too small: {sprite.size} (did we miss the plate?)")

    grip, muzzle = _grip_and_muzzle(sprite)
    # World length: long enough to read as a real P08 in the convict's
    # scaled overlay hand (~23px fist on Airline Dr.), short of a rifle.
    on_screen = 36.0
    spec = {
        "size": [int(sprite.width), int(sprite.height)],
        "grip": [round(grip[0], 2), round(grip[1], 2)],
        "barrel_tip": [round(muzzle[0], 2), round(muzzle[1], 2)],
        "on_screen_length": on_screen,
        "green_fringe": fringe,
        "source": str(SRC.relative_to(ROOT)),
    }
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    sprite.save(OUT_PNG)
    OUT_SPEC.write_text(json.dumps(spec, indent=2) + "\n")
    ART_PNG.parent.mkdir(parents=True, exist_ok=True)
    sprite.save(ART_PNG)
    print("wrote", OUT_PNG, sprite.size, "fringe", fringe)
    print("spec", json.dumps(spec))
    artifacts = Path(os.environ.get("SZ_ARTIFACTS", "/opt/cursor/artifacts"))
    if artifacts.is_dir() or True:
        artifacts.mkdir(parents=True, exist_ok=True)
        prev = Image.new("RGBA", (sprite.width + 48, sprite.height + 48), (0, 0, 0, 0))
        for y in range(0, prev.height, 16):
            for x in range(0, prev.width, 16):
                c = (48, 48, 52, 255) if ((x // 16) + (y // 16)) % 2 == 0 else (28, 28, 32, 255)
                prev.paste(c, (x, y, min(x + 16, prev.width), min(y + 16, prev.height)))
        prev.paste(sprite, (24, 24), sprite)
        dest = artifacts / "luger_p08_chroma_keyed.png"
        prev.convert("RGBA").save(dest)
        print("wrote", dest)
    return spec


if __name__ == "__main__":
    extract()
    sys.exit(0)
