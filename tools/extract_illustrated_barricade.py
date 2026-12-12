#!/usr/bin/env python3
"""Chroma-key the hand-illustrated Last Stand barricade and bake kit sprites.

Source is a #00FF00 studio plate. We key it, despill the green channel on
border pixels, then derive damaged / collapsing / rubble from the same
pixels — no procedural furniture cutouts.
"""
from __future__ import annotations

import json
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "refs" / "illustrated_barricade_chroma.jpg"
LINE_DIR = ROOT / "assets" / "barricades"
SLICE_DIR = ROOT / "assets" / "sprites" / "barricade"
PLAYABLE_H = 584.0  # PLAYABLE_BOTTOM - PLAYABLE_TOP
TARGET_THICKNESS = 86.0
OVERLAP_GAME = 18.0
SECTION_COUNT = 6
# Structural bays as fractions of the illustrated plate (north → south).
DEFAULT_SEGMENTS = [
    {"id": "anchor_north", "y0": 0.00, "y1": 0.14, "slot": "anchor_north"},
    {"id": "upper_metal", "y0": 0.14, "y1": 0.30, "slot": "shoot_over"},
    {"id": "upper_sandbag", "y0": 0.30, "y1": 0.46, "slot": "shoot_over"},
    {"id": "mid_metal", "y0": 0.46, "y1": 0.62, "slot": "shoot_over"},
    {"id": "lower_sandbag", "y0": 0.62, "y1": 0.80, "slot": "shoot_over"},
    {"id": "anchor_south", "y0": 0.80, "y1": 1.00, "slot": "anchor_south"},
]


def _hash01(x: int, y: int, seed: int) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return (n & 0xFFFFFF) / 16777215.0


def chroma_key_despill(src: Image.Image) -> Image.Image:
    """Key #00FF00, despill G=min(G,max(R,B)) on fringe, morphological alpha."""
    rgb = np.array(src.convert("RGB"), dtype=np.float32)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    excess = g - np.maximum(r, b)
    # JPEG greenscreen: ramp from wood (excess~0) to key (excess~200+).
    t0, t1 = 6.0, 38.0
    alpha = np.clip(1.0 - (excess - t0) / (t1 - t0), 0.0, 1.0)
    pure = (g > 190.0) & (r < 100.0) & (b < 100.0)
    alpha = np.where(pure, 0.0, alpha)

    # Green-channel despill on semi-transparent / keyed-adjacent pixels.
    g_despill = np.minimum(g, np.maximum(r, b))
    fringe = alpha < 0.985
    g = np.where(fringe, g_despill, g)

    # Hard kill remaining green-dominant keyed leftovers.
    still_green = (g > np.maximum(r, b) + 10.0) & (alpha < 0.92)
    alpha = np.where(still_green, 0.0, alpha)
    g = np.minimum(g, np.maximum(r, b))

    # Speck cleanup: drop isolated low-alpha pixels.
    a8 = (alpha * 255.0).astype(np.uint8)
    am = Image.fromarray(a8, "L")
    eroded = am.filter(ImageFilter.MinFilter(3))
    opened = eroded.filter(ImageFilter.MaxFilter(3))
    closed = opened.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    a_clean = np.array(closed, dtype=np.float32) / 255.0
    # Keep original AA edges; only remove specks that the morph killed.
    alpha = np.where((a_clean < 0.12) & (alpha < 0.55), 0.0, alpha)

    # One-pixel despill again after alpha cleanup (JPEG halo).
    g = np.minimum(g, np.maximum(r, b))
    rgba = np.dstack(
        [
            np.clip(r, 0, 255),
            np.clip(g, 0, 255),
            np.clip(b, 0, 255),
            np.clip(alpha * 255.0, 0, 255),
        ]
    ).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    return _crop_alpha(im, pad=6, thresh=12)


def _crop_alpha(im: Image.Image, pad: int = 4, thresh: int = 16) -> Image.Image:
    a = np.array(im.split()[-1])
    ys, xs = np.where(a > thresh)
    if xs.size == 0:
        return im
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(im.width, int(xs.max()) + pad + 1)
    y1 = min(im.height, int(ys.max()) + pad + 1)
    return im.crop((x0, y0, x1, y1))


def dusk_modulate(im: Image.Image) -> Image.Image:
    """Match the dusky Shreveport neighborhood plate."""
    px = np.array(im, dtype=np.float32)
    a = px[:, :, 3:4]
    rgb = px[:, :, :3]
    rgb *= np.array([0.82, 0.78, 0.72], dtype=np.float32)
    # Gentle contrast so planks/metal still read at night.
    rgb = (rgb - 128.0) * 1.06 + 118.0
    px[:, :, :3] = np.clip(rgb, 0, 255)
    px[:, :, 3:4] = a
    return Image.fromarray(px.astype(np.uint8), "RGBA")


