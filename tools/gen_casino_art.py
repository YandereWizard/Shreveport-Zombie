#!/usr/bin/env python3
"""Riverfront casino Last Stand layers: far Red River, promenade, structure.

Padding is a solid night-sky fill — never a stretched 8px edge strip.
The wrap-around water that made the terrace float is filled into stone
deck + a seawall; a dedicated far-background river sits behind everything.
"""
from __future__ import annotations

import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
REF = ROOT / "tools" / "refs" / "casino_sideview_plate.png"
LEGACY_REF = ROOT / "tools" / "refs" / "casino_promenade_empty.jpg"
WORLD = ROOT / "assets" / "sprites" / "world"
SCENE_W, SCENE_H = 1280, 720
PAD_X, PAD_Y = 240, 120
NIGHT_SKY = (0, 5, 17, 255)
## Eye-level Last Stand river band (px). Below the bridge/skyline, above
## the iron railing, left of the porte-cochère — never moss / SUV / casino.
RIVER_X0, RIVER_X1 = 40, 700
RIVER_Y0, RIVER_Y1 = 268, 316


def save(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    print("wrote", path, img.size)


def pad_clean(scene: Image.Image, pad_x: int, pad_y: int, fill=NIGHT_SKY) -> Image.Image:
    """Letterbox the 1280×720 plate in night sky. No edge-pixel smearing."""
    w, h = scene.size
    canvas = Image.new("RGBA", (w + pad_x * 2, h + pad_y * 2), fill)
    src = scene.convert("RGBA")
    canvas.paste(src, (pad_x, pad_y), src)
    return canvas


def _navy_water_mask(px: np.ndarray) -> np.ndarray:
    r, g, b = px[:, :, 0].astype(np.int16), px[:, :, 1].astype(np.int16), px[:, :, 2].astype(np.int16)
    lum = (r.astype(np.int32) + g + b) / 3.0
    green = (g > r + 12) & (g > b + 6) & (g > 40)
    navy = (lum < 55) & (b + 8 >= r) & (b + 18 >= g) & ~green
    sparkle = (r > 120) & (g > 80) & (b < 140) & (r > b + 15) & (lum < 210) & (lum > 50)
    near_navy = cv2.dilate(
        navy.astype(np.uint8),
        cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)),
        iterations=2,
    ) > 0
    waterish = navy | (sparkle & near_navy)
    mask = waterish.astype(np.uint8) * 255
    n_labels, labels = cv2.connectedComponents(mask, 8)
    h, w = mask.shape
    border = np.zeros((h, w), np.bool_)
    border[0, :] = True
    border[-1, :] = True
    border[:, 0] = True
    keep = np.zeros(n_labels, np.uint8)
    for i in range(1, n_labels):
        if np.any(border & (labels == i)):
            keep[i] = 1
    water = keep[labels] == 1
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    water_u8 = cv2.erode(water.astype(np.uint8) * 255, k, iterations=2)
    warm = (r > g + 8) & (r > 35) & (b < r + 8)
    stone = (np.abs(r - g) < 28) & (r > 38) & (r < 150) & (b < r + 4) & (lum > 36)
    dry = (warm | stone | green) & ~navy
    dry_u8 = cv2.dilate(
        dry.astype(np.uint8) * 255,
        cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)),
        iterations=2,
    )
    water_u8 = np.where(dry_u8 > 0, np.uint8(0), water_u8)
    water_u8 = cv2.erode(water_u8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)), iterations=1)
    water_u8[:300, 1000:] = 0
    return water_u8


def river_mask(im: Image.Image) -> Image.Image:
    """Legacy silhouette used by tests as a catalog asset."""
    px = np.array(im.convert("RGB"))
    water_u8 = _navy_water_mask(px)
    water_u8 = cv2.GaussianBlur(water_u8, (0, 0), 1.15)
    river_rgb = px.copy()
    river_rgb[:, :, 0] = np.clip(river_rgb[:, :, 0] * 0.82, 0, 255)
    river_rgb[:, :, 2] = np.clip(river_rgb[:, :, 2] * 1.10 + 10, 0, 255)
    out = Image.fromarray(river_rgb, "RGB").convert("RGBA")
    out.putalpha(Image.fromarray(water_u8, "L"))
    return out


