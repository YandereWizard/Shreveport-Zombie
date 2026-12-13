#!/usr/bin/env python3
"""Assemble the zombie-dog RGBA sprite sheet from hand-illustrated plates.

Sources (pure #00FF00 chroma):
  tools/refs/zombie_dog_sprint_chroma.jpg  — 4 gallop frames, left to right
  tools/refs/zombie_dog_poses_chroma.jpg   — idle, bark, lunging bite, dead

Every clip is derived from those illustrated pixels (lerp / affine / punch).
No procedural polygon drawing. Writes:

  assets/sprites/zombies/zombie_dog_sheet.png
  assets/sprites/zombies/zombie_dog_sheet.json
  /opt/cursor/artifacts/zombie_dog_sheet_preview.png
  /opt/cursor/artifacts/zombie_dog_animation_sheet.png
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
REF_DIR = ROOT / "tools" / "refs"
OUT_DIR = ROOT / "assets" / "sprites" / "zombies"
PREVIEW_PATH = Path("/opt/cursor/artifacts/zombie_dog_sheet_preview.png")
CONTACT_PATH = Path("/opt/cursor/artifacts/zombie_dog_animation_sheet.png")

SPRINT_REF = REF_DIR / "zombie_dog_sprint_chroma.jpg"
POSES_REF = REF_DIR / "zombie_dog_poses_chroma.jpg"

# Native-resolution cells. Painted withers is ~220 px. Packed at PACK_SCALE
# so the GPU atlas is ~4× smaller (fixes Airline Dr. first-frame hitch);
# world_scale uses target_standing so on-screen size stays the same.
CELL_W = 384
CELL_H = 288
BASELINE = 264
PACK_SCALE = 0.5
SHEET_COLS = 6
CX = CELL_W // 2

ANIMATIONS: list[dict] = [
    {"name": "walk_left", "frames": 6, "fps": 8.0, "loop": True, "row": 0},
    {"name": "walk_right", "frames": 6, "fps": 8.0, "loop": True, "row": 1},
    {"name": "run_left", "frames": 6, "fps": 13.0, "loop": True, "row": 2},
    {"name": "run_right", "frames": 6, "fps": 13.0, "loop": True, "row": 3},
    {"name": "idle", "frames": 4, "fps": 4.0, "loop": True, "row": 4},
    {"name": "attack_left", "frames": 4, "fps": 10.0, "loop": False, "row": 5},
    {"name": "attack_right", "frames": 4, "fps": 10.0, "loop": False, "row": 6},
    {"name": "bark_left", "frames": 4, "fps": 10.0, "loop": False, "row": 7},
    {"name": "bark_right", "frames": 4, "fps": 10.0, "loop": False, "row": 8},
    {"name": "injured_torso", "frames": 4, "fps": 6.0, "loop": True, "row": 9},
    {"name": "injured_arm", "frames": 4, "fps": 6.0, "loop": True, "row": 10},
    {"name": "injured_leg", "frames": 4, "fps": 6.0, "loop": True, "row": 11},
    {"name": "walk_one_arm", "frames": 4, "fps": 8.0, "loop": True, "row": 10, "source": "injured_arm"},
    {"name": "run_one_arm", "frames": 4, "fps": 13.0, "loop": True, "row": 10, "source": "injured_arm"},
    {"name": "idle_one_arm", "frames": 4, "fps": 4.0, "loop": True, "row": 10, "source": "injured_arm"},
    {"name": "attack_one_arm_left", "frames": 4, "fps": 10.0, "loop": False, "row": 10, "source": "injured_arm"},
    {"name": "attack_one_arm_right", "frames": 4, "fps": 10.0, "loop": False, "row": 10, "source": "injured_arm"},
    {"name": "hit_recoil", "frames": 4, "fps": 12.0, "loop": False, "row": 12},
    {"name": "hit_body_left", "frames": 4, "fps": 12.0, "loop": False, "row": 13},
    {"name": "hit_body_right", "frames": 4, "fps": 12.0, "loop": False, "row": 14},
    {"name": "hit_head_left", "frames": 4, "fps": 12.0, "loop": False, "row": 15},
    {"name": "hit_head_right", "frames": 4, "fps": 12.0, "loop": False, "row": 16},
    {"name": "death", "frames": 6, "fps": 8.0, "loop": False, "row": 17},
    {"name": "fall", "frames": 6, "fps": 8.0, "loop": False, "row": 17, "alias_of": "death"},
    {"name": "leg_stun", "frames": 4, "fps": 12.0, "loop": False, "row": 18},
    {"name": "fall_down", "frames": 6, "fps": 10.0, "loop": False, "row": 19},
    {"name": "crawl_left", "frames": 6, "fps": 6.0, "loop": True, "row": 20},
    {"name": "crawl_right", "frames": 6, "fps": 6.0, "loop": True, "row": 21},
    {"name": "crawl_attack_left", "frames": 4, "fps": 8.0, "loop": False, "row": 22},
    {"name": "crawl_attack_right", "frames": 4, "fps": 8.0, "loop": False, "row": 23},
    {"name": "crawl_death", "frames": 6, "fps": 8.0, "loop": False, "row": 24},
    {"name": "headshot_death", "frames": 6, "fps": 8.0, "loop": False, "row": 25},
    {"name": "headshot_death_partial", "frames": 6, "fps": 8.0, "loop": False, "row": 26},
]


def _font(size: int) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def chroma_key_rgba(rgb: np.ndarray) -> np.ndarray:
    """Key JPEG #00FF00 with G=min(G, max(R, B)) despill. Zero neon fringe."""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    greenness = g - max_rb
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b

    soft = np.clip((greenness - 8.0) / 30.0, 0.0, 1.0)
    alpha = 1.0 - soft
    hard_bg = (greenness > 36.0) & (g > 120.0) & (r < 100.0) & (b < 100.0)
    alpha = np.where(hard_bg, 0.0, alpha)
    pure = (g > 190.0) & (r < 100.0) & (b < 100.0)
    alpha = np.where(pure, 0.0, alpha)

    is_blood = (r > 48.0) & (r > g + 14.0) & (r > b + 8.0)
    alpha = np.where(is_blood, np.maximum(alpha, 0.94), alpha)
    ink = (luma < 58.0) & (greenness < 75.0) & (~hard_bg)
    alpha = np.where(ink, np.maximum(alpha, 0.96), alpha)

    # User-specified despill: G = min(G, max(R, B)). Keep blood reds.
    g_despill = np.minimum(g, max_rb)
    fringe = alpha < 0.985
    g2 = np.where(fringe | (~is_blood), g_despill, g)
    g2 = np.where(is_blood, g, g2)
    g2 = np.where(alpha < 0.40, np.minimum(g2, max_rb), g2)

    neon = (g2 > 160.0) & (g2 > r + 20.0) & (g2 > b + 20.0) & (r < 90.0) & (b < 90.0)
    alpha = np.where(neon, 0.0, alpha)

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
    return out


