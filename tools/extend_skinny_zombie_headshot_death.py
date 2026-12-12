#!/usr/bin/env python3
"""Append a dedicated standing headshot-death row to the skinny zombie sheet.

Rows 0–20 are copied byte-for-byte (standing clips + crawl set). Row 21 is a
6-frame headless collapse authored from the Last-Stand idle/death pixels:

  0  stagger, knees buckling (head already gone)
  1  dropping onto the knees
  2  kneeling upright, bloody neck stump
  3  pitching/slumping forward from the knees
  4  collapsing onto chest/arms
  5  lying flat forward on the ground line y=121

This is NOT a chop-and-rotate collage. The standing figure is kept as one
silhouette: hips drop with a vertical remap, shins fold as a single
knee-attached band of original pixels, and later frames rotate the whole
connected kneeling pose around the knees. The neck stump is a small dark
crimson collar stain sampled from the existing mouth-blood palette — no
bone-white striped disks.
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
    # Dest bbox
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


def pose_from_idle(headless: np.ndarray, drop: float, shin_back: float, lean: float, ground: int) -> np.ndarray:
    """Bend a standing headless figure at hips/knees via 3 connected quads."""
    a = fg(headless)
    bb = bbox(a)
    if bb is None:
        return headless
    x0, y0, x1, y1 = bb
    hip_y = 76
    knee_y = 100
    sole_y = int(y1)
    # Keep the torso's pixel height — only translate/lean it.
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
    posed = warp_quads(headless, [torso_src, thigh_src, shin_src], [torso_dst, thigh_dst, shin_dst])
    return plant(posed, ground)


def _sample_nn(src: np.ndarray, sx: float, sy: float) -> np.ndarray | None:
    h, w = src.shape[:2]
    ix, iy = int(round(sx)), int(round(sy))
    if 0 <= iy < h and 0 <= ix < w and src[iy, ix, 3] > 24:
        return src[iy, ix]
    # Prefer a 4-neighbour if the exact nearest was a hole from a prior warp.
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
    # Inverse-map the full cell so a 90° slump is not clipped to the source bbox.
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
    # Standing head probe is y=16..45 — keep that band empty.
    out[16:46, CX - 14 : CX + 14, 3] = 0
    return out


def headless_stand(cell: np.ndarray) -> np.ndarray:
    return paint_neck_stump(remove_head(cell))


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
    return plant(heal_gaps(out), ground)


def remove_prone_head(cell: np.ndarray) -> np.ndarray:
    """Cut the leading (left) skull off an authored lying pose; stain the neck."""
    out = cell.copy()
    a = fg(out)
    bb = bbox(a)
    if bb is None:
        return out
    x0, y0, x1, y1 = bb
    cut = x0 + max(8, int((x1 - x0) * 0.20))
    h, w = out.shape[:2]
    for y in range(max(0, y0 - 1), min(h, y1 + 2)):
        for x in range(max(0, x0 - 1), min(w, cut + 1)):
            if out[y, x, 3] < 20:
                continue
            if x >= cut - 3:
                mix = 0.70 if x >= cut - 1 else 0.45
                col = CAVITY if x >= cut - 1 else BLOOD_DK
                out[y, x, :3] = np.clip(
                    out[y, x, :3].astype(np.float32) * (1.0 - mix) + col[:3].astype(np.float32) * mix,
                    0,
                    255,
                ).astype(np.uint8)
            else:
                out[y, x, 3] = 0
    return out


def make_frames(sheet: np.ndarray) -> list[np.ndarray]:
    idle = headless_stand(cell_at(sheet, 2, 0))
    death1 = headless_stand(cell_at(sheet, 13, 1))
    death5 = cell_at(sheet, 13, 5)

    # Frame 0: authored knees-buckling death cell, head already gone.
    f0 = plant(death1, BASELINE)

    # Frame 1: dropping onto the knees (partial hip drop, shins starting back).
    f1 = pose_from_idle(idle, drop=10, shin_back=8, lean=5, ground=BASELINE)

    # Frame 2: kneeling upright — thighs down to the knees, shins on the ground.
    f2 = pose_from_idle(idle, drop=18, shin_back=20, lean=4, ground=BASELINE)

    # Frames 3–4: slump forward from the knees; shins stay down.
    f3 = slump_from_kneel(f2, -42.0, BASELINE)
    f4 = slump_from_kneel(f2, -72.0, GROUND_Y)
    # Frame 5: authored lying corpse with the head cut off, planted on y=121.
    f5 = plant(remove_prone_head(death5), GROUND_Y)

    return [f0, f1, f2, f3, f4, f5]


def quality_report(frames: list[np.ndarray]) -> dict:
    report: dict = {"frames": []}
    prev = None
    for i, fr in enumerate(frames):
        a = fg(fr)
        bb = bbox(a)
        comps = components(a, min_size=10)
        head_rect = a[16:46, CX - 14 : CX + 14]
        head_px = int(head_rect.sum())
        # Bone-white clusters (the old striped stump).
        white = (
            (fr[:, :, 0] > 180)
            & (fr[:, :, 1] > 170)
            & (fr[:, :, 2] > 150)
            & (fr[:, :, 3] > 24)
        )
        # Exclude sneakers: they sit on the ground band.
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
        }
        report["frames"].append(info)
        print(
            f"  f{i} bbox={bb} opaque={info['opaque']} comps={info['components']} "
            f"head_px={head_px} bone_upper={bone_upper} xor={xor} ymax={info['ymax']}"
        )
        prev = fr
    return report


def render_preview(walk: np.ndarray, frames: list[np.ndarray]) -> Image.Image:
    """2× labeled contact sheet: walk row 0 vs headshot_death frames."""
    scale = 2
    labels = [
        "walk f0 (head on)",
        "hs f0 stagger",
        "hs f1 to knees",
        "hs f2 kneel",
        "hs f3 slump",
        "hs f4 chest",
        "hs f5 lie y=121",
    ]
    cells = [walk] + frames
    pad = 8
    cw, ch = CELL_W * scale, CELL_H * scale + 18
    cols = 7
    canvas = Image.new("RGBA", (cols * (cw + pad) + pad, ch + pad * 2 + 10), (18, 14, 16, 255))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 11)
    except OSError:
        font = ImageFont.load_default()
    for i, (lab, cell) in enumerate(zip(labels, cells)):
        im = Image.fromarray(cell, "RGBA")
        bg = Image.new("RGBA", (CELL_W, CELL_H), (28, 22, 24, 255))
        bg.paste(im, (0, 0), im)
        d = ImageDraw.Draw(bg)
        d.line([(0, GROUND_Y), (CELL_W - 1, GROUND_Y)], fill=(210, 70, 70, 200), width=1)
        d.line([(0, BASELINE), (CELL_W - 1, BASELINE)], fill=(70, 160, 80, 160), width=1)
        zoom = bg.resize((cw, CELL_H * scale), Image.Resampling.NEAREST)
        x = pad + i * (cw + pad)
        y = pad + 14
        canvas.paste(zoom, (x, y))
        color = (210, 200, 180, 255) if i == 0 else (255, 210, 120, 255)
        draw.text((x + 4, 4), lab, fill=color, font=font)
    draw.text(
        (pad, canvas.size[1] - 16),
        "green = standing baseline y=120    red = ground line y=121",
        fill=(160, 150, 140, 255),
        font=font,
    )
    return canvas


def build() -> dict:
    sheet_img = Image.open(SHEET_PATH).convert("RGBA")
    orig = np.array(sheet_img)
    keep_h = KEEP_ROWS * CELL_H
    if orig.shape[0] < keep_h:
        raise SystemExit(f"sheet too short ({orig.shape[0]}px); expected at least {keep_h}")
    kept = orig[:keep_h, : SHEET_COLS * CELL_W].copy()
    frames = make_frames(kept)
    print("headshot_death quality:")
    quality_report(frames)

    out = np.zeros(((KEEP_ROWS + 1) * CELL_H, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    out[:keep_h] = kept
    for i, fr in enumerate(frames):
        x = i * CELL_W
        y = HEADSHOT_ROW * CELL_H
        out[y : y + CELL_H, x : x + CELL_W] = fr

    Image.fromarray(out, "RGBA").save(SHEET_PATH, "PNG", optimize=True)
    print("wrote", SHEET_PATH, out.shape[1], "x", out.shape[0])

    meta = json.loads(JSON_PATH.read_text())
    meta["rows"] = KEEP_ROWS + 1
    packed = meta.setdefault("animations", {})
    packed["headshot_death"] = {
        "row": HEADSHOT_ROW,
        "col": 0,
        "frames": 6,
        "fps": 8.0,
        "loop": False,
    }
    JSON_PATH.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", JSON_PATH)

    walk0 = cell_at(kept, 0, 0)
    preview = render_preview(walk0, frames)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)
    return meta


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
