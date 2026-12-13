#!/usr/bin/env python3
"""Append one-legged crawl rows to the skinny sheet.

Existing rows 0–13 (standing clips) are copied byte-for-byte. Rows 14–20
are authored from the same LEFT-facing idle / attack pixels as the rest of
the sheet. Crawl / fall / death poses are a jointed puppet (head, torso+arms,
trailing leg) rotated around the hip/neck — never a whole-body spine warp,
which stretched 1px ink outlines into black streaks. Rows 21–22 (headshot
deaths) are preserved if already present.

  14  leg_stun            standing stagger as ONE leg buckles
  15  fall_down           buckle → pitch forward → catch on hands → crawl
  16  crawl_left          reach / plant palms on y=121 / pull elbows back
  17  crawl_right         mirrored crawl
  18  crawl_attack_left   chest rears up; arms swipe forward from the crawl
  19  crawl_attack_right
  20  crawl_death         head and chest drop limp onto y=121 (head stays)

Wounds stain existing pixels with the same dark crimson as the
headshot-death neck (rows 21–22). No cartoon striped stump disks.
"""
from __future__ import annotations

import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHEET_PATH = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
JSON_PATH = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
PREVIEW_PATH = Path("/opt/cursor/artifacts/crawl_redraw_preview.png")
SHEET_PREVIEW_PATH = Path("/opt/cursor/artifacts/skinny_zombie_crawl_sheet_preview.png")

CELL_W = 146
CELL_H = 128
BASELINE = 120
GROUND_Y = 121
ORIG_ROWS = 14
NEW_ROWS = 7
SHEET_COLS = 6
CX = 73

# Attack-left hip / neck / shoulder in source pixels (row 3).
HIP = (70.0, 80.0)
NECK = (64.0, 48.0)
SHOULDER = (58.0, 52.0)
IDLE_HIP = (70.0, 80.0)

NEW_ANIMS = [
    {"name": "leg_stun", "frames": 4, "fps": 12.0, "loop": False, "row": 14},
    {"name": "fall_down", "frames": 6, "fps": 10.0, "loop": False, "row": 15},
    {"name": "crawl_left", "frames": 6, "fps": 6.0, "loop": True, "row": 16},
    {"name": "crawl_right", "frames": 6, "fps": 6.0, "loop": True, "row": 17},
    {"name": "crawl_attack_left", "frames": 4, "fps": 8.0, "loop": False, "row": 18},
    {"name": "crawl_attack_right", "frames": 4, "fps": 8.0, "loop": False, "row": 19},
    {"name": "crawl_death", "frames": 6, "fps": 8.0, "loop": False, "row": 20},
]

# Dark crimson sampled toward the headshot-death neck wound (rows 21–22).
CAVITY = np.array([36, 8, 8, 255], dtype=np.uint8)
FLESH = np.array([92, 22, 18, 255], dtype=np.uint8)
BLOOD = np.array([78, 14, 12, 255], dtype=np.uint8)
BLOOD_DK = np.array([48, 8, 8, 255], dtype=np.uint8)
RIM = np.array([62, 16, 14, 255], dtype=np.uint8)

MID_GRAY = (140, 140, 140, 255)


def fg(arr: np.ndarray) -> np.ndarray:
    return arr[:, :, 3] > 24


def bbox(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.nonzero(mask)
    if ys.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def cell_at(sheet: np.ndarray, row: int, col: int) -> np.ndarray:
    y = row * CELL_H
    x = col * CELL_W
    return sheet[y : y + CELL_H, x : x + CELL_W].copy()


def empty_cell() -> np.ndarray:
    return np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)


def flip_h(arr: np.ndarray) -> np.ndarray:
    return arr[:, ::-1].copy()


def paste_over(dst: np.ndarray, src: np.ndarray, x: int = 0, y: int = 0) -> None:
    """Unpremultiplied src-over. Never blend fringe RGB against empty black."""
    dh, dw = dst.shape[:2]
    sh, sw = src.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(dw, x + sw), min(dh, y + sh)
    if x1 <= x0 or y1 <= y0:
        return
    patch = src[y0 - y : y0 - y + (y1 - y0), x0 - x : x0 - x + (x1 - x0)].astype(np.float32)
    view = dst[y0:y1, x0:x1].astype(np.float32)
    sa = patch[:, :, 3:4] / 255.0
    da = view[:, :, 3:4] / 255.0
    out_a = sa + da * (1.0 - sa)
    rgb = np.where(
        out_a > 1e-6,
        (patch[:, :, :3] * sa + view[:, :, :3] * da * (1.0 - sa)) / np.maximum(out_a, 1e-6),
        0.0,
    )
    outp = np.concatenate([rgb, np.clip(out_a * 255.0, 0, 255)], axis=2)
    dst[y0:y1, x0:x1] = np.clip(outp, 0, 255).astype(np.uint8)


def components(mask: np.ndarray, min_size: int = 8) -> list[int]:
    h, w = mask.shape
    seen = np.zeros_like(mask, dtype=bool)
    sizes: list[int] = []
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or seen[y, x]:
                continue
            stack = [(y, x)]
            seen[y, x] = True
            n = 0
            while stack:
                cy, cx = stack.pop()
                n += 1
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
            if n >= min_size:
                sizes.append(n)
    return sizes


