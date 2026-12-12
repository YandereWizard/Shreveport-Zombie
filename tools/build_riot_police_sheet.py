#!/usr/bin/env python3
"""Chroma-key the Armored Riot Police Zombie stills and pack skinny-layout sheets.

Helmet-on / helmet-off figures share the skinny zombie's 146x128 cell grid,
baseline, and animation table (walk, run, attack, injuries, hits, death,
leg_stun, fall_down, crawl, crawl_attack, crawl_death, both headshot deaths).
A knocked-off helmet prop PNG is written beside them.

Sources (chroma #00FF00):
  art/source/riot_police/riot_zombie_helmet_on.jpg
  art/source/riot_police/riot_zombie_helmet_off.jpg
  art/source/riot_police/riot_helmet_prop.jpg
"""
from __future__ import annotations

import json
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SRC_DIR = ROOT / "art" / "source" / "riot_police"
STORE_DIR = Path("/cursor/stores/bot")
OUT_DIR = ROOT / "assets" / "sprites" / "zombies"
PREVIEW_PATH = Path("/opt/cursor/artifacts/riot_police_sheet_preview.png")
COMPARE_PATH = Path("/opt/cursor/artifacts/riot_zombie_preview.png")

CELL_W = 146
CELL_H = 128
BASELINE = 120
TARGET_STANDING = 96
SHEET_COLS = 6
SHEET_ROWS = 23
CX = 73

# Master animation table — lockstep with skinny_zombie_sheet.json / ZombieAnimationLibrary.
ANIMATIONS: list[dict] = [
    {"name": "walk_left", "frames": 6, "fps": 8.0, "loop": True, "row": 0},
    {"name": "walk_right", "frames": 6, "fps": 8.0, "loop": True, "row": 1},
    {"name": "idle", "frames": 4, "fps": 4.0, "loop": True, "row": 2},
    {"name": "attack_left", "frames": 4, "fps": 10.0, "loop": False, "row": 3},
    {"name": "attack_right", "frames": 4, "fps": 10.0, "loop": False, "row": 4},
    {"name": "injured_torso", "frames": 4, "fps": 6.0, "loop": True, "row": 5},
    {"name": "injured_arm", "frames": 4, "fps": 6.0, "loop": True, "row": 6},
    {"name": "injured_leg", "frames": 4, "fps": 6.0, "loop": True, "row": 7},
    {"name": "hit_recoil", "frames": 4, "fps": 12.0, "loop": False, "row": 8},
    {"name": "hit_body_left", "frames": 4, "fps": 12.0, "loop": False, "row": 9},
    {"name": "hit_body_right", "frames": 4, "fps": 12.0, "loop": False, "row": 10},
    {"name": "hit_head_left", "frames": 4, "fps": 12.0, "loop": False, "row": 11},
    {"name": "hit_head_right", "frames": 4, "fps": 12.0, "loop": False, "row": 12},
    {"name": "death", "frames": 6, "fps": 8.0, "loop": False, "row": 13},
    {"name": "fall", "frames": 6, "fps": 8.0, "loop": False, "row": 13, "alias_of": "death"},
    {"name": "leg_stun", "frames": 4, "fps": 12.0, "loop": False, "row": 14},
    {"name": "fall_down", "frames": 6, "fps": 10.0, "loop": False, "row": 15},
    {"name": "crawl_left", "frames": 6, "fps": 6.0, "loop": True, "row": 16},
    {"name": "crawl_right", "frames": 6, "fps": 6.0, "loop": True, "row": 17},
    {"name": "crawl_attack_left", "frames": 4, "fps": 8.0, "loop": False, "row": 18},
    {"name": "crawl_attack_right", "frames": 4, "fps": 8.0, "loop": False, "row": 19},
    {"name": "crawl_death", "frames": 6, "fps": 8.0, "loop": False, "row": 20},
    {"name": "headshot_death", "frames": 6, "fps": 8.0, "loop": False, "row": 21},
    {"name": "headshot_death_partial", "frames": 6, "fps": 8.0, "loop": False, "row": 22},
]


