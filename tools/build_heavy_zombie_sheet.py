#!/usr/bin/env python3
"""Assemble the heavy-zombie RGBA sprite sheet from the staged chroma-key pose.

Reuses the skinny zombie's cell layout, animation names, frame counts, fps,
and state timings. The illustrated tanky silhouette is posed into walk / run /
attack / injury / hit / knockdown / crawl / death / headshot-death clips.

Writes:
  assets/sprites/zombies/heavy_zombie_sheet.png
  assets/sprites/zombies/heavy_zombie_sheet.json
  /opt/cursor/artifacts/heavy_zombie_sheet_preview.png
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
STORE_SRC = Path("/cursor/stores/bot/heavy_zombie_sprite.jpg")
REPO_SRC = ROOT / "art" / "source" / "heavy_zombie" / "heavy_zombie_sprite.jpg"
SKINNY_JSON = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
OUT_DIR = ROOT / "assets" / "sprites" / "zombies"
PREVIEW_PATH = Path("/opt/cursor/artifacts/heavy_zombie_sheet_preview.png")

TARGET_STANDING = 96
PAD_X = 28
PAD_TOP = 20
PAD_BOTTOM = 8
CELL_W = 146
CELL_H = 128
BASELINE = 120
SHEET_COLS = 6
CX = 73

BLOOD = np.array([168, 28, 22, 255], dtype=np.uint8)
BLOOD_DK = np.array([78, 12, 10, 255], dtype=np.uint8)
FLESH = np.array([148, 36, 28, 255], dtype=np.uint8)
CAVITY = np.array([28, 6, 6, 255], dtype=np.uint8)
RIM = np.array([72, 18, 14, 255], dtype=np.uint8)


def src_path() -> Path:
    if STORE_SRC.exists():
        return STORE_SRC
    return REPO_SRC


def load_rgb(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGB"))


def chroma_key_rgba(rgb: np.ndarray) -> np.ndarray:
    """Key JPEG #00FF00 with green despill. Goal: 0 neon-green fringe pixels."""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    greenness = g - max_rb
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b

    # JPEG chroma is ~15,240,15 — not a perfect 0,255,0.
    hard_bg = (greenness > 32.0) & (g > 130.0) & (r < 90.0) & (b < 90.0)
    soft = np.clip((greenness - 6.0) / 26.0, 0.0, 1.0)
    alpha = 1.0 - soft
    alpha = np.where(hard_bg, 0.0, alpha)

    is_blood = (r > 48.0) & (r > g + 14.0) & (r > b + 8.0)
    alpha = np.where(is_blood, np.maximum(alpha, 0.94), alpha)

    ink = (luma < 52.0) & (greenness < 70.0) & (~hard_bg)
    alpha = np.where(ink, np.maximum(alpha, 0.96), alpha)

    # Undead skin / denim: keep even if slightly green-tinted.
    figure = ((r > 35.0) | (b > 28.0) | ((g < 165.0) & (luma < 150.0))) & (~hard_bg)
    alpha = np.where(figure & (greenness < 28.0), np.maximum(alpha, 0.88), alpha)

    spill = np.maximum(0.0, g - max_rb)
    spill_k = np.clip(greenness / 16.0, 0.0, 1.0)
    g2 = g - spill * spill_k
    edge = (alpha > 0.03) & (alpha < 0.94)
    g2 = np.where(edge, np.minimum(g2, max_rb + 1.5), g2)
    g2 = np.where(alpha < 0.40, np.minimum(g2, max_rb), g2)

    neon = (g2 > 150.0) & (g2 > np.maximum(r, b) + 18.0) & (r < 75.0) & (b < 75.0)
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
    out = _strip_green_fringe(out)
    out = _cleanup_alpha(out)
    out = _strip_green_fringe(out)
    return out


def _strip_green_fringe(rgba: np.ndarray) -> np.ndarray:
    """Drop leftover chroma along the silhouette; despill interior G > max(R,B)."""
    out = rgba.copy()
    r = out[:, :, 0].astype(np.int16)
    g = out[:, :, 1].astype(np.int16)
    b = out[:, :, 2].astype(np.int16)
    a = out[:, :, 3]
    max_rb = np.maximum(r, b)
    trans = a < 10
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
    greenish = (a > 0) & (g > max_rb + 5) & (g > 85)
    fringe = greenish & near
    # Neon leftovers anywhere.
    neon = (a > 0) & (g > 175) & (g > max_rb + 14) & (r < 90) & (b < 90)
    drop = fringe | neon
    out[drop] = 0
    remain = out[:, :, 3] > 0
    rr = out[:, :, 0].astype(np.int16)
    gg = out[:, :, 1].astype(np.int16)
    bb = out[:, :, 2].astype(np.int16)
    mx = np.maximum(rr, bb)
    over = remain & (gg > mx)
    out[:, :, 1] = np.where(over, np.minimum(gg, mx + 2).astype(np.uint8), out[:, :, 1])
    return out