def largest_blob(mask: np.ndarray) -> np.ndarray:
    h, w = mask.shape
    seen = np.zeros_like(mask, dtype=bool)
    best: list[tuple[int, int]] | None = None
    best_n = 0
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or seen[y, x]:
                continue
            stack = [(y, x)]
            seen[y, x] = True
            pix: list[tuple[int, int]] = []
            while stack:
                cy, cx = stack.pop()
                pix.append((cy, cx))
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
            if len(pix) > best_n:
                best_n = len(pix)
                best = pix
    keep = np.zeros_like(mask)
    if best:
        for y, x in best:
            keep[y, x] = True
    return keep


def heal_opaque(cell: np.ndarray, passes: int = 2) -> np.ndarray:
    """Fill 1px holes from opaque neighbours only — never invent near-black."""
    out = cell.copy()
    h, w = out.shape[:2]
    for _ in range(passes):
        a = out[:, :, 3] > 24
        n = np.zeros((h, w), dtype=np.uint8)
        n[1:-1, 1:-1] = (
            a[:-2, 1:-1].astype(np.uint8)
            + a[2:, 1:-1].astype(np.uint8)
            + a[1:-1, :-2].astype(np.uint8)
            + a[1:-1, 2:].astype(np.uint8)
        )
        fill = (~a) & (n >= 3)
        if not fill.any():
            break
        acc = np.zeros((h, w, 4), dtype=np.float32)
        cnt = np.zeros((h, w), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            shifted = np.roll(np.roll(out, dy, axis=0), dx, axis=1)
            m = shifted[:, :, 3] > 24
            acc[m] += shifted[m].astype(np.float32)
            cnt[m] += 1.0
        ok = fill & (cnt >= 3)
        if not ok.any():
            break
        avg = acc[ok] / cnt[ok, None]
        avg[:, 3] = 255
        out[ok] = np.clip(avg, 0, 255).astype(np.uint8)
    return out


def plant(cell: np.ndarray, ground_y: int = BASELINE) -> np.ndarray:
    a = fg(cell)
    if not a.any():
        return cell
    dy = ground_y - int(np.nonzero(a)[0].max())
    if dy == 0:
        return cell
    out = empty_cell()
    paste_over(out, cell, 0, dy)
    return out


def shift_into_cell(cell: np.ndarray, pad: int = 4) -> np.ndarray:
    a = fg(cell)
    bb = bbox(a)
    if bb is None:
        return cell
    x0, _y0, x1, _y1 = bb
    dx = 0
    if x0 < pad:
        dx = pad - x0
    if x1 + dx > CELL_W - 1 - pad:
        dx = min(dx, (CELL_W - 1 - pad) - x1)
    if dx == 0:
        return cell
    out = empty_cell()
    paste_over(out, cell, dx, 0)
    return out


def keep_main_silhouette(cell: np.ndarray, near: int = 14) -> np.ndarray:
    """Drop far-away specks; keep the largest blob and nearby blood."""
    mask = fg(cell)
    h, w = mask.shape
    seen = np.zeros_like(mask, dtype=bool)
    blobs: list[tuple[int, list[tuple[int, int]]]] = []
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or seen[y, x]:
                continue
            stack = [(y, x)]
            seen[y, x] = True
            pix: list[tuple[int, int]] = []
            while stack:
                cy, cx = stack.pop()
                pix.append((cy, cx))
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
            blobs.append((len(pix), pix))
    if not blobs:
        return cell
    blobs.sort(key=lambda t: t[0], reverse=True)
    keep = np.zeros_like(mask)
    main = blobs[0][1]
    for y, x in main:
        keep[y, x] = True
    my = float(np.mean([p[0] for p in main]))
    mx = float(np.mean([p[1] for p in main]))
    for n, pix in blobs[1:]:
        cy = float(np.mean([p[0] for p in pix]))
        cx = float(np.mean([p[1] for p in pix]))
        if n >= 40 and abs(cy - my) <= near + 8 and abs(cx - mx) <= 40:
            for y, x in pix:
                keep[y, x] = True
        elif n < 8 and abs(cy - my) <= near and abs(cx - mx) <= 28:
            for y, x in pix:
                keep[y, x] = True
    out = cell.copy()
    out[~keep, 3] = 0
    return out


def rotate_about(arr: np.ndarray, cx: float, cy: float, deg: float) -> np.ndarray:
    """Nearest-neighbour rotate. Copies only opaque source pixels — no empty black."""
    if abs(deg) < 0.05:
        return arr.copy()
    rad = np.deg2rad(float(deg))
    c, s = np.cos(rad), np.sin(rad)
    ys, xs = np.mgrid[0:CELL_H, 0:CELL_W]
    sx = np.rint(c * (xs - cx) + s * (ys - cy) + cx).astype(np.int32)
    sy = np.rint(-s * (xs - cx) + c * (ys - cy) + cy).astype(np.int32)
    valid = (sx >= 0) & (sx < CELL_W) & (sy >= 0) & (sy < CELL_H)
    src_pix = arr[np.clip(sy, 0, CELL_H - 1), np.clip(sx, 0, CELL_W - 1)]
    take = valid & (src_pix[:, :, 3] > 24)
    out = empty_cell()
    out[take] = src_pix[take]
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


def stain_stump(cell: np.ndarray, cx: int, cy: int, rx: int = 3, ry: int = 4) -> np.ndarray:
    """Dark-crimson wound on EXISTING pixels only — never a floating disk."""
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
                col, mix = CAVITY, 0.72
            elif d2 < 0.62:
                col, mix = BLOOD_DK, 0.48
            else:
                col, mix = RIM, 0.28
            _stain(out, x, y, col, mix)
    for i in range(3):
        _stain(out, cx + (0 if i % 2 == 0 else -1), cy + 1 + i, BLOOD if i < 2 else BLOOD_DK, 0.28 if i < 2 else 0.16)
    return out


def _bottom_clusters(cell: np.ndarray, y0: int, y1: int) -> list[tuple[int, int, int]]:
    m = fg(cell)[y0 : y1 + 1]
    if not m.any():
        return []
    occ = m.any(axis=0)
    runs: list[tuple[int, int, int]] = []
    start = None
    for x, v in enumerate(occ.tolist()):
        if v and start is None:
            start = x
        elif not v and start is not None:
            runs.append((start, x - 1, int(m[:, start:x].sum())))
            start = None
    if start is not None:
        runs.append((start, occ.size - 1, int(m[:, start:].sum())))
    return [r for r in runs if r[1] - r[0] >= 2 and r[2] >= 6]


def _stump_on_remaining(out: np.ndarray, ex: int, ey: int) -> tuple[int, int]:
    h, w = out.shape[:2]
    for rad in range(0, 7):
        for y in range(max(0, ey - rad), min(h, ey + rad + 1)):
            for x in range(max(0, ex - rad), min(w, ex + rad + 1)):
                if out[y, x, 3] > 24:
                    return (x, y)
    return (ex, ey)


def erase_plusx_boot(cell: np.ndarray) -> tuple[np.ndarray, tuple[int, int]]:
    """Idle/standing convention (matches ZombieWounds): keep the -X boot."""
    out = cell.copy()
    hip_y = BASELINE - 28
    split = CX
    h, w = out.shape[:2]
    for y in range(hip_y, min(h, BASELINE + 4)):
        for x in range(split, min(w, split + 20)):
            if out[y, x, 3] < 24:
                continue
            if y <= hip_y + 5 and x <= split + 5:
                continue
            out[y, x, 3] = 0
    for y in range(BASELINE - 10, min(h, BASELINE + 4)):
        for x in range(split + 2, min(w, split + 26)):
            if out[y, x, 3] >= 24:
                out[y, x, 3] = 0
    stump = _stump_on_remaining(out, split + 2, hip_y + 6)
    return out, stump


def erase_one_standing_leg(cell: np.ndarray, keep: str, hip_y: int = 84) -> tuple[np.ndarray, tuple[int, int]]:
    """Remove exactly one shin/boot. keep='front' (-X) or 'rear' (+X)."""
    out = cell.copy()
    h, w = out.shape[:2]
    y0, y1 = BASELINE - 14, min(h - 1, BASELINE + 1)
    runs = _bottom_clusters(out, y0, y1)
    if keep == "front" and len(runs) <= 1:
        return erase_plusx_boot(cell)

    if not runs:
        return out, (CX, hip_y)
    if len(runs) == 1:
        x0, x1, _n = runs[0]
        mid = (x0 + x1) // 2
        drop = (max(mid, CX - 1), x1) if keep == "front" else (x0, min(mid, CX + 1))
    else:
        runs_sorted = sorted(runs, key=lambda r: (r[0] + r[1]) * 0.5)
        drop = runs_sorted[0][:2] if keep == "rear" else runs_sorted[-1][:2]

    seeds = []
    for y in range(y0, y1 + 1):
        for x in range(drop[0], drop[1] + 1):
            if out[y, x, 3] > 24:
                seeds.append((y, x))
    if not seeds:
        return out, (CX, hip_y)

    seen = np.zeros((h, w), dtype=bool)
    q = deque(seeds)
    for y, x in seeds:
        seen[y, x] = True
    erase = np.zeros((h, w), dtype=bool)
    while q:
        y, x = q.popleft()
        if y < hip_y:
            continue
        erase[y, x] = True
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and out[ny, nx, 3] > 24:
                if ny < hip_y:
                    continue
                seen[ny, nx] = True
                q.append((ny, nx))
    out[erase, 3] = 0

    ys, xs = np.nonzero(erase)
    if ys.size == 0:
        return out, (CX, hip_y)
    ey = int(ys.min())
    ex = int(round(float(xs[ys == ey].mean()))) if (ys == ey).any() else int(xs.mean())
    return out, _stump_on_remaining(out, ex, ey)


def erase_front_foot_shin(img: np.ndarray, hip_y: int = 84, x_max: int = 70) -> np.ndarray:
    """Attack-left: flood-erase the -X planted shin, keep the +X trailer.

    An x_max wall stops the flood from crossing the crotch into the remaining
    thigh — without it the two shins share hip pixels and both legs vanish.
    """
    out = img.copy()
    h, w = out.shape[:2]
    seeds: list[tuple[int, int]] = []
    for y in range(108, min(h, 122)):
        xs = np.where(out[y, :, 3] > 24)[0]
        if xs.size == 0:
            continue
        xmin = int(xs.min())
        for x in range(xmin, min(xmin + 18, w)):
            if out[y, x, 3] > 24:
                seeds.append((y, x))
    if not seeds:
        return out
    seen = np.zeros((h, w), dtype=bool)
    q = deque(seeds)
    for y, x in seeds:
        seen[y, x] = True
    erase = np.zeros((h, w), dtype=bool)
    while q:
        y, x = q.popleft()
        if y < hip_y or x > x_max:
            continue
        erase[y, x] = True
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and out[ny, nx, 3] > 24:
                if ny < hip_y or nx > x_max:
                    continue
                seen[ny, nx] = True
                q.append((ny, nx))
    out[erase, 3] = 0
    return out


def keep_n_blobs(mask: np.ndarray, n: int = 2, min_size: int = 8) -> np.ndarray:
    """Keep the n largest components (both reaching arms, not one blob)."""
    h, w = mask.shape
    seen = np.zeros_like(mask, dtype=bool)
    blobs: list[tuple[int, list[tuple[int, int]]]] = []
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or seen[y, x]:
                continue
            stack = [(y, x)]
            seen[y, x] = True
            pix: list[tuple[int, int]] = []
            while stack:
                cy, cx = stack.pop()
                pix.append((cy, cx))
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
            if len(pix) >= min_size:
                blobs.append((len(pix), pix))
    blobs.sort(key=lambda t: t[0], reverse=True)
    keep = np.zeros_like(mask)
    for _sz, pix in blobs[:n]:
        for y, x in pix:
            keep[y, x] = True
    return keep


def split_parts(one: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    """Head, torso, both reaching arms, trailing thigh/shin/shoe.

    Arms are a separate layer so the crawl cycle can reach / plant / pull
    without flattening the whole standing sprite. Overlap bands at the neck,
    shoulder, and hip keep the puppet connected. The leftover front-thigh
    flap is dropped so it cannot hang as a jeans pennant.
    """
    head = empty_cell()
    torso = empty_cell()
    arms = empty_cell()
    leg = empty_cell()
    for y in range(CELL_H):
        for x in range(CELL_W):
            if one[y, x, 3] <= 24:
                continue
            pix = one[y, x]
            in_head = y <= 54 and 48 <= x <= 80
            in_leg = y >= 74 and x >= 58
            in_arm = x <= 56 and 38 <= y <= 82 and not in_leg
            skip_skull = y < 44 and 50 <= x <= 78
            skip_flap = y >= 76 and x < 70
            skip_lower_leg = y >= 92 and x >= 64
            if in_head:
                head[y, x] = pix
            if in_leg:
                leg[y, x] = pix
            if in_arm and not skip_skull:
                arms[y, x] = pix
            torso_ok = not skip_skull and not skip_flap and not skip_lower_leg
            shoulder = 54 <= x <= 64 and 46 <= y <= 62
            if torso_ok and (not in_arm or shoulder):
                torso[y, x] = pix
    for part in (head, torso, leg):
        m = largest_blob(fg(part))
        part[~m, 3] = 0
    am = keep_n_blobs(fg(arms), n=2, min_size=8)
    arms[~am, 3] = 0
    return head, torso, arms, leg


def fill_local_gap(cell: np.ndarray, cx: int, cy: int, rad: int = 10, min_n: int = 2) -> np.ndarray:
    """Close a hip/neck crack using nearby opaque pixels (jeans/skin), never empty black."""
    out = cell.copy()
    h, w = out.shape[:2]
    y0, y1 = max(1, cy - rad), min(h - 1, cy + rad + 1)
    x0, x1 = max(1, cx - rad), min(w - 1, cx + rad + 1)
    a = out[:, :, 3] > 24
    acc = np.zeros((h, w, 4), dtype=np.float32)
    cnt = np.zeros((h, w), dtype=np.float32)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
        shifted = np.roll(np.roll(out, dy, axis=0), dx, axis=1)
        m = shifted[:, :, 3] > 24
        acc[m] += shifted[m].astype(np.float32)
        cnt[m] += 1.0
    nhood = np.zeros((h, w), dtype=np.uint8)
    nhood[1:-1, 1:-1] = (
        a[:-2, 1:-1].astype(np.uint8)
        + a[2:, 1:-1].astype(np.uint8)
        + a[1:-1, :-2].astype(np.uint8)
        + a[1:-1, 2:].astype(np.uint8)
    )
    region = np.zeros((h, w), dtype=bool)
    region[y0:y1, x0:x1] = True
    fill = region & (~a) & (nhood >= min_n) & (cnt >= min_n)
    if fill.any():
        avg = acc[fill] / cnt[fill, None]
        avg[:, 3] = 255
        out[fill] = np.clip(avg, 0, 255).astype(np.uint8)
    return out


def _hip_stain_xy(cell: np.ndarray) -> tuple[int, int]:
    a = fg(cell)
    if not a.any():
        return CX, 90
    ys, xs = np.nonzero(a)
    return int(np.percentile(xs, 62)), int(np.percentile(ys, 58))


def _place_trailing_right(cell: np.ndarray, target_xmax: int = 104) -> np.ndarray:
    """Slide the pose so the trailing shoe sits in the right-hand 46% of the cell."""
    a = fg(cell)
    bb = bbox(a)
    if bb is None:
        return cell
    x0, _y0, x1, _y1 = bb
    dx = int(target_xmax) - x1
    if x0 + dx < 4:
        dx = 4 - x0
    if x1 + dx > CELL_W - 4:
        dx = (CELL_W - 4) - x1
    if dx == 0:
        return cell
    out = empty_cell()
    paste_over(out, cell, dx, 0)
    return out


def assemble_prone(
    src: np.ndarray,
    uang: float,
    hang: float,
    lang: float,
    pull_x: int = 0,
    ground: int = GROUND_Y,
    extra_drop: int = 0,
    target_xmax: int = 104,
    arm_dx: int = 0,
    arm_dy: int = 0,
    arm_rot: float = 0.0,
    plant_hands: bool = False,
) -> np.ndarray:
    """Tip the attack silhouette onto its forearms, trailing the remaining shin.

    Negative `uang` is clockwise in this mapper (head/arms go down-left toward
    the pavement). `hang` counter-rotates the skull around the neck so the
    face still reads LEFT instead of diving into the shoulder. `lang` is the
    trailing-leg kick (positive = more horizontal, toward +X).

    `arm_dx` / `arm_rot` / `plant_hands` are the crawl cycle: reach the claws
    forward, plant palms on y=121, then pull the elbows back.
    """
    one = erase_front_foot_shin(src)
    head, torso, arms, leg = split_parts(one)
    headed = rotate_about(head, NECK[0], NECK[1], hang)
    headed = rotate_about(headed, HIP[0], HIP[1], uang)
    trunk = rotate_about(torso, HIP[0], HIP[1], uang)
    hands = arms
    if abs(arm_rot) > 0.05:
        hands = rotate_about(hands, SHOULDER[0], SHOULDER[1], arm_rot)
    hands = rotate_about(hands, HIP[0], HIP[1], uang)
    trailer = rotate_about(leg, HIP[0], HIP[1], lang)
    headed = heal_opaque(headed)
    trunk = heal_opaque(trunk)
    hands = heal_opaque(hands)
    trailer = heal_opaque(trailer)

    upper_dy = int(extra_drop)
    if plant_hands and fg(hands).any() and fg(trailer).any():
        # Drop the upper body until the palms sit as low as the trailing shoe
        # so plant() cannot lift the hands off y=121.
        ay = int(np.nonzero(fg(hands))[0].max())
        ly = int(np.nonzero(fg(trailer))[0].max())
        upper_dy = max(upper_dy, ly - ay)

    comp = empty_cell()
    paste_over(comp, trunk, pull_x, upper_dy)
    paste_over(comp, headed, pull_x, upper_dy)
    paste_over(comp, hands, pull_x + int(arm_dx), upper_dy + int(arm_dy))
    paste_over(comp, trailer, pull_x, 0)
    hx, hy = _hip_stain_xy(comp)
    # Close the hip crack first so the stump stains cloth, not a hole.
    comp = fill_local_gap(comp, hx, hy, rad=12, min_n=2)
    # Neck join: where the counter-rotated skull meets the tank straps.
    nb = bbox(fg(headed))
    if nb is not None:
        nx = int((nb[0] + nb[2]) * 0.55)
        ny = int(nb[3])
        comp = fill_local_gap(comp, nx, ny, rad=7, min_n=2)
    # Shoulder join after an arm reach/pull offset.
    sb = bbox(fg(hands))
    if sb is not None:
        sx = int(sb[2] - 2)
        sy = int(sb[1] + 6)
        comp = fill_local_gap(comp, sx, sy, rad=8, min_n=2)
    comp = stain_stump(comp, hx, hy, rx=3, ry=3)
    comp = heal_opaque(comp, passes=2)
    comp = keep_main_silhouette(comp)
    comp = _place_trailing_right(comp, target_xmax)
    return shift_into_cell(plant(comp, ground))


def pitch_around_foot(src: np.ndarray, deg: float, ground: int) -> np.ndarray:
    """Falling tree: rotate the whole one-leg silhouette around the planted shoe."""
    a = fg(src)
    if not a.any():
        return src
    ys, xs = np.nonzero(a)
    foot_y = int(ys.max())
    foot_x = float(xs[ys >= foot_y - 4].mean())
    rot = heal_opaque(rotate_about(src, foot_x, foot_y, deg))
    rot = keep_main_silhouette(rot)
    return shift_into_cell(plant(rot, ground))


def hip_fold(src: np.ndarray, drop: int, lean_deg: float, ground: int) -> np.ndarray:
    """Standing hitch / early fall: tip the torso around the hip, shin planted."""
    hip_x, hip_y = IDLE_HIP
    upper = src.copy()
    lower = src.copy()
    split = int(hip_y)
    upper[split + 6 :, :, 3] = 0
    lower[: max(0, split - 2), :, 3] = 0
    um = largest_blob(fg(upper))
    upper[~um, 3] = 0
    lm = largest_blob(fg(lower))
    lower[~lm, 3] = 0
    upper = heal_opaque(rotate_about(upper, hip_x, hip_y, lean_deg))
    out = empty_cell()
    paste_over(out, lower, 0, 0)
    paste_over(out, upper, int(round(-lean_deg * 0.12)), int(drop))
    out = heal_opaque(out)
    out = keep_main_silhouette(out)
    return shift_into_cell(plant(out, ground))


# ---------------------------------------------------------------------------
# Pose builders
# ---------------------------------------------------------------------------

def compose_leg_stun(idle_one: np.ndarray, stump: tuple[int, int]) -> list[np.ndarray]:
    frames: list[np.ndarray] = []
    for drop, lean in ((0, 0.0), (4, -7.0), (9, -13.0), (3, -5.0)):
        if drop <= 0:
            cell = plant(idle_one.copy(), BASELINE)
        else:
            cell = hip_fold(idle_one, drop, lean, BASELINE)
        cell = stain_stump(cell, stump[0] + int(-lean * 0.2), stump[1] + int(drop * 0.35), rx=3, ry=5)
        frames.append(shift_into_cell(cell))
    return frames


def compose_fall_down(
    idle_one: np.ndarray,
    idle_stump: tuple[int, int],
    atk_frames: list[np.ndarray],
    crawl0: np.ndarray,
) -> list[np.ndarray]:
    """Knee buckle → pitch forward → catch on hands → land in the crawl pose.

    f0–f2 stay on the idle one-leg silhouette (standing -X boot) so the
    collapse reads as the same figure going down. f3 is the one-leg unit-test
    sample: prone, height ≤ 56, palms planted. f5 is crawl 0.
    """
    f0 = stain_stump(hip_fold(idle_one, 4, -10.0, BASELINE), idle_stump[0], idle_stump[1] + 2, rx=3, ry=5)
    f1 = stain_stump(hip_fold(idle_one, 14, -26.0, BASELINE), idle_stump[0] - 2, idle_stump[1] + 6, rx=3, ry=5)
    f2 = stain_stump(pitch_around_foot(idle_one, -38.0, GROUND_Y), idle_stump[0] - 6, idle_stump[1] + 4, rx=3, ry=4)
    # Catch: palms on y=121, chest still propped. Keep the cell short so the
    # prone rear-leg check runs instead of the standing shin bands.
    f3 = assemble_prone(
        atk_frames[0],
        uang=-62.0,
        hang=28.0,
        lang=10.0,
        pull_x=0,
        extra_drop=12,
        ground=GROUND_Y,
        arm_dx=-4,
        arm_rot=-8.0,
        plant_hands=True,
    )
    f4 = assemble_prone(
        atk_frames[1],
        uang=-66.0,
        hang=42.0,
        lang=12.0,
        pull_x=-2,
        extra_drop=12,
        ground=GROUND_Y,
        arm_dx=2,
        arm_rot=-4.0,
        plant_hands=True,
    )
    return [f0, f1, f2, f3, f4, crawl0]


def compose_crawl(atk_frames: list[np.ndarray]) -> list[np.ndarray]:
    """Reach forward → plant palms on y=121 → pull elbows back, twice."""
    # uang, hang, lang, pull, extra_drop, arm_dx, arm_rot, plant, src
    params = [
        (-62.0, 40.0, 8.0, 4, 8, -6, -10.0, True, 0),    # plant (extended)
        (-64.0, 42.0, 12.0, -8, 10, 6, -4.0, True, 1),    # pull (elbows back, body -X)
        (-58.0, 38.0, 6.0, 6, 4, -8, -6.0, False, 2),    # reach (hands lift / stretch)
        (-64.0, 42.0, 14.0, 2, 8, -5, -10.0, True, 3),   # plant
        (-68.0, 44.0, 18.0, -10, 10, 7, -2.0, True, 0),  # pull
        (-60.0, 40.0, 8.0, 4, 5, -7, -6.0, False, 1),    # reach
    ]
    frames: list[np.ndarray] = []
    for uang, hang, lang, pull, drop, adx, arot, plant, src_i in params:
        frames.append(
            assemble_prone(
                atk_frames[src_i],
                uang,
                hang,
                lang,
                pull,
                GROUND_Y,
                extra_drop=drop,
                arm_dx=adx,
                arm_rot=arot,
                plant_hands=plant,
            )
        )
    return frames


def compose_crawl_attack(atk_frames: list[np.ndarray]) -> list[np.ndarray]:
    # Rear up off the elbows and swipe the claws toward -X, then settle.
    params = [
        # uang, hang, lang, pull, drop, arm_dx, arm_rot, plant, src
        (-28.0, 22.0, 8.0, 0, 2, -4, -6.0, False, 0),
        (-22.0, 16.0, 12.0, -4, 2, -8, -8.0, False, 1),
        (-16.0, 10.0, 16.0, -8, 0, -10, -10.0, False, 2),
        (-30.0, 24.0, 8.0, -2, 2, -2, -4.0, False, 3),
    ]
    frames: list[np.ndarray] = []
    for uang, hang, lang, pull, drop, adx, arot, plant, src_i in params:
        frames.append(
            assemble_prone(
                atk_frames[src_i],
                uang,
                hang,
                lang,
                pull,
                GROUND_Y,
                extra_drop=drop,
                arm_dx=adx,
                arm_rot=arot,
                plant_hands=plant,
            )
        )
    return frames


def compose_crawl_death(atk_frames: list[np.ndarray]) -> list[np.ndarray]:
    # Head counter-rotate eases off so the skull drops with the chest; the
    # trailing shin goes more horizontal so the hip can settle onto y=121.
    params = [
        # Head counter-rotate eases off so the skull drops with the chest.
        # Keep lang modest — a huge kick lifts the shoe and fails the rear-leg test.
        (-62.0, 38.0, 8.0, 0, 10, 0),
        (-66.0, 24.0, 8.0, 0, 12, 0),
        (-70.0, 10.0, 8.0, 0, 14, 1),
        (-74.0, -2.0, 8.0, 0, 16, 1),
        (-76.0, -8.0, 8.0, 0, 18, 2),
        (-78.0, -14.0, 8.0, 0, 20, 2),
    ]
    frames: list[np.ndarray] = []
    for uang, hang, lang, pull, drop, src_i in params:
        frames.append(
            assemble_prone(atk_frames[src_i], uang, hang, lang, pull, GROUND_Y, extra_drop=drop)
        )
    return frames


def aligned_xor(a: np.ndarray, b: np.ndarray) -> int:
    ma, mb = fg(a), fg(b)
    if not ma.any() or not mb.any():
        return int((ma != mb).sum())
    ya, xa = np.nonzero(ma)
    yb, xb = np.nonzero(mb)
    dy = int(round(float(ya.mean() - yb.mean())))
    dx = int(round(float(xa.mean() - xb.mean())))
    shifted = np.zeros_like(b)
    paste_over(shifted, b, dx, dy)
    return int((ma != fg(shifted)).sum())


def quality_report(label: str, frames: list[np.ndarray]) -> None:
    print(f"{label} quality:")
    prev = None
    for i, fr in enumerate(frames):
        a = fg(fr)
        bb = bbox(a)
        comps = components(a, min_size=10)
        white = (fr[:, :, 0] > 180) & (fr[:, :, 1] > 170) & (fr[:, :, 2] > 150) & a
        bright_red = (fr[:, :, 0] > 150) & (fr[:, :, 1] < 80) & (fr[:, :, 2] < 80) & a
        # Opaque near-black that is NOT a 1px original outline: long runs hint
        # at the old warp streaks. Count pixels with RGB < 16 and alpha > 80.
        near_black = (fr[:, :, 0] < 16) & (fr[:, :, 1] < 16) & (fr[:, :, 2] < 16) & (fr[:, :, 3] > 80)
        xor = aligned_xor(prev, fr) if prev is not None else 0
        ymax = int(np.nonzero(a)[0].max()) if a.any() else -1
        xmin = int(np.nonzero(a)[1].min()) if a.any() else -1
        print(
            f"  f{i} bbox={bb} opaque={int(a.sum())} comps={len(comps)} "
            f"white={int(white.sum())} bright_red={int(bright_red.sum())} "
            f"near_black={int(near_black.sum())} xor={xor} ymax={ymax} xmin={xmin}"
        )
        prev = fr


# ---------------------------------------------------------------------------
# Preview
# ---------------------------------------------------------------------------

def _cell_card(cell: np.ndarray, scale: int = 2, bg_rgb: tuple[int, int, int, int] = (28, 22, 24, 255)) -> Image.Image:
    im = Image.fromarray(cell, "RGBA")
    bg = Image.new("RGBA", (CELL_W, CELL_H), bg_rgb)
    bg.paste(im, (0, 0), im)
    d = ImageDraw.Draw(bg)
    d.line([(0, GROUND_Y), (CELL_W - 1, GROUND_Y)], fill=(210, 70, 70, 200), width=1)
    d.line([(0, BASELINE), (CELL_W - 1, BASELINE)], fill=(70, 160, 80, 160), width=1)
    return bg.resize((CELL_W * scale, CELL_H * scale), Image.Resampling.NEAREST)


def render_redraw_preview(
    walk: np.ndarray,
    stun: list[np.ndarray],
    fall: list[np.ndarray],
    crawl: list[np.ndarray],
    atk: list[np.ndarray],
    death: list[np.ndarray],
) -> Image.Image:
    """Full multi-row sheet comparison plus 3× mid-gray close-ups of fall/crawl/attack."""
    scale = 2
    pad = 8
    cw, ch = CELL_W * scale, CELL_H * scale + 18
    rows_spec = [
        ("walk f0 (LEFT)  |  leg_stun (standing one-leg hitch)", [walk] + stun + [empty_cell(), empty_cell()], (210, 200, 180, 255)),
        ("walk f0  |  fall_down → hands/chest on y=121", [walk] + fall, (255, 210, 120, 255)),
        ("walk f0  |  crawl_left  (crawl_right = mirror)", [walk] + crawl, (180, 220, 160, 255)),
        ("walk f0  |  crawl_attack_left", [walk] + atk + [empty_cell(), empty_cell()], (180, 210, 255, 255)),
        ("walk f0  |  crawl_death  flatten onto y=121", [walk] + death, (230, 170, 170, 255)),
    ]
    cols = 7
    close_scale = 3
    close_cw = CELL_W * close_scale
    close_ch = CELL_H * close_scale + 18
    close_cols = 6
    header = 28
    n_close_rows = 3
    close_block_h = n_close_rows * (22 + close_ch + pad)
    canvas = Image.new(
        "RGBA",
        (
            max(cols * (cw + pad) + pad, close_cols * (close_cw + pad) + pad),
            header + len(rows_spec) * (ch + pad) + pad * 2 + 28 + close_block_h + pad,
        ),
        (18, 14, 16, 255),
    )
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
        font_sm = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 10)
        font_lg = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 14)
    except OSError:
        font = ImageFont.load_default()
        font_sm = font
        font_lg = font

    labels = {
        0: ["walk f0"] + [f"stun {i}" for i in range(4)] + ["", ""],
        1: ["walk f0"] + [f"fall {i}" for i in range(6)],
        2: ["walk f0"] + [f"crawl {i}" for i in range(6)],
        3: ["walk f0"] + [f"atk {i}" for i in range(4)] + ["", ""],
        4: ["walk f0"] + [f"death {i}" for i in range(6)],
    }
    for r, (title, cells, color) in enumerate(rows_spec):
        y = pad + header + r * (ch + pad)
        draw.text((pad, y - 16), title, fill=color, font=font)
        for i, cell in enumerate(cells[:cols]):
            zoom = _cell_card(cell, scale)
            x = pad + i * (cw + pad)
            canvas.paste(zoom, (x, y))
            lab = labels[r][i] if i < len(labels[r]) else ""
            if lab:
                draw.text((x + 4, y + CELL_H * scale + 2), lab, fill=(200, 190, 170, 255), font=font_sm)

    # 3× close-ups on mid-gray so black-line / muddy-silhouette artifacts pop.
    close_y = pad + header + len(rows_spec) * (ch + pad) + 8
    close_specs = [
        (
            "3× close-up  |  fall_down 0–5  |  buckle → pitch → catch on hands → land",
            fall[:6],
            "fall",
            (255, 210, 120, 255),
        ),
        (
            "3× close-up  |  crawl 0–5  |  plant → pull → reach  (palms on y=121)",
            crawl[:6],
            "crawl",
            (220, 220, 200, 255),
        ),
        (
            "3× close-up  |  crawl_attack 0–3  |  rearing swipe, not a horizontal smear",
            atk[:4],
            "atk",
            (200, 210, 255, 255),
        ),
    ]
    for title, cells, prefix, color in close_specs:
        draw.text((pad, close_y), title, fill=color, font=font_lg)
        row_y = close_y + 22
        for i, cell in enumerate(cells):
            zoom = _cell_card(cell, close_scale, MID_GRAY)
            x = pad + i * (close_cw + pad)
            canvas.paste(zoom, (x, row_y))
            draw.text((x + 4, row_y + CELL_H * close_scale + 2), f"{prefix} {i}", fill=(40, 40, 40, 255), font=font_sm)
        close_y = row_y + close_ch + pad

    draw.text(
        (pad, canvas.size[1] - 18),
        "green = baseline y=120    red = ground y=121    all LEFT-facing like walk f0    "
        "crawl_right / crawl_attack_right are horizontal mirrors    no striped stump disks    "
        "puppet rotate (not spine-warp) so ink outlines stay 1px",
        fill=(160, 150, 140, 255),
        font=font_sm,
    )
    return canvas


