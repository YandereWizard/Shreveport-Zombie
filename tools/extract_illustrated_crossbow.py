#!/usr/bin/env python3
"""Slice the middle-row survivalist Crossbow from the hand-illustrated #00FF00 plate.

Crops ONLY the middle weapon (rifle-stocked hunting crossbow), chroma-keys
#00FF00, despills G = min(G, max(R, B)) along edges so zero neon-green fringe
survives, and derives four winding/reload frames from the real illustration
(string travel + bolt nock) without falling back to blocky pixel rectangles.
"""
from __future__ import annotations

import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "refs" / "crossbow_weapon_chroma.jpg"
OUT_DIR = ROOT / "assets" / "sprites" / "weapons"
SPEC_PATH = OUT_DIR / "crossbow_spec.json"
ON_SCREEN_LENGTH = 56.0


def chroma_key_despill(rgb: np.ndarray) -> np.ndarray:
    """Key JPEG #00FF00. Edge despill is G = min(G, max(R, B)). 0 green fringe."""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    excess = g - max_rb
    t0, t1 = 6.0, 38.0
    alpha = np.clip(1.0 - (excess - t0) / (t1 - t0), 0.0, 1.0)
    pure = (g > 185.0) & (r < 110.0) & (b < 110.0)
    alpha = np.where(pure, 0.0, alpha)
    ink = ((0.2126 * r + 0.7152 * g + 0.0722 * b) < 48.0) & (excess < 55.0) & (~pure)
    alpha = np.where(ink, np.maximum(alpha, 0.96), alpha)
    wood = (r > g + 8.0) & (g > b) & (r > 50.0) & (~pure)
    alpha = np.where(wood, np.maximum(alpha, 0.92), alpha)

    fringe = (alpha > 0.02) & (alpha < 0.985)
    g = np.where(fringe, np.minimum(g, max_rb), g)
    g = np.minimum(g, np.maximum(r, b))

    neon = (g > 160.0) & (g > np.maximum(r, b) + 18.0) & (r < 90.0) & (b < 90.0)
    alpha = np.where(neon, 0.0, alpha)
    g = np.minimum(g, np.maximum(r, b))

    rgba = np.dstack(
        [
            np.clip(r, 0, 255),
            np.clip(g, 0, 255),
            np.clip(b, 0, 255),
            np.clip(alpha * 255.0, 0, 255),
        ]
    ).astype(np.uint8)
    rgba[rgba[:, :, 3] < 8] = 0
    return rgba


def green_fringe_count(rgba: np.ndarray) -> int:
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    chroma = (a > 12) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    return int(chroma.sum())


def largest_component(mask: np.ndarray) -> np.ndarray:
    h, w = mask.shape
    vis = np.zeros((h, w), dtype=np.uint8)
    best: list[tuple[int, int]] = []
    ys, xs = np.nonzero(mask)
    neigh = ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1))
    for y, x in zip(ys.tolist(), xs.tolist()):
        if vis[y, x]:
            continue
        q = deque([(y, x)])
        vis[y, x] = 1
        cells = [(y, x)]
        while q:
            cy, cx = q.popleft()
            for dy, dx in neigh:
                ny, nx = cy + dy, cx + dx
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not vis[ny, nx]:
                    vis[ny, nx] = 1
                    q.append((ny, nx))
                    cells.append((ny, nx))
        if len(cells) > len(best):
            best = cells
    out = np.zeros_like(mask)
    for y, x in best:
        out[y, x] = True
    return out


def crop_alpha(rgba: np.ndarray, pad: int = 8) -> tuple[np.ndarray, tuple[int, int, int, int]]:
    a = rgba[:, :, 3] > 16
    ys, xs = np.nonzero(a)
    if xs.size == 0:
        return rgba, (0, 0, rgba.shape[1], rgba.shape[0])
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(rgba.shape[1], int(xs.max()) + 1 + pad)
    y1 = min(rgba.shape[0], int(ys.max()) + 1 + pad)
    return rgba[y0:y1, x0:x1].copy(), (x0, y0, x1, y1)


