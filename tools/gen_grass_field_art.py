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


def _bag(draw: ImageDraw.ImageDraw, cx: float, cy: float, rx: float, ry: float, fill: tuple, outline: tuple) -> None:
    box = [cx - rx, cy - ry, cx + rx, cy + ry]
    draw.ellipse(box, fill=fill, outline=outline, width=2)
    ## Highlight stitch so it reads as a sandbag, not a blob.
    draw.arc([cx - rx * 0.7, cy - ry * 0.55, cx + rx * 0.7, cy + ry * 0.15], 200, 340, fill=outline, width=1)


def paint_side_barrier(stage: str) -> Image.Image:
    """Compact upright sandbag fighting position. Waist-high, not a mound."""
    w, h = 96, 64
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    outline = (28, 18, 12, 255)
    wood_d = (62, 38, 22, 255)
    wood = (102, 68, 38, 255)
    wood_l = (138, 96, 58, 255)
    bag = (176, 138, 86, 255)
    bag_d = (124, 92, 54, 255)
    rubble = stage == "rubble"
    collapsing = stage == "collapsing"
    damaged = stage == "damaged"

    d.ellipse([10, 55, 86, 63], fill=(18, 12, 8, 72 if not rubble else 44))

    if rubble:
        _bag(d, 32, 54, 16, 7, bag_d, outline)
        _bag(d, 56, 55, 15, 6, bag, outline)
        d.rectangle([38, 52, 58, 58], fill=wood_d, outline=outline, width=1)
        return im

    post_top = 16 if not collapsing else 26
    d.rectangle([10, post_top, 18, 58], fill=wood_d, outline=outline, width=2)
    d.rectangle([12, post_top + 2, 16, 56], fill=wood_l)
    d.rectangle([78, post_top, 86, 58], fill=wood_d, outline=outline, width=2)
    d.rectangle([80, post_top + 2, 84, 56], fill=wood_l)

    plank_top = 32 if not collapsing else 38
    d.rectangle([16, plank_top, 80, 58], fill=wood, outline=outline, width=2)
    d.line([(18, plank_top + 5), (78, plank_top + 5)], fill=wood_l, width=2)

    bags = [
        (30, 48, 16, 8),
        (48, 50, 15, 7),
        (66, 48, 15, 8),
        (38, 34, 14, 7),
        (58, 33, 14, 8),
    ]
    if damaged:
        bags = bags[:-1]
    if collapsing:
        bags = [
            (32, 50, 16, 7),
            (52, 52, 14, 6),
            (44, 38, 13, 6),
        ]
    for cx, cy, rx, ry in bags:
        _bag(d, cx, cy, rx, ry, bag if int(cx) % 22 > 8 else bag_d, outline)

    return im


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
        "notes": "Sandbox scaling map: dusk sky, low tree-line, back fence, turf. Side-view barricade segments. No collision on scenery.",
    }
    (WORLD / "grass_field_art.json").write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", (WORLD / "grass_field_art.json").relative_to(ROOT))
    return meta


if __name__ == "__main__":
    emit()