def render_sheet_preview(sheet: np.ndarray, packed: dict) -> Image.Image:
    img = Image.fromarray(sheet, "RGBA")
    bg = Image.new("RGBA", img.size, (16, 12, 14, 255))
    bg.paste(img, (0, 0), img)
    draw = ImageDraw.Draw(bg)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    name_by_row = {}
    for name, spec in packed.items():
        if "alias_of" in spec:
            continue
        name_by_row[int(spec["row"])] = name
    for r, name in sorted(name_by_row.items()):
        y = r * CELL_H
        draw.line([(0, y), (bg.size[0], y)], fill=(60, 50, 40, 255), width=1)
        color = (255, 210, 120, 255) if 14 <= r <= 20 else (210, 190, 150, 255)
        if r >= 21:
            color = (180, 210, 255, 255)
        draw.text((6, y + 4), name, fill=color, font=font)
    return bg


def build() -> dict:
    if JSON_PATH.exists():
        existing = json.loads(JSON_PATH.read_text())
        if str(existing.get("source", {}).get("pack", "")) == "bold_ink_plates":
            print("skip crawl extend: skinny sheet already packed from bold-ink plates")
            return existing
    sheet_img = Image.open(SHEET_PATH).convert("RGBA")
    orig = np.array(sheet_img)
    standing = orig[: ORIG_ROWS * CELL_H, : SHEET_COLS * CELL_W].copy()

    idle = cell_at(standing, 2, 0)
    atk_frames = [cell_at(standing, 3, c) for c in range(4)]

    idle_one, idle_stump = erase_one_standing_leg(idle, keep="front", hip_y=86)

    stun = compose_leg_stun(idle_one, idle_stump)
    crawl_left = compose_crawl(atk_frames)
    fall = compose_fall_down(idle_one, idle_stump, atk_frames, crawl_left[0])
    atk_left = compose_crawl_attack(atk_frames)
    cdeath = compose_crawl_death(atk_frames)
    crawl_right = [flip_h(fr) for fr in crawl_left]
    atk_right = [flip_h(fr) for fr in atk_left]

    quality_report("leg_stun", stun)
    quality_report("fall_down", fall)
    quality_report("crawl_left", crawl_left)
    quality_report("crawl_attack_left", atk_left)
    quality_report("crawl_death", cdeath)

    for name, frs in (("crawl_left", crawl_left), ("crawl_right", crawl_right)):
        xors = [aligned_xor(frs[i], frs[i + 1]) for i in range(len(frs) - 1)]
        print(f"{name} aligned-xor", xors, "min", min(xors) if xors else 0)
        if min(xors) < 40:
            print("WARNING: crawl frames look too similar after alignment")

    rows_frames = {
        "leg_stun": stun,
        "fall_down": fall,
        "crawl_left": crawl_left,
        "crawl_right": crawl_right,
        "crawl_attack_left": atk_left,
        "crawl_attack_right": atk_right,
        "crawl_death": cdeath,
    }

    crawl_h = (ORIG_ROWS + NEW_ROWS) * CELL_H
    extra = orig[crawl_h:, : SHEET_COLS * CELL_W].copy() if orig.shape[0] > crawl_h else None
    out = np.zeros((crawl_h, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    out[: ORIG_ROWS * CELL_H] = standing
    for spec in NEW_ANIMS:
        frames = rows_frames[spec["name"]]
        row = int(spec["row"])
        for i, fr in enumerate(frames):
            y = row * CELL_H
            x = i * CELL_W
            out[y : y + CELL_H, x : x + CELL_W] = fr
    if extra is not None and extra.size:
        out = np.concatenate([out, extra], axis=0)

    Image.fromarray(out, "RGBA").save(SHEET_PATH, "PNG", optimize=True)
    print("wrote", SHEET_PATH, out.shape[1], "x", out.shape[0])

    meta = json.loads(JSON_PATH.read_text())
    meta["rows"] = out.shape[0] // CELL_H
    packed = meta.setdefault("animations", {})
    for spec in NEW_ANIMS:
        packed[spec["name"]] = {
            "row": int(spec["row"]),
            "col": 0,
            "frames": int(spec["frames"]),
            "fps": float(spec["fps"]),
            "loop": bool(spec["loop"]),
        }
    JSON_PATH.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", JSON_PATH)

    walk0 = cell_at(standing, 0, 0)
    preview = render_redraw_preview(walk0, stun, fall, crawl_left, atk_left, cdeath)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)

    sheet_preview = render_sheet_preview(out, packed)
    SHEET_PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    sheet_preview.save(SHEET_PREVIEW_PATH, "PNG")
    print("wrote", SHEET_PREVIEW_PATH)
    return meta


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
