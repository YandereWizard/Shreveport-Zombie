#!/usr/bin/env python3
"""Chroma-key the bottom-row coach gun from the #00FF00 weapon plate.

Writes:
  assets/sprites/weapons/double_barrel.png          closed / aimed
  assets/sprites/weapons/double_barrel_reload.png   break-action open breech
  assets/sprites/weapons/double_barrel_meta.json    grip / muzzle / fringe

0 neon-green fringe pixels. Despill G = min(G, max(R, B)).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "refs" / "double_barrel_chroma.jpg"
OUT_DIR = ROOT / "assets" / "sprites" / "weapons"
CLOSED_PATH = OUT_DIR / "double_barrel.png"
RELOAD_PATH = OUT_DIR / "double_barrel_reload.png"
META_PATH = OUT_DIR / "double_barrel_meta.json"

# Bottom row of the 1280x720 three-gun plate (SMG / crossbow / SxS).
ROW_Y0, ROW_Y1 = 490, 700


def green_fringe_count(rgba: np.ndarray) -> int:
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    neon = (a > 20) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    any_green = (a > 20) & (g > np.maximum(r, b) + 12)
    return int(neon.sum()), int(any_green.sum())


def chroma_key_despill(rgb: np.ndarray) -> np.ndarray:
    """Key JPEG #00FF00 with flood-style green cut, ink keep, and full despill."""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    greenness = g - max_rb
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b

    hard_bg = (greenness > 28.0) & (g > 120.0) & (r < 100.0) & (b < 100.0)
    soft = np.clip((greenness - 5.0) / 24.0, 0.0, 1.0)
    alpha = 1.0 - soft
    alpha = np.where(hard_bg, 0.0, alpha)

    # Keep walnut / ink / blued steel even when JPEG tints the edge.
    wood = (r > g + 8.0) & (g > b + 4.0) & (r > 40.0) & (~hard_bg)
    ink = (luma < 48.0) & (greenness < 55.0) & (~hard_bg)
    steel = (np.abs(r - g) < 22.0) & (np.abs(g - b) < 22.0) & (luma < 170.0) & (luma > 28.0) & (greenness < 22.0)
    alpha = np.where(wood, np.maximum(alpha, 0.96), alpha)
    alpha = np.where(ink, np.maximum(alpha, 0.97), alpha)
    alpha = np.where(steel, np.maximum(alpha, 0.92), alpha)

    # Full despill: no leftover G > max(R, B) on any kept pixel.
    g2 = np.minimum(g, max_rb)
    edge = (alpha > 0.02) & (alpha < 0.92)
    g2 = np.where(edge, np.minimum(g2, max_rb), g2)

    neon = (g2 > 150.0) & (g2 > np.maximum(r, b) + 16.0) & (r < 80.0) & (b < 80.0)
    alpha = np.where(neon, 0.0, alpha)

    a8 = np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8)
    out = np.stack(
        [
            np.clip(np.rint(r), 0, 255).astype(np.uint8),
            np.clip(np.rint(g2), 0, 255).astype(np.uint8),
            np.clip(np.rint(b), 0, 255).astype(np.uint8),
            a8,
        ],
        axis=2,
    )
    out[a8 == 0] = 0
    out = _strip_fringe(out)
    out = _cleanup_specks(out)
    out = _strip_fringe(out)
    # Final hard despill so unit tests (g > max(r,b)+0.05) see zero hits.
    keep = out[:, :, 3] > 0
    rr, gg, bb = out[:, :, 0].astype(np.int16), out[:, :, 1].astype(np.int16), out[:, :, 2].astype(np.int16)
    mx = np.maximum(rr, bb)
    out[:, :, 1] = np.where(keep, np.minimum(gg, mx).astype(np.uint8), 0)
    return out


def _strip_fringe(rgba: np.ndarray) -> np.ndarray:
    out = rgba.copy()
    r = out[:, :, 0].astype(np.int16)
    g = out[:, :, 1].astype(np.int16)
    b = out[:, :, 2].astype(np.int16)
    a = out[:, :, 3]
    max_rb = np.maximum(r, b)
    trans = a < 8
    near = trans.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dy == 0 and dx == 0:
                continue
            near |= np.roll(np.roll(trans, dy, 0), dx, 1)
    greenish = (a > 0) & (g > max_rb + 4) & (g > 70)
    neon = (a > 0) & (g > 170) & (g > max_rb + 12) & (r < 90) & (b < 90)
    out[greenish & near] = 0
    out[neon] = 0
    remain = out[:, :, 3] > 0
    gg = out[:, :, 1].astype(np.int16)
    mx = np.maximum(out[:, :, 0].astype(np.int16), out[:, :, 2].astype(np.int16))
    out[:, :, 1] = np.where(remain, np.minimum(gg, mx).astype(np.uint8), 0)
    return out


