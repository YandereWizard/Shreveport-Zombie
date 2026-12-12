#!/usr/bin/env python3
"""Chroma-key the bottom-row M14 from the #00FF00 weapon plate.

Preserves ink outlines, weathered walnut, vented handguard slots, and the
20-round box mag. Goal: 0 neon-green fringe pixels.
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
UPLOADS = [
    Path("/home/ubuntu/.cursor/projects/agent-repos-Shreveport-Zombie/uploads/2aa77937b5e2fd08547dd32846116ab0f1efce88144e239cec00127fb350f372_5e20.jpg"),
    Path("/home/ubuntu/.cursor/projects/agent-repos-Shreveport-Zombie/assets/2aa77937b5e2fd08547dd32846116ab0f1efce88144e239cec00127fb350f372.jpg"),
]
SRC = ROOT / "tools" / "refs" / "m14_battle_rifle_chroma.jpg"
OUT_PNG = ROOT / "art" / "weapons" / "m14.png"
SPEC_JSON = ROOT / "art" / "weapons" / "m14_spec.json"
PREVIEW = Path("/opt/cursor/artifacts/m14_sprite_keyed.png")


def _find_plate() -> Path:
    if SRC.exists() and SRC.stat().st_size > 10_000:
        return SRC
    for p in UPLOADS:
        if p.exists() and p.stat().st_size > 10_000:
            return p
    raise SystemExit("M14 chroma plate not found")


def green_fringe_count(rgba: np.ndarray) -> int:
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    chroma = (a > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    return int(chroma.sum())


def chroma_key_rgba(rgb: np.ndarray) -> np.ndarray:
    """Key JPEG #00FF00 with green despill. Keep ink, wood, and vent holes."""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    greenness = g - max_rb
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b

    hard_bg = (greenness > 28.0) & (g > 120.0) & (r < 95.0) & (b < 95.0)
    soft = np.clip((greenness - 5.0) / 24.0, 0.0, 1.0)
    alpha = 1.0 - soft
    alpha = np.where(hard_bg, 0.0, alpha)

    # Walnut / steel: keep even with a slight JPEG green bias.
    wood = (r > g + 6.0) & (g > b + 2.0) & (r > 40.0) & (~hard_bg)
    steel = (np.abs(r - g) < 18.0) & (np.abs(g - b) < 18.0) & (luma < 170.0) & (luma > 28.0) & (~hard_bg)
    ink = (luma < 56.0) & (greenness < 55.0) & (~hard_bg)
    alpha = np.where(wood, np.maximum(alpha, 0.97), alpha)
    alpha = np.where(steel, np.maximum(alpha, 0.94), alpha)
    alpha = np.where(ink, np.maximum(alpha, 0.98), alpha)

    # Vent slots / mag well: punch true greenscreen holes. Do not fill them.
    vent = (greenness > 18.0) & (g > 140.0) & (r < 80.0) & (b < 80.0)
    alpha = np.where(vent, 0.0, alpha)

    spill = np.maximum(0.0, g - max_rb)
    spill_k = np.clip(greenness / 14.0, 0.0, 1.0)
    g2 = g - spill * spill_k
    edge = (alpha > 0.03) & (alpha < 0.94)
    g2 = np.where(edge, np.minimum(g2, max_rb + 1.0), g2)
    g2 = np.where(alpha < 0.45, np.minimum(g2, max_rb), g2)
    g2 = np.minimum(g2, max_rb + 2.0)

    neon = (g2 > 150.0) & (g2 > np.maximum(r, b) + 16.0) & (r < 80.0) & (b < 80.0)
    alpha = np.where(neon, 0.0, alpha)
    g2 = np.where(neon, 0.0, g2)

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
    return _strip_green_fringe(out)


