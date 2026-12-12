#!/usr/bin/env python3
"""Riverfront casino plate: clean characters, extract the Red River, keep neon/brass."""
from __future__ import annotations

import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
REF = ROOT / "tools" / "refs" / "casino_riverfront_backdrop.jpg"
WORLD = ROOT / "assets" / "sprites" / "world"
SCENE_W, SCENE_H = 1280, 720
PAD_X, PAD_Y = 240, 120


def save(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    print("wrote", path, img.size)


def _fill_ellipse(mask: np.ndarray, cx: float, cy: float, rx: float, ry: float, val: int = 255) -> None:
    cv2.ellipse(mask, (int(cx), int(cy)), (int(rx), int(ry)), 0, 0, 360, val, -1)


def _fill_rect(mask: np.ndarray, x0: int, y0: int, x1: int, y1: int, val: int = 255) -> None:
    cv2.rectangle(mask, (int(x0), int(y0)), (int(x1), int(y1)), val, -1)


def _stamp_tile(
    dst: np.ndarray,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    tile: np.ndarray,
    feather: int = 12,
) -> None:
    """Cover a dest rect with overlapping 1:1 copies of a clean pavement patch."""
    h, w = dst.shape[:2]
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(w, x1), min(h, y1)
    if x1 - x0 < 4 or y1 - y0 < 4 or tile.size == 0:
        return
    ph, pw = tile.shape[:2]
    step_y = max(8, ph - feather * 2)
    step_x = max(8, pw - feather * 2)
    y = y0
    while y < y1:
        x = x0
        while x < x1:
            th = min(ph, y1 - y, h - y)
            tw = min(pw, x1 - x, w - x)
            if th < 4 or tw < 4:
                x += step_x
                continue
            patch = tile[:th, :tw].astype(np.float32)
            m = np.ones((th, tw), np.float32)
            pad = max(2, min(feather, th // 3, tw // 3))
            m[:pad, :] *= np.linspace(0.0, 1.0, pad, dtype=np.float32)[:, None]
            m[-pad:, :] *= np.linspace(1.0, 0.0, pad, dtype=np.float32)[:, None]
            m[:, :pad] *= np.linspace(0.0, 1.0, pad, dtype=np.float32)[None, :]
            m[:, -pad:] *= np.linspace(1.0, 0.0, pad, dtype=np.float32)[None, :]
            region = dst[y : y + th, x : x + tw].astype(np.float32)
            dst[y : y + th, x : x + tw] = np.clip(
                region * (1.0 - m[:, :, None]) + patch * m[:, :, None], 0, 255
            ).astype(np.uint8)
            x += step_x
        y += step_y


def _character_mask(h: int, w: int) -> np.ndarray:
    """Binary mask of painted people, coins, callout, and the original slot machine."""
    mask = np.zeros((h, w), np.uint8)
    # Measured on the 1280x720 plate. Tight ellipses so TELEA doesn't smear lamps.
    ellipses = [
        (95, 360, 48, 80),     # far-left walker
        (185, 410, 48, 78),    # front-left walker
        (235, 295, 42, 72),    # blond walker
        (300, 305, 72, 28),    # ground body
        (325, 190, 38, 62),    # older walker
        (510, 330, 70, 72),    # runner
        (655, 255, 70, 32),    # luggage-adjacent body
        (700, 330, 62, 36),    # slumped body
        (740, 355, 48, 28),    # lower pile
        (840, 475, 52, 85),    # slot player
        (915, 470, 70, 110),   # painted slot cabinet
        (930, 555, 90, 70),    # coins
        (945, 275, 40, 70),    # pointing staff
        (1030, 375, 32, 55),   # doorway figure
        (1155, 460, 110, 42),  # SLOT HIT callout
        (1060, 505, 50, 16),   # white arrow
    ]
    for cx, cy, rx, ry in ellipses:
        _fill_ellipse(mask, cx, cy, rx, ry)
    rects = [
        (1045, 420, 1278, 512),  # callout plaque
        (825, 430, 1020, 630),   # coins + slot
        (770, 400, 910, 575),    # slot player
    ]
    for x0, y0, x1, y1 in rects:
        _fill_rect(mask, x0, y0, x1, y1)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13))
    mask = cv2.dilate(mask, k, iterations=1)
    return mask


def _tileable_h(rgb: np.ndarray, blend: int = 48) -> np.ndarray:
    """Cross-fade left/right so the river shader can wrap on X."""
    w = rgb.shape[1]
    b = min(blend, w // 4)
    if b < 4:
        return rgb
    out = rgb.copy()
    left = rgb[:, :b]
    right = rgb[:, -b:]
    t = np.linspace(0.0, 1.0, b, dtype=np.float32)[None, :, None]
    mixed = right.astype(np.float32) * (1.0 - t) + left.astype(np.float32) * t
    out[:, -b:] = mixed.astype(np.uint8)
    out[:, :b] = mixed.astype(np.uint8)
    return out


def clean_backdrop(src: Image.Image) -> Image.Image:
    """Keep the approved neon/brass terrace. Strip the production callout and coin burst."""
    rgb = np.array(src.convert("RGB"))
    facade = rgb[130:220, 1080:1180].copy()
    pavement_lo = rgb[510:610, 90:230].copy()
    # SLOT HIT plaque + arrow sit on the facade, not on the playfield.
    _stamp_tile(rgb, 1040, 415, 1278, 518, facade, feather=10)
    _stamp_tile(rgb, 1008, 490, 1088, 525, facade, feather=6)
    # Coin cascade at the painted cabinet — gameplay slots never spill coins.
    _stamp_tile(rgb, 860, 520, 1025, 640, pavement_lo, feather=12)
    return Image.fromarray(rgb, "RGB").convert("RGBA")


def river_mask(im: Image.Image) -> Image.Image:
    """Distant Red River band behind the lamp hedge — bluish water + reflections."""
    px = np.array(im.convert("RGB"))
    h, w = px.shape[:2]
    r, g, b = px[:, :, 0].astype(np.int16), px[:, :, 1].astype(np.int16), px[:, :, 2].astype(np.int16)
    y = np.arange(h)[:, None]
    water = (
        (y < 108)
        & (b > r + 8)
        & (b > g - 6)
        & (b > 28)
        & (r < 90)
    )
    # Keep a soft band even where reflections go gold, using the water silhouette.
    band = (y < 96) & (y > 2) & (np.arange(w)[None, :] < 1080)
    alpha = np.where(water | ((band) & (b >= r - 10) & (y < 70)), 220, 0).astype(np.uint8)
    alpha = np.where(y < 18, np.maximum(alpha, 180), alpha)
    # Fade at the hedge line so lamps stay painted.
    fade = np.clip((100 - y) / 28.0, 0.0, 1.0)
    alpha = (alpha.astype(np.float32) * fade).astype(np.uint8)
    alpha[:, 1080:] = 0
    aimg = Image.fromarray(alpha, "L")
    aimg = aimg.filter(ImageFilter.GaussianBlur(1.6))
    river_rgb = px.copy()
    # Slightly deepen the water so the overlay reads as river, not sky.
    river_rgb[:, :, 0] = np.clip(river_rgb[:, :, 0] * 0.85, 0, 255)
    river_rgb[:, :, 2] = np.clip(river_rgb[:, :, 2] * 1.08 + 8, 0, 255)
    out = Image.fromarray(river_rgb, "RGB").convert("RGBA")
    out.putalpha(aimg)
    return out


def extend_edges(scene: Image.Image, pad_x: int, pad_y: int) -> Image.Image:
    w, h = scene.size
    canvas = Image.new("RGBA", (w + pad_x * 2, h + pad_y * 2), (8, 12, 28, 255))
    # Repeat sky/river upward.
    top = scene.crop((0, 0, w, 8)).resize((w + pad_x * 2, pad_y), Image.BILINEAR)
    canvas.paste(top, (0, 0))
    bot = scene.crop((0, h - 8, w, h)).resize((w + pad_x * 2, pad_y), Image.BILINEAR)
    canvas.paste(bot, (0, h + pad_y))
    left = scene.crop((0, 0, 8, h)).resize((pad_x, h), Image.BILINEAR)
    right = scene.crop((w - 8, 0, w, h)).resize((pad_x, h), Image.BILINEAR)
    canvas.paste(left, (0, pad_y))
    canvas.paste(right, (w + pad_x, pad_y))
    canvas.paste(scene, (pad_x, pad_y))
    return canvas


def make_reel_strip() -> Image.Image:
    """Classy brass/cream reel faces — sevens only, no coin art."""
    w, h = 48, 144
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    faces = [
        ((214, 196, 150, 255), (176, 28, 28, 255), "7"),
        ((196, 178, 132, 255), (120, 24, 24, 255), "7"),
        ((222, 204, 158, 255), (80, 18, 18, 255), "BAR"),
    ]
    cell = h // 3
    for i, (bg, ink, _label) in enumerate(faces):
        y0 = i * cell
        d.rectangle([0, y0, w - 1, y0 + cell - 1], fill=bg, outline=(92, 62, 28, 255))
        d.rectangle([4, y0 + 6, w - 5, y0 + cell - 7], outline=(140, 36, 28, 255))
        # Painted 7 block rather than a font (headless-safe, no TTF).
        d.polygon(
            [
                (12, y0 + 10),
                (w - 12, y0 + 10),
                (w - 14, y0 + 18),
                (w // 2 + 4, y0 + 18),
                (w // 2 - 2, y0 + cell - 12),
                (w // 2 - 12, y0 + cell - 12),
                (w // 2 - 6, y0 + 18),
                (12, y0 + 18),
            ],
            fill=ink,
        )
    return img


def emit_casino_world() -> dict:
    WORLD.mkdir(parents=True, exist_ok=True)
    src = Image.open(REF).convert("RGBA")
    if src.size != (SCENE_W, SCENE_H):
        src = src.resize((SCENE_W, SCENE_H), Image.LANCZOS)
    cleaned = clean_backdrop(src)
    save(cleaned, WORLD / "casino_scene.png")
    save(extend_edges(cleaned, PAD_X, PAD_Y), WORLD / "casino_scene_padded.png")

    sky = cleaned.crop((0, 0, SCENE_W, 140)).resize((1920, 260), Image.LANCZOS)
    save(sky, WORLD / "casino_sky.png")
    save(cleaned.crop((0, 0, SCENE_W, 180)).resize((1920, 260), Image.LANCZOS), WORLD / "casino_backdrop.png")
    save(cleaned.crop((0, 70, 360, SCENE_H)).resize((800, 760), Image.LANCZOS), WORLD / "casino_terrace_left.png")
    save(cleaned.crop((360, 70, 1008, SCENE_H)).resize((700, 760), Image.LANCZOS), WORLD / "casino_terrace.png")
    save(cleaned.crop((1008, 70, SCENE_W, SCENE_H)).resize((400, 760), Image.LANCZOS), WORLD / "casino_entrance.png")

    river = river_mask(cleaned)
    save(river, WORLD / "casino_river.png")
    # Narrow flowing strip used by the shader sprite (tile-friendly on X).
    band = river.crop((0, 0, SCENE_W, 110))
    band_rgba = np.array(band)
    band_rgba[:, :, :3] = _tileable_h(band_rgba[:, :, :3], blend=64)
    band = Image.fromarray(band_rgba, "RGBA")
    save(band, WORLD / "casino_river_band.png")

    strip = make_reel_strip()
    save(strip, ROOT / "assets" / "sprites" / "barricade_casino" / "reel_strip.png")

    info = {
        "scene": [SCENE_W, SCENE_H],
        "river_band": [SCENE_W, 110],
        "cleaned": True,
        "bright_palette": True,
    }
    (WORLD / "casino_art.json").write_text(json.dumps(info, indent=2))
    print("casino world", json.dumps(info))
    return info


if __name__ == "__main__":
    emit_casino_world()