def inpaint(rgba: np.ndarray, hole: np.ndarray, passes: int = 10) -> np.ndarray:
    out = rgba.copy()
    hole = hole.copy()
    valid = (out[:, :, 3] > 16) & (~hole)
    for _ in range(passes):
        acc = np.zeros(out.shape, dtype=np.float32)
        wsum = np.zeros(out.shape[:2], dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            src = np.roll(np.roll(out, dy, 0), dx, 1).astype(np.float32)
            ok = np.roll(np.roll(valid, dy, 0), dx, 1)
            acc += src * ok[:, :, None]
            wsum += ok.astype(np.float32)
        fill = hole & (wsum > 0)
        if not fill.any():
            break
        avg = acc / np.maximum(wsum, 1.0)[:, :, None]
        out[fill] = np.clip(avg[fill], 0, 255).astype(np.uint8)
        valid = valid | fill
        hole = hole & (~fill)
    out[out[:, :, 3] < 8] = 0
    return out


def thick_line_mask(shape: tuple[int, int], p0: tuple[float, float], p1: tuple[float, float], width: float) -> np.ndarray:
    h, w = shape
    yy, xx = np.mgrid[0:h, 0:w]
    x0, y0 = p0
    x1, y1 = p1
    dx, dy = x1 - x0, y1 - y0
    L2 = dx * dx + dy * dy + 1e-6
    t = np.clip(((xx - x0) * dx + (yy - y0) * dy) / L2, 0.0, 1.0)
    px = x0 + t * dx
    py = y0 + t * dy
    dist = np.hypot(xx - px, yy - py)
    return dist <= width


def sample_line_color(rgba: np.ndarray, p0: tuple[float, float], p1: tuple[float, float]) -> tuple[int, int, int]:
    h, w = rgba.shape[:2]
    n = 40
    cols = []
    for i in range(n):
        t = i / (n - 1)
        x = int(round(p0[0] + (p1[0] - p0[0]) * t))
        y = int(round(p0[1] + (p1[1] - p0[1]) * t))
        if 0 <= x < w and 0 <= y < h and rgba[y, x, 3] > 40:
            cols.append(rgba[y, x, :3].astype(np.int32))
    if not cols:
        return (28, 24, 22)
    med = np.median(np.stack(cols), axis=0)
    return tuple(int(v) for v in med)


def draw_illustrated_string(
    img: Image.Image,
    p0: tuple[float, float],
    p1: tuple[float, float],
    color: tuple[int, int, int],
    width: int = 3,
) -> None:
    """Smooth ink string sampled from the plate — not a 1-bit rectangle."""
    overlay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    mx = (p0[0] + p1[0]) * 0.5
    my = (p0[1] + p1[1]) * 0.5
    # Slight catenary so slack frames look wound, not a ruler.
    bow = abs(p1[1] - p0[1]) * 0.04
    pts = []
    for i in range(18):
        t = i / 17.0
        x = p0[0] + (p1[0] - p0[0]) * t
        y = p0[1] + (p1[1] - p0[1]) * t
        y += bow * math_sin_pi(t)
        pts.append((x, y))
    ink = (max(0, color[0] - 18), max(0, color[1] - 16), max(0, color[2] - 14), 255)
    core = (min(255, color[0] + 22), min(255, color[1] + 18), min(255, color[2] + 14), 255)
    d.line(pts, fill=ink, width=width + 2, joint="curve")
    d.line(pts, fill=(*color, 255), width=width, joint="curve")
    d.line(pts, fill=core, width=max(1, width - 1), joint="curve")
    overlay = overlay.filter(ImageFilter.GaussianBlur(radius=0.45))
    img.alpha_composite(overlay)


def math_sin_pi(t: float) -> float:
    return float(np.sin(np.pi * t))


def find_landmarks(rgba: np.ndarray) -> dict:
    a = rgba[:, :, 3] > 24
    h, w = a.shape
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    wood = a & (r > g + 8) & (g > b) & (r > 55)
    steel = a & (np.abs(r - g) < 22) & (np.abs(g - b) < 22) & (r > 40) & (r < 170)
    ys, xs = np.nonzero(a)
    # Pistol grip: lowest wood mass under the trigger, not the buttstock.
    low_y = int(ys.max() - 6)
    grip_xs = np.nonzero(wood[max(0, low_y - 22) : low_y + 1].any(axis=0))[0]
    if grip_xs.size == 0:
        grip_x = int(w * 0.34)
    else:
        mid = grip_xs[(grip_xs > w * 0.24) & (grip_xs < w * 0.46)]
        use = mid if mid.size else grip_xs
        grip_x = int(np.median(use))
    grip_y = int(min(h - 8, low_y - 28))
    # Prod tips live on the C-shaped bow, not the stirrup or bolt point.
    bow = a.copy()
    bow[:, : int(w * 0.66)] = False
    bow[:, int(w * 0.92) :] = False
    bys, bxs = np.nonzero(bow)
    if bys.size:
        y_lo, y_hi = int(bys.min()), int(bys.max())
        um = bow.copy()
        um[y_lo + 12 :, :] = False
        uys, uxs = np.nonzero(um)
        if uxs.size:
            upper = (float(np.median(uxs)), float(np.median(uys)))
        else:
            ui = int(np.argmin(bys))
            upper = (float(bxs[ui]), float(bys[ui] + 1))
        lm_ = bow.copy()
        lm_[: y_hi - 22, :] = False
        lm_[:, : int(w * 0.70)] = False
        lys, lxs = np.nonzero(lm_)
        if lxs.size:
            li = int(np.argmax(lxs))
            lower = (float(lxs[li]), float(lys[li]))
        else:
            li = int(np.argmax(bys))
            lower = (float(bxs[li]), float(bys[li] - 1))
        prod_x = int(np.median(bxs))
    else:
        prod_x = int(w * 0.80)
        upper = (float(prod_x), h * 0.08)
        lower = (float(prod_x), h * 0.92)
    # Rail / bolt height: densest opaque row on the right half.
    band = a[:, int(w * 0.48) :]
    row_counts = band.sum(axis=1)
    rail_y = int(np.argmax(row_counts[int(h * 0.20) : int(h * 0.52)]) + h * 0.20)
    tip_x = int(xs.max() - 2)
    tip_y = rail_y
    # String nock: front of the walnut forestock (rightmost wood in the mid band).
    fs = wood.copy()
    fs[:, : int(w * 0.46)] = False
    fs[:, int(w * 0.74) :] = False
    fs[: int(h * 0.28), :] = False
    fs[int(h * 0.72) :, :] = False
    fys, fxs = np.nonzero(fs)
    if fxs.size:
        nock_x = float(np.clip(fxs.min() + 18, w * 0.52, w * 0.64))
        nock_y = float(rail_y + 6)
    else:
        nock_x = w * 0.60
        nock_y = float(rail_y + 6)
    nock = (nock_x, nock_y)
    return {
        "grip": (grip_x, grip_y),
        "barrel_tip": (tip_x, tip_y),
        "upper": upper,
        "lower": lower,
        "nock": nock,
        "rail_y": rail_y,
        "prod_x": prod_x,
        "wood": wood,
        "steel": steel,
    }


def bolt_mask(rgba: np.ndarray, lm: dict) -> np.ndarray:
    h, w = rgba.shape[:2]
    a = rgba[:, :, 3] > 24
    ry = int(lm["rail_y"])
    y0 = max(0, ry - 16)
    y1 = min(h, ry + 11)
    x0 = max(0, int(w * 0.42))
    x1 = min(w, int(lm["barrel_tip"][0]) + 2)
    band = np.zeros((h, w), dtype=bool)
    band[y0:y1, x0:x1] = True
    # Fletching sits on the receiver just left of the shaft.
    band[max(0, ry - 12) : min(h, ry + 10), max(0, int(w * 0.42)) : int(w * 0.52)] = True
    # Drop the fat forestock (wood below the rail) and the thick prod.
    wood = lm["wood"]
    below = np.zeros_like(band)
    below[ry + 6 :, :] = True
    m = band & a & ~(wood & below)
    # Prod limbs are tall; the bolt is a short horizontal band.
    col_h = m.sum(axis=0)
    m[:, col_h > 26] = False
    shaft = m.copy()
    if shaft.any():
        shaft = largest_component(shaft)
    fletch = np.zeros_like(m)
    fletch[max(0, ry - 14) : min(h, ry + 10), max(0, int(w * 0.42)) : int(w * 0.54)] = True
    fletch &= a
    return shaft | fletch


def string_mask(rgba: np.ndarray, lm: dict) -> np.ndarray:
    h, w = rgba.shape[:2]
    m = thick_line_mask((h, w), lm["upper"], lm["nock"], 5.5) | thick_line_mask(
        (h, w), lm["lower"], lm["nock"], 5.5
    )
    wood = lm["wood"]
    # Keep walnut mass except a few pixels of nock overlap.
    stock = wood.copy()
    nx, ny = int(lm["nock"][0]), int(lm["nock"][1])
    stock[max(0, ny - 14) : ny + 14, max(0, nx - 18) : nx + 8] = False
    return m & ~stock


def extract_middle_row(src: Image.Image) -> np.ndarray:
    rgb = np.array(src.convert("RGB"))
    h, w = rgb.shape[:2]
    # Exclusive middle band: below the SMG, above the shotgun.
    y0 = int(h * 0.33)
    y1 = int(h * 0.68)
    strip = rgb[y0:y1]
    rgba = chroma_key_despill(strip)
    mask = rgba[:, :, 3] > 20
    keep = largest_component(mask)
    rgba[~keep] = 0
    tight, _ = crop_alpha(rgba, pad=6)
    return tight


def lerp(a: tuple[float, float], b: tuple[float, float], t: float) -> tuple[float, float]:
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def _dilate(mask: np.ndarray) -> np.ndarray:
    return (
        mask
        | np.roll(mask, 1, 0)
        | np.roll(mask, -1, 0)
        | np.roll(mask, 1, 1)
        | np.roll(mask, -1, 1)
    )


def build_frames(cocked: np.ndarray, lm: dict) -> list[np.ndarray]:
    sm = _dilate(string_mask(cocked, lm))
    bm = _dilate(bolt_mask(cocked, lm))
    body = cocked.copy()
    wood = lm["wood"]
    # Punch strings and bolt so inpaint cannot reconstruct them from themselves.
    # Open-air ink (chroma-keyed gaps) stays transparent; crossings over walnut
    # or steel pick up neighbor wood/metal.
    body[sm | bm] = 0
    holes = (sm | bm) & (cocked[:, :, 3] > 16)
    body = inpaint(body, holes, passes=14)
    keep = (cocked[:, :, 3] > 16) & (~(sm | bm))
    body[keep] = cocked[keep]
    bolt = cocked.copy()
    bolt[~_dilate(bm)] = 0
    bolt_img = Image.fromarray(bolt, "RGBA")
    col_u = sample_line_color(cocked, lm["upper"], lm["nock"])
    col_l = sample_line_color(cocked, lm["lower"], lm["nock"])
    rest = (float(lm["prod_x"] - 18.0), float(lm["rail_y"]))
    rest_u = rest
    rest_l = rest
    frames = []
    steps = [
        (0.10, False, "slack"),
        (0.42, False, "wind"),
        (0.78, True, "drawn"),
        (1.00, True, "cocked"),
    ]
    for t, nock, _name in steps:
        if t >= 0.999:
            frames.append(cocked.copy())
            continue
        canvas = Image.fromarray(body.copy(), "RGBA")
        nock_pt = lerp(rest_u, lm["nock"], t)
        nock_pt = (nock_pt[0], float(lm["rail_y"]))
        draw_illustrated_string(canvas, lm["upper"], nock_pt, col_u, width=3)
        draw_illustrated_string(canvas, lm["lower"], nock_pt, col_l, width=3)
        if nock:
            # Slide the illustrated bolt onto the rail as the string comes back.
            shift = int((1.0 - t) * 28.0)
            placed = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
            placed.paste(bolt_img, (-shift, 0), bolt_img)
            canvas.alpha_composite(placed)
        frames.append(np.array(canvas))
    return frames


def extract_bolt_icon(cocked: np.ndarray, lm: dict) -> np.ndarray:
    m = bolt_mask(cocked, lm)
    if not m.any():
        return cocked
    rgba = cocked.copy()
    rgba[~m] = 0
    tight, _ = crop_alpha(rgba, pad=2)
    return tight


def write_png(path: Path, rgba: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(path)
    print("wrote", path, rgba.shape[1], "x", rgba.shape[0], "fringe", green_fringe_count(rgba))


def main() -> int:
    if not SRC.exists():
        raise SystemExit(f"missing plate {SRC}")
    src = Image.open(SRC)
    cocked = extract_middle_row(src)
    fringe = green_fringe_count(cocked)
    if fringe:
        # Last-ditch drop of any leftover screen green.
        r, g, b, a = cocked[:, :, 0], cocked[:, :, 1], cocked[:, :, 2], cocked[:, :, 3]
        drop = (a > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
        cocked[drop] = 0
        g2 = np.minimum(g, np.maximum(r, b))
        cocked[:, :, 1] = np.where(a > 0, g2, 0).astype(np.uint8)
        fringe = green_fringe_count(cocked)
    if fringe:
        raise SystemExit(f"green fringe remains: {fringe}")
    if cocked.shape[1] < 400 or cocked.shape[0] < 120:
        raise SystemExit(f"crossbow crop too small: {cocked.shape}")
    lm = find_landmarks(cocked)
    frames = build_frames(cocked, lm)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    write_png(OUT_DIR / "crossbow.png", cocked)
    for i, fr in enumerate(frames):
        if green_fringe_count(fr):
            r, g, b, a = fr[:, :, 0], fr[:, :, 1], fr[:, :, 2], fr[:, :, 3]
            fr[:, :, 1] = np.where(a > 0, np.minimum(g, np.maximum(r, b)), 0).astype(np.uint8)
        write_png(OUT_DIR / f"crossbow_reload_{i}.png", fr)
    bolt = extract_bolt_icon(cocked, lm)
    write_png(OUT_DIR / "crossbow_bolt.png", bolt)
    spec = {
        "size": [int(cocked.shape[1]), int(cocked.shape[0])],
        "grip": [int(lm["grip"][0]), int(lm["grip"][1])],
        "barrel_tip": [int(lm["barrel_tip"][0]), int(lm["barrel_tip"][1])],
        "on_screen_length": ON_SCREEN_LENGTH,
        "reload_frames": 4,
        "illustrated": True,
    }
    SPEC_PATH.write_text(json.dumps(spec, indent=2) + "\n")
    print("spec", spec, "fringe", green_fringe_count(cocked))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
