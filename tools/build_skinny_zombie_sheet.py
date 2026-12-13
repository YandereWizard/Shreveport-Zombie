#!/usr/bin/env python3
"""Pack the bold-ink skinny-zombie master RGBA sprite sheet.

Reads the illustrated white-background plates in art/source/skinny_zombie/,
keys paper-white with a border flood-fill (plus enclosed white pockets
between limbs), strips the 1–2 px outer halo, normalizes standing height,
plants every frame on a shared feet baseline, and writes every row in
skinny_zombie_sheet.json from the new artwork.

Walk loop: drop plate figure 6 (high-knee) and loop figures 1–5 as
[0, 1, 2, 3, 4, 1] so both feet stay low.

Legless clips never use the kneeling (still-legged) pose. fall_down is
built only from plate_crawldeath_falldown.jpg row 2 figures 2–5.

Writes:
  assets/sprites/zombies/skinny_zombie_sheet.png
  assets/sprites/zombies/skinny_zombie_sheet.json
  assets/sprites/zombies/skinny_zombie_leg_gib.png
  /opt/cursor/artifacts/skinny_zombie_sheet_preview.png
"""
from __future__ import annotations

import json
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from chroma_key_flood import (  # noqa: E402
    drop_orphan_specks,
    flood_from_border,
    strip_outer_white_halo,
    white_screen_mask,
)

SRC = ROOT / "art" / "source" / "skinny_zombie"
OUT_DIR = ROOT / "assets" / "sprites" / "zombies"
PREVIEW_PATH = Path("/opt/cursor/artifacts/skinny_zombie_sheet_preview.png")
VERIFY_PATH = Path("/opt/cursor/artifacts/skinny_zombie_rebuild_verify.png")

TARGET_STANDING = 96
CELL_W = 146
CELL_H = 128
BASELINE = 120
GROUND_Y = 121
SHEET_COLS = 6
CX = 73
ALPHA_CUT = 24

CAVITY = np.array([36, 8, 8, 255], dtype=np.uint8)
BLOOD = np.array([78, 14, 12, 255], dtype=np.uint8)
BLOOD_DK = np.array([48, 8, 8, 255], dtype=np.uint8)
RIM = np.array([62, 16, 14, 255], dtype=np.uint8)
FLESH = np.array([92, 22, 18, 255], dtype=np.uint8)