def add_contact_shadow(im: Image.Image) -> Image.Image:
    """Soft grounded shadow along the zombie-facing (left) foot of the wall."""
    w, h = im.size
    pad_l, pad_b = 18, 14
    canvas = Image.new("RGBA", (w + pad_l, h + pad_b), (0, 0, 0, 0))
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    arr = np.array(im)
    alpha = arr[:, :, 3]
    for y in range(h):
        xs = np.where(alpha[y] > 40)[0]
        if xs.size == 0:
            continue
        x_left = int(xs.min()) + pad_l
        x_right = int(xs.max()) + pad_l
        # Thin contact along the front edge + a darker foot under the crate.
        foot = 10 if y > h * 0.82 else 6
        d.ellipse(
            [x_left - 7, y + 2, x_left + 10, y + foot],
            fill=(6, 4, 3, 78 if y > h * 0.75 else 52),
        )
        if y > h * 0.88:
            d.ellipse(
                [x_left - 4, y + 4, x_right - 8, y + pad_b - 1],
                fill=(6, 4, 3, 70),
            )
    sh = sh.filter(ImageFilter.GaussianBlur(3.2))
    canvas.alpha_composite(sh, (0, 0))
    canvas.alpha_composite(im, (pad_l, 0))
    return canvas


def _force_no_green(im: Image.Image) -> Image.Image:
    px = np.array(im)
    r, g, b, a = px[:, :, 0], px[:, :, 1], px[:, :, 2], px[:, :, 3]
    cap = np.maximum(r, b)
    g2 = np.minimum(g, cap)
    px[:, :, 1] = g2
    still = (a > 20) & (g2.astype(np.int16) > cap.astype(np.int16) + 8)
    px[:, :, 3] = np.where(still, 0, a)
    px = np.ascontiguousarray(px)
    px[0, 0, 3] = 0
    if px.shape[1] > 1:
        px[0, 1, 3] = 0
    if px.shape[0] > 1:
        px[1, 0, 3] = 0
    return Image.fromarray(px, "RGBA")


def _organic_hole_mask(w: int, h: int, n: int, seed: int, left_frac: float = 0.62) -> np.ndarray:
    rng = random.Random(seed)
    mask = np.zeros((h, w), dtype=np.float32)
    for i in range(n):
        cx = rng.randint(8, max(9, int(w * left_frac)))
        cy = rng.randint(int(h * 0.08), int(h * 0.92))
        rw = rng.randint(12, 28)
        rh = rng.randint(16, 42)
        yy, xx = np.ogrid[:h, :w]
        nx = (xx - cx) / max(1, rw) + 0.25 * np.sin((yy + i * 13) * 0.11)
        ny = (yy - cy) / max(1, rh) + 0.2 * np.sin((xx + i * 7) * 0.09)
        blob = np.clip(1.0 - (nx * nx + ny * ny), 0.0, 1.0)
        gy = np.floor(yy / 3).astype(int)
        gx = np.floor(xx / 3).astype(int)
        nmap = ((gx * 131 + gy * 917 + seed + i * 17) & 0xFFFF) / 65535.0
        blob = np.clip(blob * (0.55 + 0.9 * nmap) - 0.15, 0.0, 1.0)
        mask = np.maximum(mask, blob)
    return mask


def apply_illustrated_damage(im: Image.Image, stage: int) -> Image.Image:
    """Splintered gaps / sagging ridge derived from the intact pixels."""
    if stage <= 1:
        return im
    arr = np.array(im, dtype=np.float32)
    h, w = arr.shape[:2]
    rgb, a = arr[:, :, :3], arr[:, :, 3]
    dim = 8.0 if stage == 2 else 16.0
    rgb = np.clip(rgb - dim, 0, 255)
    n_holes = 7 if stage == 2 else 12
    holes = _organic_hole_mask(w, h, n_holes, 40 + stage * 9)
    # Only punch where we already have wall.
    holes = holes * (a > 40)
    # Rim: darken, keep alpha. Interior: drop alpha.
    interior = holes > 0.55
    rim = (holes > 0.22) & (~interior)
    a = np.where(interior, 0.0, a)
    rgb = np.where(rim[..., None], rgb * 0.45, rgb)
    if stage >= 3:
        # Sag the sandbag ridge (right side) downward using the source pixels.
        sag = np.zeros((h, w, 4), dtype=np.float32)
        for y in range(h):
            t = y / max(1, h - 1)
            shift = int((1.0 - t) ** 1.4 * 18.0)
            src_y = min(h - 1, y + shift)
            sag[y] = arr[src_y]
        # Blend sag on the right/top.
        xx = np.linspace(0, 1, w, dtype=np.float32)[None, :]
        yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
        blend = np.clip((xx - 0.35) * 1.6, 0.0, 1.0) * np.clip(1.0 - yy * 0.55, 0.3, 1.0)
        rgb = rgb * (1.0 - blend[..., None]) + sag[:, :, :3] * blend[..., None]
        a = a * (1.0 - blend * 0.25) + sag[:, :, 3] * (blend * 0.25)
        # Broken posts at the far north.
        fade = np.clip((0.10 - yy) / 0.10, 0.0, 1.0)
        a = a * (1.0 - fade * 0.85)
    out = np.dstack([np.clip(rgb, 0, 255), np.clip(a, 0, 255)]).astype(np.uint8)
    return _force_no_green(Image.fromarray(out, "RGBA"))


