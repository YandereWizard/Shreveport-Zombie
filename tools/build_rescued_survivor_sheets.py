#!/usr/bin/env python3
"""Build visually distinct rescued-NPC sheets from survivor_base_sheet.png.

Palette-swaps Caleb's 12-row master and stamps silhouette details (ponytail,
cap, backpack, jacket hem) so Dee and Roland stay on the same animation
pipeline without looking like Caleb or the skinny zombie.
"""
from __future__ import annotations

import colorsys
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from chroma_key_flood import CONVICT_ROW_FRAMES, fill_sheet_cells  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets/sprites/survivors/survivor_base_sheet.png"
OUT_DIR = ROOT / "assets/sprites/survivors"
CELL = 160
COLS = 6
ROWS = 12


def _rgb_hsv(r: int, g: int, b: int) -> tuple[float, float, float]:
    return colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)


def _hsv_rgb(h: float, s: float, v: float) -> tuple[int, int, int]:
    r, g, b = colorsys.hsv_to_rgb(h % 1.0, max(0.0, min(1.0, s)), max(0.0, min(1.0, v)))
    return int(r * 255), int(g * 255), int(b * 255)


def _is_skin(h: float, s: float, v: float) -> bool:
    return (h < 0.12 or h > 0.92) and 0.18 < s < 0.72 and 0.22 < v < 0.78


def _is_hair(h: float, s: float, v: float, y: int) -> bool:
    return y < 58 and s < 0.28 and v < 0.42


def _is_cloth(h: float, s: float, v: float) -> bool:
    if v < 0.08 or v > 0.82:
        return False
    brown = 0.02 < h < 0.16 and s > 0.12
    gray = s < 0.22 and 0.12 < v < 0.62
    olive = 0.08 < h < 0.22 and s > 0.10
    return brown or gray or olive


def remap_dee(r: int, g: int, b: int, a: int, x: int, y: int) -> tuple[int, int, int, int]:
    if a < 8:
        return r, g, b, a
    h, s, v = _rgb_hsv(r, g, b)
    cy = y % CELL
    if _is_hair(h, s, v, cy):
        return _hsv_rgb(0.08, 0.42, min(0.22, v * 0.85)) + (a,)
    if _is_skin(h, s, v):
        return _hsv_rgb(0.07, min(0.48, s * 1.05 + 0.04), min(0.78, v * 1.06)) + (a,)
    if _is_cloth(h, s, v):
        # Teal/navy nurse jacket, darker pants toward the feet.
        if cy > 108:
            return _hsv_rgb(0.62, 0.28, max(0.10, v * 0.55)) + (a,)
        nh = 0.52 + (h - 0.08) * 0.12
        ns = min(0.72, s * 1.55 + 0.18)
        nv = min(0.62, v * 0.95 + 0.04)
        return _hsv_rgb(nh, ns, nv) + (a,)
    return r, g, b, a


def remap_roland(r: int, g: int, b: int, a: int, x: int, y: int) -> tuple[int, int, int, int]:
    if a < 8:
        return r, g, b, a
    h, s, v = _rgb_hsv(r, g, b)
    cy = y % CELL
    if _is_hair(h, s, v, cy):
        return _hsv_rgb(0.09, 0.12, min(0.55, v * 1.35 + 0.12)) + (a,)  # steel-gray hair
    if _is_skin(h, s, v):
        return _hsv_rgb(0.06, min(0.55, s * 1.1), max(0.18, v * 0.88)) + (a,)
    if _is_cloth(h, s, v):
        if cy > 108:
            return _hsv_rgb(0.08, 0.38, max(0.10, v * 0.62)) + (a,)  # brown work pants
        nh = 0.22 + (h - 0.08) * 0.10  # olive/mustard jacket
        ns = min(0.68, s * 1.4 + 0.16)
        nv = min(0.58, v * 0.92 + 0.02)
        return _hsv_rgb(nh, ns, nv) + (a,)
    return r, g, b, a