def _strip_green_fringe(rgba: np.ndarray) -> np.ndarray:
    out = rgba.copy()
    r = out[:, :, 0].astype(np.int16)
    g = out[:, :, 1].astype(np.int16)
    b = out[:, :, 2].astype(np.int16)
    a = out[:, :, 3]
    max_rb = np.maximum(r, b)
    trans = a < 8
    near = (
        trans
        | np.roll(trans, 1, 0)
        | np.roll(trans, -1, 0)
        | np.roll(trans, 1, 1)
        | np.roll(trans, -1, 1)
        | np.roll(np.roll(trans, 1, 0), 1, 1)
        | np.roll(np.roll(trans, 1, 0), -1, 1)
        | np.roll(np.roll(trans, -1, 0), 1, 1)
        | np.roll(np.roll(trans, -1, 0), -1, 1)
    )
    greenish = (a > 0) & (g > max_rb + 4) & (g > 80)
    neon = (a > 0) & (g > 170) & (g > max_rb + 12) & (r < 90) & (b < 90)
    out[greenish & near] = 0
    out[neon] = 0
    remain = out[:, :, 3] > 0
    rr = out[:, :, 0].astype(np.int16)
    gg = out[:, :, 1].astype(np.int16)
    bb = out[:, :, 2].astype(np.int16)
    mx = np.maximum(rr, bb)
    over = remain & (gg > mx)
    out[:, :, 1] = np.where(over, np.minimum(gg, mx + 1).astype(np.uint8), out[:, :, 1])
    return out


def _largest_blob(mask: np.ndarray) -> np.ndarray:
    """4-connected largest component. Vent holes stay holes."""
    h, w = mask.shape
    labels = np.zeros((h, w), dtype=np.int32)
    lab = 0
    areas: dict[int, int] = {}
    for y in range(h):
        row = mask[y]
        for x in range(w):
            if not row[x] or labels[y, x]:
                continue
            lab += 1
            stack = [(y, x)]
            labels[y, x] = lab
            n = 0
            while stack:
                cy, cx = stack.pop()
                n += 1
                if cy > 0 and mask[cy - 1, cx] and labels[cy - 1, cx] == 0:
                    labels[cy - 1, cx] = lab
                    stack.append((cy - 1, cx))
                if cy + 1 < h and mask[cy + 1, cx] and labels[cy + 1, cx] == 0:
                    labels[cy + 1, cx] = lab
                    stack.append((cy + 1, cx))
                if cx > 0 and mask[cy, cx - 1] and labels[cy, cx - 1] == 0:
                    labels[cy, cx - 1] = lab
                    stack.append((cy, cx - 1))
                if cx + 1 < w and mask[cy, cx + 1] and labels[cy, cx + 1] == 0:
                    labels[cy, cx + 1] = lab
                    stack.append((cy, cx + 1))
            areas[lab] = n
    if not areas:
        return mask
    keep = max(areas, key=areas.get)
    return labels == keep


def _bottom_row_rgb(rgb: np.ndarray) -> np.ndarray:
    """Split the three-gun plate; keep the lowest rifle."""
    r = rgb[:, :, 0].astype(np.int16)
    g = rgb[:, :, 1].astype(np.int16)
    b = rgb[:, :, 2].astype(np.int16)
    fg = ~((g > 180) & (g > r + 40) & (g > b + 40))
    counts = fg.sum(axis=1).astype(np.int32)
    # Valley between Kar98 (middle) and M14 (bottom).
    y0 = int(rgb.shape[0] * 0.52)
    y1 = int(rgb.shape[0] * 0.72)
    band = counts[y0:y1]
    split = y0 + int(np.argmin(band))
    return rgb[split:, :, :]


def _crop(rgba: np.ndarray, pad: int = 4) -> np.ndarray:
    a = rgba[:, :, 3] > 16
    ys, xs = np.nonzero(a)
    if ys.size == 0:
        return rgba
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(rgba.shape[0], int(ys.max()) + pad + 1)
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(rgba.shape[1], int(xs.max()) + pad + 1)
    return rgba[y0:y1, x0:x1]


def _silhouette_bottom(rgba: np.ndarray) -> np.ndarray:
    a = rgba[:, :, 3] > 24
    h, w = a.shape
    bot = np.full(w, -1, dtype=np.int32)
    for x in range(w):
        col = np.where(a[:, x])[0]
        if col.size:
            bot[x] = int(col.max())
    return bot


