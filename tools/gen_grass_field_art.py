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
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
WORLD = ROOT / "assets" / "sprites" / "world"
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
    ## Sit the hills on the grass so no sky stripe shows under the tree-line.
    hill = (yy >= ridge - 22) & (yy <= GRASS_Y - 2)
    d = np.clip((yy.astype(np.float64) - (ridge - 22)) / 28.0, 0.0, 1.0)
    rgba[..., 0] = np.where(hill, (np.clip(32.0 + 8.0 * d, 0, 255)).astype(np.uint8), rgba[..., 0])
    rgba[..., 1] = np.where(hill, (np.clip(40.0 + 10.0 * d, 0, 255)).astype(np.uint8), rgba[..., 1])
    rgba[..., 2] = np.where(hill, (np.clip(26.0 + 4.0 * d, 0, 255)).astype(np.uint8), rgba[..., 2])


def _paint_trees(rgba: np.ndarray, xx: np.ndarray, yy: np.ndarray) -> None:
    """Quiet distant tree-line. Smooth canopy, not a blocky skyline."""
    xf = xx.astype(np.float64)
    n0 = _hash(xx // 28, np.zeros_like(xx), 19)
    n1 = _hash(xx // 11, np.zeros_like(xx), 41)
    n2 = _hash(xx // 5, np.zeros_like(xx), 77)
    crown = HORIZON_Y - 14.0 - 12.0 * n0 - 7.0 * n1 - 4.0 * n2
    crown -= 6.0 * np.sin(xf * 0.028 + 0.4)
    ## Fill down to the grass so the horizon stays a solid silhouette.
    in_line = (yy >= crown) & (yy <= GRASS_Y - 4)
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
    post = (xx % 28) < 3
    in_post = post & (yy >= rail_y0 - 10) & (yy <= rail_y1 + 2)
    in_rail = ((yy == rail_y0) | (yy == rail_y0 + 1) | (yy == rail_y1) | (yy == rail_y1 + 1)) & (yy < GRASS_Y + 30)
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
        (860, 379, 15, 8),
        (1080, 376, 18, 10),
        (1210, 381, 14, 8),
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


def emit() -> dict:
    WORLD.mkdir(parents=True, exist_ok=True)
    turf = grass_plane()
    scene = compose_scene(turf)
    far = far_plane(scene)
    save(scene, WORLD / "grass_field_ground.png")
    save(scene, WORLD / "grass_field_scene.png")
    save(far, WORLD / "grass_field_far.png")
    meta = {
        "size": [W, H],
        "layers": ["grass_field_far", "grass_field_ground"],
        "horizon_y": HORIZON_Y,
        "grass_y": GRASS_Y,
        "notes": "Sandbox scaling map: dusk sky, low tree-line, back fence, turf. No collision.",
    }
    (WORLD / "grass_field_art.json").write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", (WORLD / "grass_field_art.json").relative_to(ROOT))
    return meta


if __name__ == "__main__":
    emit()
