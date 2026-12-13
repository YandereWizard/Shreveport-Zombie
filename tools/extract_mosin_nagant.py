#!/usr/bin/env python3
"""Slice the middle-row iron-sight Mosin-Nagant from the #00FF00 weapon plate.

Crops ONLY the 91/30 (no Luger, no BAR, no scope), chroma-keys #00FF00, and
despills with G = min(G, max(R, B)) so the dark ink outline stays and green
fringe is zero. Writes assets/sprites/weapons/mosin_nagant.png.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "refs" / "mosin_nagant_plate.jpg"
OUT = ROOT / "assets" / "sprites" / "weapons" / "mosin_nagant.png"
META = ROOT / "tools" / "refs" / "mosin_nagant_meta.json"


def chroma_key_despill(src: Image.Image) -> Image.Image:
    """Key studio #00FF00 (JPEG-tolerant) and despill G=min(G,max(R,B))."""
    rgb = np.array(src.convert("RGB"), dtype=np.float32)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    excess = g - np.maximum(r, b)
    # JPEG greenscreen: wood/steel excess ~0, key ~200+.
    t0, t1 = 8.0, 36.0
    alpha = np.clip(1.0 - (excess - t0) / (t1 - t0), 0.0, 1.0)
    pure = (g > 180.0) & (r < 110.0) & (b < 110.0) & (excess > 40.0)
    alpha = np.where(pure, 0.0, alpha)

    g_despill = np.minimum(g, np.maximum(r, b))
    fringe = alpha < 0.985
    g = np.where(fringe, g_despill, g)
    g = np.minimum(g, np.maximum(r, b))

    still_green = (g > np.maximum(r, b) + 8.0) & (alpha < 0.94)
    alpha = np.where(still_green, 0.0, alpha)

    a8 = (alpha * 255.0).astype(np.uint8)
    am = Image.fromarray(a8, "L")
    eroded = am.filter(ImageFilter.MinFilter(3))
    opened = eroded.filter(ImageFilter.MaxFilter(3))
    closed = opened.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    a_clean = np.array(closed, dtype=np.float32) / 255.0
    alpha = np.where((a_clean < 0.12) & (alpha < 0.55), 0.0, alpha)
    # Hard-zero leftover chroma so opaque pixels never stay screen-green.
    g = np.minimum(g, np.maximum(r, b))
    leftover = (alpha > 0.08) & (g > np.maximum(r, b) + 8.0) & (g > 140.0)
    alpha = np.where(leftover, 0.0, alpha)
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


def alpha_bbox(im: Image.Image, thresh: int = 16, pad: int = 0):
    a = np.array(im.split()[-1])
    ys, xs = np.where(a > thresh)
    if xs.size == 0:
        return None
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(im.width, int(xs.max()) + pad + 1)
    y1 = min(im.height, int(ys.max()) + pad + 1)
    return (x0, y0, x1, y1)


def row_occupancy(alpha: np.ndarray, thresh: int = 16) -> np.ndarray:
    return (alpha > thresh).sum(axis=1)


def split_weapon_bands(alpha: np.ndarray) -> list[tuple[int, int]]:
    """Horizontal bands of opaque pixels (Luger / Mosin / BAR).

    The Mosin and BAR sit close in Y, so occupancy never hits zero between
    them. Split on occupancy *valleys* instead of a hard empty-row gap.
    """
    occ = row_occupancy(alpha).astype(np.float64)
    kernel = np.ones(9, dtype=np.float64) / 9.0
    sm = np.convolve(occ, kernel, mode="same")
    h = sm.shape[0]
    # Interior local minima that sit well below nearby rifle peaks.
    peak = float(sm.max()) if sm.size else 0.0
    valleys: list[int] = []
    for y in range(8, h - 8):
        if sm[y] <= sm[y - 1] and sm[y] <= sm[y + 1] and sm[y] < peak * 0.22:
            if not valleys or y - valleys[-1] > 20:
                valleys.append(y)
            elif sm[y] < sm[valleys[-1]]:
                valleys[-1] = y
    cuts = [0] + valleys + [h]
    bands: list[tuple[int, int]] = []
    for a, b in zip(cuts, cuts[1:]):
        # Tighten each band to actual occupancy.
        sl = occ[a:b]
        if sl.max() < 20:
            continue
        ys = np.where(sl >= 12)[0]
        if ys.size < 8:
            continue
        bands.append((a + int(ys.min()), a + int(ys.max()) + 1))
    return bands


def green_fringe_count(im: Image.Image) -> int:
    arr = np.array(im)
    a = arr[:, :, 3]
    r, g, b = arr[:, :, 0].astype(np.int16), arr[:, :, 1].astype(np.int16), arr[:, :, 2].astype(np.int16)
    fringe = (a > 20) & (g > np.maximum(r, b) + 12) & (g > 140)
    return int(fringe.sum())


