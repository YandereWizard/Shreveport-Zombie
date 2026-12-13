#!/usr/bin/env python3
"""Plain dusk grass field for the Grass Field scaling sandbox.

No buildings, fence, cars, or porch — only a full 1280×720 grass plane so
camera zoom margins stay on turf. Deterministic so CI does not drift.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
WORLD = ROOT / "assets" / "sprites" / "world"
W, H = 1280, 720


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


def far_plane(ground: Image.Image) -> Image.Image:
    """Slightly cooler copy for zoom margins; sits behind the opaque ground."""
    arr = np.array(ground).astype(np.float32)
    arr[..., 0] *= 0.78
    arr[..., 1] *= 0.82
    arr[..., 2] *= 0.92
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def emit() -> dict:
    WORLD.mkdir(parents=True, exist_ok=True)
    ground = grass_plane()
    far = far_plane(ground)
    save(ground, WORLD / "grass_field_ground.png")
    save(ground, WORLD / "grass_field_scene.png")
    save(far, WORLD / "grass_field_far.png")
    meta = {
        "size": [W, H],
        "layers": ["grass_field_far", "grass_field_ground"],
        "notes": "Sandbox scaling map: plain dusk grass, no buildings or props.",
    }
    (WORLD / "grass_field_art.json").write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", (WORLD / "grass_field_art.json").relative_to(ROOT))
    return meta


if __name__ == "__main__":
    emit()