def src_path(name: str) -> Path:
    repo = SRC_DIR / name
    if repo.exists():
        return repo
    store = STORE_DIR / name
    if store.exists():
        return store
    raise FileNotFoundError(name)


def load_rgb(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGB"))


def chroma_key_rgba(rgb: np.ndarray) -> np.ndarray:
    """Key #00FF00 with flood-fill background, soft edge, and green despill.

    Visor glass that isn't screen-green stays; leftover G is pulled toward
    max(R, B) so no lime fringe remains on opaque pixels.
    """
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    greenness = g - max_rb
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b

    # Screen green: saturated lime, not dusty visor grey.
    screen = (g > 165.0) & (greenness > 38.0) & (r < 110.0) & (b < 110.0)
    # Flood-fill screen from the image border so interior visor/cracks stay.
    bg = _flood_from_border(screen)

    soft = np.clip((greenness - 8.0) / 34.0, 0.0, 1.0)
    alpha = 1.0 - soft
    alpha = np.where(bg | screen, 0.0, alpha)

    # Keep dark ink / cracks even if JPEG leaked a little green.
    ink = (luma < 62.0) & (greenness < 80.0) & (~bg)
    alpha = np.where(ink, np.maximum(alpha, 0.96), alpha)

    # Blood / viscera is red — never key it.
    is_blood = (r > 48.0) & (r > g + 16.0) & (r > b + 8.0)
    alpha = np.where(is_blood, np.maximum(alpha, 0.94), alpha)

    # Despill leftover G toward max(R, B).
    spill = np.maximum(0.0, g - max_rb)
    spill_k = np.clip(greenness / 18.0, 0.0, 1.0)
    g2 = g - spill * spill_k
    edge = (alpha > 0.04) & (alpha < 0.97)
    g2 = np.where(edge, np.minimum(g2, max_rb + 2.0), g2)
    g2 = np.where(alpha < 0.40, np.minimum(g2, max_rb), g2)
    # Opaque visor / nylon: neutralize any remaining lime.
    g2 = np.where((alpha >= 0.40) & (greenness > 8.0), np.minimum(g2, max_rb + 4.0), g2)
    g2 = np.clip(g2, 0.0, 255.0)

    a8 = np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8)
    a8 = np.where(bg, 0, a8)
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
    return _strip_green_fringe(_cleanup_alpha(out))


def _flood_from_border(mask: np.ndarray) -> np.ndarray:
    h, w = mask.shape
    out = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if mask[0, x]:
            q.append((0, x))
            out[0, x] = True
        if mask[h - 1, x]:
            q.append((h - 1, x))
            out[h - 1, x] = True
    for y in range(h):
        if mask[y, 0] and not out[y, 0]:
            q.append((y, 0))
            out[y, 0] = True
        if mask[y, w - 1] and not out[y, w - 1]:
            q.append((y, w - 1))
            out[y, w - 1] = True
    while q:
        y, x = q.popleft()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not out[ny, nx]:
                out[ny, nx] = True
                q.append((ny, nx))
    return out


def _cleanup_alpha(rgba: np.ndarray) -> np.ndarray:
    a = rgba[:, :, 3] > 24
    keep = a.copy()
    n = np.zeros(keep.shape, dtype=np.uint8)
    n[1:-1, 1:-1] = (
        keep[:-2, 1:-1].astype(np.uint8)
        + keep[2:, 1:-1].astype(np.uint8)
        + keep[1:-1, :-2].astype(np.uint8)
        + keep[1:-1, 2:].astype(np.uint8)
    )
    filled = keep | ((~keep) & (n >= 3))
    # Drop tiny isolated specks far from the main blob.
    labels, comps = _label(filled)
    if comps:
        sizes = {k: len(v) for k, v in comps.items()}
        max_sz = max(sizes.values())
        keep2 = np.zeros_like(filled)
        for k, pix in comps.items():
            if sizes[k] >= max(18, int(max_sz * 0.004)):
                for y, x in pix:
                    keep2[y, x] = True
        filled = keep2
    out = rgba.copy()
    out[~filled] = 0
    return out