def keep_largest_blob(im: Image.Image) -> Image.Image:
    """Drop JPEG crumbs (BAR stock ghosts) so only the 91/30 remains."""
    arr = np.array(im)
    a = arr[:, :, 3] > 40
    h, w = a.shape
    labels = np.zeros((h, w), dtype=np.int32)
    lab = 0
    sizes: dict[int, int] = {}
    for y in range(h):
        for x in range(w):
            if not a[y, x] or labels[y, x]:
                continue
            lab += 1
            stack = [(y, x)]
            labels[y, x] = lab
            n = 0
            while stack:
                cy, cx = stack.pop()
                n += 1
                for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and a[ny, nx] and labels[ny, nx] == 0:
                        labels[ny, nx] = lab
                        stack.append((ny, nx))
            sizes[lab] = n
    if not sizes:
        return im
    main = max(sizes, key=sizes.get)
    arr[labels != main] = 0
    return Image.fromarray(arr, "RGBA")


def pick_grip_and_tip(im: Image.Image) -> dict:
    """Firing-hand grip (small of the stock) and muzzle tip in texture pixels."""
    a = np.array(im.split()[-1])
    h, w = a.shape
    col_occ = (a > 40).sum(axis=0)
    tip_x = int(np.where(col_occ > 2)[0].max()) if col_occ.max() > 0 else w - 2
    ys = np.where(a[:, max(0, tip_x - 6) : tip_x + 1] > 40)[0]
    tip_y = int(np.median(ys)) if ys.size else h // 3

    # Trigger-guard hole sits ~28–36% from the butt. Step left onto the solid
    # pistol-grip wood and seat the palm in the lower half of that column.
    hole_x = None
    best_hole = 0
    for x in range(int(w * 0.26), int(w * 0.38)):
        col = a[:, x]
        opaque = np.where(col > 40)[0]
        if opaque.size < 8:
            continue
        y_top, y_bot = int(opaque.min()), int(opaque.max())
        mid = y_top + int((y_bot - y_top) * 0.40)
        hole = np.where(col[mid:y_bot] < 24)[0]
        if hole.size > best_hole:
            best_hole = hole.size
            hole_x = x
    if hole_x is None:
        gx = int(w * 0.275)
    else:
        gx = max(2, hole_x - 52)
    col = a[:, gx]
    opaque = np.where(col > 40)[0]
    if opaque.size:
        y_top, y_bot = int(opaque.min()), int(opaque.max())
        gy = int(y_top + (y_bot - y_top) * 0.72)
    else:
        gy = int(h * 0.62)
    return {
        "grip": [int(gx), int(gy)],
        "barrel_tip": [int(tip_x), int(tip_y)],
        "size": [w, h],
    }


def extract() -> dict:
    if not SRC.exists():
        raise SystemExit(f"missing plate: {SRC}")
    plate = Image.open(SRC)
    keyed = chroma_key_despill(plate)
    alpha = np.array(keyed.split()[-1])
    bands = split_weapon_bands(alpha)
    if len(bands) < 2:
        raise SystemExit(f"expected 3 weapon rows, got {bands}")
    # Middle row is the Mosin (longest rifle, between Luger and BAR).
    if len(bands) == 3:
        y0, y1 = bands[1]
    else:
        # Fall back to the band whose centroid is nearest mid-image.
        mid = keyed.height / 2.0
        y0, y1 = min(bands, key=lambda b: abs(((b[0] + b[1]) / 2.0) - mid))
    pad_y = 6
    y0 = max(0, y0 - pad_y)
    y1 = min(keyed.height, y1 + pad_y)
    strip = keyed.crop((0, y0, keyed.width, y1))
    box = alpha_bbox(strip, thresh=18, pad=4)
    if box is None:
        raise SystemExit("middle-row crop was empty")
    mosin = keep_largest_blob(strip.crop(box))
    tight = alpha_bbox(mosin, thresh=18, pad=2)
    if tight is not None:
        mosin = mosin.crop(tight)
    # Final despill pass on the tight crop.
    arr = np.array(mosin).astype(np.float32)
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
    g = np.minimum(g, np.maximum(r, b))
    leftover = (a > 20) & (g > np.maximum(r, b) + 8) & (g > 140)
    a = np.where(leftover, 0.0, a)
    mosin = Image.fromarray(
        np.dstack([r, g, b, a]).clip(0, 255).astype(np.uint8), "RGBA"
    )
    fringe = green_fringe_count(mosin)
    if fringe != 0:
        # Last-ditch: drop any remaining chroma pixels.
        arr = np.array(mosin)
        r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
        drop = (a > 0) & (g.astype(np.int16) > np.maximum(r, b) + 8) & (g > 140)
        arr[drop] = 0
        mosin = Image.fromarray(arr, "RGBA")
        fringe = green_fringe_count(mosin)
    if fringe != 0:
        raise SystemExit(f"green fringe remains: {fringe}")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    mosin.save(OUT)
    meta = pick_grip_and_tip(mosin)
    meta["fringe"] = fringe
    meta["src"] = str(SRC.relative_to(ROOT))
    meta["out"] = str(OUT.relative_to(ROOT))
    META.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", OUT, "size", mosin.size, "grip", meta["grip"], "tip", meta["barrel_tip"], "fringe", fringe)
    return meta


if __name__ == "__main__":
    try:
        extract()
    except Exception as exc:
        print("extract_mosin_nagant failed:", exc, file=sys.stderr)
        raise
