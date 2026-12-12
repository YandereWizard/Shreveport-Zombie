#!/usr/bin/env python3
"""Riverfront casino plate: empty promenade + Red River water mask."""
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


def save(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    print("wrote", path, img.size)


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


def river_mask(im: Image.Image) -> Image.Image:
    """Water around the empty pier — top, left, and bottom Red River strips."""
    px = np.array(im.convert("RGB"))
    h, w = px.shape[:2]
    r, g, b = px[:, :, 0].astype(np.int16), px[:, :, 1].astype(np.int16), px[:, :, 2].astype(np.int16)
    lum = (r.astype(np.int32) + g + b) / 3.0
    green = (g > r + 12) & (g > b + 6) & (g > 40)
    ## Navy water is cool and dark. Skip warm stone, brass, carpet, awning.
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
    ## Seed from the river borders only — the right edge is the casino facade.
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
    water_u8 = cv2.dilate(water_u8, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3)), iterations=1)
    water_u8 = cv2.GaussianBlur(water_u8, (0, 0), 1.4)
    river_rgb = px.copy()
    river_rgb[:, :, 0] = np.clip(river_rgb[:, :, 0] * 0.82, 0, 255)
    river_rgb[:, :, 2] = np.clip(river_rgb[:, :, 2] * 1.10 + 10, 0, 255)
    out = Image.fromarray(river_rgb, "RGB").convert("RGBA")
    out.putalpha(Image.fromarray(water_u8, "L"))
    return out


def extend_edges(scene: Image.Image, pad_x: int, pad_y: int) -> Image.Image:
    w, h = scene.size
    canvas = Image.new("RGBA", (w + pad_x * 2, h + pad_y * 2), (8, 12, 28, 255))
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


def emit_casino_world() -> dict:
    WORLD.mkdir(parents=True, exist_ok=True)
    src = Image.open(REF).convert("RGBA")
    if src.size != (SCENE_W, SCENE_H):
        src = src.resize((SCENE_W, SCENE_H), Image.LANCZOS)
    scene = src
    save(scene, WORLD / "casino_scene.png")
    save(extend_edges(scene, PAD_X, PAD_Y), WORLD / "casino_scene_padded.png")

    save(scene.crop((0, 0, SCENE_W, 140)).resize((1920, 260), Image.LANCZOS), WORLD / "casino_sky.png")
    save(scene.crop((0, 0, SCENE_W, 180)).resize((1920, 260), Image.LANCZOS), WORLD / "casino_backdrop.png")
    save(scene.crop((0, 70, 360, SCENE_H)).resize((800, 760), Image.LANCZOS), WORLD / "casino_terrace_left.png")
    save(scene.crop((360, 70, 1008, SCENE_H)).resize((700, 760), Image.LANCZOS), WORLD / "casino_terrace.png")
    save(scene.crop((1008, 70, SCENE_W, SCENE_H)).resize((400, 760), Image.LANCZOS), WORLD / "casino_entrance.png")

    river = river_mask(scene)
    save(river, WORLD / "casino_river.png")
    padded_river = extend_edges(river, PAD_X, PAD_Y)
    # Keep a padded full-frame mask so the overlay matches CasinoScene 1:1.
    save(padded_river, WORLD / "casino_river_band.png")

    strip = make_reel_strip()
    save(strip, ROOT / "assets" / "sprites" / "barricade_casino" / "reel_strip.png")

    info = {
        "scene": [SCENE_W, SCENE_H],
        "river": "full_frame_water_mask",
        "promenade": "empty",
        "bright_palette": True,
    }
    (WORLD / "casino_art.json").write_text(json.dumps(info, indent=2))
    print("casino world", json.dumps(info))
    return info


if __name__ == "__main__":
    emit_casino_world()