def _stamp_dee(draw: ImageDraw.ImageDraw, ox: int, oy: int) -> None:
    # Ponytail off the back of a left-facing head + nurse badge.
    hx, hy = ox + 92, oy + 28
    draw.ellipse([hx, hy, hx + 22, hy + 36], fill=(42, 24, 18, 255))
    draw.ellipse([hx + 6, hy + 28, hx + 18, hy + 52], fill=(36, 20, 16, 255))
    draw.rectangle([ox + 78, oy + 62, ox + 88, oy + 72], fill=(210, 210, 220, 255))
    draw.rectangle([ox + 80, oy + 64, ox + 86, oy + 70], fill=(40, 90, 140, 255))


def _stamp_roland(draw: ImageDraw.ImageDraw, ox: int, oy: int) -> None:
    # Work cap, broader jacket hem, backpack.
    draw.rectangle([ox + 62, oy + 14, ox + 102, oy + 24], fill=(48, 52, 36, 255))
    draw.rectangle([ox + 66, oy + 8, ox + 98, oy + 18], fill=(56, 62, 40, 255))
    draw.rectangle([ox + 100, oy + 58, ox + 118, oy + 108], fill=(62, 48, 28, 255))
    draw.rectangle([ox + 102, oy + 62, ox + 116, oy + 78], fill=(40, 32, 20, 255))
    draw.rectangle([ox + 70, oy + 118, ox + 108, oy + 128], fill=(90, 70, 32, 255))


def _process(src: Image.Image, remap, stamp) -> Image.Image:
    out = Image.new("RGBA", src.size, (0, 0, 0, 0))
    px = src.load()
    opx = out.load()
    w, h = src.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            opx[x, y] = remap(r, g, b, a, x, y)
    draw = ImageDraw.Draw(out)
    for row in range(ROWS):
        for col in range(COLS):
            stamp(draw, col * CELL, row * CELL)
    return out


def _write_import(path: Path, uid: str) -> None:
    dest = path.with_suffix(path.suffix + ".import")
    dest.write_text(
        "\n".join(
            [
                "[remap]",
                "",
                'importer="texture"',
                'type="CompressedTexture2D"',
                f'uid="{uid}"',
                f'path="res://.godot/imported/{path.name}-rescued.ctex"',
                "metadata={",
                '"vram_texture": false',
                "}",
                "",
                "[deps]",
                "",
                f'source_file="res://assets/sprites/survivors/{path.name}"',
                f'dest_files=["res://.godot/imported/{path.name}-rescued.ctex"]',
                "",
                "[params]",
                "",
                "compress/mode=0",
                "compress/high_quality=false",
                "compress/lossy_quality=0.7",
                "compress/uastc_level=0",
                "compress/rdo_quality_loss=0.0",
                "compress/hdr_compression=1",
                "compress/normal_map=0",
                "compress/channel_pack=0",
                "mipmaps/generate=false",
                "mipmaps/limit=-1",
                "roughness/mode=0",
                'roughness/src_normal=""',
                "process/channel_remap/red=0",
                "process/channel_remap/green=1",
                "process/channel_remap/blue=2",
                "process/channel_remap/alpha=3",
                "process/fix_alpha_border=true",
                "process/premult_alpha=false",
                "process/normal_map_invert_y=false",
                "process/hdr_as_srgb=false",
                "process/hdr_clamp_exposure=false",
                "process/size_limit=0",
                "detect_3d/compress_to=1",
                "",
            ]
        )
    )


def main() -> None:
    if not SRC.exists():
        raise SystemExit(f"missing {SRC}")
    src = Image.open(SRC).convert("RGBA")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    dee = _process(src, remap_dee, _stamp_dee)
    roland = _process(src, remap_roland, _stamp_roland)
    dee_path = OUT_DIR / "survivor_dee_sheet.png"
    roland_path = OUT_DIR / "survivor_roland_sheet.png"
    dee_arr, _ = fill_sheet_cells(np.array(dee.convert("RGBA")), row_frames=CONVICT_ROW_FRAMES)
    roland_arr, _ = fill_sheet_cells(np.array(roland.convert("RGBA")), row_frames=CONVICT_ROW_FRAMES)
    Image.fromarray(dee_arr, "RGBA").save(dee_path)
    Image.fromarray(roland_arr, "RGBA").save(roland_path)
    _write_import(dee_path, "uid://bdeesurvivorsheet")
    _write_import(roland_path, "uid://crolandsurvivorsh")
    print("wrote", dee_path, dee.size)
    print("wrote", roland_path, roland.size)


if __name__ == "__main__":
    main()
