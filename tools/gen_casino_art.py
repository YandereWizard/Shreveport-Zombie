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
REF = ROOT / "tools" / "refs" / "casino_promenade_empty.jpg"
WORLD = ROOT / "assets" / "sprites" / "world"
SCENE_W, SCENE_H = 1280, 720
PAD_X, PAD_Y = 240, 120
NIGHT_SKY = (0, 5, 17, 255)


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
    """Opaque Last Stand far-background: night sky, far bank, slow Red River.

    Samples the illustrated water so the distant river matches the plate.
    """
    px = np.array(scene.convert("RGB"))
    img = np.zeros((h, w, 4), np.uint8)
    yy = np.linspace(0, 1, h)[:, None]
    sky_r = np.uint8(np.clip(2 + 8 * (1.0 - yy) ** 2, 0, 255))
    sky_g = np.uint8(np.clip(6 + 16 * (1.0 - yy) ** 2, 0, 255))
    sky_b = np.uint8(np.clip(16 + 32 * (1.0 - yy), 0, 255))
    img[:, :, 0] = sky_r
    img[:, :, 1] = sky_g
    img[:, :, 2] = sky_b
    img[:, :, 3] = 255
    rng = np.random.RandomState(17)
    for _ in range(70):
        x = int(rng.randint(0, w))
        y = int(rng.randint(0, int(h * 0.22)))
        img[y, x, :3] = (200, 214, 232)
    water = water_u8 > 40
    if np.any(water):
        samples = px[water]
        mean = samples.mean(axis=0)
    else:
        mean = np.array([38.0, 42.0, 62.0])
    river_top = int(h * 0.18)
    xx = np.linspace(0, 1, w)
    for y in range(river_top, h):
        t = (y - river_top) / max(1.0, h - river_top)
        wave = 0.5 + 0.5 * np.sin(xx * 22.0 + t * 5.5)
        r = np.clip(mean[0] * (0.85 + 0.25 * (1.0 - t)) + 16 * wave, 0, 255)
        g = np.clip(mean[1] * (0.80 + 0.20 * (1.0 - t)) + 10 * wave, 0, 255)
        b = np.clip(mean[2] * (0.90 + 0.35 * t) + 14 * wave, 0, 255)
        img[y, :, 0] = r.astype(np.uint8)
        img[y, :, 1] = g.astype(np.uint8)
        img[y, :, 2] = b.astype(np.uint8)
    # Stamp the illustrated far-bank water/palms into the top-left so the
    # distant river matches the painted plate instead of a flat gradient.
    far = water.copy()
    far[220:, :] = False
    far[:, 900:] = False
    if np.any(far):
        fade = np.clip((220 - np.arange(h)[:, None]) / 48.0, 0.0, 1.0)
        mix = (far.astype(np.float32) * fade)[:, :, None]
        img[:, :, :3] = (px * mix + img[:, :, :3] * (1.0 - mix)).astype(np.uint8)
    # Soft gold lamp streaks drifting with the current.
    for i, gx in enumerate((0.18, 0.38, 0.58, 0.78)):
        cx = int(gx * w)
        for y in range(int(h * 0.28), int(h * 0.70)):
            fall = np.exp(-((np.arange(w) - cx) ** 2) / (2.0 * (18 + (y % 7)) ** 2))
            glow = (0.10 + 0.08 * np.sin(y * 0.28 + i)) * fall
            img[y, :, 0] = np.clip(img[y, :, 0] + glow * 90, 0, 255)
            img[y, :, 1] = np.clip(img[y, :, 1] + glow * 60, 0, 255)
            img[y, :, 2] = np.clip(img[y, :, 2] + glow * 28, 0, 255)
    return Image.fromarray(img, "RGBA").filter(ImageFilter.GaussianBlur(radius=0.45))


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


