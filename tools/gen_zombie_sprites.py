#!/usr/bin/env python3
"""Last Stand–style chunky zombie sprites (skinny + bulky archetypes).

Draws at 32×48 native pixels with 1px charcoal outlines, then nearest-neighbor
upscales 2× to 64×96 so Godot can display them without filtering.

Sheet layout (6 columns × 4 rows = 384×384):
  row 0  idle   4 frames  (breath / sway)
  row 1  walk   6 frames  (shamble / lumber)
  row 2  hit    4 frames  (recoil + blood burst)
  row 3  death  6 frames  (collapse / downed)

Outputs under assets/sprites/zombies/:
  skinny.png, skinny_armed.png, bulky.png, bulky_armored.png
  layout.json, preview.png
"""
from __future__ import annotations

import json
import os
import random
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "assets", "sprites", "zombies")

NATIVE_W, NATIVE_H = 32, 48
SCALE = 2
FRAME_W, FRAME_H = NATIVE_W * SCALE, NATIVE_H * SCALE  # 64×96
COLS, ROWS = 6, 4
ANIMS = {
    "idle": {"row": 0, "frames": 4, "fps": 5.0, "loop": True},
    "walk": {"row": 1, "frames": 6, "fps": 8.0, "loop": True},
    "hit": {"row": 2, "frames": 4, "fps": 14.0, "loop": False},
    "death": {"row": 3, "frames": 6, "fps": 10.0, "loop": False},
}

# Storm-sky / asphalt / charcoal / blood-red (The Last Stand)
P = {
    "outline": (18, 16, 18, 255),
    "skin": (112, 118, 98, 255),
    "skin_d": (86, 92, 76, 255),
    "skin_dd": (64, 70, 58, 255),
    "skin_b": (128, 124, 108, 255),  # bulkier, greyer flesh
    "cloth": (52, 54, 50, 255),
    "cloth_d": (38, 40, 38, 255),
    "pants": (44, 46, 50, 255),
    "pants_d": (32, 34, 38, 255),
    "vest": (42, 44, 48, 255),
    "helm": (34, 36, 40, 255),
    "helm_d": (22, 24, 26, 255),
    "metal": (48, 50, 54, 255),
    "metal_d": (26, 28, 32, 255),
    "blood": (140, 24, 24, 255),
    "blood2": (196, 32, 32, 255),
    "blood3": (92, 16, 16, 255),
    "eye": (204, 28, 24, 255),
    "eye_d": (120, 16, 14, 255),
    "bone": (176, 168, 148, 255),
    "hair": (32, 30, 28, 255),
    "shoe": (22, 20, 20, 255),
    "pistol": (28, 28, 30, 255),
    "pistol_h": (46, 42, 38, 255),
}

_IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{rel}"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def _write_import(rel_from_root: str) -> None:
    rel = rel_from_root.replace("\\", "/")
    path = os.path.join(ROOT, rel + ".import")
    body = _IMPORT.format(rel=rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.isfile(path):
        with open(path, encoding="utf-8") as f:
            existing = f.read()
        if "[params]" in existing:
            head = existing.split("[params]")[0]
            params = _IMPORT.split("[params]")[1]
            with open(path, "w", encoding="utf-8") as f:
                f.write(head.rstrip() + "\n\n[params]" + params)
            return
    with open(path, "w", encoding="utf-8") as f:
        f.write(body)


def new_img(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def setp(px, w: int, h: int, x: int, y: int, c: tuple) -> None:
    if 0 <= x < w and 0 <= y < h:
        px[x, y] = c


def rect(px, w: int, h: int, x: int, y: int, rw: int, rh: int, c: tuple) -> None:
    for iy in range(rh):
        for ix in range(rw):
            setp(px, w, h, x + ix, y + iy, c)


def dirt(img: Image.Image, seed: int, amount: int = 40) -> None:
    rng = random.Random(seed)
    px = img.load()
    w, h = img.size
    for _ in range(amount):
        x, y = rng.randrange(w), rng.randrange(h)
        r, g, b, a = px[x, y]
        if a == 0:
            continue
        d = rng.randint(-10, 8)
        px[x, y] = (max(0, min(255, r + d)), max(0, min(255, g + d)), max(0, min(255, b + d)), a)


def outline(im: Image.Image, color: tuple = P["outline"]) -> Image.Image:
    w, h = im.size
    src = im.copy()
    sp = src.load()
    px = im.load()
    for y in range(h):
        for x in range(w):
            if sp[x, y][3] != 0:
                continue
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and sp[nx, ny][3] > 0:
                    px[x, y] = color
                    break
    return im


def scale_nn(im: Image.Image) -> Image.Image:
    return im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)


# ---------------------------------------------------------------------------
# Pose tables
# ---------------------------------------------------------------------------
def _pose(anim: str, frame: int, bulky: bool) -> dict:
    """Return body offsets for a given animation frame. Feet stay near y=47."""
    p = {
        "lean": 0,
        "head_dx": 0,
        "head_dy": 0,
        "breath": 0,
        "larm_dx": 0,
        "larm_dy": 0,
        "rarm_dx": 0,
        "rarm_dy": 0,
        "lleg_dx": 0,
        "lleg_lift": 0,
        "rleg_dx": 0,
        "rleg_lift": 0,
        "blood": 0,
        "droplets": 0,
        "fallen": 0,  # 0 upright, 1 kneel, 2 down
        "recoil": 0,
    }
    if anim == "idle":
        p["breath"] = [0, 1, 0, 1][frame]
        p["head_dy"] = [0, 0, 1, 0][frame]
        p["larm_dx"] = [0, -1, 0, 1][frame]
        p["rarm_dx"] = [0, 1, 0, -1][frame]
        p["lean"] = [0, 0, 0, 1][frame] if not bulky else [0, 0, -1, 0][frame]
    elif anim == "walk":
        # 6-frame limp (skinny) / plant (bulky)
        cycle = [
            {"lean": 1, "lleg_dx": 3, "rleg_dx": -2, "lleg_lift": 0, "rleg_lift": 1,
             "larm_dx": -2, "rarm_dx": 2, "head_dy": 1},
            {"lean": 0, "lleg_dx": 2, "rleg_dx": -1, "lleg_lift": 0, "rleg_lift": 0,
             "larm_dx": -1, "rarm_dx": 1, "head_dy": 0, "breath": 0},
            {"lean": -1, "lleg_dx": 0, "rleg_dx": 1, "lleg_lift": 1, "rleg_lift": 0,
             "larm_dx": 1, "rarm_dx": -1, "head_dy": 1},
            {"lean": 1, "lleg_dx": -2, "rleg_dx": 3, "lleg_lift": 1, "rleg_lift": 0,
             "larm_dx": 2, "rarm_dx": -2, "head_dy": 0},
            {"lean": 0, "lleg_dx": -1, "rleg_dx": 2, "lleg_lift": 0, "rleg_lift": 0,
             "larm_dx": 1, "rarm_dx": -1, "head_dy": 1},
            {"lean": -1, "lleg_dx": 1, "rleg_dx": 0, "lleg_lift": 0, "rleg_lift": 1,
             "larm_dx": -1, "rarm_dx": 2, "head_dy": 0},
        ][frame]
        p.update(cycle)
        if bulky:
            # Heavier: less lift, more lean, extra breath on plant frames.
            p["lleg_lift"] = max(0, p["lleg_lift"] - 1)
            p["rleg_lift"] = max(0, p["rleg_lift"] - 1)
            p["breath"] = 1 if frame in (1, 4) else 0
            p["head_dy"] = 1 if frame in (1, 4) else 0
    elif anim == "hit":
        p["recoil"] = [2, 3, 2, 1][frame]
        p["lean"] = [-2, -3, -2, -1][frame]
        p["head_dx"] = [-1, -2, -1, 0][frame]
        p["larm_dx"] = [-2, -3, -2, -1][frame]
        p["rarm_dx"] = [2, 3, 2, 1][frame]
        p["rarm_dy"] = [-1, -2, -1, 0][frame]
        p["blood"] = [2, 3, 2, 1][frame]
        p["droplets"] = [1, 2, 2, 1][frame]
        p["breath"] = 1
    elif anim == "death":
        # 0 stagger, 1 buckle, 2 falling, 3 half, 4 down, 5 still
        stages = [
            {"lean": -2, "recoil": 2, "blood": 2, "droplets": 1, "head_dx": -1},
            {"lean": -1, "fallen": 1, "blood": 2, "larm_dx": -2, "rarm_dx": 2, "head_dy": 2},
            {"lean": 2, "fallen": 1, "blood": 3, "head_dx": 2, "head_dy": 4, "larm_dx": -3},
            {"fallen": 2, "blood": 3, "droplets": 2, "lean": 0},
            {"fallen": 2, "blood": 3, "droplets": 1, "lean": 0},
            {"fallen": 2, "blood": 2, "droplets": 0, "lean": 0},
        ][frame]
        p.update(stages)
    return p


# ---------------------------------------------------------------------------
# Figure drawing
# ---------------------------------------------------------------------------
def _blood_splatter(px, w: int, h: int, cx: int, cy: int, n: int, seed: int) -> None:
    rng = random.Random(seed)
    for i in range(n):
        ox = rng.randint(-4, 6)
        oy = rng.randint(-3, 4)
        c = P["blood2"] if i % 2 == 0 else P["blood"]
        setp(px, w, h, cx + ox, cy + oy, c)
        if rng.random() > 0.5:
            setp(px, w, h, cx + ox + 1, cy + oy, P["blood3"])


def _draw_skinny(px, pose: dict, armed: bool, seed: int) -> None:
    w, h = NATIVE_W, NATIVE_H
    if pose["fallen"] >= 2:
        _draw_skinny_down(px, pose, armed, seed)
        return

    cx = 16 + pose["lean"] - pose["recoil"]
    kneel = pose["fallen"] == 1
    base_y = 30 if not kneel else 34

    # dangling far arm (behind torso)
    ax = cx - 6 + pose["larm_dx"]
    ay = 16 + pose["larm_dy"] + (2 if kneel else 0)
    rect(px, w, h, ax, ay, 3, 3, P["skin_d"])  # shoulder
    rect(px, w, h, ax - 2, ay + 2, 3, 8, P["skin_d"])  # upper
    rect(px, w, h, ax - 3, ay + 9, 3, 6, P["skin"])  # forearm hanging
    setp(px, w, h, ax - 3, ay + 14, P["blood3"])

    # legs
    if kneel:
        rect(px, w, h, cx - 4, 36, 5, 4, P["pants_d"])  # thighs on ground
        rect(px, w, h, cx + 1, 38, 5, 4, P["pants"])
        rect(px, w, h, cx - 5, 39, 3, 6, P["pants_d"])  # shin up
        rect(px, w, h, cx + 5, 40, 6, 3, P["pants"])
        rect(px, w, h, cx - 5, 44, 3, 3, P["shoe"])
        rect(px, w, h, cx + 9, 41, 3, 3, P["shoe"])
    else:
        ly = base_y + 1
        # left (far) dragging leg
        rect(px, w, h, cx - 3 + pose["lleg_dx"], ly - pose["lleg_lift"], 3, 12 + pose["lleg_lift"], P["pants_d"])
        rect(px, w, h, cx - 3 + pose["lleg_dx"], ly + 11, 3, 4, P["shoe"])
        # right (near) stepping leg
        rect(px, w, h, cx + 1 + pose["rleg_dx"], ly - pose["rleg_lift"], 3, 12 + pose["rleg_lift"], P["pants"])
        rect(px, w, h, cx + 1 + pose["rleg_dx"], ly + 11, 4, 4, P["shoe"])
        # torn cuff
        setp(px, w, h, cx + 1 + pose["rleg_dx"], ly + 8, P["blood3"])

    # pelvis / torn shirt hem
    tw = 6 + pose["breath"]
    tx = cx - tw // 2
    ty = 17 + (2 if kneel else 0)
    rect(px, w, h, tx, ty + 10, tw, 6, P["cloth_d"])

    # ribcage torso — narrow, hunched (top shifted left)
    rect(px, w, h, tx + 1, ty, tw - 1, 11, P["cloth"])
    rect(px, w, h, tx, ty + 2, 2, 8, P["cloth_d"])  # shadow side
    # exposed ribs
    for i in range(3):
        setp(px, w, h, tx + 2, ty + 4 + i * 2, P["bone"])
        setp(px, w, h, tx + 3, ty + 4 + i * 2, P["skin_dd"])
    # blood stain on gut
    rect(px, w, h, tx + 2, ty + 7, 3, 3, P["blood3"])
    setp(px, w, h, tx + 3, ty + 8, P["blood"])

    # near arm reaching
    rx = cx + 3 + pose["rarm_dx"]
    ry = ty + 1 + pose["rarm_dy"]
    rect(px, w, h, rx, ry, 3, 3, P["skin"])
    rect(px, w, h, rx + 2, ry + 2, 3, 7, P["skin_d"])
    rect(px, w, h, rx + 4, ry + 8, 4, 3, P["skin"])  # hanging hand
    setp(px, w, h, rx + 7, ry + 9, P["blood2"])
    if armed:
        rect(px, w, h, rx + 5, ry + 7, 8, 2, P["pistol"])
        rect(px, w, h, rx + 6, ry + 6, 2, 4, P["pistol_h"])
        setp(px, w, h, rx + 12, ry + 7, P["metal_d"])

    # hunched neck + head jutting forward and down (lanky shambler)
    hx = cx + 1 + pose["head_dx"]
    hy = 9 + pose["head_dy"] + (2 if kneel else 0)
    rect(px, w, h, hx, hy + 6, 3, 3, P["skin_d"])  # neck
    rect(px, w, h, hx - 2, hy, 8, 8, P["skin"])
    rect(px, w, h, hx - 2, hy, 8, 2, P["hair"])  # patchy hair
    setp(px, w, h, hx - 3, hy + 1, P["hair"])
    setp(px, w, h, hx + 5, hy + 1, P["hair"])
    # sunken eyes
    setp(px, w, h, hx + 1, hy + 3, P["eye_d"])
    setp(px, w, h, hx + 4, hy + 3, P["eye"])
    setp(px, w, h, hx + 1, hy + 4, P["outline"])
    setp(px, w, h, hx + 4, hy + 4, P["outline"])
    # hanging jaw / mouth wound
    rect(px, w, h, hx + 1, hy + 6, 4, 2, P["skin_dd"])
    setp(px, w, h, hx + 2, hy + 6, P["blood2"])
    setp(px, w, h, hx + 3, hy + 6, P["bone"])
    if pose["blood"]:
        rect(px, w, h, hx + 5, hy + 4, 2, pose["blood"], P["blood2"])
        _blood_splatter(px, w, h, hx + 6, hy + 5, 3 + pose["droplets"] * 3, seed + 11)


def _draw_skinny_down(px, pose: dict, armed: bool, seed: int) -> None:
    w, h = NATIVE_W, NATIVE_H
    # Side-on crumpled pile, head to the left, feet right, blood pool.
    rect(px, w, h, 6, 40, 20, 4, P["blood3"])
    rect(px, w, h, 10, 42, 12, 3, P["blood"])
    setp(px, w, h, 8, 41, P["blood2"])
    setp(px, w, h, 24, 43, P["blood2"])
    # torso on side
    rect(px, w, h, 10, 34, 14, 7, P["cloth"])
    rect(px, w, h, 10, 36, 10, 3, P["blood3"])
    # legs bunched
    rect(px, w, h, 22, 36, 8, 5, P["pants"])
    rect(px, w, h, 26, 38, 5, 4, P["pants_d"])
    rect(px, w, h, 28, 40, 3, 3, P["shoe"])
    # arms limp
    rect(px, w, h, 8, 36, 4, 3, P["skin_d"])
    rect(px, w, h, 4, 37, 5, 3, P["skin"])
    rect(px, w, h, 20, 32, 4, 3, P["skin"])
    # head
    rect(px, w, h, 3, 32, 8, 7, P["skin"])
    rect(px, w, h, 3, 32, 8, 2, P["hair"])
    setp(px, w, h, 5, 35, P["eye_d"])
    setp(px, w, h, 8, 35, P["eye"])
    rect(px, w, h, 5, 37, 4, 2, P["blood2"])
    if armed:
        rect(px, w, h, 20, 40, 7, 2, P["pistol"])
    if pose["droplets"]:
        _blood_splatter(px, w, h, 16, 38, 6, seed + 3)


def _draw_bulky(px, pose: dict, armored: bool, seed: int) -> None:
    w, h = NATIVE_W, NATIVE_H
    if pose["fallen"] >= 2:
        _draw_bulky_down(px, pose, armored, seed)
        return

    cx = 16 + pose["lean"] - pose["recoil"]
    kneel = pose["fallen"] == 1
    # Towering: head sits higher than skinny.
    ty = 12 + (3 if kneel else 0)
    tw = 12 + pose["breath"]
    tx = cx - tw // 2

    # far arm (thick)
    ax = tx - 3 + pose["larm_dx"]
    ay = ty + 2 + pose["larm_dy"]
    rect(px, w, h, ax, ay, 5, 5, P["skin_dd"])
    rect(px, w, h, ax - 1, ay + 4, 5, 9, P["skin_d"])
    rect(px, w, h, ax - 1, ay + 12, 5, 4, P["skin_b"])
    setp(px, w, h, ax, ay + 15, P["blood3"])

    # legs — tree trunks
    if kneel:
        rect(px, w, h, cx - 8, 34, 8, 8, P["pants_d"])
        rect(px, w, h, cx, 34, 8, 8, P["pants"])
        rect(px, w, h, cx - 9, 40, 6, 6, P["pants_d"])
        rect(px, w, h, cx + 4, 40, 8, 4, P["pants"])
        rect(px, w, h, cx - 9, 44, 6, 3, P["shoe"])
        rect(px, w, h, cx + 10, 42, 5, 4, P["shoe"])
    else:
        ly = 30
        rect(px, w, h, cx - 6 + pose["lleg_dx"], ly - pose["lleg_lift"], 6, 14 + pose["lleg_lift"], P["pants_d"])
        rect(px, w, h, cx + 1 + pose["rleg_dx"], ly - pose["rleg_lift"], 6, 14 + pose["rleg_lift"], P["pants"])
        rect(px, w, h, cx - 6 + pose["lleg_dx"], ly + 13, 6, 4, P["shoe"])
        rect(px, w, h, cx + 1 + pose["rleg_dx"], ly + 13, 7, 4, P["shoe"])
        # knee dirt
        setp(px, w, h, cx - 4 + pose["lleg_dx"], ly + 7, P["cloth_d"])

    # pelvis
    rect(px, w, h, tx + 1, ty + 14, tw - 2, 6, P["pants_d"])

    # barrel chest
    rect(px, w, h, tx, ty, tw, 16, P["cloth"])
    rect(px, w, h, tx, ty, 3, 16, P["cloth_d"])  # shadow
    # broad shoulders
    rect(px, w, h, tx - 2, ty, tw + 4, 5, P["vest"] if armored else P["cloth_d"])
    if armored:
        rect(px, w, h, tx - 1, ty + 1, tw + 2, 8, P["helm"])
        rect(px, w, h, tx, ty + 6, tw, 2, P["metal_d"])
        # straps
        rect(px, w, h, tx + 2, ty + 2, 2, 10, P["metal"])
        rect(px, w, h, tx + tw - 4, ty + 2, 2, 10, P["metal"])
    # blood across chest
    rect(px, w, h, tx + 4, ty + 8, 5, 4, P["blood3"])
    setp(px, w, h, tx + 6, ty + 9, P["blood"])
    setp(px, w, h, tx + 5, ty + 11, P["blood2"])

    # near arm
    rx = tx + tw - 2 + pose["rarm_dx"]
    ry = ty + 2 + pose["rarm_dy"]
    rect(px, w, h, rx, ry, 5, 5, P["skin_b"])
    rect(px, w, h, rx + 2, ry + 4, 5, 9, P["skin_d"])
    rect(px, w, h, rx + 2, ry + 12, 5, 4, P["skin_b"])
    setp(px, w, h, rx + 6, ry + 14, P["blood"])

    # thick neck + head
    hx = cx - 4 + pose["head_dx"]
    hy = 2 + pose["head_dy"] + (2 if kneel else 0)
    rect(px, w, h, cx - 2, hy + 8, 5, 4, P["skin_d"])  # neck
    rect(px, w, h, hx, hy + 1, 10, 9, P["skin_b"])
    rect(px, w, h, hx + 1, hy + 2, 8, 7, P["skin"])
    if armored:
        # riot helmet
        rect(px, w, h, hx - 1, hy - 1, 12, 7, P["helm"])
        rect(px, w, h, hx - 1, hy + 4, 12, 3, P["helm_d"])  # visor band
        rect(px, w, h, hx, hy + 5, 10, 2, P["metal_d"])
        setp(px, w, h, hx + 3, hy + 5, P["eye_d"])
        setp(px, w, h, hx + 7, hy + 5, P["eye"])
        # chin strap
        rect(px, w, h, hx + 1, hy + 7, 8, 1, P["metal"])
    else:
        # bald / scraped scalp
        rect(px, w, h, hx, hy, 10, 3, P["skin_dd"])
        setp(px, w, h, hx + 2, hy + 4, P["eye_d"])
        setp(px, w, h, hx + 6, hy + 4, P["eye"])
        rect(px, w, h, hx + 3, hy + 7, 4, 2, P["blood2"])  # mouth
        setp(px, w, h, hx + 4, hy + 7, P["bone"])
    if pose["blood"]:
        rect(px, w, h, hx + 8, hy + 3, 3, pose["blood"] + 1, P["blood2"])
        _blood_splatter(px, w, h, hx + 9, hy + 4, 4 + pose["droplets"] * 4, seed + 21)


def _draw_bulky_down(px, pose: dict, armored: bool, seed: int) -> None:
    w, h = NATIVE_W, NATIVE_H
    rect(px, w, h, 4, 40, 24, 5, P["blood3"])
    rect(px, w, h, 8, 42, 16, 4, P["blood"])
    setp(px, w, h, 6, 41, P["blood2"])
    setp(px, w, h, 26, 43, P["blood2"])
    # massive torso on side
    rect(px, w, h, 8, 30, 16, 12, P["cloth"])
    rect(px, w, h, 8, 32, 16, 5, P["vest"] if armored else P["cloth_d"])
    rect(px, w, h, 12, 34, 8, 4, P["blood3"])
    # legs
    rect(px, w, h, 20, 34, 10, 8, P["pants"])
    rect(px, w, h, 24, 38, 7, 5, P["pants_d"])
    rect(px, w, h, 27, 41, 4, 4, P["shoe"])
    # arms
    rect(px, w, h, 4, 32, 6, 5, P["skin_d"])
    rect(px, w, h, 2, 35, 5, 5, P["skin_b"])
    rect(px, w, h, 18, 28, 6, 5, P["skin_b"])
    # head
    rect(px, w, h, 2, 26, 10, 9, P["skin_b"])
    if armored:
        rect(px, w, h, 1, 24, 12, 6, P["helm"])
        rect(px, w, h, 2, 28, 10, 2, P["helm_d"])
        setp(px, w, h, 5, 28, P["eye_d"])
        setp(px, w, h, 9, 28, P["eye"])
    else:
        rect(px, w, h, 2, 26, 10, 3, P["skin_dd"])
        setp(px, w, h, 5, 29, P["eye_d"])
        setp(px, w, h, 9, 29, P["eye"])
        rect(px, w, h, 5, 32, 4, 2, P["blood2"])
    if pose["droplets"]:
        _blood_splatter(px, w, h, 16, 36, 8, seed + 7)


def draw_frame(kind: str, anim: str, frame: int) -> Image.Image:
    bulky = kind.startswith("bulky")
    armed = kind == "skinny_armed"
    armored = kind == "bulky_armored"
    pose = _pose(anim, frame, bulky)
    im = new_img(NATIVE_W, NATIVE_H)
    px = im.load()
    seed = hash((kind, anim, frame)) & 0xFFFF
    if bulky:
        _draw_bulky(px, pose, armored, seed)
    else:
        _draw_skinny(px, pose, armed, seed)
    dirt(im, seed, 28 if bulky else 22)
    outline(im)
    return scale_nn(im)


def make_sheet(kind: str) -> Image.Image:
    sheet = new_img(COLS * FRAME_W, ROWS * FRAME_H)
    for anim, meta in ANIMS.items():
        for f in range(COLS):
            src_f = min(f, meta["frames"] - 1)
            fr = draw_frame(kind, anim, src_f)
            sheet.paste(fr, (f * FRAME_W, meta["row"] * FRAME_H), fr)
    return sheet


def make_preview(sheets: dict[str, Image.Image]) -> Image.Image:
    labels = ["skinny", "skinny_armed", "bulky", "bulky_armored"]
    gap = 8
    pw = COLS * FRAME_W + gap * 2
    ph = len(labels) * (FRAME_H + 18) + gap
    img = Image.new("RGBA", (pw, ph), (22, 24, 28, 255))
    d = ImageDraw.Draw(img)
    y = gap
    for name in labels:
        d.text((gap, y), name.replace("_", " "), fill=(196, 32, 32, 255))
        y += 14
        # one frame of each anim
        src = sheets[name]
        x = gap
        for anim, meta in ANIMS.items():
            col = meta["frames"] - 1 if anim == "death" else 0
            crop = src.crop(
                (col * FRAME_W, meta["row"] * FRAME_H, (col + 1) * FRAME_W, (meta["row"] + 1) * FRAME_H)
            )
            img.paste(crop, (x, y), crop)
            x += FRAME_W + 4
        y += FRAME_H + 4
    return img


def save_png(img: Image.Image, rel: str) -> str:
    path = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    _write_import(rel)
    print("wrote", path)
    return path


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    kinds = ["skinny", "skinny_armed", "bulky", "bulky_armored"]
    sheets: dict[str, Image.Image] = {}
    for kind in kinds:
        sheets[kind] = make_sheet(kind)
        save_png(sheets[kind], f"assets/sprites/zombies/{kind}.png")

    layout = {
        "frame_width": FRAME_W,
        "frame_height": FRAME_H,
        "native_width": NATIVE_W,
        "native_height": NATIVE_H,
        "scale": SCALE,
        "columns": COLS,
        "rows": ROWS,
        "sheet_width": COLS * FRAME_W,
        "sheet_height": ROWS * FRAME_H,
        "filter": "nearest",
        "archetypes": {
            "skinny": {
                "sheet": "res://assets/sprites/zombies/skinny.png",
                "types": ["standard"],
                "silhouette": "lean hunched shambler / runner",
            },
            "skinny_armed": {
                "sheet": "res://assets/sprites/zombies/skinny_armed.png",
                "types": ["armed"],
                "silhouette": "skinny + pistol",
            },
            "bulky": {
                "sheet": "res://assets/sprites/zombies/bulky.png",
                "types": ["armored"],
                "note": "used when armored helmet is broken",
                "silhouette": "broad-shouldered brute",
            },
            "bulky_armored": {
                "sheet": "res://assets/sprites/zombies/bulky_armored.png",
                "types": ["armored"],
                "note": "used while helmet_hp > 0",
                "silhouette": "towering brute with riot helmet",
            },
        },
        "animations": ANIMS,
        "padding_note": "Columns past an animation's frame count repeat the last frame.",
    }
    layout_path = os.path.join(OUT, "layout.json")
    with open(layout_path, "w", encoding="utf-8") as f:
        json.dump(layout, f, indent=2)
        f.write("\n")
    print("wrote", layout_path)

    save_png(make_preview(sheets), "assets/sprites/zombies/preview.png")


if __name__ == "__main__":
    main()
