#!/usr/bin/env python3
"""Append one-legged crawl rows to the skinny sheet.

Existing rows 0–13 (standing clips) are copied byte-for-byte. Rows 14–20
are authored from the same LEFT-facing idle / attack pixels as the rest of
the sheet, using connected spine warps (shared quad edges) so limbs never
come apart. Rows 21–22 (headshot deaths) are preserved if already present.

  14  leg_stun            standing stagger as ONE leg buckles
  15  fall_down           connected collapse onto hands/chest (y=121)
  16  crawl_left          stomach-down hand-over-hand crawl, one trailing leg
  17  crawl_right         mirrored crawl
  18  crawl_attack_left   forward lunge / claw swipe from the crawl pose
  19  crawl_attack_right
  20  crawl_death         crawler slumps flat onto y=121 (head stays)

This is NOT a chop-and-rotate collage: no detached spinning legs, no
cartoon striped stump disks, no sliced neck. Wounds stain existing pixels
with the same dark crimson as the headshot-death neck (rows 21–22).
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


def paste(dst: np.ndarray, src: np.ndarray, x: int, y: int) -> None:
    dh, dw = dst.shape[:2]
    sh, sw = src.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(dw, x + sw), min(dh, y + sh)
    if x1 <= x0 or y1 <= y0:
        return
    sx0, sy0 = x0 - x, y0 - y
    patch = src[sy0 : sy0 + (y1 - y0), sx0 : sx0 + (x1 - x0)]
    view = dst[y0:y1, x0:x1]
    a = patch[:, :, 3:4].astype(np.float32) / 255.0
    view[:] = np.clip(patch.astype(np.float32) * a + view.astype(np.float32) * (1.0 - a), 0, 255).astype(np.uint8)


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


def heal_gaps(cell: np.ndarray, passes: int = 2) -> np.ndarray:
    """Fill 1px holes so warps never leave a floating neck/limb crack."""
    out = cell.copy()
    h, w = out.shape[:2]
    for _ in range(passes):
        a = fg(out)
        n = np.zeros((h, w), dtype=np.uint8)
        n[1:-1, 1:-1] = (
            a[:-2, 1:-1].astype(np.uint8)
            + a[2:, 1:-1].astype(np.uint8)
            + a[1:-1, :-2].astype(np.uint8)
            + a[1:-1, 2:].astype(np.uint8)
        )
        fill = (~a) & (n >= 2)
        if not fill.any():
            break
        acc = np.zeros((h, w, 4), dtype=np.float32)
        cnt = np.zeros((h, w), dtype=np.float32)
        for dy, dx in (
            (-1, 0),
            (1, 0),
            (0, -1),
            (0, 1),
            (-1, -1),
            (-1, 1),
            (1, -1),
            (1, 1),
        ):
            shifted = np.roll(np.roll(out, dy, axis=0), dx, axis=1)
            m = shifted[:, :, 3] > 24
            acc[m] += shifted[m]
            cnt[m] += 1.0
        ok = fill & (cnt > 0)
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
    ys = np.nonzero(a)[0]
    dy = ground_y - int(ys.max())
    if dy == 0:
        return cell
    out = empty_cell()
    paste(out, cell, 0, dy)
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
    paste(out, cell, dx, 0)
    return out


def _barycentric_grid(
    xs: np.ndarray, ys: np.ndarray, a: np.ndarray, b: np.ndarray, c: np.ndarray
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    v0 = b - a
    v1 = c - a
    den = v0[0] * v1[1] - v1[0] * v0[1]
    if abs(den) < 1e-8:
        z = np.full(xs.shape, -1.0)
        return z, z, z
    v2x = xs + 0.5 - a[0]
    v2y = ys + 0.5 - a[1]
    u = (v2x * v1[1] - v1[0] * v2y) / den
    v = (v0[0] * v2y - v2x * v0[1]) / den
    w = 1.0 - u - v
    return w, u, v


def _quad_tris(q: np.ndarray) -> list[tuple[np.ndarray, np.ndarray, np.ndarray]]:
    q = np.asarray(q, dtype=np.float64)
    return [(q[0], q[1], q[2]), (q[0], q[2], q[3])]


def warp_quads(src: np.ndarray, src_quads: list, dst_quads: list) -> np.ndarray:
    """Inverse-map dest pixels through matching source/dest quads.

    Shared quad edges stay shared, so head/torso/hip/leg cannot come apart.
    """
    out = empty_cell()
    h, w = src.shape[:2]
    for sq, dq in zip(src_quads, dst_quads):
        sq = np.asarray(sq, dtype=np.float64)
        dq = np.asarray(dq, dtype=np.float64)
        x0 = max(0, int(np.floor(dq[:, 0].min())) - 1)
        y0 = max(0, int(np.floor(dq[:, 1].min())) - 1)
        x1 = min(w - 1, int(np.ceil(dq[:, 0].max())) + 1)
        y1 = min(h - 1, int(np.ceil(dq[:, 1].max())) + 1)
        if x1 < x0 or y1 < y0:
            continue
        ys, xs = np.mgrid[y0 : y1 + 1, x0 : x1 + 1]
        st = _quad_tris(sq)
        dt = _quad_tris(dq)
        for (sa, sb, sc), (da, db, dc) in zip(st, dt):
            wa, wb, wc = _barycentric_grid(xs, ys, da, db, dc)
            mask = (wa >= -0.03) & (wb >= -0.03) & (wc >= -0.03)
            if not mask.any():
                continue
            sx = wa * sa[0] + wb * sb[0] + wc * sc[0]
            sy = wa * sa[1] + wb * sb[1] + wc * sc[1]
            ix = np.clip(np.rint(sx).astype(np.int32), 0, w - 1)
            iy = np.clip(np.rint(sy).astype(np.int32), 0, h - 1)
            pix = src[iy, ix]
            write = mask & (pix[:, :, 3] > 24)
            if not write.any():
                continue
            # Prefer already-filled dest pixels (earlier quads) so overlaps
            # don't punch holes; fill empty dest from this quad.
            dest_empty = out[ys, xs, 3] <= 24
            take = write & dest_empty
            if take.any():
                out[ys[take], xs[take]] = pix[take]
    return heal_gaps(out)


def _norm(v: np.ndarray) -> np.ndarray:
    n = float(np.hypot(v[0], v[1]))
    if n < 1e-6:
        return np.array([0.0, 1.0])
    return v / n


def spine_warp(
    src: np.ndarray,
    src_pts: list[tuple[float, float]],
    dst_pts: list[tuple[float, float]],
    src_hw: list[tuple[float, float]],
    dst_hw: list[tuple[float, float]],
) -> np.ndarray:
    """Warp a connected strip along a polyline. hw is (neg, pos) half-widths."""
    src_p = [np.asarray(p, dtype=np.float64) for p in src_pts]
    dst_p = [np.asarray(p, dtype=np.float64) for p in dst_pts]
    src_quads = []
    dst_quads = []
    for i in range(len(src_p) - 1):
        s0, s1 = src_p[i], src_p[i + 1]
        d0, d1 = dst_p[i], dst_p[i + 1]
        s_dir = _norm(s1 - s0)
        d_dir = _norm(d1 - d0)
        s_perp = np.array([-s_dir[1], s_dir[0]])
        d_perp = np.array([-d_dir[1], d_dir[0]])
        sn0, sp0 = src_hw[i]
        sn1, sp1 = src_hw[i + 1]
        dn0, dp0 = dst_hw[i]
        dn1, dp1 = dst_hw[i + 1]
        src_quads.append(
            [
                s0 - s_perp * sn0,
                s0 + s_perp * sp0,
                s1 + s_perp * sp1,
                s1 - s_perp * sn1,
            ]
        )
        dst_quads.append(
            [
                d0 - d_perp * dn0,
                d0 + d_perp * dp0,
                d1 + d_perp * dp1,
                d1 - d_perp * dn1,
            ]
        )
    return warp_quads(src, src_quads, dst_quads)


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
        if n >= 10 and abs(cy - my) <= near + 8 and abs(cx - mx) <= 40:
            for y, x in pix:
                keep[y, x] = True
        elif n < 10 and abs(cy - my) <= near and abs(cx - mx) <= 28:
            for y, x in pix:
                keep[y, x] = True
    out = cell.copy()
    out[~keep, 3] = 0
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


def stain_stump(cell: np.ndarray, cx: int, cy: int, rx: int = 3, ry: int = 5) -> np.ndarray:
    """Dark-crimson wound on EXISTING pixels only — never a floating disk.

    Matches the headshot-death neck: a small cavity + rim on the cut, then a
    short drip down remaining cloth. No bone-white, no striped checker.
    """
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
                col, mix = BLOOD_DK, 0.55
            else:
                col, mix = RIM, 0.32
            _stain(out, x, y, col, mix)
    for i in range(4):
        _stain(out, cx + (0 if i % 2 == 0 else -1), cy + 1 + i, BLOOD if i < 2 else BLOOD_DK, 0.32 if i < 2 else 0.18)
    return out


def _bottom_clusters(cell: np.ndarray, y0: int, y1: int) -> list[tuple[int, int, int]]:
    """Return (x0, x1, count) runs of opaque columns in a foot band."""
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
    """Remove exactly one shin/boot. keep='front' (-X) or 'rear' (+X).

    Idle packs both shoes on top of each other — use the standing +X split
    there. Attack/walk have two clear foot clusters, so flood the discarded
    shin up to the hip without crossing into the kept leg.
    """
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
    """Rotate the whole connected silhouette around a pivot (nearest-neighbour)."""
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
    return heal_gaps(out)


def pose_from_idle(src: np.ndarray, drop: float, shin_back: float, lean: float, ground: int) -> np.ndarray:
    """Bend a standing LEFT-facing figure at hips/knees via 3 connected quads."""
    a = fg(src)
    bb = bbox(a)
    if bb is None:
        return src
    x0, y0, x1, y1 = bb
    hip_y = 76
    knee_y = 100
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
        (knee_x + 7, new_knee),
        (knee_x - 7, new_knee),
    ]
    shin_dst = [
        (knee_x - 8, new_knee - 1),
        (knee_x + 8, new_knee - 1),
        (heel_x + 10, ground),
        (heel_x - 8, ground - 6),
    ]
    posed = warp_quads(src, [torso_src, thigh_src, shin_src], [torso_dst, thigh_dst, shin_dst])
    return plant(posed, ground)


def knee_pivot(cell: np.ndarray) -> tuple[float, float]:
    a = fg(cell)
    bb = bbox(a)
    if bb is None:
        return float(CX), float(BASELINE - 8)
    x0, y0, x1, y1 = bb
    ky = float(min(GROUND_Y - 4, y1 - 6))
    kx = float(x0 + (x1 - x0) * 0.32)
    return kx, ky


def slump_from_kneel(kneel: np.ndarray, deg: float, ground: int) -> np.ndarray:
    """Pitch torso/thighs forward; remaining shin stays planted behind the knee."""
    kx, ky = knee_pivot(kneel)
    split = int(round(ky))
    upper = kneel.copy()
    upper[min(CELL_H, split + 4) :, :, 3] = 0
    shins = kneel.copy()
    shins[: max(0, split - 1), :, 3] = 0
    rot = rotate_around(upper, kx, ky, deg)
    out = empty_cell()
    paste(out, shins, 0, 0)
    paste(out, rot, 0, 0)
    return shift_into_cell(plant(heal_gaps(out), ground))


# ---------------------------------------------------------------------------
# Pose builders
# ---------------------------------------------------------------------------

def idle_joints() -> tuple[list, list]:
    # Narrow LEFT-facing idle profile. Spine down the body.
    pts = [(71.0, 26.0), (71.0, 46.0), (71.0, 62.0), (71.0, 78.0), (70.0, 100.0), (69.0, 120.0)]
    hw = [(10.0, 10.0), (12.0, 12.0), (13.0, 12.0), (14.0, 13.0), (11.0, 11.0), (10.0, 10.0)]
    return pts, hw


def attack_joints() -> tuple[list, list]:
    # Attack-left: hands already reaching -X, rear foot at +X.
    # Path: hands → crown → neck → chest → hip → knee → sole.
    pts = [
        (28.0, 46.0),  # hands
        (56.0, 28.0),  # crown
        (62.0, 44.0),  # neck
        (73.0, 62.0),  # chest
        (70.0, 80.0),  # hip
        (94.0, 102.0),  # rear knee
        (106.0, 120.0),  # rear sole
    ]
    hw = [
        (8.0, 10.0),
        (12.0, 12.0),
        (18.0, 14.0),
        (16.0, 14.0),
        (14.0, 14.0),
        (11.0, 11.0),
        (9.0, 9.0),
    ]
    return pts, hw


def lerp_pts(a: list, b: list, t: float) -> list:
    t = float(np.clip(t, 0.0, 1.0))
    out = []
    for p, q in zip(a, b):
        out.append((p[0] * (1.0 - t) + q[0] * t, p[1] * (1.0 - t) + q[1] * t))
    return out


def crawl_dst(frame: int, kind: str = "crawl") -> tuple[list, list]:
    """LEFT-facing stomach-down dest spine. Head/hands -X, trailing sole +X."""
    phase = frame * (np.pi / 3.0)
    if kind == "attack":
        phase = frame * (np.pi / 3.5)
    if kind == "death":
        t = frame / 5.0
        pull = 2.0 * t
        lift = max(0.0, 6.0 * (1.0 - t) ** 1.4)
        reach = 8.0 - 7.0 * t
        bob = 2.5 * t
        kick = 4.0 * t
        flat = 0.50 + 0.18 * t
        collapse = t
    elif kind == "attack":
        reaches = [6.0, 16.0, 28.0, 10.0]
        lifts = [5.0, 8.0, 12.0, 6.0]
        pull = -reaches[min(frame, 3)]
        lift = lifts[min(frame, 3)]
        reach = 16.0 + reaches[min(frame, 3)] * 0.45
        bob = -2.0 if frame == 2 else 0.0
        kick = 8.0 if frame >= 2 else 2.0
        flat = 0.60
        collapse = 0.0
    else:
        pulls = [0.0, 9.0, 17.0, 11.0, 3.0, -7.0]
        pull = -pulls[frame % 6]
        lift = 4.0 + 4.5 * np.sin(phase * 2.0)
        reach = 14.0 + 11.0 * (0.5 + 0.5 * np.sin(phase))
        bob = 2.2 * np.sin(phase)
        kick = 13.0 * np.sin(phase)
        flat = 0.62
        collapse = 0.0

    # Hands on the pavement, head slightly raised, torso along the ground,
    # remaining shin trailing to the right with a crawl kick.
    hands = (14.0 + pull - reach * 0.55, float(GROUND_Y - 2 + 3.0 * collapse))
    crown = (28.0 + pull + 4.0 * collapse, float(GROUND_Y - 14 - lift) + bob + 6.0 * collapse)
    neck = (42.0 + pull + 3.0 * collapse, float(GROUND_Y - 16 - lift * 0.6) + bob + 4.0 * collapse)
    chest = (60.0 + pull, float(GROUND_Y - 13) + bob * 0.4 + 3.0 * collapse)
    hip = (80.0 + pull + kick * 0.2, float(GROUND_Y - 11) + bob * 0.2 + 2.0 * collapse)
    knee = (100.0 + pull + kick, float(GROUND_Y - 8 - max(0.0, kick) * 0.35 + 2.0 * collapse))
    sole = (118.0 + pull + kick * 0.45, float(GROUND_Y))
    pts = [hands, crown, neck, chest, hip, knee, sole]

    thick = 11.0 * flat
    hw = [
        (7.0, 8.0),
        (9.0, 11.0),
        (thick + 1.0, thick + 2.0),
        (thick + 2.0, thick + 3.0),
        (thick + 1.0, thick + 2.0),
        (8.0, 9.0),
        (7.0, 8.0),
    ]
    if kind == "attack" and frame == 2:
        hw[0] = (9.0, 10.0)
        hw[1] = (11.0, 12.0)
        hw[2] = (thick + 3.0, thick + 2.0)
    if kind == "death":
        hw = [
            (max(4.5, a * (1.0 - 0.35 * (frame / 5.0))), max(4.5, b * (1.0 - 0.20 * (frame / 5.0))))
            for a, b in hw
        ]
    return pts, hw


def fall_dst(frame: int) -> tuple[list, list]:
    """Standing attack-one-leg joints → crawl pose, planted on y=121 by the end."""
    src_pts, src_hw = attack_joints()
    crawl_pts, crawl_hw = crawl_dst(0, "crawl")
    # Ease-in so early frames still read as standing/stagger.
    raw = frame / 5.0
    t = raw * raw * (3.0 - 2.0 * raw)  # smoothstep
    t = min(1.0, t * 1.02)
    pts = lerp_pts(src_pts, crawl_pts, t)
    hw = lerp_pts(src_hw, crawl_hw, t)
    # Pull the whole pose down so soles meet the ground line as t grows.
    # plant() will finish the job; this keeps hands reaching the pavement.
    extra_drop = 4.0 * t
    pts = [(x, y + extra_drop * 0.15) for x, y in pts]
    return pts, hw


def pose(src: np.ndarray, src_pts, src_hw, dst_pts, dst_hw, ground: int) -> np.ndarray:
    posed = spine_warp(src, src_pts, dst_pts, src_hw, dst_hw)
    posed = keep_main_silhouette(posed)
    posed = heal_gaps(posed)
    posed = plant(posed, ground)
    return shift_into_cell(posed)


def stain_hip_from_source(cell: np.ndarray, stump_xy: tuple[int, int], src_pts, dst_pts) -> np.ndarray:
    """Map the standing hip-stump into dest space and stain those pixels."""
    sx, sy = float(stump_xy[0]), float(stump_xy[1])
    # Find nearest source spine segment and carry the point along it.
    best_t = 0.0
    best_i = 0
    best_d = 1e18
    for i in range(len(src_pts) - 1):
        ax, ay = src_pts[i]
        bx, by = src_pts[i + 1]
        vx, vy = bx - ax, by - ay
        den = vx * vx + vy * vy
        t = 0.0 if den < 1e-6 else np.clip(((sx - ax) * vx + (sy - ay) * vy) / den, 0.0, 1.0)
        px, py = ax + t * vx, ay + t * vy
        d = (sx - px) ** 2 + (sy - py) ** 2
        if d < best_d:
            best_d = d
            best_i = i
            best_t = t
    ax, ay = dst_pts[best_i]
    bx, by = dst_pts[best_i + 1]
    dx = int(round(ax + best_t * (bx - ax)))
    dy = int(round(ay + best_t * (by - ay)))
    return stain_stump(cell, dx, dy, rx=4, ry=3)


def compose_leg_stun(idle_one: np.ndarray, stump: tuple[int, int]) -> list[np.ndarray]:
    """Standing one-leg hitch — hips drop, remaining shin stays planted."""
    frames: list[np.ndarray] = []
    drops = [0.0, 4.0, 9.0, 3.0]
    leans = [0.0, 3.0, 6.0, 2.0]
    backs = [0.0, 1.0, 2.0, 1.0]
    for drop, lean, back in zip(drops, leans, backs):
        if drop <= 0.1:
            cell = plant(idle_one.copy(), BASELINE)
        else:
            cell = pose_from_idle(idle_one, drop=drop, shin_back=back, lean=lean, ground=BASELINE)
        cell = stain_stump(cell, stump[0] - int(lean * 0.4), stump[1] + int(drop * 0.35), rx=3, ry=5)
        frames.append(shift_into_cell(cell))
    return frames


def compose_fall_down(
    idle_one: np.ndarray,
    idle_stump: tuple[int, int],
    atk_one: np.ndarray,
    atk_stump: tuple[int, int],
    crawl0: np.ndarray,
) -> list[np.ndarray]:
    """Standing one-leg stagger → hands out → stomach-down crawl pose.

    f0–f1 stay on the idle silhouette (connected fold). f2–f5 use the same
    attack-left warp as the crawl cycle so the remaining shoe and reaching
    hands never pop in at the last frame.
    """
    src_pts, src_hw = attack_joints()
    crawl_pts, crawl_hw = crawl_dst(0, "crawl")
    frames: list[np.ndarray] = [
        stain_stump(plant(idle_one.copy(), BASELINE), idle_stump[0], idle_stump[1], rx=3, ry=5),
        stain_stump(
            pose_from_idle(idle_one, drop=6, shin_back=2, lean=6, ground=BASELINE),
            idle_stump[0] - 2,
            idle_stump[1] + 4,
            rx=3,
            ry=5,
        ),
    ]
    for t, ground in ((0.32, BASELINE), (0.58, GROUND_Y), (0.80, GROUND_Y)):
        dst_pts = lerp_pts(src_pts, crawl_pts, t)
        dst_hw = lerp_pts(src_hw, crawl_hw, t)
        cell = pose(atk_one, src_pts, src_hw, dst_pts, dst_hw, ground)
        cell = stain_hip_from_source(cell, atk_stump, src_pts, dst_pts)
        frames.append(cell)
    frames.append(crawl0)
    return frames


def compose_crawl(atk_one: np.ndarray, stump: tuple[int, int], n: int, kind: str) -> list[np.ndarray]:
    src_pts, src_hw = attack_joints()
    frames: list[np.ndarray] = []
    for i in range(n):
        dst_pts, dst_hw = crawl_dst(i, kind)
        cell = pose(atk_one, src_pts, src_hw, dst_pts, dst_hw, GROUND_Y)
        cell = stain_hip_from_source(cell, stump, src_pts, dst_pts)
        frames.append(cell)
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
    paste(shifted, b, dx, dy)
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
        xor = aligned_xor(prev, fr) if prev is not None else 0
        ymax = int(np.nonzero(a)[0].max()) if a.any() else -1
        xmin = int(np.nonzero(a)[1].min()) if a.any() else -1
        print(
            f"  f{i} bbox={bb} opaque={int(a.sum())} comps={len(comps)} "
            f"white={int(white.sum())} bright_red={int(bright_red.sum())} "
            f"xor={xor} ymax={ymax} xmin={xmin}"
        )
        prev = fr


# ---------------------------------------------------------------------------
# Preview
# ---------------------------------------------------------------------------

def _cell_card(cell: np.ndarray, scale: int = 2) -> Image.Image:
    im = Image.fromarray(cell, "RGBA")
    bg = Image.new("RGBA", (CELL_W, CELL_H), (28, 22, 24, 255))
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
    """walk f0 + every redrawn crawl-set row, ground line y=121 marked."""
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
    canvas = Image.new(
        "RGBA",
        (cols * (cw + pad) + pad, len(rows_spec) * (ch + pad) + pad * 2 + 36),
        (18, 14, 16, 255),
    )
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
        font_sm = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 10)
    except OSError:
        font = ImageFont.load_default()
        font_sm = font

    labels = {
        0: ["walk f0"] + [f"stun {i}" for i in range(4)] + ["", ""],
        1: ["walk f0"] + [f"fall {i}" for i in range(6)],
        2: ["walk f0"] + [f"crawl {i}" for i in range(6)],
        3: ["walk f0"] + [f"atk {i}" for i in range(4)] + ["", ""],
        4: ["walk f0"] + [f"death {i}" for i in range(6)],
    }
    for r, (title, cells, color) in enumerate(rows_spec):
        y = pad + 22 + r * (ch + pad)
        draw.text((pad, y - 16), title, fill=color, font=font)
        for i, cell in enumerate(cells[:cols]):
            zoom = _cell_card(cell, scale)
            x = pad + i * (cw + pad)
            canvas.paste(zoom, (x, y))
            lab = labels[r][i] if i < len(labels[r]) else ""
            if lab:
                draw.text((x + 4, y + CELL_H * scale + 2), lab, fill=(200, 190, 170, 255), font=font_sm)

    draw.text(
        (pad, canvas.size[1] - 18),
        "green = baseline y=120    red = ground y=121    all LEFT-facing like walk f0    "
        "crawl_right / crawl_attack_right are horizontal mirrors    no striped stump disks",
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
    sheet_img = Image.open(SHEET_PATH).convert("RGBA")
    orig = np.array(sheet_img)
    standing = orig[: ORIG_ROWS * CELL_H, : SHEET_COLS * CELL_W].copy()

    idle = cell_at(standing, 2, 0)
    attack = cell_at(standing, 3, 0)

    idle_one, idle_stump = erase_one_standing_leg(idle, keep="front", hip_y=86)
    idle_one = stain_stump(idle_one, idle_stump[0], idle_stump[1], rx=3, ry=5)

    atk_one, atk_stump = erase_one_standing_leg(attack, keep="rear", hip_y=86)
    atk_one = stain_stump(atk_one, atk_stump[0], atk_stump[1], rx=4, ry=3)

    stun = compose_leg_stun(idle_one, idle_stump)
    crawl_left = compose_crawl(atk_one, atk_stump, 6, "crawl")
    fall = compose_fall_down(idle_one, idle_stump, atk_one, atk_stump, crawl_left[0])
    atk_left = compose_crawl(atk_one, atk_stump, 4, "attack")
    cdeath = compose_crawl(atk_one, atk_stump, 6, "death")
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