def _cleanup_specks(rgba: np.ndarray) -> np.ndarray:
    a = rgba[:, :, 3] > 18
    n = np.zeros(a.shape, dtype=np.uint8)
    n[1:-1, 1:-1] = (
        a[:-2, 1:-1].astype(np.uint8)
        + a[2:, 1:-1].astype(np.uint8)
        + a[1:-1, :-2].astype(np.uint8)
        + a[1:-1, 2:].astype(np.uint8)
    )
    filled = a | ((~a) & (n >= 3))
    drop = a & (n <= 1)
    keep = filled & (~drop)
    ys, xs = np.nonzero(keep)
    if ys.size == 0:
        out = rgba.copy()
        out[:] = 0
        return out
    out = rgba.copy()
    out[~keep] = 0
    return out


def crop_alpha(rgba: np.ndarray, pad: int = 4) -> tuple[np.ndarray, tuple[int, int, int, int]]:
    a = rgba[:, :, 3] > 16
    ys, xs = np.nonzero(a)
    if ys.size == 0:
        raise SystemExit("chroma key produced an empty shotgun")
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(rgba.shape[0], int(ys.max()) + 1 + pad)
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(rgba.shape[1], int(xs.max()) + 1 + pad)
    return rgba[y0:y1, x0:x1].copy(), (x0, y0, x1, y1)


def sharpen_crisp(rgba: np.ndarray) -> np.ndarray:
    """Mild unsharp on RGB only so ink outlines stay tight after JPEG."""
    img = Image.fromarray(rgba, "RGBA")
    rgb = img.convert("RGB").filter(ImageFilter.UnsharpMask(radius=1.2, percent=85, threshold=2))
    out = Image.merge("RGBA", (*rgb.split(), img.split()[-1]))
    arr = np.array(out)
    keep = arr[:, :, 3] > 0
    rr, gg, bb = arr[:, :, 0].astype(np.int16), arr[:, :, 1].astype(np.int16), arr[:, :, 2].astype(np.int16)
    mx = np.maximum(rr, bb)
    arr[:, :, 1] = np.where(keep, np.minimum(gg, mx).astype(np.uint8), 0)
    arr[~keep] = 0
    return arr


def locate_landmarks(rgba: np.ndarray) -> dict:
    a = rgba[:, :, 3] > 24
    h, w = a.shape
    bottoms = np.full(w, -1, dtype=np.int32)
    tops = np.full(w, h, dtype=np.int32)
    for x in range(w):
        ys = np.where(a[:, x])[0]
        if ys.size:
            tops[x] = int(ys[0])
            bottoms[x] = int(ys[-1])
    # Pistol grip: lowest silhouette in the rear-mid stock (not the butt toe).
    g0, g1 = int(w * 0.20), int(w * 0.38)
    region = [(x, int(bottoms[x])) for x in range(g0, g1) if bottoms[x] >= 0]
    grip_x, grip_bottom = max(region, key=lambda t: t[1])
    grip_y = max(0, grip_bottom - max(10, int(h * 0.10)))
    # Muzzle: rightmost opaque column, center of its span.
    xs = np.where(a.any(axis=0))[0]
    tip_x = int(xs[-1])
    tip_ys = np.where(a[:, tip_x])[0]
    tip_y = int(tip_ys.mean())
    # Hinge: occupancy drops from receiver/hammers to slim barrels.
    heights = np.where(bottoms >= 0, bottoms - np.minimum(tops, bottoms), 0)
    # Search the middle-right of the gun.
    h0, h1 = int(w * 0.38), int(w * 0.55)
    best_x = h0
    best_drop = -1
    for x in range(h0 + 8, h1):
        left = float(np.median(heights[max(0, x - 18) : x]))
        right = float(np.median(heights[x : min(w, x + 18)]))
        drop = left - right
        if drop > best_drop:
            best_drop = drop
            best_x = x
    hinge_x = int(best_x)
    # Pivot at the underside of the barrel group (classic SxS break pin).
    barrel_top = int(np.median(tops[min(w - 1, hinge_x + 8) : min(w, hinge_x + 80)]))
    barrel_bot = int(np.median([
        min(bottoms[x], barrel_top + int(h * 0.45))
        for x in range(min(w - 1, hinge_x + 8), min(w, hinge_x + 80))
        if bottoms[x] >= 0
    ]))
    hinge_y = int(round((barrel_top * 0.35) + (barrel_bot * 0.65)))
    return {
        "grip": [grip_x, grip_y],
        "barrel_tip": [tip_x, tip_y],
        "hinge": [hinge_x, hinge_y],
        "barrel_top": barrel_top,
        "size": [int(w), int(h)],
    }