def _strip_green_fringe(rgba: np.ndarray) -> np.ndarray:
    r = rgba[:, :, 0].astype(np.float32)
    g = rgba[:, :, 1].astype(np.float32)
    b = rgba[:, :, 2].astype(np.float32)
    a = rgba[:, :, 3].astype(np.float32)
    max_rb = np.maximum(r, b)
    is_blood = (r > 48.0) & (r > g + 14.0) & (r > b + 8.0)
    g2 = np.minimum(g, max_rb)
    g2 = np.where(is_blood, g, g2)
    neon = (a > 0) & (g2 > 160.0) & (g2 > r + 20.0) & (g2 > b + 20.0) & (r < 90.0) & (b < 90.0)
    out = rgba.copy()
    out[:, :, 1] = np.clip(np.rint(g2), 0, 255).astype(np.uint8)
    out[:, :, 3] = np.where(neon, 0, out[:, :, 3])
    out[out[:, :, 3] == 0] = 0
    return out


def _green_fringe(rgba: np.ndarray) -> int:
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    chroma = (a > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    return int(chroma.sum())


def _label(mask: np.ndarray) -> tuple[np.ndarray, dict[int, list[tuple[int, int]]]]:
    h, w = mask.shape
    labels = np.zeros((h, w), dtype=np.int32)
    comps: dict[int, list[tuple[int, int]]] = {}
    nid = 0
    for y in range(h):
        xs = np.flatnonzero(mask[y] & (labels[y] == 0))
        for x in xs:
            if labels[y, x] != 0:
                continue
            nid += 1
            stack = [(y, x)]
            labels[y, x] = nid
            pix: list[tuple[int, int]] = []
            while stack:
                cy, cx = stack.pop()
                pix.append((cy, cx))
                for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and labels[ny, nx] == 0:
                        labels[ny, nx] = nid
                        stack.append((ny, nx))
            comps[nid] = pix
    return labels, comps


def extract_figures(rgba: np.ndarray, count: int, min_area: int = 4000) -> list[np.ndarray]:
    mask = rgba[:, :, 3] > 24
    _labels, comps = _label(mask)
    blobs = [(len(pix), pix) for pix in comps.values() if len(pix) >= min_area]
    blobs.sort(key=lambda t: t[0], reverse=True)
    blobs = blobs[:count]
    if len(blobs) < count:
        raise RuntimeError(f"expected {count} figures, got {len(blobs)}")

    crops: list[tuple[float, np.ndarray]] = []
    h, w = rgba.shape[:2]
    for _area, pix in blobs:
        ys = [p[0] for p in pix]
        xs = [p[1] for p in pix]
        y0 = max(0, min(ys) - 4)
        y1 = min(h, max(ys) + 5)
        x0 = max(0, min(xs) - 4)
        x1 = min(w, max(xs) + 5)
        crop = rgba[y0:y1, x0:x1].copy()
        # Drop leftover specks from neighbouring figures.
        local = np.zeros((y1 - y0, x1 - x0), dtype=bool)
        for cy, cx in pix:
            local[cy - y0, cx - x0] = True
        # Dilate 1 px so ink outlines survive.
        dil = local.copy()
        dil[1:, :] |= local[:-1, :]
        dil[:-1, :] |= local[1:, :]
        dil[:, 1:] |= local[:, :-1]
        dil[:, :-1] |= local[:, 1:]
        crop[~dil] = 0
        cx = float(np.mean(xs))
        crops.append((cx, crop))
    crops.sort(key=lambda t: t[0])
    return [c for _, c in crops]


def opaque_bbox(frame: np.ndarray, thresh: int = 24) -> tuple[int, int, int, int] | None:
    ys, xs = np.where(frame[:, :, 3] > thresh)
    if xs.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def standing_height(frame: np.ndarray) -> int:
    box = opaque_bbox(frame)
    if box is None:
        return 0
    return box[3] - box[1] + 1


def plant(frame: np.ndarray, dx: int = 0) -> np.ndarray:
    """Place opaque pixels with paws on BASELINE, horizontally centered + dx."""
    cell = np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)
    box = opaque_bbox(frame)
    if box is None:
        return cell
    x0, y0, x1, y1 = box
    crop = frame[y0 : y1 + 1, x0 : x1 + 1]
    ch, cw = crop.shape[:2]
    dest_x = int(CX - cw // 2 + dx)
    dest_y = int(BASELINE - ch)
    if dest_x < 0:
        crop = crop[:, -dest_x:]
        cw = crop.shape[1]
        dest_x = 0
    if dest_y < 0:
        crop = crop[-dest_y:, :]
        ch = crop.shape[0]
        dest_y = 0
    x2 = min(CELL_W, dest_x + cw)
    y2 = min(CELL_H, dest_y + ch)
    src = crop[: y2 - dest_y, : x2 - dest_x]
    dst = cell[dest_y:y2, dest_x:x2]
    sa = src[:, :, 3:4].astype(np.float32) / 255.0
    da = dst[:, :, 3:4].astype(np.float32) / 255.0
    out_a = sa + da * (1.0 - sa)
    rgb = src[:, :, :3].astype(np.float32) * sa + dst[:, :, :3].astype(np.float32) * da * (1.0 - sa)
    merged = np.zeros_like(src)
    nz = out_a[:, :, 0] > 1e-4
    merged[nz, :3] = np.clip(rgb[nz] / out_a[nz], 0, 255)
    merged[:, :, 3] = np.clip(out_a[:, :, 0] * 255.0, 0, 255)
    cell[dest_y:y2, dest_x:x2] = merged.astype(np.uint8)
    return _strip_green_fringe(cell)


def lerp_rgba(a: np.ndarray, b: np.ndarray, t: float) -> np.ndarray:
    af = a.astype(np.float32)
    bf = b.astype(np.float32)
    aa = af[:, :, 3:4] / 255.0
    ba = bf[:, :, 3:4] / 255.0
    out_a = aa * (1.0 - t) + ba * t
    ar = af[:, :, :3] * aa
    br = bf[:, :, :3] * ba
    rgb = ar * (1.0 - t) + br * t
    out = np.zeros_like(af)
    nz = out_a[:, :, 0] > 1e-4
    out[nz, :3] = rgb[nz] / out_a[nz]
    out[:, :, 3] = out_a[:, :, 0] * 255.0
    return np.clip(np.rint(out), 0, 255).astype(np.uint8)


def flip_h(frame: np.ndarray) -> np.ndarray:
    return frame[:, ::-1].copy()


def nudge(frame: np.ndarray, dx: int, dy: int = 0) -> np.ndarray:
    """Translate illustrated pixels without re-baselining (paws stay put on dx-only)."""
    out = np.zeros_like(frame)
    h, w = frame.shape[:2]
    src_x0 = max(0, -dx)
    src_y0 = max(0, -dy)
    dst_x0 = max(0, dx)
    dst_y0 = max(0, dy)
    src_x1 = min(w, w - dx)
    src_y1 = min(h, h - dy)
    if src_x1 <= src_x0 or src_y1 <= src_y0:
        return out
    out[dst_y0 : dst_y0 + (src_y1 - src_y0), dst_x0 : dst_x0 + (src_x1 - src_x0)] = frame[
        src_y0:src_y1, src_x0:src_x1
    ]
    return out


def scale_from_paws(frame: np.ndarray, sy: float) -> np.ndarray:
    """Vertical squash/stretch anchored at the baseline using illustrated pixels."""
    box = opaque_bbox(frame)
    if box is None or abs(sy - 1.0) < 1e-3:
        return frame.copy()
    x0, y0, x1, y1 = box
    crop = frame[y0 : y1 + 1, x0 : x1 + 1]
    ch, cw = crop.shape[:2]
    nh = max(2, int(round(ch * sy)))
    scaled = np.array(
        Image.fromarray(crop, "RGBA").resize((cw, nh), Image.Resampling.LANCZOS),
        dtype=np.uint8,
    )
    return plant(scaled)


def rotate_illustrated(frame: np.ndarray, angle_deg: float, fit: float = 1.0) -> np.ndarray:
    """Rotate illustrated pixels, then re-plant paws on the shared baseline."""
    box = opaque_bbox(frame)
    if box is None:
        return np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)
    x0, y0, x1, y1 = box
    crop = Image.fromarray(frame[y0 : y1 + 1, x0 : x1 + 1], "RGBA")
    rot = crop.rotate(angle_deg, resample=Image.Resampling.BICUBIC, expand=True)
    arr = np.array(rot, dtype=np.uint8)
    arr = _strip_green_fringe(arr)
    bh, bw = arr.shape[:2]
    max_h = int(BASELINE - 8)
    max_w = CELL_W - 16
    scale = min(fit, max_w / max(bw, 1), max_h / max(bh, 1))
    if scale < 0.999:
        nw = max(2, int(round(bw * scale)))
        nh = max(2, int(round(bh * scale)))
        arr = np.array(
            Image.fromarray(arr, "RGBA").resize((nw, nh), Image.Resampling.LANCZOS),
            dtype=np.uint8,
        )
        arr = _strip_green_fringe(arr)
    return plant(arr)