def make_far_river(scene: Image.Image, water_u8: np.ndarray, w: int = SCENE_W, h: int = SCENE_H) -> Image.Image:
    """Opaque Last Stand far-background: night sky + one continuous Red River.

    No hard bands. Illustrated water is softly mixed in so punched promenade
    holes show the same night river, not a navy rectangle.
    """
    px = np.array(scene.convert("RGB")).astype(np.float32)
    img = np.zeros((h, w, 3), np.float32)
    yy = np.linspace(0, 1, h)[:, None]
    img[:, :, 0] = np.clip(2 + 8 * (1.0 - yy) ** 2, 0, 255)
    img[:, :, 1] = np.clip(6 + 16 * (1.0 - yy) ** 2, 0, 255)
    img[:, :, 2] = np.clip(16 + 32 * (1.0 - yy), 0, 255)
    rng = np.random.RandomState(17)
    for _ in range(70):
        x = int(rng.randint(0, w))
        y = int(rng.randint(0, int(h * 0.22)))
        img[y, x] = (200, 214, 232)
    water = water_u8 > 40
    if np.any(water):
        mean = px[water].mean(axis=0)
    else:
        mean = np.array([38.0, 42.0, 62.0], np.float32)
    river_top = int(h * 0.12)
    xx = np.linspace(0, 1, w)
    sky_row = img[max(0, river_top - 1)].copy()
    for y in range(river_top, h):
        t = (y - river_top) / max(1.0, h - river_top)
        # Soft sky→river blend over ~50px so there is no horizontal seam.
        u = min(1.0, t / 0.12)
        wave = 0.5 + 0.5 * np.sin(xx * 22.0 + t * 5.5)
        r = mean[0] * (0.85 + 0.25 * (1.0 - t)) + 16 * wave
        g = mean[1] * (0.80 + 0.20 * (1.0 - t)) + 10 * wave
        b = mean[2] * (0.90 + 0.35 * t) + 14 * wave
        img[y, :, 0] = sky_row[:, 0] * (1.0 - u) + r * u
        img[y, :, 1] = sky_row[:, 1] * (1.0 - u) + g * u
        img[y, :, 2] = sky_row[:, 2] * (1.0 - u) + b * u
    # Softly fold painted water into the generated river (no hard stamp).
    water_f = cv2.GaussianBlur(water.astype(np.float32), (0, 0), 2.2)
    water_f = np.clip(water_f, 0.0, 1.0)
    darkened = px * np.array([0.62, 0.58, 0.72], np.float32)
    img = img * (1.0 - 0.32 * water_f[:, :, None]) + darkened * (0.32 * water_f[:, :, None])
    # Night lamp streaks drifting with the current (no periodic banding).
    for i, gx in enumerate((0.18, 0.38, 0.58, 0.78)):
        cx = int(gx * w)
        for y in range(int(h * 0.22), int(h * 0.82)):
            sigma = 26.0 + 10.0 * np.sin(y * 0.035 + i)
            fall = np.exp(-((np.arange(w) - cx) ** 2) / (2.0 * sigma ** 2))
            glow = (0.08 + 0.06 * np.sin(y * 0.11 + i)) * fall
            img[y, :, 0] = np.clip(img[y, :, 0] + glow * 90, 0, 255)
            img[y, :, 1] = np.clip(img[y, :, 1] + glow * 60, 0, 255)
            img[y, :, 2] = np.clip(img[y, :, 2] + glow * 28, 0, 255)
    out = np.zeros((h, w, 4), np.uint8)
    out[:, :, :3] = np.clip(img, 0, 255).astype(np.uint8)
    out[:, :, 3] = 255
    return Image.fromarray(out, "RGBA").filter(ImageFilter.GaussianBlur(radius=0.55))


def _building_mask(px: np.ndarray) -> np.ndarray:
    h, w = px.shape[:2]
    xs = np.arange(w)[None, :].repeat(h, 0)
    ys = np.arange(h)[:, None].repeat(w, 1)
    # Hard right-side facade: marquee, awning, columns, doors, near railing.
    m = np.zeros((h, w), np.uint8)
    m[:, 860:] = 255
    m[:270, 780:] = 255
    m[270:520, 900:] = 255
    m[520:, 900:] = 255
    r, g, b = px[:, :, 0].astype(np.int16), px[:, :, 1].astype(np.int16), px[:, :, 2].astype(np.int16)
    lum = (r.astype(np.int32) + g + b) / 3.0
    open_carpet = (r > 90) & (r > g + 28) & (r > b + 18) & (xs < 900) & (ys > 230) & (ys < 430)
    waterish = (lum < 48) & (b + 10 >= r)
    m = np.where(open_carpet | waterish, np.uint8(0), m)
    m = cv2.GaussianBlur(m, (0, 0), 0.8)
    return m


