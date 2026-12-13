#!/usr/bin/env python3
"""Chroma-key the hand-illustrated One-Handed Uzi plate.

Source is a Last-Stand-style #00FF00 studio JPEG. We key the screen,
despill G = min(G, max(R, B)) on fringe (and leftover screen-green),
crop to the silhouette, and write a high-res RGBA overlay for Caleb's hand.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "refs" / "uzi_chroma.jpg"
DEST = ROOT / "art" / "weapons" / "uzi.png"
DEBUG = Path("/opt/cursor/artifacts") / "uzi_chroma_key_debug.png"


def chroma_key_despill(src: Image.Image) -> Image.Image:
    """Key #00FF00 / JPEG-green, despill along edges, keep ink + steel."""
    rgb = np.array(src.convert("RGB"), dtype=np.float32)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    excess = g - np.maximum(r, b)
    # JPEG greenscreen ramps from steel (excess ~0) to key (~200+).
    t0, t1 = 8.0, 36.0
    alpha = np.clip(1.0 - (excess - t0) / (t1 - t0), 0.0, 1.0)
    pure = (g > 190.0) & (r < 110.0) & (b < 110.0)
    alpha = np.where(pure, 0.0, alpha)

    g_despill = np.minimum(g, np.maximum(r, b))
    fringe = alpha < 0.985
    g = np.where(fringe, g_despill, g)

    still_green = (g > np.maximum(r, b) + 10.0) & (alpha < 0.92)
    alpha = np.where(still_green, 0.0, alpha)
    # User-required despill on remaining fringe / leftover key.
    g = np.minimum(g, np.maximum(r, b))

    a8 = (alpha * 255.0).astype(np.uint8)
    am = Image.fromarray(a8, "L")
    # Close pinholes in the steel; do not erode (preserve ink outline / barrel).
    closed = am.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    a_clean = np.array(closed, dtype=np.float32) / 255.0
    alpha = np.maximum(alpha, np.where((a_clean > 0.85) & (alpha > 0.25), a_clean, alpha))
    alpha = np.where((a_clean < 0.08) & (alpha < 0.45), 0.0, alpha)

    g = np.minimum(g, np.maximum(r, b))
    rgba = np.dstack(
        [
            np.clip(r, 0, 255),
            np.clip(g, 0, 255),
            np.clip(b, 0, 255),
            np.clip(alpha * 255.0, 0, 255),
        ]
    ).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA")


def crop_alpha(im: Image.Image, pad: int = 4, thresh: int = 12) -> Image.Image:
    a = np.array(im.split()[-1])
    ys, xs = np.where(a > thresh)
    if xs.size == 0:
        raise SystemExit("chroma key produced an empty Uzi")
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(im.width, int(xs.max()) + pad + 1)
    y1 = min(im.height, int(ys.max()) + pad + 1)
    return im.crop((x0, y0, x1, y1))


def green_fringe_count(im: Image.Image) -> int:
    a = np.array(im)
    r, g, b, al = a[:, :, 0], a[:, :, 1], a[:, :, 2], a[:, :, 3]
    chroma = (al > 100) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    return int(chroma.sum())