def open_breech(closed: np.ndarray, meta: dict, degrees: float = 38.0) -> np.ndarray:
    """Rotate the barrel/forend group down around the illustrated hinge pin."""
    h, w = closed.shape[:2]
    hx, hy = int(meta["hinge"][0]), int(meta["hinge"][1])
    img = Image.fromarray(closed, "RGBA")
    stock = img.copy()
    draw = ImageDraw.Draw(stock)
    # Clear barrels (everything in front of the hinge).
    draw.rectangle([hx - 1, 0, w, h], fill=(0, 0, 0, 0))
    barrels = img.copy()
    bdraw = ImageDraw.Draw(barrels)
    bdraw.rectangle([0, 0, hx + 1, h], fill=(0, 0, 0, 0))
    # Extra canvas so the muzzles can swing down.
    pad_y = int(h * 0.85)
    pad_x = int(w * 0.08)
    canvas_w, canvas_h = w + pad_x, h + pad_y
    stock_c = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    stock_c.paste(stock, (0, 0))
    barrel_c = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    barrel_c.paste(barrels, (0, 0))
    rotated = barrel_c.rotate(-degrees, resample=Image.Resampling.BICUBIC, center=(hx, hy), expand=False)
    out = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    out.alpha_composite(stock_c)
    out.alpha_composite(rotated)
    # Dark open chambers on the breech face (two stacked 12-gauge holes).
    d = ImageDraw.Draw(out)
    chamber_x = hx - 2
    span = max(8, int((hy - int(meta["barrel_top"])) * 0.45))
    r = max(5, span // 2)
    for i, cy in enumerate((hy - span - 2, hy - 2)):
        d.ellipse([chamber_x - r, cy - r + 1, chamber_x + r // 2, cy + r], fill=(18, 14, 10, 230))
        d.ellipse([chamber_x - r + 2, cy - r + 3, chamber_x + r // 2 - 1, cy + r - 2], fill=(8, 7, 6, 240))
    arr = np.array(out)
    keep = arr[:, :, 3] > 0
    rr, gg, bb = arr[:, :, 0].astype(np.int16), arr[:, :, 1].astype(np.int16), arr[:, :, 2].astype(np.int16)
    mx = np.maximum(rr, bb)
    arr[:, :, 1] = np.where(keep, np.minimum(gg, mx).astype(np.uint8), 0)
    arr[~keep] = 0
    cropped, _ = crop_alpha(arr, pad=6)
    return cropped


def pad_to(rgba: np.ndarray, w: int, h: int) -> np.ndarray:
    out = np.zeros((h, w, 4), dtype=np.uint8)
    hh, ww = rgba.shape[:2]
    out[: min(hh, h), : min(ww, w)] = rgba[: min(hh, h), : min(ww, w)]
    return out


def main() -> int:
    if not SRC.is_file():
        print("missing plate", SRC, file=sys.stderr)
        return 1
    plate = np.array(Image.open(SRC).convert("RGB"))
    row = plate[ROW_Y0:ROW_Y1]
    keyed = chroma_key_despill(row)
    keyed = sharpen_crisp(keyed)
    closed, _ = crop_alpha(keyed, pad=3)
    neon, any_g = green_fringe_count(closed)
    if neon or any_g:
        # Drop remaining green-cast pixels rather than ship fringe.
        r, g, b, a = closed[:, :, 0], closed[:, :, 1], closed[:, :, 2], closed[:, :, 3]
        bad = (a > 20) & (g.astype(np.int16) > np.maximum(r, b).astype(np.int16) + 8)
        closed[bad] = 0
        neon, any_g = green_fringe_count(closed)
    meta = locate_landmarks(closed)
    opened = open_breech(closed, meta)
    # Share one canvas so the pistol-grip pixel does not jump on reload.
    W = max(closed.shape[1], opened.shape[1])
    H = max(closed.shape[0], opened.shape[0])
    closed_p = pad_to(closed, W, H)
    opened_p = pad_to(opened, W, H)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray(closed_p, "RGBA").save(CLOSED_PATH)
    Image.fromarray(opened_p, "RGBA").save(RELOAD_PATH)
    n1, g1 = green_fringe_count(closed_p)
    n2, g2 = green_fringe_count(opened_p)
    meta.update(
        {
            "size": [int(W), int(H)],
            "on_screen_length": 52.0,
            "closed_path": str(CLOSED_PATH.relative_to(ROOT)),
            "reload_path": str(RELOAD_PATH.relative_to(ROOT)),
            "green_fringe_closed": {"neon": n1, "any": g1},
            "green_fringe_reload": {"neon": n2, "any": g2},
            "opaque_closed": int((closed_p[:, :, 3] > 20).sum()),
            "opaque_reload": int((opened_p[:, :, 3] > 20).sum()),
        }
    )
    META_PATH.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", CLOSED_PATH, closed_p.shape)
    print("wrote", RELOAD_PATH, opened_p.shape)
    print("meta", json.dumps(meta, indent=2))
    if n1 or g1 or n2 or g2:
        print("WARN green fringe remains", meta["green_fringe_closed"], meta["green_fringe_reload"])
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