def _label(mask: np.ndarray) -> tuple[np.ndarray, dict[int, list[tuple[int, int]]]]:
    h, w = mask.shape
    labels = np.zeros((h, w), dtype=np.int32)
    comps: dict[int, list[tuple[int, int]]] = {}
    lid = 0
    ys, xs = np.nonzero(mask)
    for y, x in zip(ys.tolist(), xs.tolist()):
        if labels[y, x] != 0:
            continue
        lid += 1
        q: deque[tuple[int, int]] = deque([(y, x)])
        labels[y, x] = lid
        pix: list[tuple[int, int]] = []
        while q:
            cy, cx = q.popleft()
            pix.append((cy, cx))
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                ny, nx = cy + dy, cx + dx
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and labels[ny, nx] == 0:
                    labels[ny, nx] = lid
                    q.append((ny, nx))
        comps[lid] = pix
    return labels, comps


def _strip_green_fringe(rgba: np.ndarray) -> np.ndarray:
    """Guarantee 0 lime fringe pixels on remaining alpha."""
    out = rgba.copy()
    a = out[:, :, 3].astype(np.float32)
    r = out[:, :, 0].astype(np.float32)
    g = out[:, :, 1].astype(np.float32)
    b = out[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    greenness = g - max_rb
    fringe = (a > 0) & (greenness > 10.0) & (g > 70.0)
    # Near-transparent lime → drop.
    drop = fringe & ((a < 90.0) | ((r < 36.0) & (b < 36.0) & (g > 140.0)))
    out[drop] = 0
    # Opaque leftover green → despill.
    keep = fringe & (~drop)
    g2 = np.minimum(g, max_rb)
    out[:, :, 1] = np.where(keep, np.clip(g2, 0, 255).astype(np.uint8), out[:, :, 1])
    # Anything still counting as lime fringe is dropped so the sheet is clean.
    a2 = out[:, :, 3]
    r2 = out[:, :, 0].astype(np.int16)
    g3 = out[:, :, 1].astype(np.int16)
    b2 = out[:, :, 2].astype(np.int16)
    still = (a2 > 0) & ((g3 - np.maximum(r2, b2)) > 12) & (g3 > 80)
    out[still] = 0
    return out


def count_green_fringe(rgba: np.ndarray) -> int:
    a = rgba[:, :, 3]
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    greenness = g - np.maximum(r, b)
    fringe = (a > 0) & (greenness > 12) & (g > 80)
    return int(fringe.sum())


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


def extract_figure(path: Path) -> np.ndarray:
    rgb = load_rgb(path)
    rgba = chroma_key_rgba(rgb)
    bb = bbox_of(fg_mask(rgba))
    if bb is None:
        raise RuntimeError(f"no foreground in {path}")
    cut = crop_rgba(rgba, bb, pad=2)
    fringe = count_green_fringe(cut)
    print(f"keyed {path.name} size={cut.shape[1]}x{cut.shape[0]} fringe={fringe}")
    if fringe:
        cut = _strip_green_fringe(cut)
        fringe = count_green_fringe(cut)
        print(f"  after restrip fringe={fringe}")
    return cut


def standing_height(frame: np.ndarray) -> int:
    bb = bbox_of(fg_mask(frame))
    if bb is None:
        return 1
    return bb[3] - bb[1] + 1


def scale_frame(frame: np.ndarray, factor: float) -> np.ndarray:
    if abs(factor - 1.0) < 0.001:
        return _strip_green_fringe(frame)
    h, w = frame.shape[:2]
    nw = max(1, int(round(w * factor)))
    nh = max(1, int(round(h * factor)))
    img = Image.fromarray(frame, "RGBA")
    return _strip_green_fringe(np.array(img.resize((nw, nh), Image.Resampling.LANCZOS)))


def flip_h(frame: np.ndarray) -> np.ndarray:
    return frame[:, ::-1].copy()


def transform(
    frame: np.ndarray,
    rotate_deg: float = 0.0,
    scale: float = 1.0,
    scale_x: float = 1.0,
    scale_y: float = 1.0,
) -> np.ndarray:
    img = Image.fromarray(frame, "RGBA")
    sx = scale * scale_x
    sy = scale * scale_y
    if abs(sx - 1.0) > 0.001 or abs(sy - 1.0) > 0.001:
        w, h = img.size
        img = img.resize(
            (max(1, int(round(w * sx))), max(1, int(round(h * sy)))),
            Image.Resampling.LANCZOS,
        )
    if abs(rotate_deg) > 0.05:
        img = img.rotate(rotate_deg, resample=Image.Resampling.BICUBIC, expand=True, fillcolor=(0, 0, 0, 0))
    arr = np.array(img)
    return _strip_green_fringe(arr)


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
    dst_view = dst[y0:y1, x0:x1]
    a = patch[:, :, 3:4].astype(np.float32) / 255.0
    dst_view[:] = np.clip(
        patch.astype(np.float32) * a + dst_view.astype(np.float32) * (1.0 - a), 0, 255
    ).astype(np.uint8)


def place_on_cell(
    frame: np.ndarray,
    dx: float = 0.0,
    dy: float = 0.0,
    center: bool = False,
) -> np.ndarray:
    cell = np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)
    mask = fg_mask(frame)
    bb = bbox_of(mask)
    if bb is None:
        return cell
    cropped = crop_rgba(frame, bb, pad=0)
    fx, sole = feet_anchor(cropped)
    dest_y = int(BASELINE - sole + dy)
    if center:
        dest_x = int(round(CELL_W * 0.5 - cropped.shape[1] * 0.5 + dx))
    else:
        dest_x = int(round(CELL_W * 0.5 - fx + dx))
    paste(cell, cropped, dest_x, dest_y)
    return cell