def locate_grip_and_muzzle(im: Image.Image) -> dict:
    """Pistol-grip palm seat + barrel tip in cropped texture pixels."""
    a = np.array(im.split()[-1])
    h, w = a.shape
    opaque = a > 40
    cols = opaque.sum(axis=0)
    rows_top = np.argmax(opaque, axis=0)
    # ymax per column
    rev = opaque[::-1, :]
    rows_bot = h - 1 - np.argmax(rev, axis=0)
    rows_bot = np.where(cols > 0, rows_bot, 0)
    rows_top = np.where(cols > 0, rows_top, h)

    # Muzzle: rightmost opaque cluster (barrel, not a stray pixel).
    xs = np.where(cols > 4)[0]
    muzzle_x = int(xs.max()) if xs.size else w - 2
    muzzle_y = int(np.median(np.where(opaque[:, max(0, muzzle_x - 6) : muzzle_x + 1])[0])) if opaque[
        :, max(0, muzzle_x - 6) : muzzle_x + 1
    ].any() else h // 3

    # Mag is the hanging stick: columns whose opaque pixels reach the lower
    # fifth of the canvas. Palm seats on the pistol grip *above* that mag.
    mag_xs = np.where(rows_bot > int(h * 0.78))[0]
    mag_x = int(np.median(mag_xs)) if mag_xs.size else int(w * 0.28)
    mag_bot = int(rows_bot[mag_x]) if mag_xs.size else h - 2
    receiver_top = int(np.median(rows_top[int(w * 0.20) : int(w * 0.80)]))
    # Checkered pistol-grip band — below the receiver, above the mag well.
    y0 = int(receiver_top + (mag_bot - receiver_top) * 0.38)
    y1 = int(receiver_top + (mag_bot - receiver_top) * 0.52)
    y0 = max(0, min(h - 2, y0))
    y1 = max(y0 + 1, min(h, y1))
    band = opaque[y0:y1, : int(w * 0.42)]
    xs = np.where(band.any(axis=0))[0]
    grip_x = int(np.median(xs)) if xs.size else mag_x
    grip_y = int((y0 + y1) * 0.5)
    grip_x = max(2, min(w - 3, grip_x))
    grip_y = max(2, min(h - 3, grip_y))
    return {
        "size": [w, h],
        "grip": [grip_x, grip_y],
        "barrel_tip": [muzzle_x, muzzle_y],
        "mag_x": mag_x,
        "mag_bot": mag_bot,
        "receiver_top": receiver_top,
    }


def debug_overlay(im: Image.Image, spec: dict) -> Image.Image:
    vis = Image.new("RGBA", im.size, (12, 18, 14, 255))
    vis.paste(im, (0, 0), im)
    d = ImageDraw.Draw(vis)
    gx, gy = spec["grip"]
    mx, my = spec["barrel_tip"]
    d.ellipse([gx - 6, gy - 6, gx + 6, gy + 6], outline=(255, 210, 70, 255), width=2)
    d.line([(gx - 14, gy), (gx + 14, gy)], fill=(255, 210, 70, 255), width=1)
    d.line([(gx, gy - 14), (gx, gy + 14)], fill=(255, 210, 70, 255), width=1)
    d.ellipse([mx - 5, my - 5, mx + 5, my + 5], outline=(255, 90, 40, 255), width=2)
    d.line([(mx - 12, my), (mx, my)], fill=(255, 90, 40, 255), width=2)
    return vis


def main() -> int:
    if not SRC.exists():
        print("missing", SRC, file=sys.stderr)
        return 1
    raw = Image.open(SRC)
    keyed = chroma_key_despill(raw)
    cropped = crop_alpha(keyed, pad=6, thresh=12)
    fringe = green_fringe_count(cropped)
    if fringe:
        # Last-ditch drop leftover chroma.
        a = np.array(cropped)
        r, g, b, al = a[:, :, 0], a[:, :, 1], a[:, :, 2], a[:, :, 3]
        bad = (al > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
        a[bad] = 0
        cropped = Image.fromarray(a, "RGBA")
        fringe = green_fringe_count(cropped)
    if fringe:
        raise SystemExit(f"green fringe remains: {fringe} px")
    spec = locate_grip_and_muzzle(cropped)
    spec["on_screen_length"] = 50.0
    spec["source"] = str(SRC.relative_to(ROOT))
    spec["fringe"] = fringe
    DEST.parent.mkdir(parents=True, exist_ok=True)
    cropped.save(DEST)
    DEBUG.parent.mkdir(parents=True, exist_ok=True)
    debug_overlay(cropped, spec).save(DEBUG)
    print("wrote", DEST, cropped.size, "fringe", fringe)
    print("spec", json.dumps(spec))
    print("debug", DEBUG)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
