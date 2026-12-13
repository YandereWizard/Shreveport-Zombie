#!/usr/bin/env python3
"""Grass Field scaling sandbox plates.

1280×720 dusk field: quiet sky, a low tree-line, a back fence, then the
same turf the combat lane already used. No collision, no buildings.
Deterministic so CI does not drift.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
WORLD = ROOT / "assets" / "sprites" / "world"
BARRIER = ROOT / "assets" / "sprites" / "barricade"
W, H = 1280, 720
## Walkable combat band starts here; scenery stays strictly north of it.
GRASS_Y = 360
HORIZON_Y = 318


def _hash(x: np.ndarray, y: np.ndarray, seed: int) -> np.ndarray:
    n = (x.astype(np.int64) * 374761393 + y.astype(np.int64) * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = (n ^ ((n << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF
    n = (n ^ ((n >> 17) & 0xFFFFFFFF)) & 0xFFFFFFFF
    n = (n ^ ((n << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF
    return n.astype(np.float64) / 4294967295.0


def save(img: Image.Image, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    img.save(dest)
    print("wrote", dest.relative_to(ROOT), img.size, img.mode)


def grass_plane() -> Image.Image:
    """Dusk olive grass, darker north / brighter south, faint dirt scuffs."""
    yy, xx = np.mgrid[0:H, 0:W]
    shade = yy.astype(np.float64) / float(H - 1)
    n0 = _hash(xx, yy, 17)
    n1 = _hash(xx // 3, yy // 2, 91)
    n2 = _hash(xx // 11, yy // 7, 203)
    blade = _hash(xx + yy * 3, yy * 2, 44)
    tuft = _hash(xx // 5, yy // 4, 310)
    dirt = _hash(xx // 9, yy // 8, 7)
    drift = _hash(xx // 40, yy // 18, 501)

    r = 46.0 + 38.0 * shade + (n1 - 0.5) * 14.0
    g = 72.0 + 46.0 * shade + (n0 - 0.5) * 20.0 + (tuft - 0.45) * 14.0 + (drift - 0.5) * 10.0
    b = 28.0 + 16.0 * shade + (n2 - 0.5) * 8.0
    blade_mask = blade > 0.62
    r = np.where(blade_mask, r - 4.0, r)
    g = np.where(blade_mask, g + 16.0, g)
    dirt_mask = (dirt > 0.84) & (shade > 0.35)
    r = np.where(dirt_mask, r + 14.0, r)
    g = np.where(dirt_mask, g - 6.0, g)
    b = np.where(dirt_mask, b - 4.0, b)

    rgba = np.zeros((H, W, 4), dtype=np.uint8)
    rgba[..., 0] = np.clip(r, 0, 255).astype(np.uint8)
    rgba[..., 1] = np.clip(g, 0, 255).astype(np.uint8)
    rgba[..., 2] = np.clip(b, 0, 255).astype(np.uint8)
    rgba[..., 3] = 255
    return Image.fromarray(rgba, "RGBA")


def _sky_rgb(yy: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    t = np.clip(yy.astype(np.float64) / float(HORIZON_Y), 0.0, 1.0)
    ## Navy → dusty violet → quiet warm dusk. Stay unsaturated so actors read.
    warm = np.clip((t - 0.62) / 0.38, 0.0, 1.0)
    r = 24.0 + 36.0 * t + 28.0 * warm
    g = 28.0 + 18.0 * t + 8.0 * warm
    b = 48.0 + 4.0 * t - 16.0 * warm
    return r, g, b


def _paint_hills(rgba: np.ndarray, xx: np.ndarray, yy: np.ndarray) -> None:
    ridge = HORIZON_Y + 8.0 * np.sin(xx.astype(np.float64) * 0.0068) + 5.0 * np.sin(xx.astype(np.float64) * 0.017 + 1.3)
    ridge += (_hash(xx // 24, np.zeros_like(xx), 71) - 0.5) * 6.0
    ## Dark canopy-shadow on the far turf. Keep it low and tree-colored so
    ## it reads as distant ground, not a terrace colliding with the wall.
    hill = (yy >= ridge - 22) & (yy <= GRASS_Y - 2)
    d = np.clip((yy.astype(np.float64) - (ridge - 22)) / 40.0, 0.0, 1.0)
    rgba[..., 0] = np.where(hill, (np.clip(22.0 + 8.0 * d, 0, 255)).astype(np.uint8), rgba[..., 0])
    rgba[..., 1] = np.where(hill, (np.clip(30.0 + 12.0 * d, 0, 255)).astype(np.uint8), rgba[..., 1])
    rgba[..., 2] = np.where(hill, (np.clip(16.0 + 6.0 * d, 0, 255)).astype(np.uint8), rgba[..., 2])


def _paint_trees(rgba: np.ndarray, xx: np.ndarray, yy: np.ndarray) -> None:
    """Quiet distant tree-line. Smooth canopy, not a blocky skyline."""
    xf = xx.astype(np.float64)
    n0 = _hash(xx // 28, np.zeros_like(xx), 19)
    n1 = _hash(xx // 11, np.zeros_like(xx), 41)
    n2 = _hash(xx // 5, np.zeros_like(xx), 77)
    crown = HORIZON_Y - 14.0 - 12.0 * n0 - 7.0 * n1 - 4.0 * n2
    crown -= 6.0 * np.sin(xf * 0.028 + 0.4)
    ## Thin horizon silhouette only — stop above the fence so north
    ## barricade segments sit on grass, not inside the tree mass.
    in_line = (yy >= crown) & (yy <= HORIZON_Y + 8)
    rgba[..., 0] = np.where(in_line, 20, rgba[..., 0])
    rgba[..., 1] = np.where(in_line, 28, rgba[..., 1])
    rgba[..., 2] = np.where(in_line, 18, rgba[..., 2])
    ## A few slightly taller round crowns so it isn't a flat hedge.
    blob = _hash(xx // 36, np.zeros_like(xx), 203)
    rounder = (blob > 0.62) & (yy >= crown - 10.0 - 8.0 * blob) & (yy < crown + 2)
    rgba[..., 0] = np.where(rounder, 18, rgba[..., 0])
    rgba[..., 1] = np.where(rounder, 26, rgba[..., 1])
    rgba[..., 2] = np.where(rounder, 16, rgba[..., 2])


def _paint_fence(rgba: np.ndarray, xx: np.ndarray, yy: np.ndarray) -> None:
    """Low post-and-rail along the back of the grass, north of walkable y=388."""
    rail_y0, rail_y1 = 372, 384
    ## Stop short of the barricade column so posts don't collide with the wall.
    west = xx < 900
    post = ((xx % 28) < 3) & west
    in_post = post & (yy >= rail_y0 - 10) & (yy <= rail_y1 + 2)
    in_rail = west & ((yy == rail_y0) | (yy == rail_y0 + 1) | (yy == rail_y1) | (yy == rail_y1 + 1)) & (yy < GRASS_Y + 30)
    wood = in_post | in_rail
    rgba[..., 0] = np.where(wood, 58, rgba[..., 0])
    rgba[..., 1] = np.where(wood, 42, rgba[..., 1])
    rgba[..., 2] = np.where(wood, 28, rgba[..., 2])
    shade = in_post & (xx % 28 == 0)
    rgba[..., 0] = np.where(shade, 38, rgba[..., 0])
    rgba[..., 1] = np.where(shade, 28, rgba[..., 1])
    rgba[..., 2] = np.where(shade, 18, rgba[..., 2])


def _paint_bushes(rgba: np.ndarray, xx: np.ndarray, yy: np.ndarray) -> None:
    spots = [
        (90, 378, 18, 10),
        (210, 376, 14, 8),
        (430, 380, 16, 9),
        (640, 377, 20, 11),
        (760, 378, 14, 8),
        (1188, 376, 16, 9),
    ]
    for cx, cy, rx, ry in spots:
        dx = (xx.astype(np.float64) - cx) / float(rx)
        dy = (yy.astype(np.float64) - cy) / float(ry)
        blob = dx * dx + dy * dy < 1.0
        n = _hash(xx, yy, cx + cy)
        rgba[..., 0] = np.where(blob, np.clip(22.0 + n * 10.0, 0, 255).astype(np.uint8), rgba[..., 0])
        rgba[..., 1] = np.where(blob, np.clip(34.0 + n * 14.0, 0, 255).astype(np.uint8), rgba[..., 1])
        rgba[..., 2] = np.where(blob, np.clip(16.0 + n * 6.0, 0, 255).astype(np.uint8), rgba[..., 2])


def compose_scene(grass: Image.Image) -> Image.Image:
    rgba = np.array(grass)
    yy, xx = np.mgrid[0:H, 0:W]
    sky = yy < GRASS_Y
    sr, sg, sb = _sky_rgb(yy)
    blend = np.clip((yy.astype(np.float64) - (GRASS_Y - 22)) / 22.0, 0.0, 1.0)
    sky_w = 1.0 - blend
    rgba[..., 0] = np.where(sky, np.clip(sr * sky_w + rgba[..., 0] * blend, 0, 255).astype(np.uint8), rgba[..., 0])
    rgba[..., 1] = np.where(sky, np.clip(sg * sky_w + rgba[..., 1] * blend, 0, 255).astype(np.uint8), rgba[..., 1])
    rgba[..., 2] = np.where(sky, np.clip(sb * sky_w + rgba[..., 2] * blend, 0, 255).astype(np.uint8), rgba[..., 2])
    _paint_hills(rgba, xx, yy)
    _paint_trees(rgba, xx, yy)
    _paint_fence(rgba, xx, yy)
    _paint_bushes(rgba, xx, yy)
    return Image.fromarray(rgba, "RGBA")


def far_plane(scene: Image.Image) -> Image.Image:
    """Slightly cooler copy for zoom margins; sits behind the opaque ground."""
    arr = np.array(scene).astype(np.float32)
    arr[..., 0] *= 0.82
    arr[..., 1] *= 0.84
    arr[..., 2] *= 0.94
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


## Near 3-row stack height in the 1× PNG. Godot scales this to ~56% Convict.
SIDE_NEAR_BAG_PX = 156
SIDE_CANVAS = (200, 448)
SIDE_SPAN_PX = 264  # matches grass_field 6×44 lane band
## Plump sack size at the near end (1× px). 3 rows with overlap → 156.
SIDE_BAG_W = 72
SIDE_BAG_H = 66
SIDE_BAG_OVX = 26
SIDE_BAG_OVY = 21


def _stamp_bag(
    rgba: np.ndarray,
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    seed: int,
    dark: bool = False,
    dirt: bool = False,
    tie: bool = False,
) -> None:
    """Painted plump burlap sack. No per-bag cartoon ring — silhouette is stroked later."""
    h, w = rgba.shape[:2]
    pad = int(max(rx, ry) + 10)
    x0, x1 = max(0, int(cx) - pad), min(w, int(cx) + pad + 1)
    y0, y1 = max(0, int(cy) - pad), min(h, int(cy) + pad + 1)
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1]
    x = xx.astype(np.float64) - cx
    y = yy.astype(np.float64) - cy
    ## Superellipse: stuffed sack, not a stadium oval.
    nx = x / max(rx, 1.0)
    ny = y / max(ry, 1.0)
    n = 2.45
    sack = (np.abs(nx) ** n + np.abs(ny) ** n) <= 1.0
    t = np.clip((x + rx) / max(2.0 * rx, 1.0), 0.0, 1.0)

    palettes = (
        (168.0, 134.0, 78.0),
        (158.0, 122.0, 68.0),
        (176.0, 140.0, 84.0),
        (150.0, 118.0, 64.0),
        (162.0, 128.0, 72.0),
        (144.0, 112.0, 58.0),
    )
    br, bg, bb = palettes[seed % len(palettes)]
    jitter = ((seed * 13) % 15) - 7
    br += jitter
    bg += jitter * 0.55
    bb += jitter * 0.22
    if dark:
        br, bg, bb = br * 0.78, bg * 0.76, bb * 0.72

    n0 = _hash(xx, yy, seed)
    fiber_u = _hash(xx, yy // 2, seed + 21)
    fiber_v = _hash(xx // 2, yy, seed + 44)
    hatch_a = np.sin((x * 0.42 + y * 0.08) + seed * 0.07)
    hatch_b = np.sin((y * 0.48 - x * 0.06) + seed * 0.11)
    weave = (fiber_u - 0.5) * 14.0 + (fiber_v - 0.5) * 10.0 + hatch_a * 5.5 + hatch_b * 4.5
    weave += (n0 - 0.5) * 6.0
    fold = np.sin(t * 5.4 + seed * 0.19) * np.sin((ny + 0.15) * 2.6) * 5.0
    ## Top-lit: sky on the upper face, contact dark on the belly.
    light = np.clip(0.58 - 0.78 * ny - 0.10 * nx, 0.0, 1.15)
    shade = np.clip(0.22 + 0.55 * ny + 0.08 * nx, 0.0, 1.0)
    dirt_n = _hash(xx // 2, yy // 2, seed + 71)
    dirt_m = dirt & (ny > 0.08) & (dirt_n > 0.48)
    r = br + 46.0 * light - 28.0 * shade + weave + fold - np.where(dirt_m, 26.0 + 14.0 * dirt_n, 0.0)
    g = bg + 32.0 * light - 22.0 * shade + weave * 0.72 + fold * 0.4 - np.where(dirt_m, 18.0 + 10.0 * dirt_n, 0.0)
    b = bb + 12.0 * light - 10.0 * shade + weave * 0.32 - np.where(dirt_m, 8.0, 0.0)

    ch = rgba[y0:y1, x0:x1]
    ch[..., 0] = np.where(sack, np.clip(r, 0, 255).astype(np.uint8), ch[..., 0])
    ch[..., 1] = np.where(sack, np.clip(g, 0, 255).astype(np.uint8), ch[..., 1])
    ch[..., 2] = np.where(sack, np.clip(b, 0, 255).astype(np.uint8), ch[..., 2])
    ch[..., 3] = np.where(sack, 255, ch[..., 3])

    ## Darker stitched seam along the top third — painted, not a stroke.
    seam = sack & (np.abs(ny + 0.42) < 0.055) & (t > 0.12) & (t < 0.88)
    stitch = seam & ((_hash(xx, np.zeros_like(yy), seed + 3) > 0.38) | (np.abs(ny + 0.42) < 0.02))
    ch[..., 0] = np.where(stitch, np.clip(r - 42, 0, 255).astype(np.uint8), ch[..., 0])
    ch[..., 1] = np.where(stitch, np.clip(g - 34, 0, 255).astype(np.uint8), ch[..., 1])
    ch[..., 2] = np.where(stitch, np.clip(b - 18, 0, 255).astype(np.uint8), ch[..., 2])
    ## Soft west-face AO so the wall reads as a mass, not a pile of ends.
    ao = sack & (t < 0.16)
    ch[..., 0] = np.where(ao, np.clip(r - 18, 0, 255).astype(np.uint8), ch[..., 0])
    ch[..., 1] = np.where(ao, np.clip(g - 14, 0, 255).astype(np.uint8), ch[..., 1])
    ch[..., 2] = np.where(ao, np.clip(b - 8, 0, 255).astype(np.uint8), ch[..., 2])

    if not tie:
        return
    ## Small gathered tie on the west short end — solid knot, not a hollow ring.
    wrap = sack & (np.abs(t - 0.10) < 0.018) & (np.abs(ny) < 0.72)
    ch[..., 0] = np.where(wrap, np.clip(br - 48, 0, 255).astype(np.uint8), ch[..., 0])
    ch[..., 1] = np.where(wrap, np.clip(bg - 40, 0, 255).astype(np.uint8), ch[..., 1])
    ch[..., 2] = np.where(wrap, np.clip(bb - 22, 0, 255).astype(np.uint8), ch[..., 2])
    kx = cx - rx * 0.92
    knx = (xx.astype(np.float64) - kx) / max(ry * 0.22, 1.0)
    kny = (yy.astype(np.float64) - cy) / max(ry * 0.28, 1.0)
    knot = (knx * knx + kny * kny) <= 1.0
    ch[..., 0] = np.where(knot, np.clip(br - 36, 0, 255).astype(np.uint8), ch[..., 0])
    ch[..., 1] = np.where(knot, np.clip(bg - 28, 0, 255).astype(np.uint8), ch[..., 1])
    ch[..., 2] = np.where(knot, np.clip(bb - 16, 0, 255).astype(np.uint8), ch[..., 2])
    ch[..., 3] = np.where(knot, 255, ch[..., 3])


def _stroke_silhouette(rgba: np.ndarray, radius: int = 3) -> None:
    """One actor-weight outline around the stacked wall, not around every sack."""
    solid = rgba[..., 3] >= 200
    if not np.any(solid):
        return
    dil = solid.copy()
    h, w = solid.shape
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            if dx * dx + dy * dy > radius * radius:
                continue
            if dx == 0 and dy == 0:
                continue
            y0, y1 = max(0, dy), min(h, h + dy)
            x0, x1 = max(0, dx), min(w, w + dx)
            sy0, sy1 = y0 - dy, y1 - dy
            sx0, sx1 = x0 - dx, x1 - dx
            dil[y0:y1, x0:x1] |= solid[sy0:sy1, sx0:sx1]
    ring = dil & ~solid
    rgba[..., 0] = np.where(ring, 42, rgba[..., 0])
    rgba[..., 1] = np.where(ring, 28, rgba[..., 1])
    rgba[..., 2] = np.where(ring, 16, rgba[..., 2])
    rgba[..., 3] = np.where(ring, 255, rgba[..., 3])


def paint_side_barrier(stage: str) -> Image.Image:
    """One continuous side-view sandbag wall receding down the lane depth.

    3-row brickwork the whole length, near end largest, smooth falloff.
    Contact shadow hugs the base. Painted at 3× then LANCZOS.
    """
    ss = 3
    out_w, out_h = SIDE_CANVAS
    w, h = out_w * ss, out_h * ss
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rubble = stage == "rubble"
    collapsing = stage == "collapsing"
    damaged = stage == "damaged"

    far_ground = 96.0 * ss
    near_ground = (96.0 + float(SIDE_SPAN_PX)) * ss
    left = 16.0 * ss
    n_along = 4 if rubble else 12
    n_cols = 2
    n_rows = 1 if rubble else 3

    def station_scale(t):
        tt = np.clip(t, 0.0, 1.0)
        return 0.56 + 0.44 * (0.22 * tt * tt + 0.78 * tt)

    ## Soft contact shadow hugging the ground line under the whole wall.
    yy, xx = np.mgrid[0:h, 0:w]
    t_line = np.clip((yy.astype(np.float64) - far_ground) / max(near_ground - far_ground, 1.0), 0.0, 1.0)
    s_line = station_scale(t_line)
    ground_y = far_ground + t_line * (near_ground - far_ground)
    width_at = (float(SIDE_BAG_W * 2 - SIDE_BAG_OVX) * ss) * s_line
    dx = (xx.astype(np.float64) - (left + width_at * 0.50)) / np.maximum(width_at * 0.55, 1.0)
    dy = (yy.astype(np.float64) - (ground_y + 4.0 * ss * s_line)) / np.maximum(6.0 * ss * s_line, 1.0)
    sh_d = dx * dx + dy * dy
    sh = sh_d < 1.0
    sh_a = np.clip(78.0 * (1.0 - sh_d), 0, 78).astype(np.uint8)
    if rubble:
        sh_a = (sh_a.astype(np.float64) * 0.42).astype(np.uint8)
    rgba[..., 0] = np.where(sh, 14, rgba[..., 0])
    rgba[..., 1] = np.where(sh, 9, rgba[..., 1])
    rgba[..., 2] = np.where(sh, 5, rgba[..., 2])
    rgba[..., 3] = np.where(sh, sh_a, rgba[..., 3])

    def place_bag(t: float, row: int, col: int) -> None:
        s = station_scale(t)
        gy = far_ground + t * (near_ground - far_ground)
        bw = float(SIDE_BAG_W) * ss * s
        bh = float(SIDE_BAG_H) * ss * s
        ovx = float(SIDE_BAG_OVX) * ss * s
        ovy = float(SIDE_BAG_OVY) * ss * s
        brick = (0.34 * bw) if (row % 2) else 0.0
        cx = left + brick + col * (bw - ovx) + bw * 0.5
        cy = gy - row * (bh - ovy) - bh * 0.5
        seed = 17 + int(round(t * 80.0)) * 13 + row * 31 + col * 11
        _stamp_bag(
            rgba, cx, cy, bw * 0.5, bh * 0.5, seed,
            dark=(row == 0 and (col == 0 or t < 0.18)),
            dirt=(row == 0),
            tie=(col == 0 and row != 1),
        )

    for i in range(n_along):
        t = i / float(max(n_along - 1, 1))
        rows = n_rows
        skip_mid = collapsing and t > 0.62
        skip_top = (damaged and i % 5 == 2) or (collapsing and t > 0.78)
        if skip_top:
            rows = min(rows, 2)
        for row in range(rows):
            if skip_mid and row == 1:
                continue
            cols = n_cols
            if rubble:
                cols = 2
            ## Odd rows brick-shift along depth so courses interlock.
            t_row = t
            if row % 2 == 1 and n_along > 1:
                t_row = min(1.0, t + 0.5 / float(n_along))
            for col in range(cols):
                place_bag(t_row, row, col)

    if collapsing:
        t = 0.86
        s = station_scale(t)
        gy = far_ground + t * (near_ground - far_ground)
        _stamp_bag(
            rgba,
            left + float(SIDE_BAG_W) * ss * s * 1.15,
            gy - 6.0 * ss,
            0.42 * float(SIDE_BAG_W) * ss * s,
            0.36 * float(SIDE_BAG_H) * ss * s,
            seed=201,
            dark=True,
            dirt=True,
            tie=True,
        )

    _stroke_silhouette(rgba, radius=3)
    return Image.fromarray(rgba, "RGBA").resize((out_w, out_h), Image.Resampling.LANCZOS)


def emit_side_barriers() -> None:
    BARRIER.mkdir(parents=True, exist_ok=True)
    for stage in ("intact", "damaged", "collapsing", "rubble"):
        save(paint_side_barrier(stage), BARRIER / f"grass_field_side_{stage}.png")


def emit() -> dict:
    WORLD.mkdir(parents=True, exist_ok=True)
    turf = grass_plane()
    scene = compose_scene(turf)
    far = far_plane(scene)
    save(scene, WORLD / "grass_field_ground.png")
    save(scene, WORLD / "grass_field_scene.png")
    save(far, WORLD / "grass_field_far.png")
    emit_side_barriers()
    meta = {
        "size": [W, H],
        "layers": ["grass_field_far", "grass_field_ground"],
        "horizon_y": HORIZON_Y,
        "grass_y": GRASS_Y,
        "notes": "Sandbox scaling map: dusk sky, low tree-line, back fence, turf. One receding 3-row sandbag wall. No collision on scenery.",
    }
    (WORLD / "grass_field_art.json").write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", (WORLD / "grass_field_art.json").relative_to(ROOT))
    return meta


if __name__ == "__main__":
    emit()