def erase_head(frame: np.ndarray, facing_right: bool, amount: float) -> np.ndarray:
    """amount=1 fully headless; ~0.45 knocks a back/top chunk (partial)."""
    out = frame.copy()
    mask = fg_mask(out)
    bb = bbox_of(mask)
    if bb is None:
        return out
    x0, y0, x1, y1 = bb
    h = y1 - y0 + 1
    w = x1 - x0 + 1
    head_h = max(8, int(h * (0.24 if amount >= 0.9 else 0.16)))
    head_w = max(10, int(w * (0.46 if amount >= 0.9 else 0.28)))
    if facing_right:
        hx0, hx1 = x1 - head_w, x1
    else:
        hx0, hx1 = x0, x0 + head_w
    hy0, hy1 = y0, y0 + head_h
    cx = (hx0 + hx1) * 0.5
    cy = (hy0 + hy1) * 0.45
    rx = max(4.0, (hx1 - hx0) * 0.55)
    ry = max(4.0, (hy1 - hy0) * 0.62)
    yy, xx = np.ogrid[0 : out.shape[0], 0 : out.shape[1]]
    ellipse = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2 <= 1.0
    region = ellipse & mask & (yy <= hy1 + 2)
    if amount >= 0.9:
        out[region] = 0
        # Bloody stump collar just under the cut.
        stump = (~region) & mask & (yy > hy1 - 4) & (yy < hy1 + 8) & (xx >= hx0 - 2) & (xx <= hx1 + 2)
        out[stump, 0] = 88
        out[stump, 1] = 16
        out[stump, 2] = 14
        out[stump, 3] = 255
    else:
        # Partial: chew the crown, leave a jaw/face chunk.
        out[region] = 0
        wound = (~region) & mask & (yy >= hy0) & (yy <= hy1 + 6)
        # Only the upper crescent.
        wound &= ((xx - cx) / (rx * 1.15)) ** 2 + ((yy - (cy + 4)) / (ry * 0.9)) ** 2 <= 1.15
        out[wound, 0] = np.maximum(out[wound, 0], 110)
        out[wound, 1] = np.minimum(out[wound, 1], 22)
        out[wound, 2] = np.minimum(out[wound, 2], 18)
    return out


