#!/usr/bin/env python3
"""Paint a weathered hoodie onto every skinny-zombie frame.

The hoodie skinny variant shares the exact skinny cell grid, animation names,
frame counts, fps, baseline, scale, and hitboxes. Each authored skinny pose is
kept; only clothing is replaced (faded charcoal pullover, hood up, torn cuffs,
blood, grime). Interior holes and chroma-key green fringe are stripped.

Writes:
  assets/sprites/zombies/hoodie_skinny_zombie_sheet.png
  assets/sprites/zombies/hoodie_skinny_zombie_sheet.json
  /opt/cursor/artifacts/hoodie_skinny_zombie_sheet_preview.png
"""
from __future__ import annotations

import json
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SKINNY_PNG = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
SKINNY_JSON = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
OUT_DIR = ROOT / "assets" / "sprites" / "zombies"
PREVIEW_PATH = Path("/opt/cursor/artifacts/hoodie_skinny_zombie_sheet_preview.png")

CELL_W = 146
CELL_H = 128
BASELINE = 120
TARGET_STANDING = 96
SHEET_COLS = 6
ALPHA_CUT = 24

HOODIE_SHADOW = np.array([30, 33, 38], dtype=np.float32)
HOODIE_BASE = np.array([46, 50, 56], dtype=np.float32)
HOODIE_MID = np.array([58, 63, 70], dtype=np.float32)
HOODIE_HIGH = np.array([74, 80, 88], dtype=np.float32)
HOODIE_SEAM = np.array([22, 24, 28], dtype=np.float32)
DIRT = np.array([52, 46, 38], dtype=np.float32)
BLOOD = np.array([86, 20, 16], dtype=np.float32)
BLOOD_DK = np.array([52, 10, 8], dtype=np.float32)
CORD = np.array([176, 168, 148], dtype=np.float32)
TEAR_LINING = np.array([40, 32, 30], dtype=np.float32)


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def hash_noise(x: int, y: int, seed: int = 17) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177
    n = (n ^ (n >> 16)) & 0xFFFFFFFF
    return (n & 0xFF) / 255.0


def label_mask(mask: np.ndarray) -> tuple[np.ndarray, dict[int, list[tuple[int, int]]]]:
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


def dilate(mask: np.ndarray, r: int) -> np.ndarray:
    if r <= 0:
        return mask.copy()
    out = mask.copy()
    h, w = mask.shape
    ys, xs = np.nonzero(mask)
    for y, x in zip(ys.tolist(), xs.tolist()):
        y0, y1 = max(0, y - r), min(h, y + r + 1)
        x0, x1 = max(0, x - r), min(w, x + r + 1)
        out[y0:y1, x0:x1] = True
    return out


def erode(mask: np.ndarray, r: int) -> np.ndarray:
    if r <= 0:
        return mask.copy()
    return ~dilate(~mask, r)