def make_rubble(im: Image.Image) -> Image.Image:
    """Low debris pile stamped from chunks of the intact illustration."""
    w, h = im.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    arr = np.array(im)
    a = arr[:, :, 3]
    ys, xs = np.where(a > 50)
    if xs.size == 0:
        return out
    rng = random.Random(91)
    pile_y0 = int(np.percentile(ys, 55))
    pile_y1 = int(ys.max())
    x_lo, x_hi = int(xs.min()), int(xs.max())
    sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.ellipse([x_lo, max(0, pile_y1 - 18), x_hi, min(h - 1, pile_y1 + 8)], fill=(6, 4, 3, 90))
    sh = sh.filter(ImageFilter.GaussianBlur(3.4))
    out.alpha_composite(sh, (0, 0))
    n_chunks = 14
    for i in range(n_chunks):
        idx = rng.randrange(xs.size)
        cx, cy = int(xs[idx]), int(ys[idx])
        cw = rng.randint(18, 42)
        ch = rng.randint(12, 28)
        x0 = max(0, cx - cw // 2)
        y0 = max(0, cy - ch // 2)
        x1 = min(w, x0 + cw)
        y1 = min(h, y0 + ch)
        chunk = im.crop((x0, y0, x1, y1)).convert("RGBA")
        # Drop near-empty crops.
        ca = np.array(chunk.split()[-1])
        if ca.mean() < 12:
            continue
        ang = rng.uniform(-38, 38)
        chunk = chunk.rotate(ang, expand=True, resample=Image.BICUBIC)
        # Darken the debris slightly.
        cp = np.array(chunk, dtype=np.float32)
        cp[:, :, :3] = np.clip(cp[:, :, :3] * 0.78, 0, 255)
        chunk = Image.fromarray(cp.astype(np.uint8), "RGBA")
        px = rng.randint(max(0, cx - 40), max(0, min(w - chunk.width, cx + 10)))
        py_hi = max(pile_y0 + 1, min(h - chunk.height - 2, pile_y1 - 2))
        py = rng.randint(pile_y0, py_hi)
        out.alpha_composite(chunk, (px, py))
    return _force_no_green(out)


def kit_segments(kit: dict | None) -> list[dict]:
    if kit and kit.get("segments"):
        return list(kit["segments"])
    return list(DEFAULT_SEGMENTS)


def jagged_seam(w: int, y_center: float, amp: float, seed: int) -> np.ndarray:
    """Organic plank/sandbag seam — not a razor-straight horizontal cut."""
    xs = np.arange(w, dtype=np.float32)
    wave = np.sin(xs * 0.051 + seed * 0.37) * amp * 0.55
    wave2 = np.sin(xs * 0.13 + seed * 1.1) * amp * 0.22
    step = (((xs.astype(int) // 6 + seed * 3) % 4) - 1.5) * (amp * 0.28)
    n = ((xs.astype(int) * 131 + seed * 917) & 0xFFFF) / 65535.0
    jag = (n - 0.5) * 2.0 * amp * 0.7
    return y_center + wave + wave2 + step + jag


def _segment_mask(w: int, h: int, seams: list[np.ndarray], index: int, overlap: float) -> np.ndarray:
    top = seams[index]
    bot = seams[index + 1]
    yy = np.arange(h, dtype=np.float32)[:, None]
    top_off = 0.0 if index == 0 else overlap
    bot_off = 0.0 if index == len(seams) - 2 else overlap
    y0 = top[None, :] - top_off
    y1 = bot[None, :] + bot_off
    mask = np.clip(np.minimum(yy - y0 + 1.5, y1 - yy + 1.5), 0.0, 1.0)
    return mask


def slice_sections(im: Image.Image, overlap_px: int, kit: dict | None = None) -> list[Image.Image]:
    """Full-canvas masked segments with jagged overlapping seams."""
    w, h = im.size
    segs = kit_segments(kit)
    n = max(1, len(segs))
    bounds = [0.0]
    for s in segs:
        bounds.append(float(s.get("y1", bounds[-1] + 1.0 / n)))
    bounds[0] = float(segs[0].get("y0", 0.0)) if segs else 0.0
    bounds[-1] = 1.0
    seams = [
        jagged_seam(w, bounds[i] * (h - 1), amp=max(6.0, overlap_px * 0.45), seed=11 + i * 9)
        for i in range(n + 1)
    ]
    seams[0] = np.zeros(w, dtype=np.float32)
    seams[-1] = np.full(w, float(h - 1), dtype=np.float32)
    src = np.array(im)
    slices: list[Image.Image] = []
    for i in range(n):
        mask = _segment_mask(w, h, seams, i, float(overlap_px))
        out = src.copy()
        out[:, :, 3] = (out[:, :, 3].astype(np.float32) * mask).astype(np.uint8)
        sl = _force_no_green(Image.fromarray(out, "RGBA"))
        slices.append(sl)
    return slices


def median_row_width(im: Image.Image) -> float:
    a = np.array(im.split()[-1])
    widths = []
    for y in range(a.shape[0]):
        xs = np.where(a[y] > 40)[0]
        if xs.size > 6:
            widths.append(int(xs.max() - xs.min() + 1))
    return float(np.median(widths)) if widths else float(im.width)


def front_u(im: Image.Image) -> float:
    a = np.array(im.split()[-1])
    h = a.shape[0]
    y = h // 2
    xs = np.where(a[y] > 40)[0]
    if xs.size == 0:
        return 0.12
    return float(xs.min()) / max(1, im.width)


def bake_kit(kit: dict | None = None) -> dict:
    LINE_DIR.mkdir(parents=True, exist_ok=True)
    SLICE_DIR.mkdir(parents=True, exist_ok=True)
    src = Image.open(SRC)
    intact = chroma_key_despill(src)
    intact = dusk_modulate(intact)
    intact = add_contact_shadow(intact)
    intact = _force_no_green(intact)

    # Mild X presence so 3/4 thickness lands in the 75–95 px band at game scale.
    med = median_row_width(intact)
    game_h = PLAYABLE_H
    natural_thick = med * (game_h / intact.height)
    if natural_thick < 75.0:
        x_boost = min(1.45, 82.0 / max(1.0, natural_thick))
        nw = max(8, int(intact.width * x_boost))
        intact = intact.resize((nw, intact.height), Image.LANCZOS)
        intact = _force_no_green(intact)

    damaged = apply_illustrated_damage(intact, 2)
    collapsing = apply_illustrated_damage(intact, 3)
    rubble = make_rubble(intact)

    names = {
        1: ("intact", intact),
        2: ("damaged", damaged),
        3: ("collapsing", collapsing),
        0: ("rubble", rubble),
    }
    for _stage, (label, img) in names.items():
        path = LINE_DIR / f"default_barricade_{label}.png"
        path.parent.mkdir(parents=True, exist_ok=True)
        img.save(path)
        print("wrote", path, img.size)

    overlap_src = int(round(OVERLAP_GAME * intact.height / game_h))
    intact_slices = slice_sections(intact, overlap_src, kit)
    damaged_slices = slice_sections(damaged, overlap_src, kit)
    collapsing_slices = slice_sections(collapsing, overlap_src, kit)
    n_seg = len(intact_slices)
    for i in range(n_seg):
        pairs = (
            (1, intact_slices[i]),
            (2, damaged_slices[i]),
            (3, collapsing_slices[i]),
            (0, make_rubble(intact_slices[i])),
        )
        for stage, sl in pairs:
            dest = (
                SLICE_DIR / f"section_{i}_rubble.png"
                if stage <= 0
                else SLICE_DIR / f"section_{i}_stage_{stage}.png"
            )
            sl.save(dest)
            print("wrote", dest, sl.size)

    thick = median_row_width(intact) * (game_h / intact.height)
    info = {
        "width": intact.width,
        "height": intact.height,
        "game_width": intact.width * (game_h / intact.height),
        "game_thickness": thick,
        "front_u": front_u(intact),
        "overlap_src": overlap_src,
    }
    print("bake info", json.dumps(info, indent=2))
    return info


def green_fringe_count(im: Image.Image) -> int:
    px = np.array(im)
    r, g, b, a = px[:, :, 0].astype(int), px[:, :, 1].astype(int), px[:, :, 2].astype(int), px[:, :, 3]
    return int(((a > 20) & (g > np.maximum(r, b) + 8)).sum())


if __name__ == "__main__":
    info = bake_kit()
    intact = Image.open(LINE_DIR / "default_barricade_intact.png")
    print("green fringe intact", green_fringe_count(intact))