def pose_walk(base: np.ndarray, i: int, facing_right: bool) -> np.ndarray:
    bob = [0, -2, -4, -2, 0, -1][i % 6]
    rot = [-1.6, 2.2, 3.4, 1.2, -2.0, -3.1][i % 6]
    if not facing_right:
        rot = -rot
    sx = [1.0, 1.02, 1.04, 1.01, 0.99, 0.98][i % 6]
    fr = transform(base, rotate_deg=rot, scale_x=sx, scale_y=1.0)
    return place_on_cell(fr, dy=bob)


def pose_idle(base: np.ndarray, i: int) -> np.ndarray:
    bob = [0, -1, -2, -1][i % 4]
    rot = [0.0, 0.6, 0.0, -0.5][i % 4]
    fr = transform(base, rotate_deg=rot, scale_y=1.0 + 0.012 * (i % 2))
    return place_on_cell(fr, dy=bob)


def pose_attack(base: np.ndarray, i: int, facing_right: bool) -> np.ndarray:
    lean = [4.0, 8.0, 12.0, 6.0][i % 4]
    if not facing_right:
        lean = -lean
    stretch = [1.02, 1.06, 1.10, 1.03][i % 4]
    fr = transform(base, rotate_deg=lean * 0.35, scale_x=stretch)
    dx = (6 if facing_right else -6) * (i / 3.0)
    return place_on_cell(fr, dx=dx, dy=-i)


def pose_hit(base: np.ndarray, i: int, facing_right: bool, head: bool) -> np.ndarray:
    kick = [3.0, 7.0, 5.0, 2.0][i % 4]
    rot = kick * (-1.0 if facing_right else 1.0)
    if head:
        rot *= 1.25
    fr = transform(base, rotate_deg=rot)
    dx = (-5 if facing_right else 5) * (i / 3.0)
    return place_on_cell(fr, dx=dx, dy=-1)


def pose_recoil(base: np.ndarray, i: int) -> np.ndarray:
    rot = [2.0, 6.0, 4.0, 1.0][i % 4]
    fr = transform(base, rotate_deg=rot)
    return place_on_cell(fr, dx=-4 * (i / 3.0), dy=i)


def pose_injured(base: np.ndarray, i: int, kind: str) -> np.ndarray:
    limp = [0, -1, -3, -1][i % 4] if kind == "leg" else [0, -1, -1, 0][i % 4]
    rot = [1.0, -1.5, 2.0, -1.0][i % 4]
    if kind == "torso":
        rot *= 0.6
    fr = transform(base, rotate_deg=rot)
    return place_on_cell(fr, dy=limp)


def pose_collapse(base: np.ndarray, i: int, n: int, facing_right: bool, max_deg: float) -> np.ndarray:
    t = i / max(n - 1, 1)
    rot = max_deg * (t ** 1.15)
    if facing_right:
        rot = -rot
    # Slight squash as they hit the ground.
    sy = 1.0 - 0.08 * t
    fr = transform(base, rotate_deg=rot, scale_y=sy)
    dy = int(8 * t * t)
    return place_on_cell(fr, dy=dy, center=t > 0.55)


def pose_crawl(base: np.ndarray, i: int, facing_right: bool, attack: bool = False) -> np.ndarray:
    # Lie prone: head toward the crawl direction.
    rot = -90.0 if facing_right else 90.0
    wiggle = [-3.0, 2.0, 5.0, 1.0, -4.0, -1.0][i % 6]
    if attack:
        wiggle = [8.0, 14.0, 10.0, 4.0][i % 4]
    fr = transform(base, rotate_deg=rot + wiggle * 0.15, scale=0.98)
    crawl_dx = (i % 6 - 2.5) * (3.2 if facing_right else -3.2)
    if attack:
        crawl_dx += 10.0 if facing_right else -10.0
    return place_on_cell(fr, dx=crawl_dx, dy=4, center=True)


