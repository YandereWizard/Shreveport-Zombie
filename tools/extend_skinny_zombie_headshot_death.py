#!/usr/bin/env python3
"""Append standing headshot-death rows to the skinny zombie sheet.

Rows 0–20 are copied byte-for-byte (standing clips + crawl set). Two 6-frame
LEFT-facing collapse rows (matching walk f0) are authored from idle pixels:

  Row 21  headshot_death          HIGH OVERKILL — fully headless from frame 0
  Row 22  headshot_death_partial  LOW OVERKILL  — back/top chunk of the head
                                  blown out; remaining skull stays attached

Shared motion (both rows, consistent LEFT facing):

  0  stagger, knees buckling
  1  dropping onto the knees
  2  kneeling upright
  3  pitching/slumping forward from the knees (toward -X)
  4  collapsing onto chest/arms
  5  lying face-down on the ground line y=121 (stump/head left, legs right)

This is NOT a chop-and-rotate collage. The standing figure is kept as one
silhouette: hips drop with a vertical remap, shins fold as a single
knee-attached band of original pixels, and later frames rotate the whole
connected kneeling pose around the knees. Wounds stain existing pixels —
no bone-white striped disks. death_1 / death_5 are RIGHT-facing / supine
and are never used as sources.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHEET_PATH = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
JSON_PATH = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
PREVIEW_PATH = Path("/opt/cursor/artifacts/headshot_death_preview.png")

CELL_W = 146
CELL_H = 128
BASELINE = 120
GROUND_Y = 121
KEEP_ROWS = 21
HEADSHOT_ROW = 21
PARTIAL_ROW = 22
SHEET_COLS = 6
CX = 73

# Dark crimson sampled toward the existing mouth-blood / shadow palette.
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


def heal_gaps(cell: np.ndarray) -> np.ndarray:
    """Fill 1px holes so rotation/fold never leaves a floating crack."""
    out = cell.copy()
    a = fg(out)
    h, w = a.shape
    fill_y, fill_x = [], []
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if a[y, x]:
                continue
            n = int(a[y - 1, x]) + int(a[y + 1, x]) + int(a[y, x - 1]) + int(a[y, x + 1])
            if n >= 2:
                fill_y.append(y)
                fill_x.append(x)
    for y, x in zip(fill_y, fill_x):
        neigh = []
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            if out[y + dy, x + dx, 3] > 24:
                neigh.append(out[y + dy, x + dx])
        if neigh:
            out[y, x] = np.mean(neigh, axis=0).astype(np.uint8)
            out[y, x, 3] = 255
    return out


def shift_into_cell(cell: np.ndarray, pad: int = 4) -> np.ndarray:
    """Nudge a silhouette off the left/right cell edge after a deep slump."""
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


def _barycentric(p: np.ndarray, a: np.ndarray, b: np.ndarray, c: np.ndarray) -> tuple[float, float, float] | None:
    v0 = b - a
    v1 = c - a
    v2 = p - a
    den = v0[0] * v1[1] - v1[0] * v0[1]
    if abs(den) < 1e-6:
        return None
    u = (v2[0] * v1[1] - v1[0] * v2[1]) / den  # weight of b
    v = (v0[0] * v2[1] - v2[0] * v0[1]) / den  # weight of c
    w = 1.0 - u - v  # weight of a
    return w, u, v


def _quad_tris(q: np.ndarray) -> list[tuple[np.ndarray, np.ndarray, np.ndarray]]:
    """q is 4x2: TL, TR, BR, BL."""
    return [(q[0], q[1], q[2]), (q[0], q[2], q[3])]


def warp_quads(src: np.ndarray, src_quads: list[np.ndarray], dst_quads: list[np.ndarray]) -> np.ndarray:
    """Inverse-map destination pixels through matching source/dest quads.

    Shared quad edges stay shared, so torso/thighs/shins cannot come apart.
    """
    out = empty_cell()
    pairs = []
    for sq, dq in zip(src_quads, dst_quads):
        st = _quad_tris(np.asarray(sq, dtype=np.float64))
        dt = _quad_tris(np.asarray(dq, dtype=np.float64))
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
                ix, iy = int(round(sx)), int(round(sy))
                if 0 <= iy < CELL_H and 0 <= ix < CELL_W and src[iy, ix, 3] > 24:
                    out[y, x] = src[iy, ix]
                break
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


def collar_y(cell: np.ndarray) -> int:
    """First row of the white tank (bright cloth) — stump sits just above it."""
    a = fg(cell)
    for y in range(20, 90):
        xs = np.where(a[y])[0]
        if xs.size < 6:
            continue
        pix = cell[y, xs]
        bright = (pix[:, 0] > 150) & (pix[:, 1] > 135) & (pix[:, 2] > 115)
        if int(bright.sum()) >= 4:
            return y
    return 50


def _is_tank_pixel(p: np.ndarray) -> bool:
    return int(p[3]) > 24 and int(p[0]) > 150 and int(p[1]) > 135 and int(p[2]) > 115


def remove_head(cell: np.ndarray) -> np.ndarray:
    """Flood from the crown down to the tank collar so shoulders/straps stay."""
    from collections import deque

    out = cell.copy()
    cy = collar_y(out)
    a = fg(out)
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
        if _is_tank_pixel(out[y, x]):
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
    """Stain the cut collar with dark crimson. Never paint a floating disk."""
    out = cell.copy()
    a = fg(out)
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
        for x in range(max(0, cx - 6), min(w, cx + 7)):
            if out[y, x, 3] < 20:
                continue
            t = (y - top) / 4.0
            if t < 0.35:
                col = CAVITY
                mix = 0.85
            elif t < 0.7:
                col = BLOOD_DK
                mix = 0.65
            else:
                col = RIM
                mix = 0.40
            out[y, x, :3] = np.clip(
                out[y, x, :3].astype(np.float32) * (1.0 - mix) + col[:3].astype(np.float32) * mix,
                0,
                255,
            ).astype(np.uint8)
    for i in range(6):
        x = cx + (0 if i % 2 == 0 else -1)
        y = top + 3 + i
        if 0 <= x < w and 0 <= y < h and out[y, x, 3] > 20:
            mix = 0.45 if i < 3 else 0.25
            out[y, x, :3] = np.clip(
                out[y, x, :3].astype(np.float32) * (1.0 - mix) + BLOOD[:3].astype(np.float32) * mix,
                0,
                255,
            ).astype(np.uint8)
    # Standing head probe is y=16..45 — keep that band empty on the full-obliteration row.
    out[16:46, CX - 14 : CX + 14, 3] = 0
    return out


def headless_stand(cell: np.ndarray) -> np.ndarray:
    return paint_neck_stump(remove_head(cell))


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


def blow_head_chunk(cell: np.ndarray) -> np.ndarray:
    """Blow out a back/top chunk of a LEFT-facing skull; keep face/jaw attached.

    Idle/walk face -X, so the face is the left of the head blob and the back
    of the skull sits toward +X. The wound is the crown + rear-upper quadrant
    with a dark crimson cavity — not a striped disk, not a fully missing head.
    """
    out = cell.copy()
    a = fg(out)
    if not a.any():
        return out
    cy = collar_y(out)
    ys, xs = np.nonzero(a)
    top = int(ys.min())
    head = np.zeros_like(a)
    head[top:cy, :] = a[top:cy, :]
    hb = bbox(head)
    if hb is None:
        return out
    x0, y0, x1, y1 = hb
    # Crown / back of the skull: upper 40% of head, toward the rear (+X).
    hx = int(round(x0 + (x1 - x0) * 0.62))
    hy = int(round(y0 + (y1 - y0) * 0.28))
    rx, ry = 6.4, 5.6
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
                _stain(out, x, y, col, mix)
    # Blood sheet on the remaining crown / down the back of the neck.
    for i in range(7):
        _stain(out, hx - 1, hy + 4 + i, BLOOD if i < 4 else BLOOD_DK, 0.55 if i < 3 else 0.30)
        _stain(out, hx, hy + 5 + i, BLOOD_DK, 0.40)
    return out


def partial_stand(cell: np.ndarray) -> np.ndarray:
    return blow_head_chunk(cell)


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
    """Pitch only the torso/thighs forward; shins stay planted behind the knees."""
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


def make_sequence(posed_src: np.ndarray) -> list[np.ndarray]:
    """Shared LEFT-facing kneel → forward slump → face-down lie."""
    f0 = pose_from_idle(posed_src, drop=6, shin_back=4, lean=6, ground=BASELINE)
    f1 = pose_from_idle(posed_src, drop=10, shin_back=8, lean=5, ground=BASELINE)
    f2 = pose_from_idle(posed_src, drop=18, shin_back=20, lean=4, ground=BASELINE)
    f3 = slump_from_kneel(f2, -42.0, BASELINE)
    f4 = slump_from_kneel(f2, -72.0, GROUND_Y)
    f5 = slump_from_kneel(f2, -90.0, GROUND_Y)
    return [f0, f1, f2, f3, f4, f5]


def quality_report(label: str, frames: list[np.ndarray]) -> dict:
    report: dict = {"frames": []}
    prev = None
    print(f"{label} quality:")
    for i, fr in enumerate(frames):
        a = fg(fr)
        bb = bbox(a)
        comps = components(a, min_size=10)
        head_rect = a[16:46, CX - 14 : CX + 14]
        head_px = int(head_rect.sum())
        white = (
            (fr[:, :, 0] > 180)
            & (fr[:, :, 1] > 170)
            & (fr[:, :, 2] > 150)
            & (fr[:, :, 3] > 24)
        )
        bone_upper = int(white[: BASELINE - 12].sum())
        xor = 0
        if prev is not None:
            xor = int((fg(prev) != a).sum())
        info = {
            "i": i,
            "bbox": bb,
            "opaque": int(a.sum()),
            "components": len(comps),
            "head_px": head_px,
            "bone_upper": bone_upper,
            "xor_prev": xor,
            "ymax": int(np.nonzero(a)[0].max()) if a.any() else -1,
            "xmin": int(np.nonzero(a)[1].min()) if a.any() else -1,
        }
        report["frames"].append(info)
        print(
            f"  f{i} bbox={bb} opaque={info['opaque']} comps={info['components']} "
            f"head_px={head_px} bone_upper={bone_upper} xor={xor} ymax={info['ymax']}"
        )
        prev = fr
    return report


def _cell_card(cell: np.ndarray, scale: int = 2) -> Image.Image:
    im = Image.fromarray(cell, "RGBA")
    bg = Image.new("RGBA", (CELL_W, CELL_H), (28, 22, 24, 255))
    bg.paste(im, (0, 0), im)
    d = ImageDraw.Draw(bg)
    d.line([(0, GROUND_Y), (CELL_W - 1, GROUND_Y)], fill=(210, 70, 70, 200), width=1)
    d.line([(0, BASELINE), (CELL_W - 1, BASELINE)], fill=(70, 160, 80, 160), width=1)
    return bg.resize((CELL_W * scale, CELL_H * scale), Image.Resampling.NEAREST)


def render_preview(walk: np.ndarray, full: list[np.ndarray], partial: list[np.ndarray]) -> Image.Image:
    """2× stacked contact sheet: walk f0 + HIGH OVERKILL row + LOW OVERKILL row."""
    scale = 2
    pad = 8
    cw, ch = CELL_W * scale, CELL_H * scale + 18
    cols = 7
    rows = 2
    canvas = Image.new(
        "RGBA",
        (cols * (cw + pad) + pad, rows * (ch + pad) + pad * 2 + 28),
        (18, 14, 16, 255),
    )
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 11)
    except OSError:
        font = ImageFont.load_default()

    high_labels = [
        "walk f0 (LEFT)",
        "HIGH f0 stagger",
        "HIGH f1 to knees",
        "HIGH f2 kneel",
        "HIGH f3 slump",
        "HIGH f4 chest",
        "HIGH f5 lie y=121",
    ]
    low_labels = [
        "walk f0 (LEFT)",
        "LOW f0 stagger",
        "LOW f1 to knees",
        "LOW f2 kneel",
        "LOW f3 slump",
        "LOW f4 chest",
        "LOW f5 lie y=121",
    ]
    high_cells = [walk] + full
    low_cells = [walk] + partial
    for row, (labels, cells, color) in enumerate(
        (
            (high_labels, high_cells, (255, 210, 120, 255)),
            (low_labels, low_cells, (180, 210, 255, 255)),
        )
    ):
        for i, (lab, cell) in enumerate(zip(labels, cells)):
            zoom = _cell_card(cell, scale)
            x = pad + i * (cw + pad)
            y = pad + 16 + row * (ch + pad)
            canvas.paste(zoom, (x, y))
            lab_color = (210, 200, 180, 255) if i == 0 else color
            draw.text((x + 4, y - 14), lab, fill=lab_color, font=font)

    draw.text(
        (pad, canvas.size[1] - 16),
        "HIGH OVERKILL = fully headless    LOW OVERKILL = partial head wound    "
        "green = baseline y=120    red = ground y=121    both rows face LEFT like walk f0",
        fill=(160, 150, 140, 255),
        font=font,
    )
    return canvas


def build() -> dict:
    if JSON_PATH.exists():
        existing = json.loads(JSON_PATH.read_text())
        if str(existing.get("source", {}).get("pack", "")) == "bold_ink_plates":
            print("skip headshot extend: skinny sheet already packed from bold-ink plates")
            return existing
    sheet_img = Image.open(SHEET_PATH).convert("RGBA")
    orig = np.array(sheet_img)
    keep_h = KEEP_ROWS * CELL_H
    if orig.shape[0] < keep_h:
        raise SystemExit(f"sheet too short ({orig.shape[0]}px); expected at least {keep_h}")
    kept = orig[:keep_h, : SHEET_COLS * CELL_W].copy()
    idle = cell_at(kept, 2, 0)

    full = make_sequence(headless_stand(idle))
    partial = make_sequence(partial_stand(idle))
    quality_report("headshot_death (HIGH OVERKILL, headless)", full)
    quality_report("headshot_death_partial (LOW OVERKILL, chunk)", partial)

    out = np.zeros(((KEEP_ROWS + 2) * CELL_H, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    out[:keep_h] = kept
    for i, fr in enumerate(full):
        x = i * CELL_W
        y = HEADSHOT_ROW * CELL_H
        out[y : y + CELL_H, x : x + CELL_W] = fr
    for i, fr in enumerate(partial):
        x = i * CELL_W
        y = PARTIAL_ROW * CELL_H
        out[y : y + CELL_H, x : x + CELL_W] = fr

    Image.fromarray(out, "RGBA").save(SHEET_PATH, "PNG", optimize=True)
    print("wrote", SHEET_PATH, out.shape[1], "x", out.shape[0])

    meta = json.loads(JSON_PATH.read_text())
    meta["rows"] = KEEP_ROWS + 2
    packed = meta.setdefault("animations", {})
    packed["headshot_death"] = {
        "row": HEADSHOT_ROW,
        "col": 0,
        "frames": 6,
        "fps": 8.0,
        "loop": False,
    }
    packed["headshot_death_partial"] = {
        "row": PARTIAL_ROW,
        "col": 0,
        "frames": 6,
        "fps": 8.0,
        "loop": False,
    }
    JSON_PATH.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", JSON_PATH)

    walk0 = cell_at(kept, 0, 0)
    preview = render_preview(walk0, full, partial)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)
    return meta


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