def _paint_seawall(rgb: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """Crisp stone seawall along the promenade's far edge (where alpha starts)."""
    h, w = alpha.shape
    opaque = alpha > 180
    edge = opaque & ~cv2.erode(opaque.astype(np.uint8), np.ones((5, 5), np.uint8), iterations=1).astype(bool)
    # Only the far (top / left) lip — not the near railing already in the plate.
    ys = np.arange(h)[:, None]
    xs = np.arange(w)[None, :]
    far_lip = edge & ((ys < 420) | (xs < 220))
    wall = cv2.dilate(far_lip.astype(np.uint8) * 255, np.ones((3, 7), np.uint8), iterations=2)
    rail = cv2.dilate(far_lip.astype(np.uint8) * 255, np.ones((1, 3), np.uint8), iterations=1)
    out = rgb.copy()
    out[wall > 0] = (108, 96, 82)
    out[rail > 0] = (168, 150, 118)
    # Iron posts along the seawall
    for x in range(18, min(w - 8, 760), 28):
        col = np.where(far_lip[:, x])[0]
        if col.size == 0:
            continue
        y = int(col.min())
        out[max(0, y - 16):y + 2, x:x + 3] = (36, 32, 30)
        if y - 2 >= 0:
            out[y - 2, max(0, x - 4):x + 7] = (48, 42, 36)
    return out


def split_casino_layers(scene: Image.Image) -> dict[str, Image.Image]:
    px = np.array(scene.convert("RGB"))
    water_u8 = _navy_water_mask(px)
    filled_rgb, alpha = _fill_wrap_water(px, water_u8)
    filled_rgb = _paint_seawall(filled_rgb, alpha)
    bmask = _building_mask(filled_rgb)
    # Punch every water texel so the far-background Red River shows around
    # the deck. Also punch the wrap zones the mask misses (gold sparkle
    # water hugging the left bank and the near-right corner).
    h, w = water_u8.shape
    xs = np.arange(w)[None, :].repeat(h, 0)
    ys = np.arange(h)[:, None].repeat(w, 1)
    wrap_zone = (
        ((xs < 96) & (ys > 240))
        | ((ys > 605) & (xs < 520))
        | ((xs > 1000) & (ys > 555))
    )
    water_punch = cv2.dilate(
        ((water_u8 > 40) | wrap_zone).astype(np.uint8) * 255,
        cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)),
        iterations=1,
    )
    # Never punch the stone deck / carpet interior.
    deck = (xs > 140) & (xs < 980) & (ys > 170) & (ys < 545)
    water_punch = np.where(deck, np.uint8(0), water_punch)
    prom_a = np.where(water_punch > 0, np.uint8(0), alpha)
    filled_rgb = _paint_seawall(filled_rgb, prom_a)
    promenade = Image.fromarray(filled_rgb, "RGB").convert("RGBA")
    promenade.putalpha(Image.fromarray(prom_a, "L"))
    structure = Image.fromarray(filled_rgb, "RGB").convert("RGBA")
    s_a = np.minimum(bmask, prom_a)
    s_a = np.where(water_punch > 0, np.uint8(0), s_a)
    structure.putalpha(Image.fromarray(s_a, "L"))
    far = make_far_river(scene, water_u8)
    return {
        "far_river": far,
        "promenade": promenade,
        "structure": structure,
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
    src = Image.open(REF).convert("RGBA")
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

    river = river_mask(scene)
    save(river, WORLD / "casino_river.png")
    save(pad_clean(river, PAD_X, PAD_Y, (0, 0, 0, 0)), WORLD / "casino_river_band.png")

    strip = make_reel_strip()
    save(strip, ROOT / "assets" / "sprites" / "barricade_casino" / "reel_strip.png")

    emit_other_map_layers()

    info = {
        "scene": [SCENE_W, SCENE_H],
        "layers": ["casino_far_river", "casino_promenade", "casino_structure"],
        "river": "far_background_flow",
        "promenade": "solid_deck_seawall",
        "bright_palette": True,
        "pad": "night_sky_fill",
        "depth": "last_stand",
    }
    (WORLD / "casino_art.json").write_text(json.dumps(info, indent=2))
    print("casino world", json.dumps(info))
    return info


if __name__ == "__main__":
    emit_casino_world()