def pose_crawl_death(base: np.ndarray, i: int) -> np.ndarray:
    t = i / 5.0
    rot = 90.0 + 8.0 * t
    fr = transform(base, rotate_deg=rot, scale_y=1.0 - 0.12 * t, scale_x=1.0 + 0.04 * t)
    return place_on_cell(fr, dy=6 + int(4 * t), center=True)


def pose_headshot_death(
    base: np.ndarray, i: int, facing_right: bool, high_overkill: bool
) -> np.ndarray:
    wounded = erase_head(base, facing_right, 1.0 if high_overkill else 0.42)
    return pose_collapse(wounded, i, 6, facing_right, 88.0)


def build_rows(base_right: np.ndarray) -> dict[str, list[np.ndarray]]:
    base_left = flip_h(base_right)
    rows: dict[str, list[np.ndarray]] = {}
    rows["walk_right"] = [pose_walk(base_right, i, True) for i in range(6)]
    rows["walk_left"] = [pose_walk(base_left, i, False) for i in range(6)]
    rows["idle"] = [pose_idle(base_right, i) for i in range(4)]
    rows["attack_right"] = [pose_attack(base_right, i, True) for i in range(4)]
    rows["attack_left"] = [pose_attack(base_left, i, False) for i in range(4)]
    rows["injured_torso"] = [pose_injured(base_right, i, "torso") for i in range(4)]
    rows["injured_arm"] = [pose_injured(base_right, i, "arm") for i in range(4)]
    rows["injured_leg"] = [pose_injured(base_right, i, "leg") for i in range(4)]
    rows["hit_recoil"] = [pose_recoil(base_right, i) for i in range(4)]
    rows["hit_body_right"] = [pose_hit(base_right, i, True, False) for i in range(4)]
    rows["hit_body_left"] = [pose_hit(base_left, i, False, False) for i in range(4)]
    rows["hit_head_right"] = [pose_hit(base_right, i, True, True) for i in range(4)]
    rows["hit_head_left"] = [pose_hit(base_left, i, False, True) for i in range(4)]
    # Standing deaths collapse toward the left like the skinny set.
    rows["death"] = [pose_collapse(base_left, i, 6, False, 86.0) for i in range(6)]
    rows["fall"] = rows["death"]
    rows["leg_stun"] = [pose_hit(base_left, i, False, False) for i in range(4)]
    rows["fall_down"] = [pose_collapse(base_left, i, 6, False, 90.0) for i in range(6)]
    rows["crawl_left"] = [pose_crawl(base_left, i, False) for i in range(6)]
    rows["crawl_right"] = [pose_crawl(base_right, i, True) for i in range(6)]
    rows["crawl_attack_left"] = [pose_crawl(base_left, i, False, attack=True) for i in range(4)]
    rows["crawl_attack_right"] = [pose_crawl(base_right, i, True, attack=True) for i in range(4)]
    rows["crawl_death"] = [pose_crawl_death(base_left, i) for i in range(6)]
    rows["headshot_death"] = [pose_headshot_death(base_left, i, False, True) for i in range(6)]
    rows["headshot_death_partial"] = [pose_headshot_death(base_left, i, False, False) for i in range(6)]
    return rows