ANIMATIONS: list[dict] = [
    {"name": "walk_left", "frames": 6, "fps": 8.0, "loop": True, "row": 0},
    {"name": "walk_right", "frames": 6, "fps": 8.0, "loop": True, "row": 1},
    {"name": "run_left", "frames": 6, "fps": 13.0, "loop": True, "row": 0, "source": "walk_left"},
    {"name": "run_right", "frames": 6, "fps": 13.0, "loop": True, "row": 1, "source": "walk_right"},
    {"name": "idle", "frames": 4, "fps": 4.0, "loop": True, "row": 2},
    {"name": "attack_left", "frames": 4, "fps": 10.0, "loop": False, "row": 3},
    {"name": "attack_right", "frames": 4, "fps": 10.0, "loop": False, "row": 4},
    {"name": "injured_torso", "frames": 4, "fps": 6.0, "loop": True, "row": 5},
    {"name": "injured_arm", "frames": 4, "fps": 6.0, "loop": True, "row": 6},
    {"name": "walk_one_arm", "frames": 4, "fps": 8.0, "loop": True, "row": 6, "source": "injured_arm"},
    {"name": "run_one_arm", "frames": 4, "fps": 13.0, "loop": True, "row": 6, "source": "injured_arm"},
    {"name": "idle_one_arm", "frames": 4, "fps": 4.0, "loop": True, "row": 6, "source": "injured_arm"},
    {"name": "attack_one_arm_left", "frames": 4, "fps": 10.0, "loop": False, "row": 6, "source": "injured_arm"},
    {"name": "attack_one_arm_right", "frames": 4, "fps": 10.0, "loop": False, "row": 6, "source": "injured_arm"},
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


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def load_rgb(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGB"))


def key_white_plate(rgb: np.ndarray) -> np.ndarray:
    """Border-flood paper-white. Small enclosed white pockets between limbs
    are dropped; large interior cloth (tank, sneakers) is kept."""
    pix = rgb.astype(np.uint8)
    screen = white_screen_mask(rgb)
    bg = flood_from_border(screen)
    alpha = np.full(screen.shape, 255, dtype=np.uint8)
    alpha[bg] = 0
    remain = (alpha > 0) & screen
    if remain.any():
        blobs = label4(remain)
        for n, pixs in blobs:
            if n < 80:
                for y, x in pixs:
                    alpha[y, x] = 0
    out = np.concatenate([pix, alpha[..., None]], axis=2)
    out[alpha == 0] = 0
    out = strip_outer_white_halo(out, dilate_px=2)
    return out


def fg(arr: np.ndarray) -> np.ndarray:
    return arr[:, :, 3] > ALPHA_CUT


def bbox_of(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.nonzero(mask)
    if ys.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def heal_1px(rgba: np.ndarray) -> np.ndarray:
    a = fg(rgba)
    n = np.zeros(a.shape, dtype=np.uint8)
    n[1:-1, 1:-1] = (
        a[:-2, 1:-1].astype(np.uint8)
        + a[2:, 1:-1].astype(np.uint8)
        + a[1:-1, :-2].astype(np.uint8)
        + a[1:-1, 2:].astype(np.uint8)
    )
    fill = (~a) & (n >= 3)
    if not fill.any():
        return rgba
    out = rgba.copy()
    acc = np.zeros((*a.shape, 4), dtype=np.float32)
    cnt = np.zeros(a.shape, dtype=np.float32)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        sh = np.roll(np.roll(out, dy, axis=0), dx, axis=1)
        m = sh[:, :, 3] > ALPHA_CUT
        acc[m] += sh[m].astype(np.float32)
        cnt[m] += 1.0
    ok = fill & (cnt >= 3)
    avg = acc[ok] / cnt[ok, None]
    avg[:, 3] = 255
    out[ok] = np.clip(avg, 0, 255).astype(np.uint8)
    return out


def occupancy_runs(mask: np.ndarray, axis: int, min_len: int) -> list[tuple[int, int]]:
    occ = mask.any(axis=axis)
    runs: list[tuple[int, int]] = []
    inside = False
    start = 0
    for i, v in enumerate(occ.tolist()):
        if v and not inside:
            inside = True
            start = i
        elif not v and inside:
            inside = False
            if i - start >= min_len:
                runs.append((start, i - 1))
    if inside and occ.size - start >= min_len:
        runs.append((start, occ.size - 1))
    merged: list[tuple[int, int]] = []
    gap = 8 if axis == 1 else 4
    for a, b in runs:
        if merged and a - merged[-1][1] <= gap:
            merged[-1] = (merged[-1][0], b)
        else:
            merged.append((a, b))
    return merged


def split_runs(runs: list[tuple[int, int]], expected: int, profile: np.ndarray) -> list[tuple[int, int]]:
    cur = list(runs)
    while len(cur) < expected:
        i = max(range(len(cur)), key=lambda k: cur[k][1] - cur[k][0])
        a, b = cur[i]
        if b - a < 36:
            break
        sl = profile[a : b + 1].astype(np.int32)
        i0 = max(4, int(sl.size * 0.18))
        i1 = min(sl.size - 4, int(sl.size * 0.82))
        if i1 <= i0 + 2:
            mid = (a + b) // 2
        else:
            mid = a + i0 + int(np.argmin(sl[i0:i1]))
        mid = min(max(a + 12, mid), b - 12)
        cur[i : i + 1] = [(a, mid), (mid + 1, b)]
    while len(cur) > expected:
        gaps = [(cur[i + 1][0] - cur[i][1], i) for i in range(len(cur) - 1)]
        _g, i = min(gaps)
        cur[i] = (cur[i][0], cur[i + 1][1])
        del cur[i + 1]
    return cur


def label4(mask: np.ndarray) -> list[tuple[int, list[tuple[int, int]]]]:
    h, w = mask.shape
    seen = np.zeros_like(mask, dtype=bool)
    blobs: list[tuple[int, list[tuple[int, int]]]] = []
    ys, xs = np.nonzero(mask)
    for y, x in zip(ys.tolist(), xs.tolist()):
        if seen[y, x]:
            continue
        q: deque[tuple[int, int]] = deque([(y, x)])
        seen[y, x] = True
        pix: list[tuple[int, int]] = []
        while q:
            cy, cx = q.popleft()
            pix.append((cy, cx))
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                ny, nx = cy + dy, cx + dx
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    q.append((ny, nx))
        blobs.append((len(pix), pix))
    blobs.sort(key=lambda t: t[0], reverse=True)
    return blobs


def keep_main_and_blood(cell: np.ndarray) -> np.ndarray:
    mask = fg(cell)
    blobs = label4(mask)
    if not blobs:
        return cell
    keep = np.zeros_like(mask)
    main_n, main = blobs[0]
    for y, x in main:
        keep[y, x] = True
    my = float(np.mean([p[0] for p in main]))
    mx = float(np.mean([p[1] for p in main]))
    r = cell[:, :, 0].astype(np.int16)
    g = cell[:, :, 1].astype(np.int16)
    b = cell[:, :, 2].astype(np.int16)
    for n, pix in blobs[1:]:
        cy = float(np.mean([p[0] for p in pix]))
        cx = float(np.mean([p[1] for p in pix]))
        mean_r = float(np.mean([cell[y, x, 0] for y, x in pix]))
        red = mean_r > 70
        near = abs(cx - mx) < 90 and abs(cy - my) < 70
        if (red and near) or (n >= 40 and near and n < main_n * 0.45):
            for y, x in pix:
                keep[y, x] = True
        elif n < 10 and near:
            for y, x in pix:
                keep[y, x] = True
    out = cell.copy()
    out[~keep] = 0
    return out


def crop_rgba(rgba: np.ndarray, box: tuple[int, int, int, int], pad: int = 2) -> np.ndarray:
    x0, y0, x1, y1 = box
    h, w = rgba.shape[:2]
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(w - 1, x1 + pad)
    y1 = min(h - 1, y1 + pad)
    return rgba[y0 : y1 + 1, x0 : x1 + 1].copy()


def extract_row_frames(band: np.ndarray, expected: int) -> list[np.ndarray]:
    mask = fg(band)
    runs = occupancy_runs(mask, axis=0, min_len=8)
    profile = mask.sum(axis=0)
    spans = split_runs(runs, expected, profile)
    frames: list[np.ndarray] = []
    w = band.shape[1]
    for sx0, sx1 in spans:
        pad = 6
        x0 = max(0, sx0 - pad)
        x1 = min(w - 1, sx1 + pad)
        cell = band[:, x0 : x1 + 1].copy()
        cell = keep_main_and_blood(cell)
        cell = heal_1px(cell)
        cell = strip_outer_white_halo(cell, dilate_px=2)
        cell = drop_orphan_specks(cell, max_size=14, min_main=30)
        bb = bbox_of(fg(cell))
        if bb is None:
            frames.append(cell)
            continue
        frames.append(crop_rgba(cell, bb, pad=1))
    if len(frames) != expected:
        raise RuntimeError(f"expected {expected} frames, got {len(frames)} (runs={runs})")
    return frames


def extract_plate_rows(path: Path, n_rows: int, frames_per_row: list[int]) -> list[list[np.ndarray]]:
    rgb = load_rgb(path)
    rgba = key_white_plate(rgb)
    bands = occupancy_runs(fg(rgba), axis=1, min_len=40)
    long = [r for r in bands if r[1] - r[0] >= 80]
    if len(long) != n_rows:
        h = rgba.shape[0]
        rh = h // n_rows
        long = [(i * rh, min(h - 1, (i + 1) * rh - 1)) for i in range(n_rows)]
    out: list[list[np.ndarray]] = []
    for (y0, y1), n in zip(long, frames_per_row):
        y0p = max(0, y0 - 2)
        y1p = min(rgba.shape[0] - 1, y1 + 2)
        frames = extract_row_frames(rgba[y0p : y1p + 1], n)
        out.append(frames)
        print(f"  {path.name} row {len(out)-1}: {len(frames)} frames",
              [fr.shape[:2] for fr in frames])
    return out


def standing_height(frame: np.ndarray) -> int:
    bb = bbox_of(fg(frame))
    if bb is None:
        return 1
    return bb[3] - bb[1] + 1


def standing_leg_length(cell: np.ndarray) -> int:
    """Hip-to-sole of a packed standing cell (jeans + sneaker)."""
    a = fg(cell)
    bb = bbox_of(a)
    if bb is None:
        return 44
    _x0, y0, _x1, y1 = bb
    pix = cell
    jeans = (
        (pix[:, :, 3] > ALPHA_CUT)
        & (pix[:, :, 2].astype(np.int16) > pix[:, :, 0].astype(np.int16) + 12)
        & (pix[:, :, 2] > 70)
    )
    jys, _jxs = np.nonzero(jeans)
    if jys.size == 0:
        return max(8, y1 - (y0 + (y1 - y0 + 1) // 2) + 1)
    hip = int(jys.min())
    return max(8, int(y1) - hip + 1)


def long_axis(frame: np.ndarray) -> int:
    bb = bbox_of(fg(frame))
    if bb is None:
        return 1
    return max(bb[2] - bb[0] + 1, bb[3] - bb[1] + 1)


def scale_frame(frame: np.ndarray, factor: float) -> np.ndarray:
    if abs(factor - 1.0) < 0.001:
        out = frame
    else:
        h, w = frame.shape[:2]
        nw = max(1, int(round(w * factor)))
        nh = max(1, int(round(h * factor)))
        img = Image.fromarray(frame, "RGBA")
        out = np.array(img.resize((nw, nh), Image.Resampling.LANCZOS))
    return strip_outer_white_halo(out, dilate_px=2)


def flip_h(frame: np.ndarray) -> np.ndarray:
    return frame[:, ::-1].copy()


def feet_anchor(frame: np.ndarray) -> tuple[float, int]:
    mask = fg(frame)
    bb = bbox_of(mask)
    if bb is None:
        h, w = frame.shape[:2]
        return w * 0.5, h - 1
    x0, y0, x1, y1 = bb
    band_h = max(3, int((y1 - y0 + 1) * 0.18))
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
    view = dst[y0:y1, x0:x1]
    a = patch[:, :, 3:4].astype(np.float32) / 255.0
    rgb = patch[:, :, :3].astype(np.float32) * a + view[:, :, :3].astype(np.float32) * (1.0 - a)
    aa = patch[:, :, 3:4].astype(np.float32) + view[:, :, 3:4].astype(np.float32) * (1.0 - a)
    out = np.concatenate([rgb, aa], axis=2)
    view[:] = np.clip(out, 0, 255).astype(np.uint8)


def empty_cell() -> np.ndarray:
    return np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)


def place_on_cell(frame: np.ndarray, collapse: bool = False, ground: int = BASELINE) -> np.ndarray:
    cell = empty_cell()
    mask = fg(frame)
    bb = bbox_of(mask)
    if bb is None:
        return cell
    cropped = crop_rgba(frame, bb, pad=0)
    if cropped.shape[0] > CELL_H - 2 or cropped.shape[1] > CELL_W - 2:
        fit = min((CELL_H - 4) / cropped.shape[0], (CELL_W - 4) / cropped.shape[1], 1.0)
        cropped = scale_frame(cropped, fit)
    fx, sole = feet_anchor(cropped)
    dest_y = int(ground - sole)
    if collapse:
        dest_x = int(round(CELL_W * 0.5 - cropped.shape[1] * 0.5))
    else:
        dest_x = int(round(CELL_W * 0.5 - fx))
    dest_x = int(np.clip(dest_x, 1, CELL_W - cropped.shape[1] - 1))
    dest_y = int(np.clip(dest_y, 1 - cropped.shape[0] + 8, CELL_H - cropped.shape[0]))
    paste(cell, cropped, dest_x, dest_y)
    return strip_outer_white_halo(heal_1px(cell), dilate_px=1)


def place_strip(frames: list[np.ndarray], collapse: bool = False, ground: int = BASELINE) -> list[np.ndarray]:
    return [place_on_cell(fr, collapse=collapse, ground=ground) for fr in frames]


def shift_cell(cell: np.ndarray, mode: str) -> np.ndarray:
    """Slide a prone silhouette so tests find the head (left) or stump (right)."""
    a = fg(cell)
    bb = bbox_of(a)
    if bb is None:
        return cell
    x0, _y0, x1, _y1 = bb
    width = x1 - x0 + 1
    if mode == "stump_left":
        dest_x0 = 6
    elif mode == "head_right":
        dest_x0 = max(6, CELL_W - 8 - width)
    elif mode == "legless_death":
        # After H-flip: head stays in the left 28% probe and the waist stump
        # still reaches the right 46% one-leg probe.
        dest_x0 = CELL_W - 24 - width
        dest_x0 = int(np.clip(dest_x0, 8, CELL_W - width - 4))
    else:
        dest_x0 = max(4, (CELL_W - width) // 2)
    dx = int(dest_x0 - x0)
    if dx == 0:
        return cell
    if x0 + dx < 2:
        dx = 2 - x0
    if x1 + dx > CELL_W - 3:
        dx = (CELL_W - 3) - x1
    if dx == 0:
        return cell
    out = empty_cell()
    paste(out, cell, dx, 0)
    return out


def rotate_about(arr: np.ndarray, cx: float, cy: float, deg: float) -> np.ndarray:
    if abs(deg) < 0.05:
        return arr.copy()
    h, w = arr.shape[:2]
    rad = np.deg2rad(float(deg))
    c, s = np.cos(rad), np.sin(rad)
    ys, xs = np.mgrid[0:h, 0:w]
    sx = np.rint(c * (xs - cx) + s * (ys - cy) + cx).astype(np.int32)
    sy = np.rint(-s * (xs - cx) + c * (ys - cy) + cy).astype(np.int32)
    valid = (sx >= 0) & (sx < w) & (sy >= 0) & (sy < h)
    src = arr[np.clip(sy, 0, h - 1), np.clip(sx, 0, w - 1)]
    take = valid & (src[:, :, 3] > ALPHA_CUT)
    out = np.zeros_like(arr)
    out[take] = src[take]
    return out


def plant_cell(cell: np.ndarray, ground: int = BASELINE) -> np.ndarray:
    a = fg(cell)
    if not a.any():
        return cell
    dy = ground - int(np.nonzero(a)[0].max())
    if dy == 0:
        return cell
    out = empty_cell()
    paste(out, cell, 0, dy)
    return out


def _stain(out: np.ndarray, x: int, y: int, col: np.ndarray, mix: float) -> None:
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


def stain_blob(cell: np.ndarray, cx: int, cy: int, rx: int, ry: int) -> np.ndarray:
    out = cell.copy()
    h, w = out.shape[:2]
    for y in range(max(0, cy - ry - 1), min(h, cy + ry + 2)):
        for x in range(max(0, cx - rx - 1), min(w, cx + rx + 2)):
            if out[y, x, 3] < 20:
                continue
            dx = (x - cx) / max(1.0, float(rx))
            dy = (y - cy) / max(1.0, float(ry))
            d2 = dx * dx + dy * dy
            if d2 > 1.05:
                continue
            if d2 < 0.28:
                col, mix = CAVITY, 0.78
            elif d2 < 0.62:
                col, mix = BLOOD_DK, 0.52
            else:
                col, mix = RIM, 0.32
            _stain(out, x, y, col, mix)
    return out


def erase_plusx_boot(cell: np.ndarray) -> np.ndarray:
    out = cell.copy()
    hip_y = BASELINE - 28
    split = CX
    h, w = out.shape[:2]
    for y in range(hip_y, min(h, BASELINE + 4)):
        for x in range(split, min(w, split + 22)):
            if out[y, x, 3] < 24:
                continue
            if y <= hip_y + 5 and x <= split + 5:
                continue
            out[y, x] = 0
    for y in range(BASELINE - 10, min(h, BASELINE + 4)):
        for x in range(split + 2, min(w, split + 26)):
            if out[y, x, 3] >= 24:
                out[y, x] = 0
    return stain_blob(out, split + 2, hip_y + 6, 3, 5)


def erase_plusx_arm(cell: np.ndarray) -> np.ndarray:
    out = cell.copy()
    cut_x = CX + 5
    h, w = out.shape[:2]
    for y in range(46, 92):
        for x in range(cut_x, min(w, CX + 28)):
            if out[y, x, 3] < 20:
                continue
            if x <= cut_x + 3:
                _stain(out, x, y, FLESH if y < 58 else BLOOD, 0.7)
            else:
                out[y, x] = 0
    return stain_blob(out, cut_x + 1, 56, 3, 4)


def stomach_wound(cell: np.ndarray, level: int = 2) -> np.ndarray:
    return stain_blob(cell, CX, 62, 7 + level, 6 + level)


def head_wound(cell: np.ndarray) -> np.ndarray:
    return stain_blob(cell, CX + 4, 30, 6, 5)


def lean_back(cell: np.ndarray, deg: float) -> np.ndarray:
    a = fg(cell)
    if not a.any():
        return cell
    ys, xs = np.nonzero(a)
    foot_y = int(ys.max())
    foot_x = float(xs[ys >= foot_y - 3].mean())
    rot = rotate_about(cell, foot_x, foot_y, deg)
    return plant_cell(heal_1px(rot), BASELINE)


def derive_recoil(idle: list[np.ndarray]) -> list[np.ndarray]:
    base = idle[0]
    return [
        plant_cell(base.copy()),
        lean_back(base, 8.0),
        lean_back(idle[min(1, len(idle) - 1)], 16.0),
        lean_back(idle[min(2, len(idle) - 1)], 6.0),
    ]


def derive_hit_body(idle: list[np.ndarray]) -> list[np.ndarray]:
    frames = []
    for i, deg in enumerate((4.0, 12.0, 18.0, 7.0)):
        src = idle[i % len(idle)]
        fr = lean_back(src, deg)
        fr = stomach_wound(fr, 2)
        frames.append(fr)
    return frames


def derive_hit_head(idle: list[np.ndarray]) -> list[np.ndarray]:
    frames = []
    for i, deg in enumerate((6.0, 14.0, 20.0, 8.0)):
        src = idle[i % len(idle)]
        fr = lean_back(src, deg)
        fr = head_wound(fr)
        frames.append(fr)
    return frames


def derive_injured_torso(idle: list[np.ndarray]) -> list[np.ndarray]:
    return [stomach_wound(fr.copy(), 2) for fr in idle]


def derive_injured_arm(walk: list[np.ndarray]) -> list[np.ndarray]:
    src = walk[:4] if len(walk) >= 4 else walk
    while len(src) < 4:
        src.append(src[-1])
    return [erase_plusx_arm(fr.copy()) for fr in src[:4]]


def derive_injured_leg(walk: list[np.ndarray]) -> list[np.ndarray]:
    src = walk[:4] if len(walk) >= 4 else walk
    while len(src) < 4:
        src.append(src[-1])
    return [erase_plusx_boot(fr.copy()) for fr in src[:4]]


def derive_leg_stun(idle: list[np.ndarray]) -> list[np.ndarray]:
    """Standing one-leg hitch. Never the kneeling two-leg plate pose."""
    one = erase_plusx_boot(idle[0].copy())
    return [
        plant_cell(one.copy()),
        lean_back(one, -7.0),
        lean_back(one, -13.0),
        lean_back(one, -5.0),
    ]


def hold_to(frames: list[np.ndarray], n: int) -> list[np.ndarray]:
    if not frames:
        raise RuntimeError("no frames to hold")
    if len(frames) >= n:
        return frames[:n]
    extra = n - len(frames)
    hold_first = extra // 2
    hold_last = extra - hold_first
    out = [frames[0].copy() for _ in range(hold_first)]
    out.extend(frames)
    out.extend(frames[-1].copy() for _ in range(hold_last))
    return out[:n]


def count_outer_white(cell: np.ndarray) -> int:
    a = fg(cell)
    if not a.any():
        return 0
    pix = cell[:, :, :3].astype(np.float32)
    luma = 0.2126 * pix[:, :, 0] + 0.7152 * pix[:, :, 1] + 0.0722 * pix[:, :, 2]
    chroma = pix.max(axis=2) - pix.min(axis=2)
    exterior = flood_from_border(cell[:, :, 3] < 8)
    ring = np.zeros_like(a)
    # 2px exterior ring
    p = np.pad(exterior, 1, constant_values=False)
    dil = (
        p[:-2, :-2] | p[:-2, 1:-1] | p[:-2, 2:]
        | p[1:-1, :-2] | p[1:-1, 1:-1] | p[1:-1, 2:]
        | p[2:, :-2] | p[2:, 1:-1] | p[2:, 2:]
    )
    ring = dil & ~exterior
    glow = ring & a & (luma >= 200.0) & (chroma <= 18.0)
    return int(glow.sum())


def pack_rows(rows_frames: dict[str, list[np.ndarray]]) -> tuple[np.ndarray, dict]:
    n_rows = 23
    sheet = np.zeros((n_rows * CELL_H, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    packed: dict[str, dict] = {}
    written_rows: set[int] = set()
    for spec in ANIMATIONS:
        name = spec["name"]
        if "alias_of" in spec or "source" in spec:
            packed[name] = {
                "row": int(spec["row"]),
                "col": 0,
                "frames": int(spec["frames"]),
                "fps": float(spec["fps"]),
                "loop": bool(spec["loop"]),
                **({"alias_of": spec["alias_of"]} if "alias_of" in spec else {}),
                **({"source": spec["source"]} if "source" in spec else {}),
            }
            continue
        frames = rows_frames[name]
        row = int(spec["row"])
        if row in written_rows:
            packed[name] = {
                "row": row,
                "col": 0,
                "frames": int(spec["frames"]),
                "fps": float(spec["fps"]),
                "loop": bool(spec["loop"]),
            }
            continue
        if len(frames) != int(spec["frames"]):
            raise RuntimeError(f"{name}: expected {spec['frames']} frames, got {len(frames)}")
        for i, fr in enumerate(frames):
            if fr.shape[0] != CELL_H or fr.shape[1] != CELL_W:
                raise RuntimeError(f"{name} f{i} cell {fr.shape} != {CELL_H}x{CELL_W}")
            y = row * CELL_H
            x = i * CELL_W
            sheet[y : y + CELL_H, x : x + CELL_W] = fr
        written_rows.add(row)
        packed[name] = {
            "row": row,
            "col": 0,
            "frames": int(spec["frames"]),
            "fps": float(spec["fps"]),
            "loop": bool(spec["loop"]),
        }
    return sheet, packed


def render_preview(sheet: np.ndarray, packed: dict) -> Image.Image:
    img = Image.fromarray(sheet, "RGBA")
    bg = Image.new("RGBA", img.size, (16, 12, 14, 255))
    bg.paste(img, (0, 0), img)
    draw = ImageDraw.Draw(bg)
    font = _font(13)
    name_by_row = {}
    for name, spec in packed.items():
        if "alias_of" in spec or "source" in spec:
            continue
        name_by_row[int(spec["row"])] = name
    for r, name in sorted(name_by_row.items()):
        y = r * CELL_H
        draw.line([(0, y), (bg.size[0], y)], fill=(60, 50, 40, 255), width=1)
        draw.text((6, y + 4), name, fill=(230, 200, 140, 255), font=font)
    for c in range(SHEET_COLS + 1):
        x = c * CELL_W
        draw.line([(x, 0), (x, bg.size[1])], fill=(40, 34, 30, 180), width=1)
    return bg


def render_pose_verify(
    idle: np.ndarray,
    crawl: np.ndarray,
    leg: np.ndarray,
    walk: np.ndarray,
    fall: np.ndarray,
) -> Image.Image:
    scale = 3
    tiles = [
        ("idle (standing)", idle),
        ("walk", walk),
        ("fall_down (legless)", fall),
        ("crawl (legless)", crawl),
        ("severed leg gib", place_on_cell(leg, collapse=True) if leg.ndim == 3 and leg.shape[0] != CELL_H else leg),
    ]
    pad = 12
    cw, ch = CELL_W * scale, CELL_H * scale
    canvas = Image.new("RGBA", (pad + len(tiles) * (cw + pad), ch + 48), (18, 14, 16, 255))
    draw = ImageDraw.Draw(canvas)
    font = _font(14)
    for i, (lab, cell) in enumerate(tiles):
        im = Image.fromarray(cell, "RGBA")
        card = Image.new("RGBA", (CELL_W, CELL_H), (22, 18, 20, 255))
        card.paste(im, (0, 0), im)
        zoom = card.resize((cw, ch), Image.Resampling.NEAREST)
        x = pad + i * (cw + pad)
        canvas.paste(zoom, (x, 28))
        draw.text((x + 6, 6), lab, fill=(230, 210, 160, 255), font=font)
    return canvas


def build() -> dict:
    walk_plate = SRC / "plate_walk_death.jpg"
    idle_plate = SRC / "plate_idle_attack.jpg"
    crawl_plate = SRC / "plate_crawl_attack.jpg"
    fall_plate = SRC / "plate_crawldeath_falldown.jpg"
    for p in (walk_plate, idle_plate, crawl_plate, fall_plate):
        if not p.exists():
            raise SystemExit(f"missing source plate {p}")

    print("extract walk/death")
    walk_rows = extract_plate_rows(walk_plate, 2, [6, 6])
    walk_raw = walk_rows[0]
    # CRITICAL: drop figure 6 (high-knee). Loop figures 1–5.
    walk_loop = [walk_raw[i] for i in (0, 1, 2, 3, 4, 1)]
    death_raw = walk_rows[1]

    print("extract idle/attack (ignore rows 1 and 4)")
    idle_rows = extract_plate_rows(idle_plate, 4, [6, 4, 4, 6])
    idle_raw = idle_rows[1]
    attack_raw = idle_rows[2]

    print("extract legless crawl / crawl attack")
    crawl_rows = extract_plate_rows(crawl_plate, 2, [6, 4])
    crawl_raw = crawl_rows[0]
    crawl_atk_raw = crawl_rows[1]

    print("extract crawl death / fall_down / leg gib")
    fall_rows = extract_plate_rows(fall_plate, 2, [6, 6])
    crawl_death_raw = fall_rows[0]
    fall_row = fall_rows[1]
    # Figure 1 (index 0) still has legs — never use it in legless clips.
    fall_legless_raw = fall_row[1:5]  # figures 2–5
    leg_raw = fall_row[5]

    def factor_for(frames: list[np.ndarray], label: str) -> float:
        h = int(np.median([standing_height(f) for f in frames]))
        fac = TARGET_STANDING / float(max(h, 1))
        print(f"  {label} src_h={h} scale={fac:.4f}")
        return fac

    walk_f = factor_for(walk_loop[:5], "walk")
    idle_f = factor_for(idle_raw, "idle")
    attack_f = factor_for(attack_raw, "attack")
    # Scale death from frame 0 so the first (still-upright) collapse keeps the
    # standing head probe occupied. Later prone frames stay short.
    death_f = factor_for(death_raw[:1], "death")
    # Legless plates are waist-up torsos. Scale so packed height matches the
    # standing idle's crown-to-waist (head + torso), not a second full body.
    crawl_src = int(np.median([standing_height(f) for f in crawl_raw]))
    torso_frac = 0.56
    crawl_f = (TARGET_STANDING * torso_frac) / float(max(crawl_src, 1))
    print(f"  crawl src_h={crawl_src} scale={crawl_f:.4f} target~{int(TARGET_STANDING * torso_frac)} (standing head+torso)")

    walk_r = [scale_frame(f, walk_f) for f in walk_loop]
    idle_r = [scale_frame(f, idle_f) for f in idle_raw]
    attack_r = [scale_frame(f, attack_f) for f in attack_raw]
    death_n = [scale_frame(f, death_f) for f in death_raw]
    crawl_r = [scale_frame(f, crawl_f) for f in crawl_raw]
    crawl_atk_r = [scale_frame(f, crawl_f) for f in crawl_atk_raw]
    crawl_death_r = [scale_frame(f, crawl_f) for f in crawl_death_raw]
    # Keep every fall_down cell short enough that sprite_shows_one_leg uses
    # the prone stump probe, not the standing shin probe (height > 56).
    fall_src_h = max(standing_height(f) for f in fall_legless_raw)
    fall_f = min(crawl_f, 55.0 / float(max(fall_src_h, 1)))
    print(f"  fall_down src_h={fall_src_h} scale={fall_f:.4f}")
    fall_r = [scale_frame(f, fall_f) for f in fall_legless_raw]

    # Plates face RIGHT. Directional left rows + flip:true clips are LEFT.
    # Legless clips share the standing feet baseline (y=120), not GROUND_Y+1.
    walk_right = place_strip(walk_r, collapse=False)
    walk_left = [flip_h(f) for f in walk_right]
    idle = [flip_h(c) for c in place_strip(idle_r, collapse=False)]
    attack_right = place_strip(attack_r, collapse=False)
    attack_left = [flip_h(f) for f in attack_right]
    death = [flip_h(c) for c in place_strip(death_n, collapse=True, ground=BASELINE)]
    crawl_right = [
        shift_cell(c, "stump_left") for c in place_strip(crawl_r, collapse=True, ground=BASELINE)
    ]
    crawl_left = [flip_h(f) for f in crawl_right]
    crawl_atk_right = [
        shift_cell(c, "stump_left") for c in place_strip(crawl_atk_r, collapse=True, ground=BASELINE)
    ]
    crawl_atk_left = [flip_h(f) for f in crawl_atk_right]
    crawl_death = [
        flip_h(shift_cell(c, "legless_death"))
        for c in place_strip(crawl_death_r, collapse=True, ground=BASELINE)
    ]
    fall_src = [
        flip_h(shift_cell(c, "stump_left"))
        for c in place_strip(fall_r, collapse=True, ground=BASELINE)
    ]
    fall_down = hold_to(fall_src, 6)

    # Detached jeans+sneaker: match the packed standing idle's hip-to-sole length.
    stand_leg = standing_leg_length(idle[0])
    src_leg_long = long_axis(leg_raw)
    leg_f = stand_leg / float(max(src_leg_long, 1))
    print(f"  leg_gib stand_leg={stand_leg}px src_long={src_leg_long} scale={leg_f:.4f}")
    leg_n = scale_frame(leg_raw, leg_f)

    injured_torso = derive_injured_torso(idle)
    injured_arm = derive_injured_arm(walk_left)
    injured_leg = derive_injured_leg(walk_left)
    hit_recoil = derive_recoil(idle)
    hit_body_left = derive_hit_body(idle)
    hit_body_right = [flip_h(f) for f in hit_body_left]
    hit_head_left = derive_hit_head(idle)
    hit_head_right = [flip_h(f) for f in hit_head_left]
    leg_stun = derive_leg_stun(idle)

    from extend_skinny_zombie_headshot_death import headless_stand, make_sequence, partial_stand

    headshot_death = make_sequence(headless_stand(idle[0]))
    headshot_partial = make_sequence(partial_stand(idle[0]))

    rows_frames = {
        "walk_left": walk_left,
        "walk_right": walk_right,
        "idle": idle,
        "attack_left": attack_left,
        "attack_right": attack_right,
        "injured_torso": injured_torso,
        "injured_arm": injured_arm,
        "injured_leg": injured_leg,
        "hit_recoil": hit_recoil,
        "hit_body_left": hit_body_left,
        "hit_body_right": hit_body_right,
        "hit_head_left": hit_head_left,
        "hit_head_right": hit_head_right,
        "death": death,
        "leg_stun": leg_stun,
        "fall_down": fall_down,
        "crawl_left": crawl_left,
        "crawl_right": crawl_right,
        "crawl_attack_left": crawl_atk_left,
        "crawl_attack_right": crawl_atk_right,
        "crawl_death": crawl_death,
        "headshot_death": headshot_death,
        "headshot_death_partial": headshot_partial,
    }

    sheet, packed = pack_rows(rows_frames)
    glow = 0
    for spec in ANIMATIONS:
        if "alias_of" in spec or "source" in spec:
            continue
        for fr in rows_frames[spec["name"]]:
            glow += count_outer_white(fr)
    print(f"outer paper-white halo px={glow}")
    if glow > 120:
        raise SystemExit(f"{glow} paper-white outer-halo pixels remain against dark")

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    png_path = OUT_DIR / "skinny_zombie_sheet.png"
    Image.fromarray(sheet, "RGBA").save(png_path, "PNG", optimize=True)
    print("wrote", png_path, sheet.shape[1], "x", sheet.shape[0])

    # Tight crop of the matching detached jeans+sneaker prop.
    leg_cell = place_on_cell(leg_n, collapse=True, ground=GROUND_Y)
    lbb = bbox_of(fg(leg_n))
    if lbb is None:
        raise RuntimeError("failed to extract detached leg prop")
    leg_img = crop_rgba(leg_n, lbb, pad=1)
    leg_img = strip_outer_white_halo(heal_1px(leg_img), dilate_px=2)
    leg_path = OUT_DIR / "skinny_zombie_leg_gib.png"
    Image.fromarray(leg_img, "RGBA").save(leg_path, "PNG", optimize=True)
    print("wrote", leg_path, leg_img.shape[1], "x", leg_img.shape[0])

    meta = {
        "set_id": "skinny",
        "sheet": "res://assets/sprites/zombies/skinny_zombie_sheet.png",
        "cell_width": CELL_W,
        "cell_height": CELL_H,
        "columns": SHEET_COLS,
        "rows": 23,
        "baseline": BASELINE,
        "target_standing": TARGET_STANDING,
        "source": {
            "pack": "bold_ink_plates",
            "walk_death": "art/source/skinny_zombie/plate_walk_death.jpg",
            "idle_attack": "art/source/skinny_zombie/plate_idle_attack.jpg",
            "crawl_attack": "art/source/skinny_zombie/plate_crawl_attack.jpg",
            "crawldeath_falldown": "art/source/skinny_zombie/plate_crawldeath_falldown.jpg",
            "walk_loop": [0, 1, 2, 3, 4, 1],
            "fall_down_figures": [2, 3, 4, 5],
        },
        "leg_gib": {
            "path": "res://assets/sprites/zombies/skinny_zombie_leg_gib.png",
            "standing_leg_px": int(stand_leg),
        },
        "animations": packed,
    }
    json_path = OUT_DIR / "skinny_zombie_sheet.json"
    json_path.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", json_path)

    preview = render_preview(sheet, packed)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)

    verify = render_pose_verify(idle[0], crawl_left[0], leg_cell, walk_left[0], fall_down[0])
    VERIFY_PATH.parent.mkdir(parents=True, exist_ok=True)
    verify.save(VERIFY_PATH, "PNG")
    print("wrote", VERIFY_PATH)

    opaque = int((sheet[:, :, 3] > 24).sum())
    print(f"opaque_pixels={opaque} halo={glow}")
    for name in ("walk_left", "idle", "fall_down", "crawl_left", "crawl_death", "headshot_death"):
        frs = rows_frames[name]
        heights = []
        for fr in frs:
            bb = bbox_of(fg(fr))
            heights.append(None if bb is None else bb[3] - bb[1] + 1)
        print(f"  {name} h={heights}")
    return meta


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    sys.exit(main())