def bbox_of(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.nonzero(mask)
    if ys.size == 0:
        return None
    return int(ys.min()), int(xs.min()), int(ys.max()), int(xs.max())


def green_fringe_count(rgba: np.ndarray) -> int:
    a = rgba[:, :, 3]
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    chroma = (a > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    return int(chroma.sum())


def strip_green_fringe(rgba: np.ndarray) -> np.ndarray:
    out = rgba.copy()
    r = out[:, :, 0].astype(np.int16)
    g = out[:, :, 1].astype(np.int16)
    b = out[:, :, 2].astype(np.int16)
    a = out[:, :, 3]
    fringe = (a > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    out[fringe] = 0
    # Despill leftover green-leaning edge pixels.
    edge = (a > 0) & (g > np.maximum(r, b) + 12) & (g > 90)
    if edge.any():
        g2 = np.minimum(g.astype(np.int16), np.maximum(r, b).astype(np.int16) + 4)
        out[:, :, 1] = np.where(edge, np.clip(g2, 0, 255).astype(np.uint8), out[:, :, 1])
    return out


def fill_interior_holes(rgba: np.ndarray) -> tuple[np.ndarray, int]:
    """Fill transparent pixels not reachable from the cell border."""
    h, w = rgba.shape[:2]
    opaque = rgba[:, :, 3] > ALPHA_CUT
    reachable = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if not opaque[0, x]:
            reachable[0, x] = True
            q.append((0, x))
        if not opaque[h - 1, x]:
            reachable[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if not opaque[y, 0]:
            reachable[y, 0] = True
            q.append((y, 0))
        if not opaque[y, w - 1]:
            reachable[y, w - 1] = True
            q.append((y, w - 1))
    while q:
        y, x = q.popleft()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not reachable[ny, nx] and not opaque[ny, nx]:
                reachable[ny, nx] = True
                q.append((ny, nx))
    holes = ~opaque & ~reachable
    n = int(holes.sum())
    if n == 0:
        return rgba, 0
    out = rgba.copy()
    # Neighbor mean fill so holes pick up surrounding fabric, never green.
    ys, xs = np.nonzero(holes)
    for y, x in zip(ys.tolist(), xs.tolist()):
        acc = np.zeros(3, dtype=np.float32)
        wsum = 0.0
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and opaque[ny, nx]:
                    acc += out[ny, nx, :3].astype(np.float32)
                    wsum += 1.0
        if wsum <= 0:
            acc = HOODIE_BASE.copy()
            wsum = 1.0
        col = np.clip(acc / wsum, 0, 255).astype(np.uint8)
        out[y, x, 0] = col[0]
        out[y, x, 1] = col[1]
        out[y, x, 2] = col[2]
        out[y, x, 3] = 255
    return out, n


def count_interior_holes(rgba: np.ndarray) -> int:
    h, w = rgba.shape[:2]
    opaque = rgba[:, :, 3] > ALPHA_CUT
    reachable = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if not opaque[0, x]:
            reachable[0, x] = True
            q.append((0, x))
        if not opaque[h - 1, x]:
            reachable[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if not opaque[y, 0]:
            reachable[y, 0] = True
            q.append((y, 0))
        if not opaque[y, w - 1]:
            reachable[y, w - 1] = True
            q.append((y, w - 1))
    while q:
        y, x = q.popleft()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not reachable[ny, nx] and not opaque[ny, nx]:
                reachable[ny, nx] = True
                q.append((ny, nx))
    return int((~opaque & ~reachable).sum())


def hoodie_color(x: int, y: int, luma: float, seed: int = 3) -> np.ndarray:
    # Original tank luma only drives cool charcoal shading — never warmth.
    t = 0.22 + 0.55 * float(np.clip((luma - 110.0) / 90.0, 0.0, 1.0))
    n = hash_noise(x, y, seed)
    n2 = hash_noise(x + 9, y * 3, seed + 4)
    grain = (n - 0.5) * 10.0 + (n2 - 0.5) * 6.0
    if int(x * 1.1 + y * 0.35 + n * 4) % 7 == 0:
        grain -= 7.0
    col = HOODIE_SHADOW * (1.0 - t) + HOODIE_MID * t
    col = col * 0.62 + HOODIE_BASE * 0.38 + grain
    if n > 0.94 and n2 > 0.62:
        col = col * 0.62 + BLOOD * 0.38
    elif n < 0.07 and n2 < 0.35:
        col = col * 0.78 + DIRT * 0.22
    # Clamp toward cool slate so beige tank lighting cannot go maroon.
    col[0] = min(col[0], col[2] + 4.0)
    col[1] = min(max(col[1], col[2] - 6.0), col[2] + 6.0)
    return np.clip(col, 0, 255)


def classify(cell: np.ndarray) -> dict[str, np.ndarray]:
    r = cell[:, :, 0].astype(np.float32)
    g = cell[:, :, 1].astype(np.float32)
    b = cell[:, :, 2].astype(np.float32)
    a = cell[:, :, 3]
    luma = 0.3 * r + 0.59 * g + 0.11 * b
    chroma = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
    opaque = a > ALPHA_CUT
    jeans = opaque & (b > r + 3) & (b >= g - 8) & (luma < 155) & (luma > 32)
    light = opaque & (luma > 138) & (chroma < 62)
    tank = np.zeros_like(opaque)
    shoes = np.zeros_like(opaque)
    labels, comps = label_mask(light)
    sil = bbox_of(opaque)
    if comps and sil is not None:
        sy0, sx0, sy1, sx1 = sil
        scy = (sy0 + sy1) * 0.5
        scx = (sx0 + sx1) * 0.5
        tank_ids = []
        shoe_ids = []
        for lid, pix in comps.items():
            ys = [p[0] for p in pix]
            xs = [p[1] for p in pix]
            cy, cx = float(np.mean(ys)), float(np.mean(xs))
            area = float(len(pix))
            near_baseline = cy >= BASELINE - 14
            near_sil_bottom = cy >= sy1 - 12
            far_from_center = ((cy - scy) ** 2 + (cx - scx) ** 2) ** 0.5 > 28
            if near_baseline or (near_sil_bottom and area < 160) or (far_from_center and area < 50 and near_sil_bottom):
                shoe_ids.append(lid)
            else:
                tank_ids.append(lid)
        if not tank_ids and shoe_ids:
            # Fall back: largest light blob is cloth, rest are shoes.
            biggest = max(shoe_ids, key=lambda i: len(comps[i]))
            tank_ids = [biggest]
            shoe_ids = [i for i in shoe_ids if i != biggest]
        for lid in tank_ids:
            tank |= labels == lid
        for lid in shoe_ids:
            shoes |= labels == lid
    # Absorb blood / stained cloth that is attached to the tank so injured
    # frames do not keep a cream tank-top under the gore.
    if tank.any():
        allow = opaque & ~jeans & ~shoes
        grown = tank.copy()
        q: deque[tuple[int, int]] = deque(list(zip(*np.nonzero(tank))))
        h, w = tank.shape
        start_n = int(tank.sum())
        while q:
            if int(grown.sum()) > start_n + 220:
                break
            y, x = q.popleft()
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                ny, nx = y + dy, x + dx
                if not (0 <= ny < h and 0 <= nx < w) or grown[ny, nx] or not allow[ny, nx]:
                    continue
                rr, gg, bb = r[ny, nx], g[ny, nx], b[ny, nx]
                lu = luma[ny, nx]
                ch = chroma[ny, nx]
                stained = (rr > gg + 20 and rr > bb + 18) or (lu > 132 and ch < 58)
                if not stained:
                    continue
                grown[ny, nx] = True
                q.append((ny, nx))
        tank = grown
        shoes &= ~tank
    # Skin: mid luma, low-mid chroma, not jeans/tank/shoes.
    skin = (
        opaque
        & ~jeans
        & ~tank
        & ~shoes
        & (luma > 68)
        & (luma < 170)
        & (chroma < 85)
        & (g >= b - 8)
    )
    blood = opaque & (r > 95) & (r > g + 28) & (r > b + 28) & (luma < 150)
    return {
        "opaque": opaque,
        "jeans": jeans,
        "tank": tank,
        "shoes": shoes,
        "skin": skin,
        "blood": blood,
        "luma": luma,
        "r": r,
        "g": g,
        "b": b,
    }


def facing_from_name(name: str, masks: dict[str, np.ndarray]) -> int:
    if name.endswith("_left") or "left" in name:
        return -1
    if name.endswith("_right") or "right" in name:
        return 1
    tank = masks["tank"]
    skin = masks["skin"]
    bb = bbox_of(tank)
    if bb is None:
        return 1
    _y0, x0, _y1, x1 = bb
    cx = (x0 + x1) * 0.5
    head = skin & (np.arange(CELL_H)[:, None] < (bb[0] + 18))
    if not head.any():
        return 1
    hxs = np.nonzero(head)[1]
    return 1 if float(hxs.mean()) >= cx else -1


def head_mask(masks: dict[str, np.ndarray]) -> np.ndarray:
    skin = masks["skin"]
    tank = masks["tank"]
    opaque = masks["opaque"]
    if not skin.any():
        return np.zeros_like(opaque)
    labels, comps = label_mask(skin)
    if not comps:
        return np.zeros_like(opaque)
    tank_d = dilate(tank, 3) if tank.any() else opaque
    tbb = bbox_of(tank)
    best_id = None
    best_score = -1e9
    for lid, pix in comps.items():
        ys = [p[0] for p in pix]
        xs = [p[1] for p in pix]
        cy, cx = float(np.mean(ys)), float(np.mean(xs))
        touches = False
        for y, x in pix:
            if tank_d[y, x]:
                touches = True
                break
        # Prefer the skin blob sitting on the neck (top of tank).
        score = -cy * 2.0 + (40.0 if touches else 0.0)
        if tbb is not None:
            score += max(0.0, (tbb[0] + 8) - cy)
        if len(pix) < 8:
            score -= 50
        if score > best_score:
            best_score = score
            best_id = lid
    if best_id is None:
        return np.zeros_like(opaque)
    return labels == best_id


def paint_hoodie(cell: np.ndarray, anim: str) -> np.ndarray:
    if int((cell[:, :, 3] > ALPHA_CUT).sum()) < 40:
        return cell.copy()
    masks = classify(cell)
    out = cell.copy()
    tank = masks["tank"]
    skin = masks["skin"]
    jeans = masks["jeans"]
    blood = masks["blood"]
    luma = masks["luma"]
    opaque = masks["opaque"]
    facing = facing_from_name(anim, masks)
    head = head_mask(masks)
    is_headless = "headshot_death" in anim and head.sum() < 12
    is_crawl = anim.startswith("crawl")
    is_down = anim in ("death", "fall", "fall_down", "leg_stun") or is_crawl or "headshot" in anim

    original = cell.copy()
    hy = np.arange(CELL_H)[:, None]
    hx = np.arange(CELL_W)[None, :]

    # Face stays the original painted head on the facing side.
    face = np.zeros_like(opaque)
    if head.any() and not is_headless:
        hbb = bbox_of(head)
        if hbb is not None:
            hcx = (hbb[1] + hbb[3]) * 0.5
            if facing > 0:
                face = head & (hx >= hcx - 1.0)
            else:
                face = head & (hx <= hcx + 1.0)

    # 1. Recolor tank-top -> cool charcoal hoodie. Keep only true blood stains.
    if tank.any():
        ys, xs = np.nonzero(tank)
        for y, x in zip(ys.tolist(), xs.tolist()):
            col = hoodie_color(x, y, float(luma[y, x]), seed=11)
            if blood[y, x]:
                col = col * 0.55 + BLOOD * 0.45
            out[y, x, :3] = col.astype(np.uint8)
            out[y, x, 3] = max(out[y, x, 3], 255)

    # 2. Slight torso bulk (hoodie is thicker than a tank). Fill 1px dilation.
    if tank.any():
        bulk = dilate(tank, 1) & ~opaque & ~jeans & ~face
        ys, xs = np.nonzero(bulk)
        for y, x in zip(ys.tolist(), xs.tolist()):
            col = hoodie_color(x, y, 110.0, seed=8)
            out[y, x, :3] = col.astype(np.uint8)
            out[y, x, 3] = 255
        opaque = out[:, :, 3] > ALPHA_CUT

    # 3. Sleeves: skin near the tank that is not the head.
    arm_skin = skin & ~head
    sleeve = np.zeros_like(opaque)
    tcx = CELL_W * 0.5
    tcy = CELL_H * 0.5
    if tank.any() and arm_skin.any():
        near = dilate(tank, 13 if not is_down else 10)
        sleeve = arm_skin & near
        labels, comps = label_mask(arm_skin)
        tbb = bbox_of(tank)
        tcx = (tbb[1] + tbb[3]) * 0.5 if tbb else CELL_W * 0.5
        tcy = (tbb[0] + tbb[2]) * 0.5 if tbb else CELL_H * 0.5
        for _lid, pix in comps.items():
            dists = [((p[0] - tcy) ** 2 + (p[1] - tcx) ** 2) ** 0.5 for p in pix]
            if not dists:
                continue
            mx = max(dists)
            if mx < 6:
                continue
            cut = mx * 0.78
            for (y, x), d in zip(pix, dists):
                if d >= cut:
                    sleeve[y, x] = False
        ys, xs = np.nonzero(sleeve)
        for y, x in zip(ys.tolist(), xs.tolist()):
            col = hoodie_color(x, y, float(luma[y, x]) * 0.85, seed=19)
            if blood[y, x]:
                col = col * 0.55 + BLOOD * 0.45
            out[y, x, :3] = col.astype(np.uint8)
            out[y, x, 3] = 255

        hand = arm_skin & ~sleeve
        cuff = dilate(sleeve, 1) & dilate(hand, 1)
        ys, xs = np.nonzero(cuff)
        for y, x in zip(ys.tolist(), xs.tolist()):
            n = hash_noise(x, y, 41)
            col = TEAR_LINING if n > 0.45 else HOODIE_SEAM
            if n > 0.82:
                col = BLOOD_DK
            out[y, x, :3] = col.astype(np.uint8)
            out[y, x, 3] = 255

        if sleeve.any() and hash_noise(int(tcx), int(tcy), 5) > 0.2:
            sys_, sxs = np.nonzero(sleeve)
            if sys_.size:
                iy = int(np.percentile(sys_, 55))
                close = np.abs(sys_ - iy) < 3
                ix = int(np.mean(sxs[close])) if np.any(close) else int(sxs.mean())
                for dy in range(-2, 3):
                    for dx in range(-2, 3):
                        yy, xx = iy + dy, ix + dx
                        if 0 <= yy < CELL_H and 0 <= xx < CELL_W and sleeve[yy, xx]:
                            if abs(dy) + abs(dx) <= 2:
                                out[yy, xx, :3] = TEAR_LINING.astype(np.uint8)

    # 4. Hood up: volume behind/above the head, face pixels restored at the end.
    hood_anchor = head if head.any() and not is_headless else tank
    if hood_anchor.any():
        hbb = bbox_of(hood_anchor)
        if hbb is not None:
            y0, x0, y1, x1 = hbb
            cx = (x0 + x1) * 0.5
            cy = (y0 + y1) * 0.5
            back_sign = -facing
            rx = max(4.5, (x1 - x0) * 0.42 + 2.8)
            ry = max(5.0, (y1 - y0) * 0.48 + 3.2)
            dx = (hx - (cx + back_sign * 3.2)) / rx
            dy = (hy - (cy - 3.0)) / ry
            hood_ell = (dx * dx + dy * dy) <= 1.05
            # Back slab of the original head (hair under the hood).
            if facing > 0:
                back_head = head & (hx <= cx + 0.5)
            else:
                back_head = head & (hx >= cx - 0.5)
            hood = hood_ell | back_head
            if tank.any():
                hood |= dilate(tank, 2) & hood_ell
            hood &= ~face & ~masks["jeans"] & ~masks["shoes"]
            near_fig = dilate(opaque | tank | head, 3)
            hood &= near_fig
            # Don't swallow the whole skull — drop pixels deep inside the face half.
            if face.any():
                hood &= ~dilate(face, 0)
            ys, xs = np.nonzero(hood)
            for y, x in zip(ys.tolist(), xs.tolist()):
                src_luma = float(luma[y, x]) if original[y, x, 3] > ALPHA_CUT else 96.0
                col = hoodie_color(x, y, src_luma * 0.7, seed=27)
                if y <= y0 + 1:
                    col = col * 0.82 + HOODIE_SHADOW * 0.18
                out[y, x, :3] = col.astype(np.uint8)
                out[y, x, 3] = 255
            if face.any():
                rim = dilate(face, 1) & hood
                ys, xs = np.nonzero(rim)
                for y, x in zip(ys.tolist(), xs.tolist()):
                    out[y, x, :3] = HOODIE_SEAM.astype(np.uint8)

            if not is_down and tank.any():
                tbb = bbox_of(tank)
                if tbb is not None:
                    nx = int(round((tbb[1] + tbb[3]) * 0.5 + facing * 1.5))
                    ny = int(tbb[0] + 1)
                    for i in range(6):
                        yy = ny + i
                        xx = nx + (0 if i < 2 else facing * (i % 2))
                        xx2 = nx - facing * 2 + (0 if i < 2 else -facing * (i % 2))
                        for xxn in (xx, xx2):
                            if 0 <= yy < CELL_H and 0 <= xxn < CELL_W and out[yy, xxn, 3] > ALPHA_CUT:
                                if face[yy, xxn]:
                                    continue
                                mix = 0.5
                                out[yy, xxn, :3] = (
                                    out[yy, xxn, :3].astype(np.float32) * (1 - mix) + CORD * mix
                                ).astype(np.uint8)

    # Restore the original face so the hoodie never paints over features.
    if face.any():
        out[face] = original[face]

    # 5. Kangaroo pocket on the lower tank.
    if tank.any() and not is_crawl:
        tbb = bbox_of(tank)
        if tbb is not None:
            y0, x0, y1, x1 = tbb
            py0 = int(y0 + (y1 - y0) * 0.52)
            py1 = int(y0 + (y1 - y0) * 0.88)
            px0 = int(x0 + 2)
            px1 = int(x1 - 1)
            if py1 > py0 + 2 and px1 > px0 + 3:
                for y in range(py0, py1 + 1):
                    for x in range(px0, px1 + 1):
                        if tank[y, x] or (out[y, x, 3] > ALPHA_CUT and not jeans[y, x]):
                            edge = y in (py0, py1) or x in (px0, px1)
                            col = HOODIE_SEAM if edge else hoodie_color(x, y, 88.0, seed=33)
                            out[y, x, :3] = (
                                out[y, x, :3].astype(np.float32) * 0.35 + col * 0.65
                            ).astype(np.uint8)

    # 6. Extra chest/sleeve blood so the hoodie reads grimy, never as holes.
    if tank.any():
        tbb = bbox_of(tank)
        if tbb is not None:
            y0, x0, y1, x1 = tbb
            for k in range(8):
                yy = int(y0 + 4 + hash_noise(k, 2, 90) * max(4, y1 - y0 - 6))
                xx = int(x0 + 2 + hash_noise(k, 7, 91) * max(3, x1 - x0 - 4))
                rad = 1 + int(hash_noise(k, 3, 92) * 1.5)
                for dy in range(-rad, rad + 1):
                    for dx in range(-rad, rad + 1):
                        if dy * dy + dx * dx > rad * rad:
                            continue
                        y, x = yy + dy, xx + dx
                        if 0 <= y < CELL_H and 0 <= x < CELL_W and out[y, x, 3] > ALPHA_CUT:
                            if jeans[y, x]:
                                continue
                            mix = 0.55 if hash_noise(x, y, 77) > 0.4 else 0.35
                            blot = BLOOD if mix > 0.4 else BLOOD_DK
                            out[y, x, :3] = (
                                out[y, x, :3].astype(np.float32) * (1 - mix) + blot * mix
                            ).astype(np.uint8)

    # 7. Dirty jeans: keep the original blue, add sparse brown stains.
    if jeans.any():
        ys, xs = np.nonzero(jeans)
        for y, x in zip(ys.tolist(), xs.tolist()):
            n = hash_noise(x, y, 61)
            if n > 0.9:
                mix = 0.28
                out[y, x, :3] = (
                    out[y, x, :3].astype(np.float32) * (1 - mix) + DIRT * mix
                ).astype(np.uint8)
            elif n < 0.04:
                mix = 0.4
                out[y, x, :3] = (
                    out[y, x, :3].astype(np.float32) * (1 - mix) + BLOOD_DK * mix
                ).astype(np.uint8)

    out = strip_green_fringe(out)
    out, _holes = fill_interior_holes(out)
    out = strip_green_fringe(out)
    return out


def build() -> dict:
    sheet = np.array(Image.open(SKINNY_PNG).convert("RGBA"))
    meta = json.loads(SKINNY_JSON.read_text())
    cell_w = int(meta.get("cell_width", CELL_W))
    cell_h = int(meta.get("cell_height", CELL_H))
    n_rows = int(meta.get("rows", 23))
    n_cols = int(meta.get("columns", SHEET_COLS))
    out = np.zeros_like(sheet)
    anims: dict = meta.get("animations", {})
    painted_cells = 0
    holes_total = 0
    fringe_total = 0
    empty_ok = 0
    for name, info in anims.items():
        row = int(info.get("row", 0))
        col0 = int(info.get("col", 0))
        n = int(info.get("frames", 1))
        for i in range(n):
            c = col0 + i
            y = row * cell_h
            x = c * cell_w
            cell = sheet[y : y + cell_h, x : x + cell_w].copy()
            if int((cell[:, :, 3] > ALPHA_CUT).sum()) < 40:
                out[y : y + cell_h, x : x + cell_w] = cell
                empty_ok += 1
                continue
            painted = paint_hoodie(cell, name)
            painted, holes = fill_interior_holes(painted)
            holes_total += holes
            fringe_total += green_fringe_count(painted)
            if int((painted[:, :, 3] > ALPHA_CUT).sum()) < 40:
                raise RuntimeError(f"empty frame after hoodie paint: {name}[{i}]")
            out[y : y + cell_h, x : x + cell_w] = painted
            painted_cells += 1

    # Copy unused (blank) cells as-is.
    used = set()
    for name, info in anims.items():
        row = int(info.get("row", 0))
        col0 = int(info.get("col", 0))
        n = int(info.get("frames", 1))
        for i in range(n):
            used.add((row, col0 + i))
    for row in range(n_rows):
        for col in range(n_cols):
            if (row, col) in used:
                continue
            y = row * cell_h
            x = col * cell_w
            out[y : y + cell_h, x : x + cell_w] = sheet[y : y + cell_h, x : x + cell_w]

    out = strip_green_fringe(out)
    fringe = green_fringe_count(out)
    holes = 0
    for name, info in anims.items():
        row = int(info.get("row", 0))
        col0 = int(info.get("col", 0))
        n = int(info.get("frames", 1))
        for i in range(n):
            cell = out[row * cell_h : (row + 1) * cell_h, (col0 + i) * cell_w : (col0 + i + 1) * cell_w]
            if int((cell[:, :, 3] > ALPHA_CUT).sum()) < 40:
                continue
            holes += count_interior_holes(cell)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    png_path = OUT_DIR / "hoodie_skinny_zombie_sheet.png"
    Image.fromarray(out, "RGBA").save(png_path, "PNG", optimize=True)
    hoodie_meta = dict(meta)
    hoodie_meta["set_id"] = "hoodie_skinny"
    hoodie_meta["sheet"] = "res://assets/sprites/zombies/hoodie_skinny_zombie_sheet.png"
    json_path = OUT_DIR / "hoodie_skinny_zombie_sheet.json"
    json_path.write_text(json.dumps(hoodie_meta, indent=2) + "\n")
    print(
        f"wrote {png_path} {out.shape} painted={painted_cells} holes={holes} fringe={fringe} empty_skipped={empty_ok}"
    )
    if fringe != 0:
        raise RuntimeError(f"green fringe pixels remain: {fringe}")
    if holes != 0:
        raise RuntimeError(f"interior holes remain: {holes}")
    write_preview(out, hoodie_meta)
    return hoodie_meta


def write_preview(sheet: np.ndarray, meta: dict) -> None:
    clips = [
        ("idle", 0, "Idle"),
        ("walk_right", 0, "Walk 1"),
        ("walk_right", 2, "Walk 3"),
        ("walk_right", 4, "Walk 5"),
        ("attack_right", 2, "Attack"),
        ("injured_torso", 1, "Injured"),
        ("hit_recoil", 1, "Hit"),
        ("leg_stun", 1, "Leg stun"),
        ("fall_down", 3, "Fall"),
        ("crawl_right", 1, "Crawl"),
        ("death", 5, "Death"),
        ("headshot_death", 1, "Headless"),
    ]
    cell_w = int(meta["cell_width"])
    cell_h = int(meta["cell_height"])
    pad = 10
    cols = len(clips)
    W = 24 + cols * (cell_w + pad)
    H = 70 + cell_h + 28
    bg = Image.new("RGBA", (W, H), (18, 16, 18, 255))
    draw = ImageDraw.Draw(bg)
    title = _font(20)
    tiny = _font(11)
    draw.text((16, 12), "Hoodie Skinny Zombie  —  shared skinny poses", fill=(230, 210, 160, 255), font=title)
    draw.text((16, 38), "Charcoal pullover, hood up, torn cuffs. Zero holes / zero chroma fringe.", fill=(160, 148, 128, 255), font=tiny)
    sheet_img = Image.fromarray(sheet, "RGBA")
    for i, (anim, frame, label) in enumerate(clips):
        info = meta["animations"][anim]
        row, col = int(info["row"]), int(info["col"]) + frame
        box = (col * cell_w, row * cell_h, (col + 1) * cell_w, (row + 1) * cell_h)
        cell = sheet_img.crop(box)
        x = 12 + i * (cell_w + pad)
        y = 62
        bg.alpha_composite(cell, (x, y))
        draw.text((x + 8, y + cell_h - 2), label, fill=(200, 188, 150, 255), font=tiny)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH, bg.size)


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
