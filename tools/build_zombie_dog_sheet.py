#!/usr/bin/env python3
"""Assemble the zombie-dog RGBA sprite sheet.

Procedural ink-and-wash quadruped: exposed flank ribcage on every frame,
dedicated bark (head-back / open-jaw), bounding sprint, bite/lunge, hurt,
knockdown, crawl, and death. Writes:

  assets/sprites/zombies/zombie_dog_sheet.png
  assets/sprites/zombies/zombie_dog_sheet.json
  /opt/cursor/artifacts/zombie_dog_sheet_preview.png
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "assets" / "sprites" / "zombies"
PREVIEW_PATH = Path("/opt/cursor/artifacts/zombie_dog_sheet_preview.png")
CONTACT_PATH = Path("/opt/cursor/artifacts/zombie_dog_animation_sheet.png")

CELL_W = 160
CELL_H = 128
BASELINE = 120
SHEET_COLS = 6
TARGET_STANDING = 52  # withers-to-soles in sheet pixels
CX = CELL_W // 2
SCALE = 2  # supersample

# Palette — sickly Last-Stand greys/browns, no screen-green.
FUR = np.array([78, 72, 58, 255], dtype=np.float32)
FUR_DK = np.array([42, 38, 32, 255], dtype=np.float32)
FUR_LT = np.array([108, 104, 82, 255], dtype=np.float32)
SKIN = np.array([126, 128, 102, 255], dtype=np.float32)
SKIN_DK = np.array([86, 90, 68, 255], dtype=np.float32)
INK = np.array([18, 12, 10, 255], dtype=np.float32)
BONE = np.array([214, 200, 168, 255], dtype=np.float32)
BONE_DK = np.array([168, 150, 118, 255], dtype=np.float32)
CAVITY = np.array([28, 6, 6, 255], dtype=np.float32)
FLESH = np.array([148, 32, 24, 255], dtype=np.float32)
BLOOD = np.array([132, 18, 16, 255], dtype=np.float32)
BLOOD_DK = np.array([72, 10, 8, 255], dtype=np.float32)
EYE = np.array([176, 28, 18, 255], dtype=np.float32)
EYE_GLOW = np.array([220, 70, 42, 255], dtype=np.float32)
TONGUE = np.array([148, 42, 48, 255], dtype=np.float32)
TEETH = np.array([232, 224, 206, 255], dtype=np.float32)
NOSE = np.array([28, 22, 20, 255], dtype=np.float32)
PAD = np.array([42, 28, 24, 255], dtype=np.float32)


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


def empty(w: int, h: int) -> np.ndarray:
    return np.zeros((h, w, 4), dtype=np.float32)


def _stamp_disk(img: np.ndarray, cx: float, cy: float, rx: float, ry: float, col: np.ndarray, softness: float = 0.7) -> None:
    h, w = img.shape[:2]
    x0 = max(0, int(math.floor(cx - rx - 2)))
    x1 = min(w, int(math.ceil(cx + rx + 3)))
    y0 = max(0, int(math.floor(cy - ry - 2)))
    y1 = min(h, int(math.ceil(cy + ry + 3)))
    if x1 <= x0 or y1 <= y0:
        return
    ys, xs = np.ogrid[y0:y1, x0:x1]
    dx = (xs - cx) / max(rx, 0.01)
    dy = (ys - cy) / max(ry, 0.01)
    d = np.sqrt(dx * dx + dy * dy)
    a = np.clip((1.0 - d) / max(softness / max(min(rx, ry), 0.5), 0.08), 0.0, 1.0)
    patch = img[y0:y1, x0:x1]
    src_a = (col[3] / 255.0) * a
    dst_a = patch[:, :, 3] / 255.0
    out_a = src_a + dst_a * (1.0 - src_a)
    for c in range(3):
        num = col[c] * src_a + patch[:, :, c] * dst_a * (1.0 - src_a)
        patch[:, :, c] = np.where(out_a > 1e-5, num / np.maximum(out_a, 1e-5), patch[:, :, c])
    patch[:, :, 3] = out_a * 255.0


def _stamp_capsule(img: np.ndarray, x0: float, y0: float, x1: float, y1: float, r0: float, r1: float, col: np.ndarray) -> None:
    steps = max(6, int(math.hypot(x1 - x0, y1 - y0) / 1.6))
    for i in range(steps + 1):
        t = i / steps
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        r = r0 + (r1 - r0) * t
        _stamp_disk(img, x, y, r, r * 0.92, col, softness=0.85)


def _stamp_poly(img: np.ndarray, pts: list[tuple[float, float]], col: np.ndarray) -> None:
    if len(pts) < 3:
        return
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    minx, maxx = int(math.floor(min(xs))), int(math.ceil(max(xs)))
    miny, maxy = int(math.floor(min(ys))), int(math.ceil(max(ys)))
    h, w = img.shape[:2]
    minx, maxx = max(0, minx), min(w, maxx)
    miny, maxy = max(0, miny), min(h, maxy)
    if maxx <= minx or maxy <= miny:
        return
    # Rasterize via PIL for the polygon, then composite.
    mask = Image.new("L", (maxx - minx, maxy - miny), 0)
    local = [(p[0] - minx, p[1] - miny) for p in pts]
    ImageDraw.Draw(mask).polygon(local, fill=255)
    m = np.array(mask, dtype=np.float32) / 255.0
    patch = img[miny:maxy, minx:maxx]
    src_a = (col[3] / 255.0) * m
    dst_a = patch[:, :, 3] / 255.0
    out_a = src_a + dst_a * (1.0 - src_a)
    for c in range(3):
        num = col[c] * src_a + patch[:, :, c] * dst_a * (1.0 - src_a)
        patch[:, :, c] = np.where(out_a > 1e-5, num / np.maximum(out_a, 1e-5), patch[:, :, c])
    patch[:, :, 3] = out_a * 255.0


def _rot(px: float, py: float, ox: float, oy: float, deg: float) -> tuple[float, float]:
    rad = math.radians(deg)
    c, s = math.cos(rad), math.sin(rad)
    dx, dy = px - ox, py - oy
    return ox + c * dx - s * dy, oy + s * dx + c * dy


def _lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def base_pose() -> dict[str, tuple[float, float]]:
    """Canonical RIGHT-facing idle joints in cell space (pre-supersample)."""
    return {
        "hip": (70.0, 88.0),
        "chest": (104.0, 84.0),
        "withers": (98.0, 70.0),
        "neck": (116.0, 74.0),
        "head": (128.0, 66.0),
        "snout": (142.0, 72.0),
        "jaw": (138.0, 78.0),
        "ear": (122.0, 50.0),
        "ear2": (116.0, 54.0),
        "tail": (50.0, 94.0),
        "tail_tip": (36.0, 108.0),
        "sh_f": (108.0, 88.0),
        "el_f": (106.0, 104.0),
        "wr_f": (110.0, 114.0),
        "pw_f": (118.0, 120.0),
        "sh_f2": (100.0, 90.0),
        "el_f2": (96.0, 106.0),
        "wr_f2": (100.0, 115.0),
        "pw_f2": (108.0, 120.0),
        "sh_h": (66.0, 90.0),
        "st_h": (58.0, 104.0),
        "hk_h": (66.0, 113.0),
        "pw_h": (74.0, 120.0),
        "sh_h2": (74.0, 92.0),
        "st_h2": (68.0, 106.0),
        "hk_h2": (76.0, 114.0),
        "pw_h2": (84.0, 120.0),
    }


def copy_pose(p: dict) -> dict[str, tuple[float, float]]:
    return {k: (float(v[0]), float(v[1])) for k, v in p.items()}


def shift_pose(p: dict, dx: float, dy: float) -> dict:
    return {k: (v[0] + dx, v[1] + dy) for k, v in p.items()}


def apply_leg_cycle(p: dict, t: float, amp: float, bound: bool = False) -> dict:
    """t in [0, 1). Opposite-phase trot, or rotary bound if bound=True."""
    out = copy_pose(p)
    s = math.sin(t * math.tau)
    c = math.cos(t * math.tau)
    s2 = math.sin(t * math.tau + math.pi)
    c2 = math.cos(t * math.tau + math.pi)
    if bound:
        # Both fronts together, hinds opposite — a sprinting bound.
        front_x, front_y = amp * 1.15 * s, amp * 0.45 * max(0.0, -c)
        hind_x, hind_y = amp * 1.15 * s2, amp * 0.5 * max(0.0, -c2)
        bob = amp * 0.28 * math.sin(t * math.tau * 2.0 + 0.4)
        stretch = amp * 0.22 * s
        out["chest"] = (p["chest"][0] + stretch, p["chest"][1] - bob)
        out["withers"] = (p["withers"][0] + stretch * 0.8, p["withers"][1] - bob)
        out["hip"] = (p["hip"][0] - stretch * 0.6, p["hip"][1] - bob * 0.7)
        out["neck"] = (p["neck"][0] + stretch * 1.1, p["neck"][1] - bob * 0.5)
        out["head"] = (p["head"][0] + stretch * 1.2, p["head"][1] - bob * 0.35)
        out["snout"] = (p["snout"][0] + stretch * 1.25, p["snout"][1] - bob * 0.25)
        out["jaw"] = (p["jaw"][0] + stretch * 1.25, p["jaw"][1] - bob * 0.2)
        out["ear"] = (p["ear"][0] + stretch, p["ear"][1] - bob)
        out["ear2"] = (p["ear2"][0] + stretch, p["ear2"][1] - bob)
        fx, fy = front_x, front_y
        hx, hy = hind_x, hind_y
        for k in ("sh_f", "el_f", "wr_f", "pw_f", "sh_f2", "el_f2", "wr_f2", "pw_f2"):
            out[k] = (p[k][0] + fx, p[k][1] + fy * (1.4 if "pw" in k or "wr" in k else 0.7))
        for k in ("sh_h", "st_h", "hk_h", "pw_h", "sh_h2", "st_h2", "hk_h2", "pw_h2"):
            out[k] = (p[k][0] + hx, p[k][1] + hy * (1.4 if "pw" in k or "hk" in k else 0.7))
        out["tail"] = (p["tail"][0] - stretch * 0.4, p["tail"][1] - bob * 0.4 + amp * 0.2 * s)
        out["tail_tip"] = (p["tail_tip"][0] - stretch * 0.5, p["tail_tip"][1] + amp * 0.45 * s)
        return out
    # Trot: diagonal pairs.
    f1x, f1y = amp * 0.7 * s, amp * 0.22 * max(0.0, -c)
    f2x, f2y = amp * 0.7 * s2, amp * 0.22 * max(0.0, -c2)
    bob = amp * 0.12 * abs(s)
    out["chest"] = (p["chest"][0], p["chest"][1] - bob)
    out["withers"] = (p["withers"][0], p["withers"][1] - bob)
    out["hip"] = (p["hip"][0], p["hip"][1] - bob * 0.8)
    out["head"] = (p["head"][0], p["head"][1] - bob * 0.4)
    out["snout"] = (p["snout"][0], p["snout"][1] - bob * 0.3)
    out["jaw"] = (p["jaw"][0], p["jaw"][1] - bob * 0.3)
    out["neck"] = (p["neck"][0], p["neck"][1] - bob * 0.5)
    out["ear"] = (p["ear"][0], p["ear"][1] - bob)
    out["ear2"] = (p["ear2"][0], p["ear2"][1] - bob)
    for k, dx, dy in (
        ("sh_f", f1x * 0.4, f1y * 0.4),
        ("el_f", f1x * 0.7, f1y * 0.8),
        ("wr_f", f1x, f1y),
        ("pw_f", f1x * 1.1, f1y * 1.15),
        ("sh_f2", f2x * 0.4, f2y * 0.4),
        ("el_f2", f2x * 0.7, f2y * 0.8),
        ("wr_f2", f2x, f2y),
        ("pw_f2", f2x * 1.1, f2y * 1.15),
        ("sh_h", f2x * 0.35, f2y * 0.35),
        ("st_h", f2x * 0.7, f2y * 0.8),
        ("hk_h", f2x, f2y),
        ("pw_h", f2x * 1.1, f2y * 1.15),
        ("sh_h2", f1x * 0.35, f1y * 0.35),
        ("st_h2", f1x * 0.7, f1y * 0.8),
        ("hk_h2", f1x, f1y),
        ("pw_h2", f1x * 1.1, f1y * 1.15),
    ):
        out[k] = (p[k][0] + dx, p[k][1] + dy)
    out["tail"] = (p["tail"][0], p["tail"][1] + amp * 0.12 * s)
    out["tail_tip"] = (p["tail_tip"][0], p["tail_tip"][1] + amp * 0.35 * s)
    return out


def pose_bark(p: dict, i: int, n: int = 4) -> tuple[dict, float]:
    u = i / max(n - 1, 1)
    # Head lifts back, jaw drops.
    lift = 16.0 * math.sin(math.pi * min(u * 1.15, 1.0))
    jaw = 0.2 + 0.95 * math.sin(math.pi * min(u * 1.05, 1.0))
    out = copy_pose(p)
    hx, hy = p["head"]
    for k in ("head", "snout", "jaw", "ear", "ear2"):
        x, y = _rot(p[k][0], p[k][1], p["neck"][0], p["neck"][1], -lift)
        out[k] = (x, y)
    # Jaw hinge around the head.
    jx, jy = out["jaw"]
    sx, sy = out["snout"]
    out["jaw"] = (jx - 1.0 * jaw, jy + 9.0 * jaw)
    out["snout"] = (sx + 1.5 * jaw, sy - 2.0 * jaw)
    out["chest"] = (p["chest"][0], p["chest"][1] - 1.5 * jaw)
    return out, jaw


def pose_bite(p: dict, i: int, n: int = 4) -> tuple[dict, float]:
    u = i / max(n - 1, 1)
    lunge = 14.0 * math.sin(math.pi * min(u * 1.05, 1.0))
    jaw = 0.2 + 0.75 * math.sin(math.pi * min(max(u * 1.3, 0.0), 1.0))
    if u > 0.7:
        jaw *= 0.35  # snap shut
    out = copy_pose(p)
    for k, v in p.items():
        if k.startswith("sh_h") or k.startswith("st_") or k.startswith("hk_") or k.startswith("pw_h"):
            out[k] = (v[0] - lunge * 0.15, v[1])
        else:
            out[k] = (v[0] + lunge * (1.05 if "head" in k or "snout" in k or "jaw" in k or "ear" in k else 0.55), v[1] - lunge * 0.08)
    out["jaw"] = (out["jaw"][0] - 1.0 * jaw, out["jaw"][1] + 8.0 * jaw)
    return out, jaw


def pose_recoil(p: dict, i: int, n: int = 4, head: bool = False) -> dict:
    u = i / max(n - 1, 1)
    kick = (12.0 if head else 8.0) * math.sin(math.pi * u)
    out = copy_pose(p)
    for k, v in p.items():
        extra = 4.0 * u if head and k in ("head", "snout", "jaw", "ear", "ear2") else 0.0
        out[k] = (v[0] - kick - extra * 0.4, v[1] + extra * 0.5)
    return out


def pose_hunch(p: dict, i: int, n: int = 4, limp: bool = False) -> dict:
    u = 0.4 + 0.12 * math.sin(t := (2.0 * math.pi * i / max(n, 1)))
    out = copy_pose(p)
    drop = 5.0 * u
    for k, v in p.items():
        out[k] = (v[0] - 2.0 * u, v[1] + drop * (0.4 if "pw" in k else 1.0))
    out["head"] = (p["head"][0] - 4.0 * u, p["head"][1] + 6.0 * u)
    out["snout"] = (p["snout"][0] - 3.0 * u, p["snout"][1] + 7.0 * u)
    out["jaw"] = (p["jaw"][0] - 3.0 * u, p["jaw"][1] + 8.0 * u)
    if limp:
        for k in ("pw_h", "hk_h", "st_h"):
            out[k] = (out[k][0] + 6.0, out[k][1] - 4.0)
    return out


def pose_idle(p: dict, i: int, n: int = 4) -> dict:
    t = 2.0 * math.pi * i / max(n, 1)
    bob = 1.4 * math.sin(t)
    out = copy_pose(p)
    for k, v in p.items():
        if k.startswith("pw"):
            out[k] = v
        else:
            out[k] = (v[0], v[1] - bob * (0.35 if "head" in k or "snout" in k or "jaw" in k else 1.0))
    out["tail_tip"] = (p["tail_tip"][0], p["tail_tip"][1] + 2.2 * math.sin(t + 0.6))
    return out


def pose_collapse(p: dict, u: float, onto_side: bool = True) -> dict:
    out = copy_pose(p)
    drop = 18.0 * u
    back = 10.0 * u
    for k, v in p.items():
        x, y = v[0] - back * (0.4 if "pw" in k else 1.0), v[1] + drop
        if onto_side:
            # Rotate around hip toward the ground.
            x, y = _rot(x, y, p["hip"][0] - back, BASELINE - 4, 52.0 * u)
        out[k] = (x, min(y, BASELINE - (0 if "pw" in k else 2)))
    return out


def pose_crawl(p: dict, i: int, n: int = 6, attack: bool = False) -> dict:
    t = 2.0 * math.pi * i / max(n, 1)
    out = copy_pose(p)
    # Flatten onto the ground, head toward +X.
    for k, v in p.items():
        x = v[0] + 8.0
        y = _lerp(v[1], BASELINE - 10.0, 0.72)
        out[k] = (x, y)
    drag = 6.0 * math.sin(t)
    reach = 10.0 * math.sin(math.pi * i / max(n - 1, 1)) if attack else 0.0
    for k in ("head", "snout", "jaw", "neck", "ear", "ear2", "sh_f", "el_f", "wr_f", "pw_f"):
        out[k] = (out[k][0] + drag + reach, out[k][1])
    out["pw_f"] = (out["pw_f"][0], BASELINE)
    out["pw_f2"] = (out["pw_f2"][0] + drag * 0.5, BASELINE)
    out["pw_h"] = (out["pw_h"][0] - 4.0, BASELINE)
    out["pw_h2"] = (out["pw_h2"][0] - 2.0, BASELINE)
    return out


def _fur_color(rng: np.random.Generator, dark: bool = False) -> np.ndarray:
    base = FUR_DK if dark else FUR
    jitter = rng.normal(0, 7, 3)
    col = base.copy()
    col[:3] = np.clip(col[:3] + jitter, 0, 255)
    return col


def draw_dog(pose: dict, jaw_open: float = 0.12, headless: bool = False, partial_head: bool = False, extra_blood: float = 0.0) -> np.ndarray:
    """Draw a RIGHT-facing dog into a supersampled canvas, then downscale to a cell."""
    W, H = CELL_W * SCALE, CELL_H * SCALE
    img = empty(W, H)
    rng = np.random.default_rng(7)

    def P(k: str) -> tuple[float, float]:
        x, y = pose[k]
        return x * SCALE, y * SCALE

    hip, chest = P("hip"), P("chest")
    withers, neck = P("withers"), P("neck")
    head, snout, jaw = P("head"), P("snout"), P("jaw")
    ear, ear2 = P("ear"), P("ear2")
    tail, tip = P("tail"), P("tail_tip")

    # --- far legs (darker) ---
    _leg(img, P("sh_f2"), P("el_f2"), P("wr_f2"), P("pw_f2"), dark=True)
    _leg(img, P("sh_h2"), P("st_h2"), P("hk_h2"), P("pw_h2"), dark=True, hind=True)

    # tail
    _stamp_capsule(img, hip[0] - 6, hip[1] + 2, tail[0], tail[1], 5.5 * SCALE / 2, 3.2 * SCALE / 2, FUR_DK)
    _stamp_capsule(img, tail[0], tail[1], tip[0], tip[1], 3.2 * SCALE / 2, 2.0 * SCALE / 2, FUR)

    # body
    _stamp_disk(img, hip[0], hip[1] - 4 * SCALE, 17 * SCALE, 15 * SCALE, FUR)
    _stamp_disk(img, chest[0], chest[1] - 2 * SCALE, 16 * SCALE, 14 * SCALE, FUR_LT)
    _stamp_capsule(img, hip[0], hip[1] - 6 * SCALE, chest[0], chest[1] - 6 * SCALE, 14 * SCALE, 13 * SCALE, FUR)
    _stamp_disk(img, withers[0], withers[1], 12 * SCALE, 9 * SCALE, FUR_DK)
    # belly
    _stamp_capsule(img, hip[0] + 2 * SCALE, hip[1] + 6 * SCALE, chest[0] - 2 * SCALE, chest[1] + 8 * SCALE, 7 * SCALE, 6 * SCALE, SKIN_DK)

    # exposed ribcage — always the same local construction on the flank
    _draw_ribs(img, chest, hip, withers)

    # extra belly tear
    if extra_blood > 0.0:
        mx = (chest[0] + hip[0]) * 0.5
        my = (chest[1] + hip[1]) * 0.5 + 6 * SCALE
        _stamp_disk(img, mx, my, 7 * SCALE, 5 * SCALE, FLESH)
        _stamp_disk(img, mx, my, 4 * SCALE, 3 * SCALE, CAVITY)

    # neck — stop at the collar if the head is gone so no snout-shaped stump remains
    _stamp_capsule(img, chest[0] + 4 * SCALE, chest[1] - 6 * SCALE, neck[0], neck[1], 8 * SCALE, 6.5 * SCALE, FUR)
    if not headless:
        _stamp_capsule(img, neck[0], neck[1], head[0] - 2 * SCALE, head[1] + 2 * SCALE, 6.5 * SCALE, 7 * SCALE, FUR)

    # hackles / fur tufts along the spine
    _fur_tufts(img, hip, withers, chest)

    # near legs
    _leg(img, P("sh_h"), P("st_h"), P("hk_h"), P("pw_h"), hind=True)
    _leg(img, P("sh_f"), P("el_f"), P("wr_f"), P("pw_f"))

    if not headless:
        _draw_head(img, head, snout, jaw, ear, ear2, jaw_open, partial_head)
    else:
        _stamp_disk(img, neck[0] + 2 * SCALE, neck[1], 7 * SCALE, 6 * SCALE, FLESH)
        _stamp_disk(img, neck[0] + 3 * SCALE, neck[1], 4 * SCALE, 3.4 * SCALE, CAVITY)
        _stamp_disk(img, neck[0] + 4 * SCALE, neck[1] + 7 * SCALE, 2.2 * SCALE, 6 * SCALE, BLOOD)
        _stamp_disk(img, neck[0], neck[1] + 1 * SCALE, 2.4 * SCALE, 1.6 * SCALE, BONE)

    # blood drips from the cavity — consistent landmark
    rib_cx = (chest[0] * 0.55 + hip[0] * 0.45)
    rib_cy = (chest[1] * 0.45 + hip[1] * 0.55) + 2 * SCALE
    _stamp_disk(img, rib_cx + 2 * SCALE, rib_cy + 10 * SCALE, 1.6 * SCALE, 4.5 * SCALE, BLOOD)
    _stamp_disk(img, rib_cx - 3 * SCALE, rib_cy + 7 * SCALE, 1.2 * SCALE, 3.2 * SCALE, BLOOD_DK)

    # ink outline + grain
    img = _ink_outline(img)
    img = _grain(img, rng)
    # downscale
    rgba = np.clip(img, 0, 255).astype(np.uint8)
    pil = Image.fromarray(rgba, "RGBA").resize((CELL_W, CELL_H), Image.Resampling.LANCZOS)
    cell = np.array(pil, dtype=np.uint8)
    cell = _strip_green_fringe(cell)
    cell = _plant(cell)
    cell = _strip_green_fringe(cell)
    return cell


def _strip_green_fringe(rgba: np.ndarray) -> np.ndarray:
    out = rgba.copy()
    r = out[:, :, 0].astype(np.int16)
    g = out[:, :, 1].astype(np.int16)
    b = out[:, :, 2].astype(np.int16)
    a = out[:, :, 3]
    # LANCZOS ringing on ink edges can mint neon-green specks.
    drop = (a < 12) | ((g > 150) & (g > r + 18) & (g > b + 18) & (r < 90) & (b < 90))
    out[drop] = 0
    remain = out[:, :, 3] > 0
    rr = out[:, :, 0].astype(np.int16)
    gg = out[:, :, 1].astype(np.int16)
    bb = out[:, :, 2].astype(np.int16)
    mx = np.maximum(rr, bb)
    over = remain & (gg > mx + 4)
    out[:, :, 1] = np.where(over, np.minimum(gg, mx + 2).astype(np.uint8), out[:, :, 1])
    return out


def _fur_tufts(img: np.ndarray, hip, withers, chest) -> None:
    pts = [
        (hip[0] - 4 * SCALE, hip[1] - 12 * SCALE),
        (hip[0] + 8 * SCALE, withers[1] - 4 * SCALE),
        (withers[0], withers[1] - 8 * SCALE),
        (chest[0] - 4 * SCALE, withers[1] - 3 * SCALE),
        (chest[0] + 6 * SCALE, chest[1] - 14 * SCALE),
    ]
    for i, (x, y) in enumerate(pts):
        _stamp_poly(
            img,
            [
                (x - 3 * SCALE, y + 6 * SCALE),
                (x, y - (4 + i % 2) * SCALE),
                (x + 3.4 * SCALE, y + 5 * SCALE),
            ],
            FUR_DK if i % 2 == 0 else FUR,
        )


def _leg(img, sh, el, wr, pw, dark: bool = False, hind: bool = False) -> None:
    col = FUR_DK if dark else FUR
    r_sh = 7.0 * SCALE if hind else 6.2 * SCALE
    _stamp_disk(img, sh[0], sh[1], r_sh, r_sh * 0.9, col)
    _stamp_capsule(img, sh[0], sh[1], el[0], el[1], r_sh * 0.7, 4.2 * SCALE, col)
    _stamp_capsule(img, el[0], el[1], wr[0], wr[1], 4.0 * SCALE, 3.2 * SCALE, FUR_DK if not dark else FUR_DK)
    _stamp_capsule(img, wr[0], wr[1], pw[0], pw[1], 3.2 * SCALE, 2.8 * SCALE, SKIN_DK)
    _stamp_disk(img, pw[0], pw[1], 4.4 * SCALE, 2.6 * SCALE, PAD)
    # claws
    for ox in (-2.2, 0.4, 2.6):
        _stamp_disk(img, pw[0] + ox * SCALE, pw[1] + 1.2 * SCALE, 0.9 * SCALE, 1.4 * SCALE, INK)


def _draw_ribs(img: np.ndarray, chest: tuple[float, float], hip: tuple[float, float], withers: tuple[float, float]) -> None:
    """Exposed flank ribcage — same construction every frame so bones read consistently."""
    cx = chest[0] * 0.58 + hip[0] * 0.42
    cy = withers[1] * 0.35 + chest[1] * 0.65 + 2 * SCALE
    # cavity
    _stamp_disk(img, cx, cy + 2 * SCALE, 13 * SCALE, 9.5 * SCALE, FLESH)
    _stamp_disk(img, cx - 1 * SCALE, cy + 2 * SCALE, 10.5 * SCALE, 7.5 * SCALE, CAVITY)
    _stamp_disk(img, cx - 2 * SCALE, cy + 3 * SCALE, 7 * SCALE, 5 * SCALE, BLOOD_DK)
    # spine bar
    _stamp_capsule(img, cx - 9 * SCALE, cy - 5 * SCALE, cx + 9 * SCALE, cy - 6 * SCALE, 1.6 * SCALE, 1.4 * SCALE, BONE)
    # 5 ribs arcing down from the spine
    for i, t in enumerate((-0.85, -0.45, 0.0, 0.42, 0.82)):
        rx = cx + t * 9.5 * SCALE
        top = (rx, cy - 5.2 * SCALE)
        bot = (rx + 1.5 * SCALE * (1 if t > 0 else -0.2), cy + 6.5 * SCALE)
        _stamp_capsule(img, top[0], top[1], bot[0], bot[1], 1.55 * SCALE, 1.15 * SCALE, BONE)
        _stamp_capsule(img, top[0] - 0.6 * SCALE, top[1], bot[0] - 0.8 * SCALE, bot[1] - 0.5 * SCALE, 0.6 * SCALE, 0.5 * SCALE, BONE_DK)
    # wet rim
    _stamp_disk(img, cx + 8 * SCALE, cy + 1 * SCALE, 2.2 * SCALE, 3.4 * SCALE, FLESH)
    _stamp_disk(img, cx - 8 * SCALE, cy + 4 * SCALE, 2.0 * SCALE, 2.6 * SCALE, BLOOD)


def _draw_head(img, head, snout, jaw, ear, ear2, jaw_open: float, partial: bool) -> None:
    # ears — one torn
    _stamp_poly(img, [
        (ear[0] - 2 * SCALE, head[1] - 2 * SCALE),
        (ear[0] - 1 * SCALE, ear[1] - 2 * SCALE),
        (ear[0] + 5 * SCALE, ear[1] + 2 * SCALE),
        (ear[0] + 3 * SCALE, head[1]),
    ], FUR_DK)
    _stamp_poly(img, [
        (ear2[0] - 4 * SCALE, head[1]),
        (ear2[0] - 1 * SCALE, ear2[1] + 2 * SCALE),
        (ear2[0] + 3 * SCALE, ear2[1] + 6 * SCALE),
        (ear2[0], head[1] + 2 * SCALE),
    ], FUR)  # torn stub
    _stamp_disk(img, ear2[0] + 1 * SCALE, ear2[1] + 4 * SCALE, 2.2 * SCALE, 1.6 * SCALE, FLESH)

    # skull
    _stamp_disk(img, head[0], head[1] + 2 * SCALE, 9.5 * SCALE, 8.2 * SCALE, FUR_LT)
    _stamp_disk(img, head[0] - 1 * SCALE, head[1] + 1 * SCALE, 7 * SCALE, 6 * SCALE, SKIN)
    # snout
    _stamp_capsule(img, head[0] + 2 * SCALE, head[1] + 4 * SCALE, snout[0], snout[1], 5.2 * SCALE, 3.6 * SCALE, SKIN)
    _stamp_disk(img, snout[0], snout[1] - 1 * SCALE, 3.4 * SCALE, 2.8 * SCALE, SKIN_DK)
    _stamp_disk(img, snout[0] + 1.5 * SCALE, snout[1] - 1.5 * SCALE, 2.2 * SCALE, 1.8 * SCALE, NOSE)

    # jaw / open mouth
    jy = jaw[1] + 2.5 * SCALE * jaw_open
    _stamp_capsule(img, head[0] + 1 * SCALE, head[1] + 7 * SCALE, jaw[0], jy, 4.2 * SCALE, 3.0 * SCALE, SKIN_DK)
    if jaw_open > 0.25:
        # open maw
        mx = (snout[0] + jaw[0]) * 0.5
        my = (snout[1] + jy) * 0.5
        _stamp_disk(img, mx - 1 * SCALE, my, 4.5 * SCALE, 3.2 * SCALE + 2.5 * SCALE * jaw_open, CAVITY)
        _stamp_disk(img, mx, my + 1 * SCALE, 3.2 * SCALE, 2.0 * SCALE, BLOOD_DK)
        # teeth
        for i, ox in enumerate((-3.0, -1.0, 1.2, 3.2)):
            _stamp_disk(img, mx + ox * SCALE, my - 2.2 * SCALE, 0.7 * SCALE, 1.5 * SCALE, TEETH)
        for ox in (-2.2, 0.2, 2.4):
            _stamp_disk(img, mx + ox * SCALE, my + 2.4 * SCALE + 1.5 * SCALE * jaw_open, 0.65 * SCALE, 1.3 * SCALE, TEETH)
        # tongue
        _stamp_capsule(img, mx, my, mx + 3 * SCALE, my + 3.5 * SCALE + 4 * SCALE * jaw_open, 1.8 * SCALE, 1.3 * SCALE, TONGUE)
    else:
        _stamp_capsule(img, head[0] + 4 * SCALE, head[1] + 7 * SCALE, snout[0] - 2 * SCALE, snout[1] + 3 * SCALE, 1.4 * SCALE, 1.1 * SCALE, INK)

    # eye
    ex, ey = head[0] + 3.5 * SCALE, head[1] + 1.5 * SCALE
    _stamp_disk(img, ex, ey, 2.6 * SCALE, 2.2 * SCALE, INK)
    _stamp_disk(img, ex + 0.3 * SCALE, ey, 1.5 * SCALE, 1.3 * SCALE, EYE)
    _stamp_disk(img, ex + 0.6 * SCALE, ey - 0.3 * SCALE, 0.7 * SCALE, 0.6 * SCALE, EYE_GLOW)

    if partial:
        # blow out the rear of the skull, keep jaw
        _stamp_disk(img, head[0] - 4 * SCALE, head[1] - 2 * SCALE, 6 * SCALE, 5.5 * SCALE, np.array([0, 0, 0, 0], dtype=np.float32))
        # carve by setting alpha 0 in an ellipse
        _carve_ellipse(img, head[0] - 3 * SCALE, head[1] - 1 * SCALE, 6.5 * SCALE, 5.5 * SCALE)
        _stamp_disk(img, head[0] - 1 * SCALE, head[1] + 1 * SCALE, 3.5 * SCALE, 3 * SCALE, CAVITY)
        _stamp_disk(img, head[0], head[1] + 2 * SCALE, 2.2 * SCALE, 2.4 * SCALE, BLOOD)


def _carve_ellipse(img: np.ndarray, cx: float, cy: float, rx: float, ry: float) -> None:
    h, w = img.shape[:2]
    x0 = max(0, int(cx - rx - 1))
    x1 = min(w, int(cx + rx + 2))
    y0 = max(0, int(cy - ry - 1))
    y1 = min(h, int(cy + ry + 2))
    ys, xs = np.ogrid[y0:y1, x0:x1]
    d = ((xs - cx) / max(rx, 0.01)) ** 2 + ((ys - cy) / max(ry, 0.01)) ** 2
    patch = img[y0:y1, x0:x1]
    kill = d < 1.0
    patch[kill, 3] = 0
    rim = (d >= 1.0) & (d < 1.25) & (patch[:, :, 3] > 20)
    for c, v in enumerate(CAVITY[:3]):
        patch[:, :, c] = np.where(rim, v, patch[:, :, c])


def _ink_outline(img: np.ndarray) -> np.ndarray:
    a = img[:, :, 3]
    opaque = a > 40
    pad = np.pad(opaque, 1, mode="constant")
    n = (
        pad[:-2, 1:-1].astype(np.uint8)
        + pad[2:, 1:-1].astype(np.uint8)
        + pad[1:-1, :-2].astype(np.uint8)
        + pad[1:-1, 2:].astype(np.uint8)
        + pad[:-2, :-2].astype(np.uint8)
        + pad[:-2, 2:].astype(np.uint8)
        + pad[2:, :-2].astype(np.uint8)
        + pad[2:, 2:].astype(np.uint8)
    )
    edge = opaque & (n < 8)
    out = img.copy()
    # thicken 1px
    edge2 = edge | np.roll(edge, 1, 0) | np.roll(edge, -1, 1)
    ink_a = np.where(edge2, 230.0, 0.0)
    src_a = ink_a / 255.0
    dst_a = out[:, :, 3] / 255.0
    out_a = src_a + dst_a * (1.0 - src_a)
    for c in range(3):
        num = INK[c] * src_a + out[:, :, c] * dst_a * (1.0 - src_a)
        out[:, :, c] = np.where(out_a > 1e-5, num / np.maximum(out_a, 1e-5), out[:, :, c])
    out[:, :, 3] = np.maximum(out[:, :, 3], ink_a)
    return out


def _grain(img: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    out = img.copy()
    h, w = img.shape[:2]
    n = rng.normal(0, 5.5, (h, w, 3)).astype(np.float32)
    mask = img[:, :, 3:4] > 30
    out[:, :, :3] = np.clip(out[:, :, :3] + n * mask, 0, 255)
    return out


def _plant(cell: np.ndarray) -> np.ndarray:
    a = cell[:, :, 3] > 24
    if not a.any():
        return cell
    ys = np.nonzero(a)[0]
    dy = BASELINE - int(ys.max())
    if dy == 0:
        return cell
    out = np.zeros_like(cell)
    if dy > 0:
        out[dy:, :] = cell[: CELL_H - dy, :]
    else:
        out[: CELL_H + dy, :] = cell[-dy:, :]
    return out


def flip_h(cell: np.ndarray) -> np.ndarray:
    return cell[:, ::-1].copy()


def _font(size: int):
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    ):
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def build() -> dict:
    idle0 = base_pose()
    walk_right = [draw_dog(apply_leg_cycle(idle0, i / 6.0, amp=7.5, bound=False), jaw_open=0.12) for i in range(6)]
    run_right = [draw_dog(apply_leg_cycle(idle0, i / 6.0, amp=11.5, bound=True), jaw_open=0.18) for i in range(6)]
    idle = [draw_dog(pose_idle(idle0, i, 4), jaw_open=0.10 + 0.04 * (i % 2)) for i in range(4)]
    attack_right = []
    for i in range(4):
        p, jaw = pose_bite(idle0, i, 4)
        attack_right.append(draw_dog(p, jaw_open=jaw))
    bark_right = []
    for i in range(4):
        p, jaw = pose_bark(idle0, i, 4)
        bark_right.append(draw_dog(p, jaw_open=jaw))
    inj_torso = [draw_dog(pose_hunch(idle0, i), jaw_open=0.2, extra_blood=1.0) for i in range(4)]
    inj_arm = [draw_dog(pose_hunch(idle0, i), jaw_open=0.18, extra_blood=0.4) for i in range(4)]
    inj_leg = [draw_dog(pose_hunch(idle0, i, limp=True), jaw_open=0.16, extra_blood=0.3) for i in range(4)]
    hit_recoil = [draw_dog(pose_recoil(idle0, i), jaw_open=0.22) for i in range(4)]
    hit_body_right = [draw_dog(pose_recoil(idle0, i), jaw_open=0.2, extra_blood=0.8) for i in range(4)]
    hit_head_right = [draw_dog(pose_recoil(idle0, i, head=True), jaw_open=0.35) for i in range(4)]
    death = [draw_dog(pose_collapse(idle0, i / 5.0), jaw_open=0.45 + 0.1 * (i > 3), extra_blood=0.6) for i in range(6)]
    leg_stun = [draw_dog(pose_hunch(idle0, i, limp=True), jaw_open=0.25, extra_blood=0.5) for i in range(4)]
    fall_down = [draw_dog(pose_collapse(idle0, min(1.0, i / 5.0), onto_side=True), jaw_open=0.3) for i in range(6)]
    crawl_right = [draw_dog(pose_crawl(idle0, i, 6, attack=False), jaw_open=0.2) for i in range(6)]
    crawl_attack_right = [draw_dog(pose_crawl(idle0, i, 4, attack=True), jaw_open=0.55) for i in range(4)]
    crawl_death = [draw_dog(pose_crawl(pose_collapse(idle0, 0.35, onto_side=False), i, 6), jaw_open=0.5, extra_blood=0.8) for i in range(6)]
    headshot = [draw_dog(pose_collapse(idle0, i / 5.0), jaw_open=0.0, headless=True, extra_blood=1.0) for i in range(6)]
    headshot_partial = [draw_dog(pose_collapse(idle0, i / 5.0), jaw_open=0.4, partial_head=True, extra_blood=0.7) for i in range(6)]

    walk_left = [flip_h(f) for f in walk_right]
    run_left = [flip_h(f) for f in run_right]
    attack_left = [flip_h(f) for f in attack_right]
    bark_left = [flip_h(f) for f in bark_right]
    hit_body_left = [flip_h(f) for f in hit_body_right]
    hit_head_left = [flip_h(f) for f in hit_head_right]
    crawl_left = [flip_h(f) for f in crawl_right]
    crawl_attack_left = [flip_h(f) for f in crawl_attack_right]

    rows_frames = {
        "walk_left": walk_left,
        "walk_right": walk_right,
        "run_left": run_left,
        "run_right": run_right,
        "idle": idle,
        "attack_left": attack_left,
        "attack_right": attack_right,
        "bark_left": bark_left,
        "bark_right": bark_right,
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
    print(f"sheet opaque={opaque} green_fringe={fringe}")
    if fringe != 0:
        raise RuntimeError(f"green fringe pixels remain: {fringe}")
    sheet_img = Image.fromarray(sheet, "RGBA")
    png_path = OUT_DIR / "zombie_dog_sheet.png"
    sheet_img.save(png_path, "PNG", optimize=True)
    print("wrote", png_path, sheet_img.size)

    meta = {
        "set_id": "zombie_dog",
        "sheet": "res://assets/sprites/zombies/zombie_dog_sheet.png",
        "cell_width": CELL_W,
        "cell_height": CELL_H,
        "columns": SHEET_COLS,
        "rows": n_rows,
        "baseline": BASELINE,
        "target_standing": TARGET_STANDING,
        "quadruped": True,
        "animations": packed,
    }
    json_path = OUT_DIR / "zombie_dog_sheet.json"
    json_path.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", json_path)

    preview = render_sheet_preview(sheet_img, packed)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)
    contact = render_contact_sheet(rows_frames)
    CONTACT_PATH.parent.mkdir(parents=True, exist_ok=True)
    contact.save(CONTACT_PATH, "PNG")
    print("wrote", CONTACT_PATH)
    return meta


def _green_fringe(rgba: np.ndarray) -> int:
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    chroma = (a > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    return int(chroma.sum())


def render_sheet_preview(sheet: Image.Image, packed: dict) -> Image.Image:
    bg = Image.new("RGBA", sheet.size, (18, 14, 16, 255))
    bg.paste(sheet, (0, 0), sheet)
    draw = ImageDraw.Draw(bg)
    font = _font(13)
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


def render_contact_sheet(rows_frames: dict) -> Image.Image:
    """Labeled contact sheet highlighting exposed bones + bark frames."""
    clips = [
        ("idle", "Idle"),
        ("walk_right", "Trot"),
        ("run_right", "Sprint / bound"),
        ("bark_right", "Bark (head-back / open jaw)"),
        ("attack_right", "Bite / lunge"),
        ("hit_recoil", "Hurt"),
        ("death", "Death"),
        ("headshot_death", "Headshot death"),
        ("crawl_right", "Crawl"),
    ]
    font = _font(16)
    title = _font(22)
    pad_x, pad_y, header, label_h = 12, 10, 64, 28
    cols = 6
    W = 40 + cols * (CELL_W + pad_x)
    H = header + len(clips) * (CELL_H + label_h + pad_y) + 24
    bg = Image.new("RGBA", (W, H), (16, 12, 14, 255))
    draw = ImageDraw.Draw(bg)
    draw.text((20, 16), "Zombie Dog  —  animation contact sheet  (exposed flank ribs on every frame)", fill=(230, 204, 140, 255), font=title)
    draw.text((20, 42), "Gritty ink-and-wash quadruped  •  bark / sprint / bite / hurt / death", fill=(170, 150, 120, 255), font=font)
    y = header
    for key, label in clips:
        frames = rows_frames.get(key, [])
        draw.text((20, y), label, fill=(220, 190, 130, 255), font=font)
        y += label_h
        for i, fr in enumerate(frames[:cols]):
            x = 20 + i * (CELL_W + pad_x)
            cell_bg = Image.new("RGBA", (CELL_W, CELL_H), (28, 22, 20, 255))
            bg.paste(cell_bg, (x, y))
            spr = Image.fromarray(fr, "RGBA")
            bg.alpha_composite(spr, (x, y))
        y += CELL_H + pad_y
    return bg


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    sys.exit(main())