def _cleanup_alpha(rgba: np.ndarray) -> np.ndarray:
    a = rgba[:, :, 3] > 20
    # Vectorized 4-neighbor hole fill.
    n = np.zeros(a.shape, dtype=np.uint8)
    n[1:-1, 1:-1] = (
        a[:-2, 1:-1].astype(np.uint8)
        + a[2:, 1:-1].astype(np.uint8)
        + a[1:-1, :-2].astype(np.uint8)
        + a[1:-1, 2:].astype(np.uint8)
    )
    filled = a | ((~a) & (n >= 3))
    # Drop isolated specks: components handled via a coarse area filter.
    keep = filled.copy()
    ys, xs = np.nonzero(keep)
    if ys.size == 0:
        out = rgba.copy()
        out[:] = 0
        return out
    # Keep only pixels near the main mass (bbox of the largest occupancy).
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())
    mass = np.zeros_like(keep)
    mass[y0 : y1 + 1, x0 : x1 + 1] = keep[y0 : y1 + 1, x0 : x1 + 1]
    out = rgba.copy()
    out[~mass] = 0
    return out


def green_fringe_count(rgba: np.ndarray) -> int:
    """Neon chroma leftover: opaque pixels that are still screen-green."""
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    chroma = (a > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    return int(chroma.sum())


def fg_mask(rgba: np.ndarray) -> np.ndarray:
    return rgba[:, :, 3] > 24


def bbox_of(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.nonzero(mask)
    if ys.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def crop_rgba(rgba: np.ndarray, box: tuple[int, int, int, int], pad: int = 1) -> np.ndarray:
    x0, y0, x1, y1 = box
    h, w = rgba.shape[:2]
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(w - 1, x1 + pad)
    y1 = min(h - 1, y1 + pad)
    return rgba[y0 : y1 + 1, x0 : x1 + 1].copy()


def scale_frame(frame: np.ndarray, factor: float) -> np.ndarray:
    if abs(factor - 1.0) < 0.001:
        return frame
    h, w = frame.shape[:2]
    nw = max(1, int(round(w * factor)))
    nh = max(1, int(round(h * factor)))
    img = Image.fromarray(frame, "RGBA")
    return np.array(img.resize((nw, nh), Image.Resampling.LANCZOS))


def flip_h(frame: np.ndarray) -> np.ndarray:
    return frame[:, ::-1].copy()


def empty_cell(w: int = CELL_W, h: int = CELL_H) -> np.ndarray:
    return np.zeros((h, w, 4), dtype=np.uint8)


def paste(dst: np.ndarray, src: np.ndarray, x: int, y: int) -> None:
    dh, dw = dst.shape[:2]
    sh, sw = src.shape[:2]
    x0 = max(0, x)
    y0 = max(0, y)
    x1 = min(dw, x + sw)
    y1 = min(dh, y + sh)
    if x1 <= x0 or y1 <= y0:
        return
    sx0 = x0 - x
    sy0 = y0 - y
    patch = src[sy0 : sy0 + (y1 - y0), sx0 : sx0 + (x1 - x0)]
    view = dst[y0:y1, x0:x1]
    a = patch[:, :, 3:4].astype(np.float32) / 255.0
    view[:] = np.clip(patch.astype(np.float32) * a + view.astype(np.float32) * (1.0 - a), 0, 255).astype(np.uint8)


def standing_height(frame: np.ndarray) -> int:
    bb = bbox_of(fg_mask(frame))
    if bb is None:
        return 1
    return bb[3] - bb[1] + 1


def feet_anchor(frame: np.ndarray) -> tuple[float, int]:
    mask = fg_mask(frame)
    bb = bbox_of(mask)
    if bb is None:
        h, w = frame.shape[:2]
        return w * 0.5, h - 1
    x0, y0, x1, y1 = bb
    band_h = max(3, int((y1 - y0 + 1) * 0.16))
    feet = mask[max(y0, y1 - band_h + 1) : y1 + 1, x0 : x1 + 1]
    if not feet.any():
        return (x0 + x1) * 0.5, y1
    fy, fx = np.where(feet)
    return x0 + float(fx.mean()), y1


def place_on_cell(frame: np.ndarray, collapse: bool = False) -> np.ndarray:
    cell = empty_cell()
    mask = fg_mask(frame)
    bb = bbox_of(mask)
    if bb is None:
        return cell
    cropped = crop_rgba(frame, bb, pad=0)
    fx, sole = feet_anchor(cropped)
    dest_y = BASELINE - sole
    if collapse:
        dest_x = int(round(CELL_W * 0.5 - cropped.shape[1] * 0.5))
    else:
        dest_x = int(round(CELL_W * 0.5 - fx))
    paste(cell, cropped, dest_x, int(dest_y))
    return cell


def plant(cell: np.ndarray, ground_y: int = BASELINE) -> np.ndarray:
    a = fg_mask(cell)
    if not a.any():
        return cell
    ys = np.nonzero(a)[0]
    dy = ground_y - int(ys.max())
    if dy == 0:
        return cell
    out = empty_cell()
    paste(out, cell, 0, dy)
    return out


def _sample_nn(src: np.ndarray, sx: float, sy: float) -> np.ndarray | None:
    h, w = src.shape[:2]
    ix, iy = int(round(sx)), int(round(sy))
    if 0 <= iy < h and 0 <= ix < w and src[iy, ix, 3] > 24:
        return src[iy, ix]
    best = None
    best_d = 9.0
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            ny, nx = iy + oy, ix + ox
            if 0 <= ny < h and 0 <= nx < w and src[ny, nx, 3] > 24:
                d = (ny - sy) ** 2 + (nx - sx) ** 2
                if d < best_d:
                    best_d = d
                    best = src[ny, nx]
    return best


def rotate_around(cell: np.ndarray, px: float, py: float, deg: float) -> np.ndarray:
    rad = np.deg2rad(deg)
    c, s = np.cos(rad), np.sin(rad)
    out = empty_cell()
    for y in range(CELL_H):
        for x in range(CELL_W):
            dx = x - px
            dy = y - py
            sx = c * dx + s * dy + px
            sy = -s * dx + c * dy + py
            pix = _sample_nn(cell, sx, sy)
            if pix is not None:
                out[y, x] = pix
    return out


def bilinear_warp(src: np.ndarray, map_fn) -> np.ndarray:
    """Inverse-map warp. map_fn(x, y) -> (sx, sy) in source pixel space."""
    h, w = src.shape[:2]
    out = np.zeros_like(src)
    ys, xs = np.meshgrid(np.arange(h, dtype=np.float32), np.arange(w, dtype=np.float32), indexing="ij")
    sx, sy = map_fn(xs, ys)
    sx_i = np.rint(sx).astype(np.int32)
    sy_i = np.rint(sy).astype(np.int32)
    valid = (sx_i >= 0) & (sx_i < w) & (sy_i >= 0) & (sy_i < h)
    ys_s = np.clip(sy_i, 0, h - 1)
    xs_s = np.clip(sx_i, 0, w - 1)
    out[valid] = src[ys_s[valid], xs_s[valid]]
    empty = valid & (src[ys_s, xs_s, 3] <= 24)
    out[empty] = 0
    return out


def pose_walk(stand: np.ndarray, i: int, n: int = 6, run: bool = False) -> np.ndarray:
    """Stride the standing silhouette: leg shear, arm swing, bob. Facing right."""
    t = 2.0 * math.pi * (i / float(n))
    amp = 7.5 if run else 5.0
    bob = (2.8 if run else 1.8) * math.sin(t)
    lean = (4.0 if run else 2.4) * math.sin(t + 0.35)
    hip_y = 78.0
    a = fg_mask(stand)
    bb = bbox_of(a)
    if bb is None:
        return stand
    x0, y0, x1, y1 = bb
    cx = 0.5 * (x0 + x1)

    def mapper(xs, ys):
        # dest -> source: undo bob/lean/shear
        y = ys - bob
        # undo lean (small rotation around hips)
        rad = np.deg2rad(-lean)
        c, s = np.cos(rad), np.sin(rad)
        dx = xs - cx
        dy = y - hip_y
        sx = c * dx - s * dy + cx
        sy = s * dx + c * dy + hip_y
        # undo leg shear below hips (opposite phases left/right of midline)
        below = np.clip((sy - hip_y) / 44.0, 0.0, 1.0)
        side = np.sign(sx - cx)
        shear = amp * np.sin(t) * below * side
        # undo arm swing (upper-mid, opposite to legs)
        arm_band = ((sy > y0 + 18) & (sy < hip_y - 2)).astype(np.float32)
        arm = -0.65 * amp * np.sin(t) * arm_band * np.sign(sx - cx + 0.001)
        sx = sx - shear - arm
        return sx, sy

    posed = bilinear_warp(stand, mapper)
    return plant(posed)


def pose_idle(stand: np.ndarray, i: int, n: int = 4) -> np.ndarray:
    t = 2.0 * math.pi * (i / float(n))
    bob = 1.2 * math.sin(t)
    breath = 1.0 + 0.012 * math.sin(t)

    def mapper(xs, ys):
        cx = float(CX)
        sy = (ys - bob - BASELINE) / breath + BASELINE
        sx = (xs - cx) / (1.0 + 0.008 * math.sin(t)) + cx
        return sx, sy

    return plant(bilinear_warp(stand, mapper))


def pose_attack(stand: np.ndarray, i: int, n: int = 4) -> np.ndarray:
    """Lunge toward +X (facing right) with a reaching shear."""
    u = i / max(n - 1, 1)
    lunge = 6.0 + 10.0 * math.sin(math.pi * min(u, 1.0))
    lean = 4.0 + 8.0 * u
    hip_y = 78.0

    def mapper(xs, ys):
        rad = np.deg2rad(-lean)
        c, s = np.cos(rad), np.sin(rad)
        dx = xs - CX - lunge
        dy = ys - hip_y
        sx = c * dx - s * dy + CX
        sy = s * dx + c * dy + hip_y
        # reaching arm (right / +X) extra shear
        reach = ((sy > 40) & (sy < 86) & (sx > CX - 4)).astype(np.float32)
        sx = sx - 10.0 * u * reach
        return sx, sy

    return plant(bilinear_warp(stand, mapper))


def pose_recoil(stand: np.ndarray, i: int, n: int = 4, head: bool = False) -> np.ndarray:
    u = i / max(n - 1, 1)
    kick = (10.0 if head else 7.0) * math.sin(math.pi * u)
    lean = (-8.0 if head else -5.0) * math.sin(math.pi * u)
    hip_y = 80.0

    def mapper(xs, ys):
        rad = np.deg2rad(-lean)
        c, s = np.cos(rad), np.sin(rad)
        dx = xs - CX + kick
        dy = ys - hip_y
        sx = c * dx - s * dy + CX
        sy = s * dx + c * dy + hip_y
        if head:
            top = ((sy < 58)).astype(np.float32)
            sx = sx + 6.0 * u * top
            sy = sy + 3.0 * u * top
        return sx, sy

    return plant(bilinear_warp(stand, mapper))


def pose_hunch(stand: np.ndarray, i: int, n: int = 4, limp: bool = False) -> np.ndarray:
    u = 0.35 + 0.12 * math.sin(2.0 * math.pi * i / max(n, 1))
    hip_y = 80.0

    def mapper(xs, ys):
        rad = np.deg2rad(6.0 + 4.0 * u)
        c, s = np.cos(rad), np.sin(rad)
        dx = xs - CX
        dy = ys - hip_y
        sx = c * dx - s * dy + CX
        sy = s * dx + c * dy + hip_y
        # compress torso toward hips
        above = np.clip((hip_y - sy) / 50.0, 0.0, 1.0)
        sy = sy + 8.0 * u * above
        if limp:
            below = np.clip((sy - hip_y) / 40.0, 0.0, 1.0)
            sx = sx + 5.0 * below * np.sign(sx - CX + 0.001)
        return sx, sy

    return plant(bilinear_warp(stand, mapper))


def stain_region(cell: np.ndarray, y0: int, y1: int, x0: int, x1: int, strength: float = 0.55) -> np.ndarray:
    out = cell.copy()
    h, w = out.shape[:2]
    yy0, yy1 = max(0, y0), min(h, y1)
    xx0, xx1 = max(0, x0), min(w, x1)
    sl = out[yy0:yy1, xx0:xx1]
    a = sl[:, :, 3] > 24
    if not a.any():
        return out
    blood = np.array([150, 22, 16], dtype=np.float32)
    rgb = sl[:, :, :3].astype(np.float32)
    rgb[a] = rgb[a] * (1.0 - strength) + blood * strength
    sl[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    out[yy0:yy1, xx0:xx1] = sl
    return out


def _barycentric(p: np.ndarray, a: np.ndarray, b: np.ndarray, c: np.ndarray):
    v0 = b - a
    v1 = c - a
    v2 = p - a
    den = v0[0] * v1[1] - v1[0] * v0[1]
    if abs(den) < 1e-6:
        return None
    u = (v2[0] * v1[1] - v1[0] * v2[1]) / den
    v = (v0[0] * v2[1] - v2[0] * v0[1]) / den
    w = 1.0 - u - v
    return w, u, v


def warp_quads(src: np.ndarray, src_quads: list, dst_quads: list) -> np.ndarray:
    out = empty_cell()
    pairs = []
    for sq, dq in zip(src_quads, dst_quads):
        sqa = np.asarray(sq, dtype=np.float64)
        dqa = np.asarray(dq, dtype=np.float64)
        st = [(sqa[0], sqa[1], sqa[2]), (sqa[0], sqa[2], sqa[3])]
        dt = [(dqa[0], dqa[1], dqa[2]), (dqa[0], dqa[2], dqa[3])]
        pairs.extend(zip(st, dt))
    all_d = np.vstack([np.asarray(q, dtype=np.float64) for q in dst_quads])
    x0 = max(0, int(np.floor(all_d[:, 0].min())) - 1)
    y0 = max(0, int(np.floor(all_d[:, 1].min())) - 1)
    x1 = min(CELL_W - 1, int(np.ceil(all_d[:, 0].max())) + 1)
    y1 = min(CELL_H - 1, int(np.ceil(all_d[:, 1].max())) + 1)
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            p = np.array([x + 0.5, y + 0.5], dtype=np.float64)
            for (sa, sb, sc), (da, db, dc) in pairs:
                bary = _barycentric(p, da, db, dc)
                if bary is None:
                    continue
                wa, wb, wc = bary
                if wa < -0.02 or wb < -0.02 or wc < -0.02:
                    continue
                sx = wa * sa[0] + wb * sb[0] + wc * sc[0]
                sy = wa * sa[1] + wb * sb[1] + wc * sc[1]
                pix = _sample_nn(src, sx, sy)
                if pix is not None:
                    out[y, x] = pix
                break
    return out


def collapse_pose(src: np.ndarray, drop: float, shin_back: float, lean: float, ground: int = BASELINE) -> np.ndarray:
    a = fg_mask(src)
    bb = bbox_of(a)
    if bb is None:
        return src
    x0, y0, x1, y1 = bb
    hip_y = int(y0 + (y1 - y0) * 0.58)
    knee_y = int(y0 + (y1 - y0) * 0.78)
    sole_y = int(y1)
    torso_h = hip_y - y0
    thigh_h = knee_y - hip_y
    new_hip = hip_y + drop
    new_top = new_hip - torso_h
    new_knee = min(ground - 3, new_hip + max(14, thigh_h - drop * 0.35))
    cx = 0.5 * (x0 + x1)
    knee_x = cx - 2.0 - lean * 0.3
    heel_x = knee_x + shin_back
    torso_src = [(x0, y0), (x1, y0), (x1, hip_y), (x0, hip_y)]
    thigh_src = [(x0, hip_y), (x1, hip_y), (x1, knee_y), (x0, knee_y)]
    shin_src = [(x0, knee_y), (x1, knee_y), (x1, sole_y), (x0, sole_y)]
    torso_dst = [
        (x0 - lean, new_top),
        (x1 - lean, new_top),
        (x1, new_hip),
        (x0, new_hip),
    ]
    thigh_dst = [
        (x0, new_hip),
        (x1, new_hip),
        (knee_x + 8, new_knee),
        (knee_x - 8, new_knee),
    ]
    shin_dst = [
        (knee_x - 9, new_knee - 1),
        (knee_x + 9, new_knee - 1),
        (heel_x + 12, ground),
        (heel_x - 9, ground - 6),
    ]
    posed = warp_quads(src, [torso_src, thigh_src, shin_src], [torso_dst, thigh_dst, shin_dst])
    return plant(posed, ground)


def death_frames(stand_left: np.ndarray) -> list[np.ndarray]:
    specs = [
        (4, -2, 4),
        (12, 4, 8),
        (22, 10, 12),
        (34, 18, 18),
        (48, 28, 26),
        (58, 36, 32),
    ]
    frames = []
    for drop, shin, lean in specs:
        fr = collapse_pose(stand_left, drop, shin, lean)
        fr = stain_region(fr, 48, 92, 40, 110, 0.18)
        frames.append(fr)
    # Last frame: flatten onto the ground line.
    last = rotate_around(frames[-1], 70, 108, 55)
    last = plant(last, BASELINE)
    frames[-1] = last
    return frames


def fall_down_frames(stand_left: np.ndarray) -> list[np.ndarray]:
    specs = [
        (2, 0, 3),
        (10, 6, 8),
        (20, 12, 14),
        (32, 20, 20),
        (46, 30, 28),
        (56, 38, 34),
    ]
    out = []
    for i, (drop, shin, lean) in enumerate(specs):
        fr = collapse_pose(stand_left, drop, shin, lean)
        if i >= 2:
            fr = rotate_around(fr, 68, 104, 8 * (i - 1))
            fr = plant(fr, BASELINE)
        out.append(fr)
    return out


def leg_stun_frames(stand_left: np.ndarray) -> list[np.ndarray]:
    frames = []
    for i in range(4):
        u = i / 3.0
        fr = collapse_pose(stand_left, 3 + 8 * u, 4 * u, 3 + 6 * u)
        fr = stain_region(fr, 90, 120, 55, 100, 0.45)
        frames.append(fr)
    return frames


def crawl_frames(stand_right: np.ndarray, attack: bool = False) -> list[np.ndarray]:
    """Prone crawl, head toward +X (right). Built from the standing silhouette."""
    n = 4 if attack else 6
    # Rotate so the crown points right, soles left, then squash onto the ground.
    rot = rotate_around(stand_right, CX, 78, -82)
    a = fg_mask(rot)
    bb = bbox_of(a)
    if bb is None:
        return [stand_right] * n
    fig = crop_rgba(rot, bb, pad=1)
    # Flatten a bit so the crawler reads as prone, not a spinning statue.
    img = Image.fromarray(fig, "RGBA")
    nw = max(8, int(round(fig.shape[1] * 1.05)))
    nh = max(8, int(round(fig.shape[0] * 0.46)))
    flat = np.array(img.resize((nw, nh), Image.Resampling.LANCZOS))
    frames = []
    for i in range(n):
        t = 2.0 * math.pi * (i / float(n))
        dx = int(round(5.0 * math.sin(t)))
        dy = int(round(1.5 * math.sin(t * 2)))
        if attack:
            dx += int(round(8.0 * math.sin(math.pi * i / max(n - 1, 1))))
        cell = empty_cell()
        dest_y = BASELINE - flat.shape[0] + 1 - dy
        dest_x = int(CELL_W * 0.5 - flat.shape[1] * 0.5) + dx
        paste(cell, flat, dest_x, dest_y)
        if attack and i >= 1:
            cell = stain_region(cell, dest_y, dest_y + 18, dest_x + nw - 28, dest_x + nw, 0.35)
        frames.append(plant(cell))
    return frames


def crawl_death_frames(crawl0: np.ndarray) -> list[np.ndarray]:
    frames = []
    for i in range(6):
        u = i / 5.0
        def mapper(xs, ys, uu=u):
            sy = ys + 6.0 * uu
            sx = xs - 4.0 * uu
            return sx, sy
        fr = plant(bilinear_warp(crawl0, mapper))
        if i >= 3:
            fr = stain_region(fr, 96, 120, 30, 120, 0.25)
        frames.append(fr)
    return frames


def _stain_px(out: np.ndarray, x: int, y: int, col: np.ndarray, mix: float) -> None:
    h, w = out.shape[:2]
    if not (0 <= x < w and 0 <= y < h):
        return
    if out[y, x, 3] < 20:
        return
    out[y, x, :3] = np.clip(
        out[y, x, :3].astype(np.float32) * (1.0 - mix) + col[:3].astype(np.float32) * mix,
        0,
        255,
    ).astype(np.uint8)


def collar_y(cell: np.ndarray) -> int:
    """Top of the maroon shirt — stump sits just above the collar."""
    a = fg_mask(cell)
    bb = bbox_of(a)
    if bb is None:
        return 50
    _x0, y0, _x1, y1 = bb
    h = y1 - y0 + 1
    # Shirt starts ~22% down the standing silhouette.
    return int(y0 + max(12, h * 0.24))


def remove_head(cell: np.ndarray) -> np.ndarray:
    """Flood from the crown down to the shirt collar so shoulders stay."""
    from collections import deque

    out = cell.copy()
    cy = collar_y(out)
    a = fg_mask(out)
    if not a.any():
        return out
    h, w = a.shape
    ys, xs = np.nonzero(a)
    top = int(ys.min())
    seen = np.zeros_like(a, dtype=bool)
    erase = np.zeros_like(a, dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in xs[ys == top]:
        q.append((top, int(x)))
        seen[top, int(x)] = True
    while q:
        y, x = q.popleft()
        if y >= cy:
            continue
        erase[y, x] = True
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and a[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    out[erase, 3] = 0
    return out


def paint_neck_stump(cell: np.ndarray) -> np.ndarray:
    out = cell.copy()
    a = fg_mask(out)
    if not a.any():
        return out
    ys, xs = np.nonzero(a)
    top = int(ys.min())
    band = (ys >= top) & (ys <= top + 4)
    if not band.any():
        return out
    cx = int(round(float(xs[band].mean())))
    h, w = out.shape[:2]
    for y in range(top, min(h, top + 5)):
        for x in range(max(0, cx - 7), min(w, cx + 8)):
            if out[y, x, 3] < 20:
                continue
            t = (y - top) / 4.0
            if t < 0.35:
                col, mix = CAVITY, 0.85
            elif t < 0.7:
                col, mix = BLOOD_DK, 0.65
            else:
                col, mix = RIM, 0.40
            _stain_px(out, x, y, col, mix)
    for i in range(6):
        x = cx + (0 if i % 2 == 0 else -1)
        y = top + 3 + i
        _stain_px(out, x, y, BLOOD if i < 3 else BLOOD_DK, 0.45 if i < 3 else 0.25)
    return out


def partial_head_wound(cell: np.ndarray) -> np.ndarray:
    """Blow out a back/top chunk; keep face/jaw attached."""
    out = cell.copy()
    a = fg_mask(out)
    if not a.any():
        return out
    cy = collar_y(out)
    ys, xs = np.nonzero(a)
    top = int(ys.min())
    head = np.zeros_like(a)
    head[top:cy, :] = a[top:cy, :]
    hb = bbox_of(head)
    if hb is None:
        return out
    x0, y0, x1, y1 = hb
    # LEFT-facing: face is -X, rear of skull is +X.
    hx = int(round(x0 + (x1 - x0) * 0.62))
    hy = int(round(y0 + (y1 - y0) * 0.28))
    rx, ry = 7.2, 6.0
    h, w = out.shape[:2]
    for y in range(max(0, hy - int(ry) - 3), min(h, hy + int(ry) + 4)):
        for x in range(max(0, hx - int(rx) - 3), min(w, hx + int(rx) + 4)):
            if out[y, x, 3] < 20:
                continue
            dx = (x - hx) / rx
            dy = (y - hy) / ry
            d2 = dx * dx + dy * dy
            if d2 < 0.78:
                out[y, x, 3] = 0
            elif d2 < 1.20:
                mix = 0.82 if d2 < 0.95 else 0.55
                col = CAVITY if d2 < 1.0 else BLOOD_DK
                _stain_px(out, x, y, col, mix)
    for i in range(7):
        _stain_px(out, hx - 1, hy + 4 + i, BLOOD if i < 4 else BLOOD_DK, 0.55 if i < 3 else 0.30)
        _stain_px(out, hx, hy + 5 + i, BLOOD_DK, 0.40)
    return out


def headshot_frames(stand_left: np.ndarray, high_overkill: bool) -> list[np.ndarray]:
    wounded = paint_neck_stump(remove_head(stand_left)) if high_overkill else partial_head_wound(stand_left)
    specs = [
        (3, -1, 3),
        (10, 4, 7),
        (20, 10, 12),
        (32, 18, 18),
        (46, 28, 26),
        (56, 36, 32),
    ]
    frames = []
    for i, (drop, shin, lean) in enumerate(specs):
        fr = collapse_pose(wounded, drop, shin, lean)
        if i >= 4:
            fr = rotate_around(fr, 68, 106, 18 * (i - 3))
            fr = plant(fr, BASELINE)
        if high_overkill:
            fr = paint_neck_stump(remove_head(fr))
        else:
            fr = partial_head_wound(fr)
        frames.append(fr)
    return frames


def extract_standing() -> np.ndarray:
    path = src_path()
    print("source", path)
    rgb = load_rgb(path)
    rgba = chroma_key_rgba(rgb)
    fringe = green_fringe_count(rgba)
    print(f"keyed {rgba.shape} fringe={fringe} opaque={int((rgba[:,:,3]>24).sum())}")
    if fringe != 0:
        # Last-ditch: drop remaining chroma.
        r = rgba[:, :, 0].astype(np.int16)
        g = rgba[:, :, 1].astype(np.int16)
        b = rgba[:, :, 2].astype(np.int16)
        chroma = (rgba[:, :, 3] > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
        rgba[chroma] = 0
        fringe = green_fringe_count(rgba)
        print(f"fringe after last-ditch {fringe}")
    bb = bbox_of(fg_mask(rgba))
    if bb is None:
        raise RuntimeError("chroma key produced an empty figure")
    cropped = crop_rgba(rgba, bb, pad=2)
    h = standing_height(cropped)
    factor = TARGET_STANDING / float(max(h, 1))
    scaled = scale_frame(cropped, factor)
    # Source pose faces RIGHT. Place in a cell.
    cell = place_on_cell(scaled)
    print(f"standing cell opaque={int((cell[:,:,3]>24).sum())} height={standing_height(cell)}")
    return cell


def skinny_anim_table() -> dict:
    meta = json.loads(SKINNY_JSON.read_text())
    return meta.get("animations", {})


def build() -> dict:
    stand_right = extract_standing()
    stand_left = flip_h(stand_right)

    walk_right = [pose_walk(stand_right, i, 6, run=False) for i in range(6)]
    walk_left = [flip_h(f) for f in walk_right]
    run_right = [pose_walk(stand_right, i, 6, run=True) for i in range(6)]
    run_left = [flip_h(f) for f in run_right]
    idle = [pose_idle(stand_right, i, 4) for i in range(4)]
    attack_right = [pose_attack(stand_right, i, 4) for i in range(4)]
    attack_left = [flip_h(f) for f in attack_right]
    inj_torso = [stain_region(pose_hunch(stand_right, i), 52, 86, 50, 100, 0.5) for i in range(4)]
    inj_arm = [stain_region(pose_hunch(stand_right, i), 48, 78, 78, 120, 0.55) for i in range(4)]
    inj_leg = [stain_region(pose_hunch(stand_right, i, limp=True), 88, 120, 60, 110, 0.5) for i in range(4)]
    hit_recoil = [pose_recoil(stand_right, i, 4, head=False) for i in range(4)]
    hit_body_right = [stain_region(pose_recoil(stand_right, i), 54, 88, 52, 98, 0.35) for i in range(4)]
    hit_body_left = [flip_h(f) for f in hit_body_right]
    hit_head_right = [pose_recoil(stand_right, i, 4, head=True) for i in range(4)]
    hit_head_left = [flip_h(f) for f in hit_head_right]
    death = death_frames(stand_left)
    leg_stun = leg_stun_frames(stand_left)
    fall_down = fall_down_frames(stand_left)
    crawl_right = crawl_frames(stand_right, attack=False)
    crawl_left = [flip_h(f) for f in crawl_right]
    crawl_attack_right = crawl_frames(stand_right, attack=True)
    crawl_attack_left = [flip_h(f) for f in crawl_attack_right]
    crawl_death = crawl_death_frames(crawl_left[0] if crawl_left else stand_left)
    headshot = headshot_frames(stand_left, high_overkill=True)
    headshot_partial = headshot_frames(stand_left, high_overkill=False)

    rows_frames = {
        "walk_left": walk_left,
        "walk_right": walk_right,
        "run_left": run_left,
        "run_right": run_right,
        "idle": idle,
        "attack_left": attack_left,
        "attack_right": attack_right,
        "injured_torso": inj_torso,
        "injured_arm": inj_arm,
        "injured_leg": inj_leg,
        "walk_one_arm": inj_arm,
        "run_one_arm": inj_arm,
        "idle_one_arm": inj_arm,
        "attack_one_arm_left": [flip_h(f) for f in inj_arm],
        "attack_one_arm_right": inj_arm,
        "hit_recoil": hit_recoil,
        "hit_body_left": hit_body_left,
        "hit_body_right": hit_body_right,
        "hit_head_left": hit_head_left,
        "hit_head_right": hit_head_right,
        "death": death,
        "fall": death,
        "leg_stun": leg_stun,
        "fall_down": fall_down,
        "crawl_left": crawl_left,
        "crawl_right": crawl_right,
        "crawl_attack_left": crawl_attack_left,
        "crawl_attack_right": crawl_attack_right,
        "crawl_death": crawl_death,
        "headshot_death": headshot,
        "headshot_death_partial": headshot_partial,
    }

    skinny = skinny_anim_table()
    n_rows = 23
    sheet = np.zeros((n_rows * CELL_H, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    packed: dict[str, dict] = {}
    for name, info in skinny.items():
        frames = rows_frames.get(name)
        if not frames:
            print("missing clip", name)
            continue
        row = int(info.get("row", 0))
        n = int(info.get("frames", len(frames)))
        collapse = name in ("death", "fall", "crawl_death", "headshot_death", "headshot_death_partial")
        for i in range(n):
            fr = frames[min(i, len(frames) - 1)]
            cell = fr if fr.shape[0] == CELL_H and fr.shape[1] == CELL_W else place_on_cell(fr, collapse=collapse)
            y = row * CELL_H
            x = i * CELL_W
            sheet[y : y + CELL_H, x : x + CELL_W] = cell
        packed[name] = {
            "row": row,
            "col": 0,
            "frames": n,
            "fps": float(info.get("fps", 8.0)),
            "loop": bool(info.get("loop", False)),
        }
        if "alias_of" in info:
            packed[name]["alias_of"] = info["alias_of"]
        if "source" in info:
            packed[name]["source"] = info["source"]

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sheet_img = Image.fromarray(sheet, "RGBA")
    png_path = OUT_DIR / "heavy_zombie_sheet.png"
    sheet_img.save(png_path, "PNG", optimize=True)
    print("wrote", png_path, sheet_img.size)

    meta = {
        "set_id": "heavy",
        "sheet": "res://assets/sprites/zombies/heavy_zombie_sheet.png",
        "cell_width": CELL_W,
        "cell_height": CELL_H,
        "columns": SHEET_COLS,
        "rows": n_rows,
        "baseline": BASELINE,
        "target_standing": TARGET_STANDING,
        "animations": packed,
    }
    json_path = OUT_DIR / "heavy_zombie_sheet.json"
    json_path.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", json_path)

    fringe = green_fringe_count(sheet)
    opaque = int((sheet[:, :, 3] > 24).sum())
    print(f"sheet opaque={opaque} green_fringe={fringe}")
    if fringe != 0:
        raise RuntimeError(f"green fringe pixels remain: {fringe}")

    preview = render_sheet_preview(sheet_img, packed)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)
    return meta


def render_sheet_preview(sheet: Image.Image, packed: dict) -> Image.Image:
    bg = Image.new("RGBA", sheet.size, (18, 14, 16, 255))
    bg.paste(sheet, (0, 0), sheet)
    draw = ImageDraw.Draw(bg)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 14)
    except OSError:
        font = ImageFont.load_default()
    name_by_row = {}
    for k, v in packed.items():
        if "alias_of" in v or "source" in v:
            continue
        name_by_row[int(v["row"])] = k
    for r, name in sorted(name_by_row.items()):
        y = r * CELL_H
        draw.line([(0, y), (bg.size[0], y)], fill=(60, 50, 40, 255), width=1)
        draw.text((6, y + 4), name, fill=(230, 200, 140, 255), font=font)
    for c in range(SHEET_COLS + 1):
        x = c * CELL_W
        draw.line([(x, 0), (x, bg.size[1])], fill=(40, 34, 30, 180), width=1)
    return bg


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    sys.exit(main())