def mul_rgb(frame: np.ndarray, factor: float) -> np.ndarray:
    out = frame.copy()
    rgb = out[:, :, :3].astype(np.float32) * factor
    out[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    return out


def punch_corpse_head(frame: np.ndarray, amount: float) -> np.ndarray:
    """Erase / darken the skull using the illustrated pixels themselves.

    Standing frames face right (head on the right). The collapsed pose is
    head-left. amount=1 zeros the skull; 0.45 darkens it.
    """
    box = opaque_bbox(frame)
    if box is None:
        return frame.copy()
    x0, y0, x1, y1 = box
    out = frame.copy().astype(np.float32)
    w = float(x1 - x0 + 1)
    h = float(y1 - y0 + 1)
    standing = h > w * 0.55
    if standing:
        # Snout and skull sit on the right of the right-facing idle/run poses.
        cx, cy = x0 + w * 0.90, y0 + h * 0.30
        rx, ry = max(10.0, w * 0.28), max(8.0, h * 0.34)
    else:
        cx, cy = x0 + w * 0.18, y0 + h * 0.40
        rx, ry = max(10.0, w * 0.28), max(8.0, h * 0.48)
    ys, xs = np.ogrid[0 : out.shape[0], 0 : out.shape[1]]
    dist = ((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2
    in_head = (out[:, :, 3] > 24) & (dist <= 1.15)
    if amount >= 0.95:
        out[:, :, 3] = np.where(in_head, 0.0, out[:, :, 3])
        out[:, :, :3] = np.where(in_head[:, :, None], 0.0, out[:, :, :3])
    else:
        k = 1.0 - amount
        out[:, :, :3] = np.where(in_head[:, :, None], out[:, :, :3] * k, out[:, :, :3])
        out[:, :, 3] = np.where(in_head, out[:, :, 3] * (0.55 + 0.45 * k), out[:, :, 3])
    out = np.clip(out, 0, 255).astype(np.uint8)
    out[out[:, :, 3] == 0] = 0
    return out


def six_from_four(frames: list[np.ndarray], kind: str) -> list[np.ndarray]:
    a, b, c, d = frames
    if kind == "walk":
        # Trot: keep the two most grounded gallop frames and in-betweens.
        return [
            a,
            lerp_rgba(a, b, 0.5),
            b,
            lerp_rgba(b, a, 0.45),
            a,
            lerp_rgba(a, b, 0.25),
        ]
    # Sprint cycle with a closing in-between so the loop does not pop.
    return [a, b, c, d, lerp_rgba(d, a, 0.5), a]


def pose_cycle(rest: np.ndarray, peak: np.ndarray) -> list[np.ndarray]:
    return [
        rest,
        lerp_rgba(rest, peak, 0.40),
        peak,
        lerp_rgba(peak, rest, 0.30),
    ]


def idle_cycle(idle: np.ndarray) -> list[np.ndarray]:
    return [
        idle,
        scale_from_paws(idle, 0.985),
        idle,
        scale_from_paws(idle, 0.992),
    ]


def death_cycle(idle: np.ndarray, dead: np.ndarray) -> list[np.ndarray]:
    fall25 = rotate_illustrated(idle, 22.0, fit=0.96)
    fall50 = rotate_illustrated(idle, 48.0, fit=0.90)
    fall78 = rotate_illustrated(idle, 76.0, fit=0.86)
    return [
        idle,
        fall25,
        fall50,
        fall78,
        lerp_rgba(fall78, dead, 0.55),
        dead,
    ]


def crawl_cycle(dead: np.ndarray, sprint_ext: np.ndarray) -> list[np.ndarray]:
    """Drag the illustrated corpse; slight rock is affine of the dead pose."""
    del sprint_ext  # keep signature; crawl is the collapsed illustration
    rock_n = rotate_illustrated(dead, -7.0, fit=1.0)
    rock_p = rotate_illustrated(dead, 8.0, fit=1.0)
    haul = nudge(dead, 16)
    haul_b = nudge(dead, -14)
    return [
        dead,
        lerp_rgba(dead, rock_n, 0.7),
        rock_n,
        haul,
        rock_p,
        haul_b,
    ]


def crawl_attack_cycle(dead: np.ndarray, bite: np.ndarray) -> list[np.ndarray]:
    """Jaws-forward snap: rotate the illustrated bite onto the ground line."""
    snap = rotate_illustrated(bite, 82.0, fit=0.84)
    coiled = rotate_illustrated(bite, 70.0, fit=0.84)
    return [dead, lerp_rgba(dead, coiled, 0.55), snap, lerp_rgba(snap, dead, 0.4)]


def hurt_cycle(idle: np.ndarray, bark: np.ndarray) -> list[np.ndarray]:
    recoiled = mul_rgb(nudge(idle, -10), 0.88)
    flinch = lerp_rgba(idle, bark, 0.35)
    return [idle, recoiled, flinch, lerp_rgba(flinch, idle, 0.5)]


def load_plates() -> tuple[list[np.ndarray], list[np.ndarray]]:
    if not SPRINT_REF.is_file() or not POSES_REF.is_file():
        raise FileNotFoundError(f"missing illustrated plates: {SPRINT_REF} / {POSES_REF}")
    sprint_rgb = np.array(Image.open(SPRINT_REF).convert("RGB"))
    poses_rgb = np.array(Image.open(POSES_REF).convert("RGB"))
    sprint = chroma_key_rgba(sprint_rgb)
    poses = chroma_key_rgba(poses_rgb)
    sprint_figs = extract_figures(sprint, 4)
    pose_figs = extract_figures(poses, 4)
    return sprint_figs, pose_figs


def build() -> dict:
    sprint_figs, pose_figs = load_plates()
    sprint_r = [plant(f) for f in sprint_figs]
    idle_r = plant(pose_figs[0])
    bark_r = plant(pose_figs[1])
    bite_r = plant(pose_figs[2])
    dead_r = plant(pose_figs[3])

    run_r = six_from_four(sprint_r, "run")
    walk_r = six_from_four(sprint_r, "walk")
    idle = idle_cycle(idle_r)
    bark = pose_cycle(idle_r, bark_r)
    attack = pose_cycle(idle_r, bite_r)
    injured = hurt_cycle(idle_r, bark_r)
    injured_leg = [
        idle_r,
        lerp_rgba(idle_r, sprint_r[0], 0.4),
        mul_rgb(nudge(idle_r, -6), 0.90),
        idle_r,
    ]
    hit_recoil = [
        idle_r,
        nudge(idle_r, -12),
        mul_rgb(nudge(idle_r, -16), 0.86),
        lerp_rgba(nudge(idle_r, -8), idle_r, 0.5),
    ]
    hit_body = [
        idle_r,
        nudge(idle_r, -10),
        lerp_rgba(nudge(idle_r, -8), bite_r, 0.25),
        idle_r,
    ]
    hit_head = [
        idle_r,
        lerp_rgba(idle_r, bark_r, 0.45),
        mul_rgb(bark_r, 0.84),
        lerp_rgba(bark_r, idle_r, 0.4),
    ]
    death = death_cycle(idle_r, dead_r)
    fall_down = death_cycle(idle_r, dead_r)
    leg_stun = [
        idle_r,
        lerp_rgba(idle_r, sprint_r[0], 0.5),
        mul_rgb(nudge(sprint_r[0], -6), 0.9),
        idle_r,
    ]
    crawl_r = crawl_cycle(dead_r, sprint_r[3])
    crawl_atk = crawl_attack_cycle(dead_r, bite_r)
    crawl_death = [
        crawl_r[0],
        lerp_rgba(crawl_r[0], dead_r, 0.4),
        lerp_rgba(crawl_r[2], dead_r, 0.6),
        dead_r,
        mul_rgb(dead_r, 0.92),
        mul_rgb(dead_r, 0.85),
    ]
    headshot = [punch_corpse_head(fr, 1.0) for fr in death]
    headshot_partial = [punch_corpse_head(fr, 0.45) for fr in death]

    run_l = [flip_h(f) for f in run_r]
    walk_l = [flip_h(f) for f in walk_r]
    bark_l = [flip_h(f) for f in bark]
    attack_l = [flip_h(f) for f in attack]
    hit_body_l = [flip_h(f) for f in hit_body]
    hit_head_l = [flip_h(f) for f in hit_head]
    crawl_l = [flip_h(f) for f in crawl_r]
    crawl_atk_l = [flip_h(f) for f in crawl_atk]

    rows_frames: dict[str, list[np.ndarray]] = {
        "walk_left": walk_l,
        "walk_right": walk_r,
        "run_left": run_l,
        "run_right": run_r,
        "idle": idle,
        "attack_left": attack_l,
        "attack_right": attack,
        "bark_left": bark_l,
        "bark_right": bark,
        "injured_torso": injured,
        "injured_arm": injured,
        "injured_leg": injured_leg,
        "walk_one_arm": injured,
        "run_one_arm": injured,
        "idle_one_arm": injured,
        "attack_one_arm_left": [flip_h(f) for f in injured],
        "attack_one_arm_right": injured,
        "hit_recoil": hit_recoil,
        "hit_body_left": hit_body_l,
        "hit_body_right": hit_body,
        "hit_head_left": hit_head_l,
        "hit_head_right": hit_head,
        "death": death,
        "fall": death,
        "leg_stun": leg_stun,
        "fall_down": fall_down,
        "crawl_left": crawl_l,
        "crawl_right": crawl_r,
        "crawl_attack_left": crawl_atk_l,
        "crawl_attack_right": crawl_atk,
        "crawl_death": crawl_death,
        "headshot_death": headshot,
        "headshot_death_partial": headshot_partial,
    }

    target_standing = standing_height(idle_r)
    print(f"planted idle standing_height={target_standing} cell={CELL_W}x{CELL_H} baseline={BASELINE}")
    for name, frs in (
        ("idle", idle_r),
        ("bark", bark_r),
        ("bite", bite_r),
        ("dead", dead_r),
        ("sprint0", sprint_r[0]),
        ("sprint3", sprint_r[3]),
    ):
        box = opaque_bbox(frs)
        print(f"  {name} bbox={box} h={standing_height(frs)}")

    n_rows = 27
    sheet = np.zeros((n_rows * CELL_H, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    packed: dict[str, dict] = {}
    for spec in ANIMATIONS:
        name = spec["name"]
        frames = rows_frames.get(name) or rows_frames.get(spec.get("source", ""), [])
        if not frames:
            print("missing clip", name)
            continue
        row = int(spec["row"])
        n = int(spec["frames"])
        for i in range(n):
            fr = frames[min(i, len(frames) - 1)]
            y = row * CELL_H
            x = i * CELL_W
            sheet[y : y + CELL_H, x : x + CELL_W] = fr
        packed[name] = {
            "row": row,
            "col": 0,
            "frames": n,
            "fps": float(spec["fps"]),
            "loop": bool(spec["loop"]),
        }
        if "alias_of" in spec:
            packed[name]["alias_of"] = spec["alias_of"]
        if "source" in spec:
            packed[name]["source"] = spec["source"]

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sheet = _strip_green_fringe(sheet)
    fringe = _green_fringe(sheet)
    opaque = int((sheet[:, :, 3] > 24).sum())
    print(f"sheet opaque={opaque} green_fringe={fringe} size={sheet.shape[1]}x{sheet.shape[0]}")
    if fringe != 0:
        raise RuntimeError(f"green fringe pixels remain: {fringe}")
    sheet_img = Image.fromarray(sheet, "RGBA")
    out_cell_w, out_cell_h = CELL_W, CELL_H
    out_baseline = BASELINE
    out_standing = int(target_standing)
    if abs(PACK_SCALE - 1.0) > 1e-6:
        nw = max(1, int(round(sheet_img.size[0] * PACK_SCALE)))
        nh = max(1, int(round(sheet_img.size[1] * PACK_SCALE)))
        sheet_img = sheet_img.resize((nw, nh), Image.Resampling.LANCZOS)
        packed_arr = _strip_green_fringe(np.array(sheet_img.convert("RGBA"), dtype=np.uint8))
        packed_arr[packed_arr[:, :, 3] < 18] = (0, 0, 0, 0)
        fringe = _green_fringe(packed_arr)
        if fringe != 0:
            raise RuntimeError(f"green fringe after pack: {fringe}")
        sheet_img = Image.fromarray(packed_arr, "RGBA")
        out_cell_w = max(1, int(round(CELL_W * PACK_SCALE)))
        out_cell_h = max(1, int(round(CELL_H * PACK_SCALE)))
        out_baseline = int(round(BASELINE * PACK_SCALE))
        out_standing = max(1, int(round(target_standing * PACK_SCALE)))
        print(f"packed {PACK_SCALE}x -> {sheet_img.size} cell={out_cell_w}x{out_cell_h} standing={out_standing}")
    png_path = OUT_DIR / "zombie_dog_sheet.png"
    sheet_img.save(png_path, "PNG", optimize=True)
    print("wrote", png_path, sheet_img.size)

    meta = {
        "set_id": "zombie_dog",
        "sheet": "res://assets/sprites/zombies/zombie_dog_sheet.png",
        "cell_width": out_cell_w,
        "cell_height": out_cell_h,
        "columns": SHEET_COLS,
        "rows": n_rows,
        "baseline": out_baseline,
        "target_standing": out_standing,
        "quadruped": True,
        "source": {
            "sprint": "tools/refs/zombie_dog_sprint_chroma.jpg",
            "poses": "tools/refs/zombie_dog_poses_chroma.jpg",
        },
        "animations": packed,
    }
    json_path = OUT_DIR / "zombie_dog_sheet.json"
    json_path.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", json_path)

    preview = render_sheet_preview(sheet_img, packed)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH, preview.size)
    contact = render_contact_sheet(rows_frames)
    CONTACT_PATH.parent.mkdir(parents=True, exist_ok=True)
    contact.save(CONTACT_PATH, "PNG")
    print("wrote", CONTACT_PATH, contact.size)
    return meta


def render_sheet_preview(sheet: Image.Image, packed: dict) -> Image.Image:
    """Compact labeled preview (cells downscaled) so the artifact stays readable."""
    disp_w, disp_h = 160, 120
    cell_w = max(1, sheet.size[0] // SHEET_COLS)
    cell_h = max(1, sheet.size[1] // 27)
    scale_x = disp_w / float(cell_w)
    scale_y = disp_h / float(cell_h)
    small = sheet.resize(
        (max(1, int(round(sheet.size[0] * scale_x))), max(1, int(round(sheet.size[1] * scale_y)))),
        Image.Resampling.LANCZOS,
    )
    bg = Image.new("RGBA", small.size, (18, 14, 16, 255))
    bg.paste(small, (0, 0), small)
    draw = ImageDraw.Draw(bg)
    font = _font(12)
    name_by_row = {}
    for k, v in packed.items():
        if "alias_of" in v or "source" in v:
            continue
        name_by_row[int(v["row"])] = k
    for r, name in sorted(name_by_row.items()):
        y = int(round(r * disp_h))
        draw.line([(0, y), (bg.size[0], y)], fill=(60, 50, 40, 255), width=1)
        draw.text((4, y + 2), name, fill=(230, 200, 140, 255), font=font)
    for c in range(SHEET_COLS + 1):
        x = int(round(c * disp_w))
        draw.line([(x, 0), (x, bg.size[1])], fill=(40, 34, 30, 180), width=1)
    return bg


def render_contact_sheet(rows_frames: dict) -> Image.Image:
    clips = [
        ("idle", "Idle"),
        ("walk_right", "Trot (from gallop plates)"),
        ("run_right", "Sprint / gallop"),
        ("bark_right", "Bark (head-back / open jaw)"),
        ("attack_right", "Bite / lunge"),
        ("hit_recoil", "Hurt"),
        ("death", "Death"),
        ("headshot_death", "Headshot death"),
        ("crawl_right", "Crawl"),
    ]
    font = _font(16)
    title = _font(22)
    disp_w, disp_h = 200, 150
    pad_x, pad_y, header, label_h = 10, 8, 72, 26
    cols = 6
    W = 36 + cols * (disp_w + pad_x)
    H = header + len(clips) * (disp_h + label_h + pad_y) + 28
    bg = Image.new("RGBA", (W, H), (16, 12, 14, 255))
    draw = ImageDraw.Draw(bg)
    draw.text(
        (18, 14),
        "Zombie Dog  —  hand-illustrated animation contact sheet",
        fill=(230, 204, 140, 255),
        font=title,
    )
    draw.text(
        (18, 44),
        "Chroma-keyed #00FF00 plates  •  shared paw baseline  •  derived trot / hurt / death / crawl",
        fill=(170, 150, 120, 255),
        font=font,
    )
    y = header
    for key, label in clips:
        frames = rows_frames.get(key, [])
        draw.text((18, y), label, fill=(220, 190, 130, 255), font=font)
        y += label_h
        for i, fr in enumerate(frames[:cols]):
            x = 18 + i * (disp_w + pad_x)
            cell_bg = Image.new("RGBA", (disp_w, disp_h), (28, 22, 20, 255))
            bg.paste(cell_bg, (x, y))
            spr = Image.fromarray(fr, "RGBA").resize((disp_w, disp_h), Image.Resampling.LANCZOS)
            bg.alpha_composite(spr, (x, y))
            # Ground line at the shared baseline, scaled into the preview cell.
            gy = y + int(round(BASELINE * (disp_h / float(CELL_H))))
            draw.line([(x, gy), (x + disp_w, gy)], fill=(70, 110, 70, 90), width=1)
        y += disp_h + pad_y
    return bg


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    sys.exit(main())