def pack_sheet(rows: dict[str, list[np.ndarray]], set_id: str, sheet_rel: str) -> tuple[Image.Image, dict]:
    sheet = np.zeros((SHEET_ROWS * CELL_H, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    packed: dict[str, dict] = {}
    for spec in ANIMATIONS:
        name = spec["name"]
        frames = rows[name]
        row = int(spec["row"])
        n = int(spec["frames"])
        for i in range(n):
            cell = frames[i]
            y = row * CELL_H
            x = i * CELL_W
            sheet[y : y + CELL_H, x : x + CELL_W] = cell
        packed[name] = {
            "row": row,
            "col": 0,
            "frames": n,
            "fps": float(spec["fps"]),
            "loop": bool(spec["loop"]),
            **({"alias_of": spec["alias_of"]} if "alias_of" in spec else {}),
        }
        if name in ("run_left", "run_right"):
            pass
    # Run reuses walk rows (library SPEC source=walk); record them for completeness.
    packed["run_left"] = {
        "row": 0,
        "col": 0,
        "frames": 6,
        "fps": 13.0,
        "loop": True,
        "source": "walk_left",
    }
    packed["run_right"] = {
        "row": 1,
        "col": 0,
        "frames": 6,
        "fps": 13.0,
        "loop": True,
        "source": "walk_right",
    }
    meta = {
        "set_id": set_id,
        "sheet": sheet_rel,
        "cell_width": CELL_W,
        "cell_height": CELL_H,
        "columns": SHEET_COLS,
        "rows": SHEET_ROWS,
        "baseline": BASELINE,
        "target_standing": TARGET_STANDING,
        "animations": packed,
    }
    img = Image.fromarray(sheet, "RGBA")
    return img, meta


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def labeled_cell(cell: np.ndarray, label: str, bg: tuple[int, int, int] = (18, 16, 18)) -> Image.Image:
    canvas = Image.new("RGBA", (CELL_W, CELL_H + 22), bg + (255,))
    body = Image.new("RGBA", (CELL_W, CELL_H), bg + (255,))
    body.alpha_composite(Image.fromarray(cell, "RGBA"))
    canvas.paste(body, (0, 18))
    draw = ImageDraw.Draw(canvas)
    draw.text((6, 2), label, fill=(230, 210, 150, 255), font=_font(11))
    return canvas


def render_compare(
    on_rows: dict[str, list[np.ndarray]],
    off_rows: dict[str, list[np.ndarray]],
    helm: np.ndarray,
    skinny_cell: Image.Image | None,
) -> Image.Image:
    """Side-by-side helmet on/off, tumbling prop, key states vs standard zombie."""
    panels: list[tuple[str, Image.Image]] = []
    panels.append(("Helmet ON", labeled_cell(on_rows["walk_right"][1], "walk  helmet ON", (22, 28, 22))))
    # Helmet-off + tumbling prop composited into one cell-width strip.
    off = Image.fromarray(off_rows["walk_right"][1], "RGBA")
    prop_img = Image.fromarray(helm, "RGBA")
    ph = 36
    pw = max(1, int(round(prop_img.size[0] * ph / max(1, prop_img.size[1]))))
    prop_s = prop_img.resize((pw, ph), Image.Resampling.LANCZOS).rotate(-38, expand=True, resample=Image.Resampling.BICUBIC)
    combo = Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
    combo.alpha_composite(off)
    combo.alpha_composite(prop_s, (CELL_W - prop_s.size[0] - 6, 18))
    panels.append(("Helmet OFF + prop", labeled_cell(np.array(combo), "helmet OFF + tumble", (28, 22, 18))))
    if skinny_cell is not None:
        sc = skinny_cell.convert("RGBA").resize((CELL_W, CELL_H), Image.Resampling.NEAREST)
        panels.append(("Standard zombie", labeled_cell(np.array(sc), "standard walk", (24, 20, 18))))
    for name, label in (
        ("attack_right", "attack"),
        ("leg_stun", "leg_stun"),
        ("fall_down", "fall_down"),
        ("crawl_right", "crawl"),
        ("crawl_attack_right", "crawl_attack"),
        ("death", "death"),
        ("headshot_death", "headshot >=16"),
        ("headshot_death_partial", "headshot <16"),
    ):
        fr = on_rows[name][min(2, len(on_rows[name]) - 1)]
        panels.append((label, labeled_cell(fr, label, (16, 16, 20))))

    cols = 4
    rows = (len(panels) + cols - 1) // cols
    pad = 8
    cell_w, cell_h = panels[0][1].size
    W = cols * (cell_w + pad) + pad
    H = rows * (cell_h + pad) + 48
    out = Image.new("RGBA", (W, H), (12, 10, 12, 255))
    draw = ImageDraw.Draw(out)
    draw.text((pad, 10), "Armored Riot Police Zombie  —  helmet ON / OFF + animation states", fill=(240, 220, 160, 255), font=_font(16))
    for i, (_title, im) in enumerate(panels):
        r, c = divmod(i, cols)
        x = pad + c * (cell_w + pad)
        y = 40 + r * (cell_h + pad)
        out.paste(im, (x, y))
    return out


def write_meta(path: Path, meta: dict) -> None:
    path.write_text(json.dumps(meta, indent=2) + "\n")


def build() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    on_src = extract_figure(src_path("riot_zombie_helmet_on.jpg"))
    off_src = extract_figure(src_path("riot_zombie_helmet_off.jpg"))
    helm_src = extract_figure(src_path("riot_helmet_prop.jpg"))

    factor = TARGET_STANDING / float(max(standing_height(on_src), 1))
    on_n = scale_frame(on_src, factor)
    # Helmet-off is pixel-matched; lock to the same scale as helmet-on.
    off_n = scale_frame(off_src, factor)
    helm_h = max(18, int(round(TARGET_STANDING * 0.24)))
    helm_factor = helm_h / float(max(standing_height(helm_src), 1))
    helm_n = scale_frame(helm_src, helm_factor)

    print(f"standing on={standing_height(on_n)} off={standing_height(off_n)} helm={standing_height(helm_n)}")

    on_rows = build_rows(on_n)
    off_rows = build_rows(off_n)

    on_img, on_meta = pack_sheet(
        on_rows, "riot_police", "res://assets/sprites/zombies/riot_police_sheet.png"
    )
    off_img, off_meta = pack_sheet(
        off_rows, "riot_police_bare", "res://assets/sprites/zombies/riot_police_bare_sheet.png"
    )

    on_path = OUT_DIR / "riot_police_sheet.png"
    off_path = OUT_DIR / "riot_police_bare_sheet.png"
    helm_path = OUT_DIR / "riot_helmet_prop.png"
    on_img.save(on_path, "PNG", optimize=True)
    off_img.save(off_path, "PNG", optimize=True)
    helm_n = _strip_green_fringe(helm_n)
    Image.fromarray(helm_n, "RGBA").save(helm_path, "PNG", optimize=True)
    write_meta(OUT_DIR / "riot_police_sheet.json", on_meta)
    write_meta(OUT_DIR / "riot_police_bare_sheet.json", off_meta)
    print("wrote", on_path, on_img.size)
    print("wrote", off_path, off_img.size)
    print("wrote", helm_path)

    fringe_on = count_green_fringe(np.array(on_img))
    fringe_off = count_green_fringe(np.array(off_img))
    fringe_helm = count_green_fringe(helm_n)
    print(f"green_fringe sheet_on={fringe_on} sheet_off={fringe_off} helm={fringe_helm}")
    if fringe_on or fringe_off or fringe_helm:
        print("WARNING: green fringe remaining", file=sys.stderr)

    skinny_cell = None
    skinny_sheet = OUT_DIR / "skinny_zombie_sheet.png"
    if skinny_sheet.exists():
        sk = Image.open(skinny_sheet).convert("RGBA")
        skinny_cell = sk.crop((CELL_W, 0, CELL_W * 2, CELL_H))  # walk_right f0

    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview_bg = Image.new("RGBA", on_img.size, (16, 14, 16, 255))
    preview_bg.alpha_composite(on_img)
    draw = ImageDraw.Draw(preview_bg)
    font = _font(13)
    for spec in ANIMATIONS:
        if "alias_of" in spec:
            continue
        y = spec["row"] * CELL_H
        draw.text((6, y + 4), spec["name"], fill=(230, 200, 140, 255), font=font)
    preview_bg.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)

    compare = render_compare(on_rows, off_rows, helm_n, skinny_cell)
    COMPARE_PATH.parent.mkdir(parents=True, exist_ok=True)
    compare.convert("RGB").save(COMPARE_PATH, "PNG")
    print("wrote", COMPARE_PATH)
    return 0 if (fringe_on + fringe_off + fringe_helm) == 0 else 1


if __name__ == "__main__":
    sys.exit(build())