def _find_grip_and_muzzle(rgba: np.ndarray) -> tuple[tuple[int, int], tuple[int, int]]:
    a = rgba[:, :, 3] > 24
    h, w = a.shape
    bot = _silhouette_bottom(rgba)
    ys, xs = np.nonzero(a)
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())
    # Muzzle: rightmost opaque cluster, vertically centered on that column.
    mx = x1
    col = np.where(a[:, mx])[0]
    my = int((int(col.min()) + int(col.max())) / 2)

    span = x1 - x0
    # Mag hangs under the receiver (~35–50% along the rifle).
    mag_lo = x0 + int(span * 0.32)
    mag_hi = x0 + int(span * 0.55)
    mag_x = mag_lo
    mag_y = -1
    for x in range(mag_lo, mag_hi):
        if bot[x] > mag_y:
            mag_y = int(bot[x])
            mag_x = x

    # Pistol-grip wrist of the walnut stock (behind the trigger, not the mag).
    grip_lo = x0 + int(span * 0.16)
    grip_hi = x0 + int(span * 0.28)
    gx = grip_lo
    gy_bot = -1
    for x in range(grip_lo, max(grip_lo + 1, grip_hi)):
        if bot[x] > gy_bot:
            gy_bot = int(bot[x])
            gx = x
    gy = gy_bot - max(8, int(h * 0.045)) if gy_bot >= 0 else int((y0 + y1) / 2)
    gy = int(np.clip(gy, 0, h - 1))
    gx = int(np.clip(gx, 0, w - 1))
    return (gx, gy), (mx, my)


def extract() -> dict:
    plate = _find_plate()
    SRC.parent.mkdir(parents=True, exist_ok=True)
    if plate.resolve() != SRC.resolve():
        shutil.copy2(plate, SRC)
        print("copied plate", plate, "->", SRC)
    rgb = np.array(Image.open(SRC).convert("RGB"))
    row = _bottom_row_rgb(rgb)
    keyed = chroma_key_rgba(row)
    mask = keyed[:, :, 3] > 16
    blob = _largest_blob(mask)
    keyed = keyed.copy()
    keyed[~blob] = 0
    cut = _crop(keyed, pad=3)
    cut = _strip_green_fringe(cut)
    fringe = green_fringe_count(cut)
    if fringe > 0:
        # Last pass: drop remaining chroma.
        r = cut[:, :, 0].astype(np.int16)
        g = cut[:, :, 1].astype(np.int16)
        b = cut[:, :, 2].astype(np.int16)
        a = cut[:, :, 3]
        chroma = (a > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
        cut[chroma] = 0
        fringe = green_fringe_count(cut)
    if fringe > 0:
        raise SystemExit(f"green fringe pixels remain: {fringe}")
    if int((cut[:, :, 3] > 16).sum()) < 400:
        raise SystemExit("chroma key produced an empty M14")

    grip, muzzle = _find_grip_and_muzzle(cut)
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(cut, "RGBA").save(OUT_PNG)
    spec = {
        "size": [int(cut.shape[1]), int(cut.shape[0])],
        "grip": [int(grip[0]), int(grip[1])],
        "barrel_tip": [int(muzzle[0]), int(muzzle[1])],
        "on_screen_length": 54.0,
        "illustrated": True,
        "green_fringe": int(fringe),
        "opaque": int((cut[:, :, 3] > 16).sum()),
    }
    SPEC_JSON.write_text(json.dumps(spec, indent=2) + "\n")
    print("wrote", OUT_PNG, spec)

    PREVIEW.parent.mkdir(parents=True, exist_ok=True)
    vis = cut.copy()
    img = Image.fromarray(vis, "RGBA")
    d = ImageDraw.Draw(img)
    gx, gy = grip
    mx, my = muzzle
    d.ellipse((gx - 5, gy - 5, gx + 5, gy + 5), outline=(255, 40, 40, 255), width=2)
    d.ellipse((mx - 5, my - 5, mx + 5, my + 5), outline=(40, 180, 255, 255), width=2)
    # Checker behind so vents read as holes.
    chk = Image.new("RGBA", img.size, (18, 22, 16, 255))
    for yy in range(0, img.height, 8):
        for xx in range(0, img.width, 8):
            if (xx // 8 + yy // 8) % 2 == 0:
                ImageDraw.Draw(chk).rectangle((xx, yy, xx + 7, yy + 7), fill=(28, 34, 24, 255))
    composed = Image.alpha_composite(chk, img)
    composed.save(PREVIEW)
    print("preview", PREVIEW, "fringe", fringe)
    return spec


if __name__ == "__main__":
    extract()
    sys.exit(0)
