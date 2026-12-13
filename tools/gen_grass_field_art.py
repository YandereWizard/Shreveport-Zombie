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


def _stamp_bag(rgba: np.ndarray, cx: float, cy: float, rx: float, ry: float, seed: int, dark: bool = False) -> None:
    """Side-on burlap sandbag: stadium body, cinched left tie, painted fill.

    Not an end-on oval / log-end. Long axis is horizontal so a 2–3 bag
    wall reads as sacks lying on their sides.
    """
    h, w = rgba.shape[:2]
    pad = int(max(rx, ry) + 6)
    x0, x1 = max(0, int(cx) - pad), min(w, int(cx) + pad + 1)
    y0, y1 = max(0, int(cy) - pad), min(h, int(cy) + pad + 1)
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1]
    x = xx.astype(np.float64) - cx
    y = yy.astype(np.float64) - cy
    t = np.clip((x + rx) / max(2.0 * rx, 1.0), 0.0, 1.0)
    ## Gathered left end, full belly, rounded right. Stadium, not ellipse.
    cinch = 0.48 + 0.52 * np.clip((t - 0.06) / 0.20, 0.0, 1.0)
    belly = 1.0 + 0.10 * np.sin(np.clip(t, 0.0, 1.0) * np.pi)
    local_ry = np.maximum(ry * cinch * belly, 2.0)
    inner = max(rx - ry, 1.0)
    ax = np.abs(x)
    body = (ax <= inner) & (np.abs(y) <= local_ry)
    dx = ax - inner
    caps = (ax > inner) & (dx * dx + y * y <= local_ry * local_ry)
    sack = body | caps
    ## Outline = sack minus a 1.6px erosion.
    erode = np.maximum(local_ry - 1.65, 0.5)
    body_i = (ax <= inner) & (np.abs(y) <= erode)
    caps_i = (ax > inner) & (dx * dx + y * y <= erode * erode)
    inner_s = body_i | caps_i
    ring = sack & (~inner_s)

    n = _hash(xx, yy, seed)
    n2 = _hash(xx // 2, yy // 2, seed + 9)
    weave = _hash(xx // 3, yy, seed + 21)
    if dark:
        br, bg, bb = 118.0, 92.0, 52.0
    else:
        br, bg, bb = 168.0, 136.0, 78.0
    light = np.clip(0.58 - 0.22 * (x / max(rx, 1.0)) - 0.55 * (y / max(ry, 1.0)), 0.0, 1.0)
    grain = (n - 0.5) * 14.0 + (n2 - 0.5) * 8.0 + (weave - 0.5) * 6.0
    fold = np.sin(t * 7.4 + seed * 0.2) * np.sin((y / max(ry, 1.0) + 0.15) * 3.4) * 5.0
    r = br + 36.0 * light + grain + fold
    g = bg + 26.0 * light + grain * 0.72 + fold * 0.4
    b = bb + 12.0 * light + grain * 0.38
    out_r, out_g, out_b = 28, 16, 8

    ch = rgba[y0:y1, x0:x1]
    ch[..., 0] = np.where(sack, np.clip(r, 0, 255).astype(np.uint8), ch[..., 0])
    ch[..., 1] = np.where(sack, np.clip(g, 0, 255).astype(np.uint8), ch[..., 1])
    ch[..., 2] = np.where(sack, np.clip(b, 0, 255).astype(np.uint8), ch[..., 2])
    ch[..., 3] = np.where(sack, 255, ch[..., 3])
    ch[..., 0] = np.where(ring, out_r, ch[..., 0])
    ch[..., 1] = np.where(ring, out_g, ch[..., 1])
    ch[..., 2] = np.where(ring, out_b, ch[..., 2])

    ## Twine wrap just inside the cinched left end.
    wrap = sack & (np.abs(t - 0.16) < 0.028) & (np.abs(y) < local_ry * 0.82)
    ch[..., 0] = np.where(wrap, 86, ch[..., 0])
    ch[..., 1] = np.where(wrap, 64, ch[..., 1])
    ch[..., 2] = np.where(wrap, 36, ch[..., 2])
    ## Knot blob on the left face (zombie side).
    kx = cx - rx * 0.96
    kn = ((xx - kx) / max(ry * 0.38, 1.0)) ** 2 + ((yy - cy) / max(ry * 0.48, 1.0)) ** 2
    knot = kn <= 1.0
    knot_ring = (kn <= 1.0) & (kn >= 0.55)
    ch[..., 0] = np.where(knot, np.clip(r - 22.0, 0, 255).astype(np.uint8), ch[..., 0])
    ch[..., 1] = np.where(knot, np.clip(g - 18.0, 0, 255).astype(np.uint8), ch[..., 1])
    ch[..., 2] = np.where(knot, np.clip(b - 12.0, 0, 255).astype(np.uint8), ch[..., 2])
    ch[..., 3] = np.where(knot, 255, ch[..., 3])
    ch[..., 0] = np.where(knot_ring, out_r, ch[..., 0])
    ch[..., 1] = np.where(knot_ring, out_g, ch[..., 1])
    ch[..., 2] = np.where(knot_ring, out_b, ch[..., 2])
    ## Top stitch so the sack has a seam, not a smooth barrel.
    seam = sack & (np.abs(y + local_ry * 0.42) < 1.35) & (t > 0.18) & (t < 0.92)
    ch[..., 0] = np.where(seam, 48, ch[..., 0])
    ch[..., 1] = np.where(seam, 30, ch[..., 1])
    ch[..., 2] = np.where(seam, 16, ch[..., 2])


def paint_side_barrier(stage: str) -> Image.Image:
    """One lane's low sandbag wall, camera from the side.

    3 rows × 2–3 elongated burlap sacks. No crate, no posts, no end-on
    ovals. Wide canvas so uniform in-game scale stays waist-high and
    about a character across. Painted at 4× then LANCZOS.
    """
    ss = 4
    out_w, out_h = 320, 148
    w, h = out_w * ss, out_h * ss
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rubble = stage == "rubble"
    collapsing = stage == "collapsing"
    damaged = stage == "damaged"

    ## Tight contact shadow under the wall — not a detached south blob.
    yy, xx = np.mgrid[0:h, 0:w]
    shx = (xx.astype(np.float64) - w * 0.50) / (w * 0.42)
    shy = (yy.astype(np.float64) - (h - 18.0 * ss)) / (10.0 * ss)
    sh = shx * shx + shy * shy < 1.0
    sh_a = np.clip(96.0 * (1.0 - (shx * shx + shy * shy)), 0, 96).astype(np.uint8)
    if rubble:
        sh_a = (sh_a.astype(np.float64) * 0.55).astype(np.uint8)
    rgba[..., 0] = np.where(sh, 14, rgba[..., 0])
    rgba[..., 1] = np.where(sh, 9, rgba[..., 1])
    rgba[..., 2] = np.where(sh, 5, rgba[..., 2])
    rgba[..., 3] = np.where(sh, sh_a, rgba[..., 3])

    def bag_center(col: int, row: int, n_cols: int) -> tuple[float, float, float, float]:
        ## ~2.3:1 side-on sack. Two bags across ≈ one character; 3 rows stay low.
        bw, bh = 112.0 * ss, 50.0 * ss
        overlap_x = 48.0 * ss
        overlap_y = 22.0 * ss
        total_w = n_cols * bw - (n_cols - 1) * overlap_x
        x0 = (w - total_w) * 0.5 + col * (bw - overlap_x)
        ground = h - 22.0 * ss
        y1 = ground - row * (bh - overlap_y)
        y0 = y1 - bh
        x0 += (9.0 * ss) if row % 2 else 0.0
        return x0 + bw * 0.5, (y0 + y1) * 0.5, bw * 0.5, bh * 0.5

    def draw_bag(col: int, row: int, n_cols: int, dark: bool = False) -> None:
        cx, cy, rx, ry = bag_center(col, row, n_cols)
        _stamp_bag(rgba, cx, cy, rx, ry, seed=11 + col * 17 + row * 31, dark=dark)

    if rubble:
        draw_bag(0, 0, 2, True)
        cx, cy, rx, ry = bag_center(1, 0, 2)
        _stamp_bag(rgba, cx + 8, cy + 10, rx, ry * 0.92, seed=77, dark=False)
        return Image.fromarray(rgba, "RGBA").resize((out_w, out_h), Image.Resampling.LANCZOS)

    rows = [(0, 3), (1, 2), (2, 2)]
    if damaged:
        rows = [(0, 3), (1, 2), (2, 1)]
    if collapsing:
        rows = [(0, 3), (1, 2)]
    for row, n_cols in rows:
        for col in range(n_cols):
            draw_bag(col, row, n_cols, dark=(col == 0 and row == 0) or (collapsing and row == 1))
    if collapsing:
        cx, cy, rx, ry = bag_center(1, 1, 2)
        _stamp_bag(rgba, cx + 18, cy + 28, rx, ry * 0.88, seed=99, dark=True)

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
        "notes": "Sandbox scaling map: dusk sky, low tree-line, back fence, turf. Side-on sandbag bays (no crate). No collision on scenery.",
    }
    (WORLD / "grass_field_art.json").write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", (WORLD / "grass_field_art.json").relative_to(ROOT))
    return meta


if __name__ == "__main__":
    emit()
