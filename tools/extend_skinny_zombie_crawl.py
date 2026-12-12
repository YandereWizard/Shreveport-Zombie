#!/usr/bin/env python3
"""Append real one-legged prone crawl rows to the skinny sheet.

Existing rows 0–13 (standing clips) are copied byte-for-byte. Rows 14–20 are
composed from standing-sheet parts so crawl art matches the Last-Stand
pixel palette while actually articulating limbs frame-to-frame:

  14  leg_stun          standing stagger as ONE leg buckles
  15  fall_down         one-legged pitch onto hands/stomach (not death-row reuse)
  16  crawl_left        prone-on-stomach crawl, one trailing leg + stump
  17  crawl_right       mirrored crawl
  18  crawl_attack_left torso-up swipe at the barricade
  19  crawl_attack_right
  20  crawl_death       one-legged crawler collapsing flat (head stays)
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHEET_PATH = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
JSON_PATH = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
PREVIEW_PATH = Path("/opt/cursor/artifacts/skinny_zombie_crawl_sheet_preview.png")

CELL_W = 146
CELL_H = 128
BASELINE = 120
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

BLOOD = np.array([168, 28, 22, 255], dtype=np.uint8)
BLOOD_DK = np.array([78, 12, 10, 255], dtype=np.uint8)
FLESH = np.array([148, 36, 28, 255], dtype=np.uint8)
BONE = np.array([206, 194, 168, 255], dtype=np.uint8)
CAVITY = np.array([22, 6, 6, 255], dtype=np.uint8)


def fg(arr: np.ndarray) -> np.ndarray:
    return arr[:, :, 3] > 24


def bbox(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.nonzero(mask)
    if ys.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def crop(arr: np.ndarray, box: tuple[int, int, int, int], pad: int = 0) -> np.ndarray:
    x0, y0, x1, y1 = box
    h, w = arr.shape[:2]
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(w - 1, x1 + pad)
    y1 = min(h - 1, y1 + pad)
    return arr[y0 : y1 + 1, x0 : x1 + 1].copy()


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


def cell_at(sheet: np.ndarray, row: int, col: int) -> np.ndarray:
    y = row * CELL_H
    x = col * CELL_W
    return sheet[y : y + CELL_H, x : x + CELL_W].copy()


def flip_h(arr: np.ndarray) -> np.ndarray:
    return arr[:, ::-1].copy()


def empty_cell() -> np.ndarray:
    return np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)


def figure_crop(cell: np.ndarray) -> np.ndarray:
    bb = bbox(fg(cell))
    if bb is None:
        return cell
    return crop(cell, bb, pad=1)


def place_on_baseline(figure: np.ndarray, dx: int = 0, lift: int = 0) -> np.ndarray:
    cell = empty_cell()
    dest_y = BASELINE - figure.shape[0] + 1 - lift
    dest_x = int(CELL_W * 0.5 - figure.shape[1] * 0.5) + dx
    paste(cell, figure, dest_x, dest_y)
    return cell


def rotate_nearest(arr: np.ndarray, deg: float) -> np.ndarray:
    img = Image.fromarray(arr, "RGBA")
    return np.array(img.rotate(deg, resample=Image.Resampling.NEAREST, expand=True))


def scale_nearest(arr: np.ndarray, sx: float, sy: float) -> np.ndarray:
    h, w = arr.shape[:2]
    nw = max(1, int(round(w * sx)))
    nh = max(1, int(round(h * sy)))
    img = Image.fromarray(arr, "RGBA")
    return np.array(img.resize((nw, nh), Image.Resampling.NEAREST))


def shift_cell(cell: np.ndarray, dx: int, dy: int) -> np.ndarray:
    out = empty_cell()
    paste(out, figure_crop(cell) if False else cell, dx, dy)
    # paste() already clips; shift the whole cell contents
    out = empty_cell()
    paste(out, cell, dx, dy)
    return out


def erase_rect(arr: np.ndarray, x0: int, y0: int, x1: int, y1: int) -> None:
    h, w = arr.shape[:2]
    arr[max(0, y0) : min(h, y1 + 1), max(0, x0) : min(w, x1 + 1), 3] = 0


def keep_x_range(arr: np.ndarray, x0: int, x1: int) -> np.ndarray:
    out = arr.copy()
    out[:, : max(0, x0), 3] = 0
    out[:, min(out.shape[1], x1 + 1) :, 3] = 0
    return out


def keep_y_range(arr: np.ndarray, y0: int, y1: int) -> np.ndarray:
    out = arr.copy()
    out[: max(0, y0), :, 3] = 0
    out[min(out.shape[0], y1 + 1) :, :, 3] = 0
    return out


def sample_mean(arr: np.ndarray) -> np.ndarray:
    m = fg(arr)
    if not m.any():
        return np.array([90, 96, 70, 255], dtype=np.uint8)
    return np.clip(arr[m].mean(axis=0), 0, 255).astype(np.uint8)


def dab_disk(cell: np.ndarray, cx: int, cy: int, radius: int, color: np.ndarray, only_opaque: bool = True) -> None:
    h, w = cell.shape[:2]
    yy, xx = np.ogrid[:h, :w]
    blob = (xx - cx) ** 2 + (yy - cy) ** 2 <= radius * radius
    if only_opaque:
        blob = blob & fg(cell)
    cell[blob] = color


def paint_stump(cell: np.ndarray, cx: int, cy: int, rx: int = 5, ry: int = 4) -> None:
    h, w = cell.shape[:2]
    for y in range(cy - ry - 1, cy + ry + 2):
        for x in range(cx - rx - 1, cx + rx + 2):
            if x < 0 or y < 0 or x >= w or y >= h:
                continue
            dx = (x - cx) / max(1, rx)
            dy = (y - cy) / max(1, ry)
            d2 = dx * dx + dy * dy
            if d2 > 1.15:
                continue
            if d2 < 0.45:
                col = BONE if (x + y) % 3 == 0 else CAVITY
            elif d2 < 0.85:
                col = FLESH
            else:
                col = BLOOD
            if cell[y, x, 3] < 20:
                cell[y, x] = col
            else:
                a = 0.78
                cell[y, x, :3] = np.clip(cell[y, x, :3].astype(np.float32) * (1 - a) + col[:3] * a, 0, 255).astype(np.uint8)
                cell[y, x, 3] = 255


def blood_drip(cell: np.ndarray, cx: int, cy: int, length: int = 6) -> None:
    h, w = cell.shape[:2]
    for i in range(length):
        x = cx + (i % 3) - 1
        y = cy + i
        if 0 <= x < w and 0 <= y < h:
            cell[y, x] = BLOOD if i < length - 2 else BLOOD_DK


def largest_component(mask: np.ndarray) -> np.ndarray:
    """4-connected largest True blob."""
    h, w = mask.shape
    seen = np.zeros_like(mask, dtype=bool)
    best = np.zeros_like(mask, dtype=bool)
    best_n = 0
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or seen[y, x]:
                continue
            stack = [(y, x)]
            pix = []
            seen[y, x] = True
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
                best = np.zeros_like(mask, dtype=bool)
                for py, px in pix:
                    best[py, px] = True
    return best


def isolate_component(arr: np.ndarray, mask: np.ndarray) -> np.ndarray:
    out = arr.copy()
    out[~mask, 3] = 0
    bb = bbox(mask)
    if bb is None:
        return out
    return crop(out, bb, pad=1)


# ---------------------------------------------------------------------------
# Part extraction from standing rows
# ---------------------------------------------------------------------------

class Parts:
    def __init__(self, standing: np.ndarray) -> None:
        idle = cell_at(standing, 2, 0)
        walk1 = cell_at(standing, 1, 1)  # walk_right stride — legs apart
        walk0 = cell_at(standing, 1, 0)
        walk_l1 = cell_at(standing, 0, 1)
        inj = cell_at(standing, 7, 2)
        self.idle = idle
        self.inj = inj
        fig = figure_crop(idle)
        fh, fw = fig.shape[:2]
        # Head / torso / hips in standing-figure space.
        self.head = crop(fig, (0, 0, fw - 1, max(8, int(fh * 0.26))), pad=0)
        self.torso = crop(fig, (0, int(fh * 0.22), fw - 1, int(fh * 0.72)), pad=0)
        # Keep only the -X (viewer's left / zombie's right-in-idle) shin+boot
        # from a stride frame where the two feet are clearly separated.
        self.one_leg = self._extract_planted_leg(walk1)
        self.trail_leg = self._extract_trailing_leg(walk1)
        self.arm_a = self._extract_arm(walk0, side="left")
        self.arm_b = self._extract_arm(walk1, side="left")
        self.arm_c = self._extract_arm(walk_l1, side="right")
        self.skin = sample_mean(self.head)
        self.cloth = sample_mean(self.torso)
        self.stand_one_leg = self._standing_one_leg(idle)
        self.stand_inj = self._standing_one_leg(inj)

    def _extract_planted_leg(self, cell: np.ndarray) -> np.ndarray:
        """Front/planted shoe+shin of walk_right stride (x~69–86)."""
        band = cell[92:121, 66:90].copy()
        m = largest_component(fg(band))
        return isolate_component(band, m)

    def _extract_trailing_leg(self, cell: np.ndarray) -> np.ndarray:
        band = cell[88:112, 34:62].copy()
        m = largest_component(fg(band))
        isolated = isolate_component(band, m)
        if fg(isolated).sum() < 20:
            return self._extract_planted_leg(cell)
        return isolated

    def _extract_arm(self, cell: np.ndarray, side: str) -> np.ndarray:
        m = fg(cell)
        bb = bbox(m)
        if bb is None:
            return self.head
        x0, y0, x1, y1 = bb
        if side == "left":
            strip = cell[y0 + 16 : y0 + 70, x0 : x0 + 16].copy()
        else:
            strip = cell[y0 + 16 : y0 + 70, max(0, x1 - 16) : x1 + 1].copy()
        blob = largest_component(fg(strip))
        arm = isolate_component(strip, blob)
        if fg(arm).sum() < 18:
            # Fallback: skinny flesh stroke sampled from torso.
            arm = np.zeros((18, 7, 4), dtype=np.uint8)
            arm[:, 1:6] = np.array([self.skin[0], self.skin[1], self.skin[2], 255], dtype=np.uint8)
        return arm

    def _standing_one_leg(self, cell: np.ndarray) -> np.ndarray:
        """Erase the +X boot/shin of a standing cell, paint a hip stump."""
        out = cell.copy()
        # Idle boots occupy ~x60–82. Keep the -X cluster, drop +X.
        for y in range(BASELINE - 32, BASELINE + 4):
            for x in range(CX, min(CELL_W, CX + 26)):
                if out[y, x, 3] < 24:
                    continue
                if y <= BASELINE - 26 and x <= CX + 4:
                    continue
                out[y, x, 3] = 0
        # Sweep leftover sole specks on the severed side.
        for y in range(BASELINE - 8, BASELINE + 4):
            for x in range(CX + 2, min(CELL_W, CX + 30)):
                out[y, x, 3] = 0
        paint_stump(out, CX + 3, BASELINE - 24, rx=4, ry=4)
        blood_drip(out, CX + 3, BASELINE - 20, 7)
        return out


def draw_arm_stroke(skin: np.ndarray, length: int, thick: int = 5, hand: bool = True) -> np.ndarray:
    length = max(8, length)
    thick = max(3, thick)
    arr = np.zeros((thick + 4, length + 6, 4), dtype=np.uint8)
    col = np.array([int(skin[0]), int(skin[1]), int(skin[2]), 255], dtype=np.uint8)
    shade = np.clip(col.astype(np.int16) - np.array([18, 16, 12, 0]), 0, 255).astype(np.uint8)
    cy = arr.shape[0] // 2
    for x in range(2, length + 2):
        taper = 0 if x < length - 3 else 1
        for dy in range(-(thick // 2) + taper, thick // 2 + 1 - taper):
            arr[cy + dy, x] = col if dy >= 0 else shade
    if hand:
        hx, hy = length + 1, cy
        for dy in range(-2, 3):
            for dx in range(0, 4):
                yy, xx = hy + dy, hx + dx
                if 0 <= yy < arr.shape[0] and 0 <= xx < arr.shape[1]:
                    arr[yy, xx] = col
    return arr


# ---------------------------------------------------------------------------
# Clip builders
# ---------------------------------------------------------------------------

def compose_crawl_left(parts: Parts, frame: int, attack: bool = False, death_t: float | None = None) -> np.ndarray:
    """Prone-on-stomach, head on the LEFT, one trailing leg on the RIGHT."""
    cell = empty_cell()
    n = 6
    t = frame / max(1, n - 1)
    phase = frame * (np.pi / 3.0)
    if death_t is not None:
        t = death_t
        phase = death_t * np.pi
        attack = False

    # Body: rotate the standing torso so the shoulders point left (head-end).
    torso = rotate_nearest(parts.torso, 90.0)  # CCW: original top -> left
    # Slight undulation — squash/stretch so silhouettes differ per frame.
    wave = 0.10 * np.sin(phase)
    torso = scale_nearest(torso, 1.10 + wave, 1.05 - 0.08 * np.sin(phase * 0.5))
    if death_t is not None:
        torso = scale_nearest(torso, 1.04 + 0.12 * t, 1.02 - 0.34 * t)

    head = rotate_nearest(parts.head, 90.0 + (8.0 if not (death_t and death_t > 0.6) else 0.0))
    lift = 5 + int(3 * np.sin(phase * 2.0))
    if attack:
        lift += 7
    if death_t is not None:
        lift = max(0, int(6 * (1.0 - t)))

    # Layout: head-end around x=28, hip around x=88, trailing foot toward x=118.
    body_x = 34 + int(3 * np.sin(phase))
    body_y = BASELINE - torso.shape[0] + 1 - (2 if attack else 0)
    if death_t is not None:
        body_y = BASELINE - torso.shape[0] + 1 + int(2 * t)

    paste(cell, torso, body_x, body_y)

    # Head at the leading (left) end, bobbing above the torso.
    hx = body_x - head.shape[1] + 4 - int(4 * np.sin(phase))
    if attack:
        hx -= 6
    hy = body_y - lift + 4
    if death_t is not None:
        hx = body_x - head.shape[1] + 6
        hy = body_y - lift + 2 + int(4 * t)
    paste(cell, head, hx, hy)

    # Alternating arm strokes reaching LEFT (pulling the body forward).
    reach_a = 12 + int(16 * (0.5 + 0.5 * np.sin(phase)))
    reach_b = 10 + int(14 * (0.5 + 0.5 * np.sin(phase + np.pi)))
    if attack:
        reach_a += 10
        reach_b += 6
    if death_t is not None:
        reach_a = int(10 * (1.0 - 0.5 * t))
        reach_b = int(8 * (1.0 - 0.7 * t))
    src_arm = parts.arm_a if frame % 2 == 0 else parts.arm_b
    pulled = rotate_nearest(src_arm, -55.0 + 30.0 * np.sin(phase))
    stroke = rotate_nearest(draw_arm_stroke(parts.skin, reach_a, 4), 10.0 * np.sin(phase) - 12.0)
    other = rotate_nearest(draw_arm_stroke(parts.skin, reach_b, 4), -22.0 + 14.0 * np.cos(phase))
    paste(cell, pulled, hx - 6, hy + 6 + int(4 * np.sin(phase)))
    paste(cell, stroke, hx - 4, hy + 10 + int(3 * np.sin(phase)))
    paste(cell, other, hx + 4, hy + 13 - int(2 * np.cos(phase)))

    # Hip stump (missing thigh) just inside the trailing end of the torso.
    hip_x = body_x + torso.shape[1] - 6
    hip_y = body_y + torso.shape[0] // 2
    paint_stump(cell, hip_x, hip_y, rx=6, ry=5)
    blood_drip(cell, hip_x, hip_y + 2, 5 + (frame % 3))

    # ONE trailing intact leg, kicking in an alternating crawl stroke.
    leg_src = parts.one_leg if frame % 2 == 0 else parts.trail_leg
    leg_ang = -70.0 - 28.0 * np.sin(phase)  # more horizontal, then kicks
    if death_t is not None:
        leg_ang = -88.0 + 8.0 * (1.0 - t)
    leg = rotate_nearest(leg_src, leg_ang)
    if death_t is not None:
        leg = scale_nearest(leg, 1.0 + 0.08 * t, 1.0 - 0.12 * t)
    lx = hip_x + 2 + int(6 * (0.5 + 0.5 * np.cos(phase)))
    ly = BASELINE - leg.shape[0] + 1 - int(3 * max(0.0, np.sin(phase)))
    if death_t is not None:
        ly = BASELINE - leg.shape[0] + 1 + int(2 * t)
    paste(cell, leg, lx, ly)

    return cell


def compose_crawl_attack_left(parts: Parts, frame: int) -> np.ndarray:
    return compose_crawl_left(parts, frame, attack=True)


def compose_crawl_death(parts: Parts, frame: int) -> np.ndarray:
    return compose_crawl_left(parts, frame, death_t=frame / 5.0)


def compose_leg_stun(parts: Parts) -> list[np.ndarray]:
    src = parts.stand_inj
    dips = [0, 5, 11, 4]
    leans = [0, 3, 6, 2]
    frames: list[np.ndarray] = []
    for i, (dip, lean) in enumerate(zip(dips, leans)):
        fig = figure_crop(src)
        # Buckle the remaining leg: squash lower third.
        h = fig.shape[0]
        upper = fig[: int(h * 0.62)].copy()
        lower = fig[int(h * 0.62) :].copy()
        lower = scale_nearest(lower, 1.0 + 0.04 * i, max(0.55, 1.0 - 0.12 * (1 if i == 2 else 0.4)))
        stacked = np.zeros((upper.shape[0] + lower.shape[0], max(upper.shape[1], lower.shape[1]), 4), dtype=np.uint8)
        paste(stacked, upper, 0, 0)
        paste(stacked, lower, 0, upper.shape[0] - 1)
        cell = place_on_baseline(stacked, dx=lean, lift=-dip)
        paint_stump(cell, CX + 3, BASELINE - 22 - dip, rx=5, ry=4)
        blood_drip(cell, CX + 3, BASELINE - 18 - dip, 6 + i)
        frames.append(cell)
    return frames


def compose_fall_down(parts: Parts) -> list[np.ndarray]:
    """One-legged standing figure pitches FORWARD onto hands/stomach.

    Canonical sheet faces left (head toward -X once prone) so uses_flip can
    mirror it. Frames 0–1 still read as standing; 2–4 are the dive; 5 is the
    first crawl pose. Never reuse standing-death (row 13) pixels.
    """
    frames: list[np.ndarray] = []
    stand = figure_crop(parts.stand_one_leg)
    for i in range(6):
        t = i / 5.0
        # 0° standing → ~100° CCW so the head leads left onto the stomach.
        ang = t * 100.0
        body = rotate_nearest(stand, ang)
        # Drop toward the ground while stretching into a prone silhouette.
        sy = max(0.42, 1.0 - 0.50 * t)
        sx = 1.0 + 0.22 * t
        body = scale_nearest(body, sx, sy)
        lift = int(-4 * t)  # negative lift = lower onto pavement
        dx = int(-8 * t)
        cell = place_on_baseline(body, dx=dx, lift=lift)
        # Hands reach the ground from frame 2 onward.
        if i >= 2:
            arm = rotate_nearest(draw_arm_stroke(parts.skin, 12 + i * 3, 4), 20.0 - i * 8.0)
            bb = bbox(fg(cell))
            if bb is not None:
                paste(cell, arm, bb[0] - 4, BASELINE - arm.shape[0] - 1)
        paint_stump(cell, CX + 2 + int(10 * t), BASELINE - 20 + int(12 * t), rx=5, ry=4)
        blood_drip(cell, CX + 2 + int(10 * t), BASELINE - 16 + int(12 * t), 5)
        if i == 5:
            cell = compose_crawl_left(parts, 0)
        frames.append(cell)
    return frames


def silhouette_xor(a: np.ndarray, b: np.ndarray) -> int:
    return int((fg(a) != fg(b)).sum())


def aligned_xor(a: np.ndarray, b: np.ndarray) -> int:
    """XOR after aligning opaque centroids — catches 'shifted static bitmap'."""
    ma, mb = fg(a), fg(b)
    if not ma.any() or not mb.any():
        return silhouette_xor(a, b)
    ya, xa = np.nonzero(ma)
    yb, xb = np.nonzero(mb)
    dy = int(round(float(ya.mean() - yb.mean())))
    dx = int(round(float(xa.mean() - xb.mean())))
    shifted = np.zeros_like(b)
    paste(shifted, b, dx, dy)
    return int((fg(a) != fg(shifted)).sum())


def build() -> dict:
    sheet_img = Image.open(SHEET_PATH).convert("RGBA")
    orig = np.array(sheet_img)
    standing = orig[: ORIG_ROWS * CELL_H, : SHEET_COLS * CELL_W].copy()
    parts = Parts(standing)

    stun = compose_leg_stun(parts)
    fall = compose_fall_down(parts)
    crawl_left = [compose_crawl_left(parts, i) for i in range(6)]
    crawl_right = [flip_h(fr) for fr in crawl_left]
    atk_left = [compose_crawl_attack_left(parts, i) for i in range(4)]
    atk_right = [flip_h(fr) for fr in atk_left]
    cdeath = [compose_crawl_death(parts, i) for i in range(6)]

    rows_frames = {
        "leg_stun": stun,
        "fall_down": fall,
        "crawl_left": crawl_left,
        "crawl_right": crawl_right,
        "crawl_attack_left": atk_left,
        "crawl_attack_right": atk_right,
        "crawl_death": cdeath,
    }

    # Guard: crawl cycles must actually articulate, not slide a corpse.
    for name in ("crawl_left", "crawl_right"):
        frs = rows_frames[name]
        xors = [aligned_xor(frs[i], frs[i + 1]) for i in range(len(frs) - 1)]
        print(f"{name} aligned-xor", xors, "min", min(xors) if xors else 0)
        if min(xors) < 40:
            print("WARNING: crawl frames look too similar after alignment")

    crawl_h = (ORIG_ROWS + NEW_ROWS) * CELL_H
    extra = orig[crawl_h:, : SHEET_COLS * CELL_W].copy() if orig.shape[0] > crawl_h else None
    out = np.zeros((crawl_h, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    out[: ORIG_ROWS * CELL_H] = standing
    for spec in NEW_ANIMS:
        frames = rows_frames[spec["name"]]
        row = int(spec["row"])
        for i, fr in enumerate(frames):
            cell = fr if fr.shape == (CELL_H, CELL_W, 4) else place_on_baseline(figure_crop(fr))
            y = row * CELL_H
            x = i * CELL_W
            out[y : y + CELL_H, x : x + CELL_W] = cell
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

    preview = render_preview(out, packed)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)
    return meta


def render_preview(sheet: np.ndarray, packed: dict) -> Image.Image:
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
        color = (255, 210, 120, 255) if r >= ORIG_ROWS else (210, 190, 150, 255)
        draw.text((6, y + 4), name, fill=color, font=font)
    return bg


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