def _fill_wrap_water(scene_px: np.ndarray, water_u8: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Replace wrap-around water with a rocky bank. Keep far-top water open.

    Uses the conservative painted-water silhouette so railings, lamps, and
    the RED RIVER sign stay intact. No inpaint — surrounding water would
    just paint navy back into the hole.
    """
    h, w = water_u8.shape
    r = scene_px[:, :, 0].astype(np.int16)
    g = scene_px[:, :, 1].astype(np.int16)
    b = scene_px[:, :, 2].astype(np.int16)
    lum = (r.astype(np.int32) + g + b) / 3.0
    ys = np.arange(h)[:, None]
    xs = np.arange(w)[None, :]
    water = water_u8 > 48
    # Sign / lamps / brass are never wrap fill.
    bright = lum > 70
    far = water & (ys < 155) & (xs < 780) & ~bright
    wrap = water & ~far & ~bright
    stone = scene_px[(xs > 240) & (xs < 720) & (ys > 260) & (ys < 500) & (lum > 55) & (lum < 160)]
    if stone.size == 0:
        mean = np.array([102.0, 88.0, 70.0])
    else:
        mean = stone.mean(axis=0)
    rng = np.random.RandomState(9)
    grain = rng.randn(h, w, 1) * 6.0
    bank_px = np.clip(mean * np.array([0.70, 0.66, 0.58]) + grain, 8, 255).astype(np.uint8)
    out = scene_px.copy()
    out[wrap] = bank_px[wrap]
    alpha = np.full((h, w), 255, np.uint8)
    alpha = np.where(far, np.uint8(0), alpha)
    return out, alpha


def _protect_keep_mask(px: np.ndarray, water_u8: np.ndarray | None = None) -> np.ndarray:
    """Stone deck, carpet, brass, lamps, sign, palms, railing — never punch these."""
    r = px[:, :, 0].astype(np.int16)
    g = px[:, :, 1].astype(np.int16)
    b = px[:, :, 2].astype(np.int16)
    lum = (r.astype(np.int32) + g + b) / 3.0
    h, w = r.shape
    xs = np.arange(w)[None, :].repeat(h, 0)
    ys = np.arange(h)[:, None].repeat(w, 1)
    navy = (lum < 58) & (b + 10 >= r) & (b + 16 >= g) & (g < 70) & (g <= r + 10)
    green = (g > r + 8) & (g > b) & (g > 28)
    carpet = (r > 90) & (r > g + 24) & (r > b + 16)
    stone = (np.abs(r - g) < 30) & (r > 42) & (r < 170) & (b < r + 8) & (lum > 40) & (xs > 130) & (xs < 1000) & (ys > 155) & (ys < 575)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    structure = cv2.dilate((green | carpet | stone).astype(np.uint8) * 255, k, iterations=2)
    # Lamps, sign letters, wood — never open-water gold sparkle.
    brass_raw = (r > 110) & (g > 70) & (r > b + 16) & (lum > 80)
    warm_raw = (r > g + 6) & (r > 40) & (b < r) & (lum > 42) & (lum < 210)
    brass = brass_raw & (structure > 0)
    warm = warm_raw & (structure > 0)
    core = (green | warm | carpet | stone | brass) & ~navy
    if water_u8 is not None:
        core = core & (water_u8 < 40)
    core_d = cv2.dilate(core.astype(np.uint8) * 255, k, iterations=1)
    iron = (lum < 72) & (lum > 16) & (np.abs(r - g) < 18) & (np.abs(g - b) < 22) & (core_d > 0)
    keep = (core | iron) & ~navy
    if water_u8 is not None:
        keep = keep & (water_u8 < 40)
    return cv2.dilate(keep.astype(np.uint8) * 255, k, iterations=1)


def _organic_water_punch(px: np.ndarray, water_u8: np.ndarray) -> np.ndarray:
    """Punch wrap + far water along the painted silhouette — never a rectangle."""
    r = px[:, :, 0].astype(np.int16)
    g = px[:, :, 1].astype(np.int16)
    b = px[:, :, 2].astype(np.int16)
    lum = (r.astype(np.int32) + g + b) / 3.0
    navy = (lum < 58) & (b + 10 >= r) & (b + 16 >= g) & (g < 70) & (g <= r + 10)
    sparkle = (r > 95) & (g > 65) & (b < 155) & (r > b + 8) & (lum < 205) & (lum > 45)
    waterish = (water_u8 > 28) | navy | sparkle
    keep = _protect_keep_mask(px, water_u8)
    punch = waterish & (keep == 0)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    punch_u8 = cv2.dilate(punch.astype(np.uint8) * 255, k, iterations=1)
    # Eat bright grey JPEG fringe next to punched water, but not keep-pixels.
    fringe = cv2.dilate(punch_u8, k, iterations=1)
    sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
    palm = (g > r + 6) & (g > b) & (g > 28)
    halo = (fringe > 0) & (keep == 0) & (lum > 88) & (sat < 42) & ~palm
    punch_u8 = np.where(halo, np.uint8(255), punch_u8)
    punch_u8 = np.where(keep > 0, np.uint8(0), punch_u8)
    return punch_u8


def _defringe_and_feather(rgb: np.ndarray, alpha: np.ndarray, night=(8, 12, 26)) -> tuple[np.ndarray, np.ndarray]:
    """Drop white/grey cutout halos and feather into night water/sky."""
    a = alpha.astype(np.float32)
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    lum = (r + g + b) / 3.0
    sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    opaque = a > 20
    inner = cv2.erode(opaque.astype(np.uint8), k, iterations=1) > 0
    fringe = opaque & ~inner
    palm = (g > r + 6) & (g > b) & (g > 28)
    halo = fringe & (lum > 70) & (sat < 55) & ~palm
    pale = fringe & (lum > 118) & (sat < 80) & ~palm
    a = np.where(halo | pale, 0.0, a)
    opaque = a > 20
    inner = cv2.erode(opaque.astype(np.uint8), k, iterations=1) > 0
    fringe = opaque & ~inner
    t = 0.55
    r = np.where(fringe, r * (1.0 - t) + night[0] * t, r)
    g = np.where(fringe, g * (1.0 - t) + night[1] * t, g)
    b = np.where(fringe, b * (1.0 - t) + night[2] * t, b)
    a_blur = cv2.GaussianBlur(a, (0, 0), 0.9)
    a = np.where(inner, np.maximum(a, 245.0), a_blur)
    af = np.clip(a / 255.0, 0.0, 1.0)
    edge = (af > 0.02) & (af < 0.97)
    r = np.where(edge, r * af + night[0] * (1.0 - af), r)
    g = np.where(edge, g * af + night[1] * (1.0 - af), g)
    b = np.where(edge, b * af + night[2] * (1.0 - af), b)
    # Drop tiny JPEG-halo specks floating in the river.
    am = (a > 20).astype(np.uint8)
    n_lab, labels, stats, _ = cv2.connectedComponentsWithStats(am, 8)
    for i in range(1, n_lab):
        if stats[i, cv2.CC_STAT_AREA] < 90:
            a[labels == i] = 0.0
    out = np.stack([r, g, b], axis=2).clip(0, 255).astype(np.uint8)
    return out, np.clip(a, 0, 255).astype(np.uint8)


def sideview_water_mask(px: np.ndarray) -> np.ndarray:
    """Open Red River water only — never bridge, skyline, railing, moss, SUV, casino."""
    h, w = px.shape[:2]
    r = px[:, :, 0].astype(np.int16)
    g = px[:, :, 1].astype(np.int16)
    b = px[:, :, 2].astype(np.int16)
    lum = (r.astype(np.int32) + g + b) / 3.0
    sat = np.maximum(np.maximum(r, g), b) - np.minimum(np.minimum(r, g), b)
    ys = np.arange(h)[:, None]
    xs = np.arange(w)[None, :]
    # Geometric open-water band below the bridge/skyline and above the railing.
    band = (ys >= RIVER_Y0) & (ys <= RIVER_Y1) & (xs >= RIVER_X0) & (xs <= RIVER_X1)
    green = (g > r + 5) & (g > b) & (g > 24)
    suv = (xs >= 498) & (xs <= 662) & (ys >= 286)
    warm_build = (r > g + 10) & (r > 48) & (b < r) & (lum > 42) & (xs > 620)
    keep = np.zeros((h, w), np.float32)
    keep[band] = 255.0
    keep[green] = 0.0
    keep[suv] = 0.0
    keep[warm_build] = 0.0
    # Three globe lamps on the riverfront railing — keep posts in the scene plate.
    for cx, cy, rad in ((95, 298, 16), (218, 296, 16), (448, 297, 15)):
        dist = np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2)
        keep[dist <= rad] = 0.0
        keep[(np.abs(xs - cx) <= 4) & (ys >= cy) & (ys <= RIVER_Y1)] = 0.0
    # Soft falloff so the punch never becomes a hard navy rectangle.
    top_fade = np.clip((ys - RIVER_Y0) / 7.0, 0.0, 1.0)
    bot_fade = np.clip((RIVER_Y1 - ys) / 8.0, 0.0, 1.0)
    keep *= top_fade * bot_fade
    keep = cv2.GaussianBlur(keep, (0, 0), 0.9)
    keep[:, :RIVER_X0] = 0
    keep[:, RIVER_X1:] = 0
    keep[:RIVER_Y0, :] = 0
    keep[RIVER_Y1 + 1 :, :] = 0
    keep[suv] = 0
    return np.clip(keep, 0, 255).astype(np.uint8)


def split_casino_layers(scene: Image.Image) -> dict[str, Image.Image]:
    """Eye-level Last Stand stack: far water / driveway plate / porte-cochère."""
    px = np.array(scene.convert("RGB"))
    h, w = px.shape[:2]
    water = sideview_water_mask(px)
    far_rgba = np.zeros((h, w, 4), np.uint8)
    far_rgba[:, :, :3] = px
    far_rgba[:, :, 3] = water
    # Complementary punch — same RGB, inverted alpha — so the undistorted
    # stack reconstructs the plate and only the far layer is free to flow.
    prom_rgba = np.zeros((h, w, 4), np.uint8)
    prom_rgba[:, :, :3] = px
    prom_rgba[:, :, 3] = 255 - water
    struct_a = prom_rgba[:, :, 3].copy()
    struct_x = 656
    fade_w = 48
    struct_a[:, :struct_x] = 0
    fade = np.clip(np.linspace(0, 255, fade_w), 0, 255).astype(np.uint8)
    struct_a[:, struct_x : struct_x + fade_w] = np.minimum(
        struct_a[:, struct_x : struct_x + fade_w], fade[None, :]
    )
    struct_rgba = np.zeros((h, w, 4), np.uint8)
    struct_rgba[:, :, :3] = px
    struct_rgba[:, :, 3] = struct_a
    return {
        "far_river": Image.fromarray(far_rgba, "RGBA"),
        "promenade": Image.fromarray(prom_rgba, "RGBA"),
        "structure": Image.fromarray(struct_rgba, "RGBA"),
    }


def make_reel_strip() -> Image.Image:
    """Tiny cream reel faces for the clipped glass window — sevens only, no coins."""
    w, h = 22, 36
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    faces = [
        ((232, 214, 168, 255), (176, 28, 28, 255)),
        ((214, 196, 150, 255), (120, 24, 24, 255)),
        ((240, 222, 176, 255), (80, 18, 18, 255)),
    ]
    cell = h // 3
    for i, (bg, ink) in enumerate(faces):
        y0 = i * cell
        d.rectangle([0, y0, w - 1, y0 + cell - 1], fill=bg, outline=(92, 62, 28, 255))
        d.polygon(
            [
                (5, y0 + 2),
                (w - 5, y0 + 2),
                (w - 6, y0 + 5),
                (w // 2 + 2, y0 + 5),
                (w // 2 - 1, y0 + cell - 3),
                (w // 2 - 6, y0 + cell - 3),
                (w // 2 - 3, y0 + 5),
                (5, y0 + 5),
            ],
            fill=ink,
        )
    return img


def emit_other_map_layers() -> None:
    """Split farm / neighborhood plates into far / ground / structure."""
    jobs = [
        (
            WORLD / "neighborhood_scene.png",
            "neighborhood",
            {"far_h": 170, "struct_x": 980},
        ),
        (
            WORLD / "farm_scene.png",
            "farm",
            {"far_h": 210, "struct_x": 880},
        ),
    ]
    for src_path, prefix, cfg in jobs:
        if not src_path.exists():
            continue
        src = Image.open(src_path).convert("RGBA")
        if src.size[0] > SCENE_W and src.size[1] > SCENE_H:
            inner = src.crop((PAD_X, PAD_Y, PAD_X + SCENE_W, PAD_Y + SCENE_H))
        else:
            inner = src.resize((SCENE_W, SCENE_H), Image.LANCZOS) if src.size != (SCENE_W, SCENE_H) else src
        save(inner, WORLD / f"{prefix}_native.png")
        px = np.array(inner)
        h, w = px.shape[:2]
        far_h = int(cfg["far_h"])
        far = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        far.paste(inner.crop((0, 0, w, far_h)), (0, 0))
        save(far, WORLD / f"{prefix}_far.png")
        struct_x = int(cfg["struct_x"])
        struct = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        crop = inner.crop((struct_x, 0, w, h))
        # Keep building-ish pixels; punch open sky / field on the crop's left fringe.
        cp = np.array(crop)
        lum = cp[:, :, :3].astype(np.int16).mean(axis=2)
        a = cp[:, :, 3].copy()
        # Soften the left edge so the overlay doesn't leave a hard seam.
        fade = np.clip(np.linspace(0, 255, min(48, crop.size[0])), 0, 255).astype(np.uint8)
        a[:, : fade.size] = np.minimum(a[:, : fade.size], fade[None, :])
        cp[:, :, 3] = a
        struct.paste(Image.fromarray(cp, "RGBA"), (struct_x, 0), Image.fromarray(cp, "RGBA"))
        save(struct, WORLD / f"{prefix}_structure.png")
        ground = inner.copy()
        gp = np.array(ground)
        # Punch only the sky/horizon band so the far layer sits behind the
        # playable ground. Keep the building in this plate; the structure
        # overlay is the same pixels at a higher z so the facade reads as
        # foreground without a hard cut through the lawn.
        fade_h = max(12, far_h - 36)
        gp[:fade_h, :, 3] = 0
        save(Image.fromarray(gp, "RGBA"), WORLD / f"{prefix}_ground.png")


def emit_casino_world() -> dict:
    WORLD.mkdir(parents=True, exist_ok=True)
    src_path = REF if REF.exists() else LEGACY_REF
    src = Image.open(src_path).convert("RGBA")
    if src.size != (SCENE_W, SCENE_H):
        src = src.resize((SCENE_W, SCENE_H), Image.LANCZOS)
    scene = src
    save(scene, WORLD / "casino_scene.png")
    save(pad_clean(scene, PAD_X, PAD_Y, NIGHT_SKY), WORLD / "casino_scene_padded.png")

    layers = split_casino_layers(scene)
    save(layers["far_river"], WORLD / "casino_far_river.png")
    save(layers["promenade"], WORLD / "casino_promenade.png")
    save(layers["structure"], WORLD / "casino_structure.png")

    ## Catalog crops — MapBuilder no longer spawns these as the playfield.
    save(scene.crop((0, 0, SCENE_W, 140)).resize((1920, 260), Image.LANCZOS), WORLD / "casino_sky.png")
    save(scene.crop((0, 0, SCENE_W, 180)).resize((1920, 260), Image.LANCZOS), WORLD / "casino_backdrop.png")
    save(scene.crop((0, 70, 360, SCENE_H)).resize((800, 760), Image.LANCZOS), WORLD / "casino_terrace_left.png")
    save(scene.crop((360, 70, 1008, SCENE_H)).resize((700, 760), Image.LANCZOS), WORLD / "casino_terrace.png")
    save(scene.crop((1008, 70, SCENE_W, SCENE_H)).resize((400, 760), Image.LANCZOS), WORLD / "casino_entrance.png")

    river = layers["far_river"]
    save(river, WORLD / "casino_river.png")
    save(pad_clean(river, PAD_X, PAD_Y, (0, 0, 0, 0)), WORLD / "casino_river_band.png")

    ## Farm / neighborhood plates are owned by their map PRs. Casino rebuild
    ## only refreshes riverfront art.

    info = {
        "scene": [SCENE_W, SCENE_H],
        "layers": ["casino_far_river", "casino_promenade", "casino_structure"],
        "composition": "eye_level_sideview",
        "river": "far_background_flow_band",
        "promenade": "driveway_water_punch",
        "bright_palette": True,
        "pad": "night_sky_fill",
        "depth": "last_stand",
        "river_band": [RIVER_X0, RIVER_Y0, RIVER_X1, RIVER_Y1],
    }
    (WORLD / "casino_art.json").write_text(json.dumps(info, indent=2) + "\n")
    print("casino world", json.dumps(info))
    return info


if __name__ == "__main__":
    emit_casino_world()
