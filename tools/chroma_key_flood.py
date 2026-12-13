#!/usr/bin/env python3
"""Flood-fill chroma key + interior-hole fill for survivor (Convict) art.

Root cause of the "Swiss cheese" face/neck holes
-----------------------------------------------
The original packer (`slice.py` / `slice_all.py` in the bot store) keyed
magenta with a *global* RGB-distance ramp against the border median:

    d = ||rgb - magenta_bg||
    alpha = clip((d - 45) / (110 - 45), 0, 1)     # bg was ~[197, 28, 98]

Tan skin, flushed cheeks, inner mouth, and olive/brown plaid sit close
enough to that raspberry key that interior pixels dropped to alpha 80–249.
Those semi-transparent islands showed the Airline Dr. porch siding through
The Convict's face, jaw, cheek, and neck.

The fix is the same one already used for riot-police visors: flood-fill the
screen colour *from the image border* so interior look-alikes stay opaque,
then snap remaining enclosed weak-alpha pixels inside the silhouette.
"""
from __future__ import annotations

from collections import deque

import numpy as np

OPAQUE_CUT = 250
BODY_CUT = 80


def flood_from_border(mask: np.ndarray) -> np.ndarray:
    """4-connected flood of True pixels starting at the image border."""
    h, w = mask.shape
    out = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if mask[0, x]:
            q.append((0, x))
            out[0, x] = True
        if mask[h - 1, x] and not out[h - 1, x]:
            q.append((h - 1, x))
            out[h - 1, x] = True
    for y in range(h):
        if mask[y, 0] and not out[y, 0]:
            q.append((y, 0))
            out[y, 0] = True
        if mask[y, w - 1] and not out[y, w - 1]:
            q.append((y, w - 1))
            out[y, w - 1] = True
    while q:
        y, x = q.popleft()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not out[ny, nx]:
                out[ny, nx] = True
                q.append((ny, nx))
    return out


def binary_dilate(mask: np.ndarray, n: int = 1) -> np.ndarray:
    out = mask.astype(bool)
    for _ in range(n):
        p = np.pad(out, 1, constant_values=False)
        out = (
            p[:-2, :-2]
            | p[:-2, 1:-1]
            | p[:-2, 2:]
            | p[1:-1, :-2]
            | p[1:-1, 1:-1]
            | p[1:-1, 2:]
            | p[2:, :-2]
            | p[2:, 1:-1]
            | p[2:, 2:]
        )
    return out


def binary_erode(mask: np.ndarray, n: int = 1) -> np.ndarray:
    out = mask.astype(bool)
    for _ in range(n):
        p = np.pad(out, 1, constant_values=False)
        out = (
            p[:-2, :-2]
            & p[:-2, 1:-1]
            & p[:-2, 2:]
            & p[1:-1, :-2]
            & p[1:-1, 1:-1]
            & p[1:-1, 2:]
            & p[2:, :-2]
            & p[2:, 1:-1]
            & p[2:, 2:]
        )
    return out


def binary_closing(mask: np.ndarray, n: int = 2) -> np.ndarray:
    return binary_erode(binary_dilate(mask, n), n)


def fill_binary_holes(mask: np.ndarray) -> np.ndarray:
    """Fill enclosed False regions; background connected to the border stays False."""
    exterior = flood_from_border(~mask.astype(bool))
    return ~exterior


def magenta_screen_mask(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Pixels that look like the raspberry / magenta back-drop — not tan skin.

    Skin is high-R *and* mid-G; the screen is high-R with G typically < 80.
    Olive plaid is mid-R/mid-G. Dark ink is low luma. None of those should
    match. The returned mask is still *not* applied globally: callers flood
    it from the border so an interior magenta-ish pixel stays.
    """
    pix = rgb.astype(np.float32)
    r, g, b = pix[:, :, 0], pix[:, :, 1], pix[:, :, 2]
    border = np.concatenate(
        [
            pix[:4].reshape(-1, 3),
            pix[-4:].reshape(-1, 3),
            pix[:, :4].reshape(-1, 3),
            pix[:, -4:].reshape(-1, 3),
        ]
    )
    bg = np.median(border, axis=0)
    dist = np.sqrt(((pix - bg) ** 2).sum(-1))
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    close = dist < 58.0
    classic = (r > 140.0) & (g < 72.0) & (b > 36.0) & (r > g + 78.0) & (b > g + 8.0)
    fringe = (dist < 92.0) & (g < 96.0) & (r > g + 48.0) & (r > 100.0)
    screen = (close | classic | fringe) & (luma > 34.0) & (g < 112.0)
    # Never treat dark ink / hair / gunmetal as screen.
    screen &= ~((luma < 48.0) & (g < 60.0) & (dist > 40.0))
    return screen, dist, bg


def chroma_key_magenta_flood(rgb: np.ndarray) -> np.ndarray:
    """Key a magenta/raspberry plate with border flood-fill + soft fringe.

    Interior pixels are never keyed, even if they sit near the screen colour.
    """
    pix = rgb.astype(np.float32)
    r, g, b = pix[:, :, 0], pix[:, :, 1], pix[:, :, 2]
    screen, dist, bg = magenta_screen_mask(rgb)
    bg_mask = flood_from_border(screen)
    # Soften only the flooded background's ring — never the interior.
    soft = np.clip((dist - 36.0) / 70.0, 0.0, 1.0)
    alpha = np.ones(r.shape, dtype=np.float32)
    alpha[bg_mask] = 0.0
    ring = binary_dilate(bg_mask, 2) & ~bg_mask
    alpha = np.where(ring, np.minimum(alpha, soft), alpha)
    # Un-mix leftover screen on the fringe.
    al = np.maximum(alpha, 1e-3)[..., None]
    unmixed = (pix - (1.0 - al) * bg) / al
    unmixed = np.clip(unmixed, 0.0, 255.0)
    use = (alpha > 0.02) & (alpha < 0.98)
    rgb_out = np.where(use[..., None], unmixed, pix)
    # Magenta despill on the fringe: pull R/B toward G.
    edge = (alpha > 0.04) & (alpha < 0.97)
    rr, gg, bb = rgb_out[:, :, 0], rgb_out[:, :, 1], rgb_out[:, :, 2]
    rr = np.where(edge, np.minimum(rr, np.maximum(gg, rr * 0.55) + 36.0), rr)
    bb = np.where(edge, np.minimum(bb, np.maximum(gg, bb * 0.55) + 28.0), bb)
    a8 = np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8)
    a8 = np.where(bg_mask, 0, a8)
    out = np.stack(
        [
            np.clip(np.rint(rr), 0, 255).astype(np.uint8),
            np.clip(np.rint(gg), 0, 255).astype(np.uint8),
            np.clip(np.rint(bb), 0, 255).astype(np.uint8),
            a8,
        ],
        axis=2,
    )
    out[a8 == 0] = 0
    return fill_interior_rgba(out)


def fill_interior_rgba(
    rgba: np.ndarray,
    body_cut: int = BODY_CUT,
    opaque_cut: int = OPAQUE_CUT,
    close_iter: int = 2,
    erode_iter: int = 1,
) -> np.ndarray:
    """Snap enclosed weak-alpha pixels inside the silhouette to fully opaque.

    Outer anti-aliased fringe (the 1 px ring of the closed silhouette) is
    left alone so the outline stays painted. Large openings that connect to
    the cell border — the gunless forward-arm socket — stay open.
    """
    if rgba.size == 0:
        return rgba
    out = rgba.copy()
    a = out[:, :, 3]
    body = a >= body_cut
    closed = binary_closing(body, close_iter) if close_iter else body
    filled = fill_binary_holes(closed)
    core = binary_erode(filled, erode_iter) if erode_iter else filled
    interior_weak = core & (a < opaque_cut)
    if interior_weak.any():
        snap = interior_weak & (a >= 16)
        out[:, :, 3] = np.where(snap, np.uint8(255), out[:, :, 3])
        empty = interior_weak & (a < 16)
        if empty.any():
            _inpaint_empty(out, empty, rgba, body_cut, opaque_cut)
    # Snapping the core can newly enclose leftover fringe specks. Keep
    # iterating until alpha < opaque_cut is only reachable from the border.
    for _ in range(6):
        enc = enclosed_transparent_mask(out, opaque_cut)
        if not enc.any():
            break
        semi = enc & (out[:, :, 3] >= 16)
        out[:, :, 3] = np.where(semi, np.uint8(255), out[:, :, 3])
        hollow = enc & (out[:, :, 3] < 16)
        if hollow.any():
            _inpaint_empty(out, hollow, out, body_cut, opaque_cut)
            out[:, :, 3] = np.where(hollow, np.uint8(255), out[:, :, 3])
    return out


def _inpaint_empty(
    out: np.ndarray,
    empty: np.ndarray,
    src: np.ndarray,
    body_cut: int,
    opaque_cut: int,
) -> None:
    h, w = empty.shape
    ys, xs = np.where(empty)
    for y, x in zip(ys.tolist(), xs.tolist()):
        acc = np.zeros(3, dtype=np.float64)
        n = 0
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and src[ny, nx, 3] >= opaque_cut:
                    acc += src[ny, nx, :3]
                    n += 1
        if n == 0:
            for dy in range(-3, 4):
                for dx in range(-3, 4):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and src[ny, nx, 3] >= body_cut:
                        acc += src[ny, nx, :3]
                        n += 1
        if n:
            out[y, x, :3] = np.clip(acc / n, 0, 255).astype(np.uint8)
        out[y, x, 3] = 255


def enclosed_transparent_mask(rgba: np.ndarray, opaque_cut: int = OPAQUE_CUT) -> np.ndarray:
    """True where alpha < opaque_cut and the pixel is not reachable from the border."""
    trans = rgba[:, :, 3] < opaque_cut
    exterior = flood_from_border(trans)
    return trans & ~exterior


def count_enclosed_holes(rgba: np.ndarray, opaque_cut: int = OPAQUE_CUT) -> int:
    return int(enclosed_transparent_mask(rgba, opaque_cut).sum())


def fill_sheet_cells(
    sheet: np.ndarray,
    cell_w: int = 160,
    cell_h: int = 160,
    row_frames: dict[int, int] | None = None,
) -> tuple[np.ndarray, int]:
    """Fill interior holes in every occupied cell of a sprite sheet."""
    out = sheet.copy()
    rows = sheet.shape[0] // cell_h
    cols = sheet.shape[1] // cell_w
    filled_px = 0
    for row in range(rows):
        n = row_frames[row] if row_frames and row in row_frames else cols
        n = min(n, cols)
        for col in range(n):
            y0, x0 = row * cell_h, col * cell_w
            cell = out[y0 : y0 + cell_h, x0 : x0 + cell_w]
            if cell[:, :, 3].max() < 8:
                continue
            before = count_enclosed_holes(cell)
            fixed = fill_interior_rgba(cell)
            after = count_enclosed_holes(fixed)
            filled_px += max(0, before - after) + int(
                ((cell[:, :, 3] < OPAQUE_CUT) & (fixed[:, :, 3] >= OPAQUE_CUT)).sum()
            )
            out[y0 : y0 + cell_h, x0 : x0 + cell_w] = fixed
            if after:
                # Second pass in case inpaint left a 1 px gap.
                out[y0 : y0 + cell_h, x0 : x0 + cell_w] = fill_interior_rgba(fixed)
    return out, filled_px


CONVICT_ROW_FRAMES = {
    0: 4,
    1: 6,
    2: 6,
    3: 4,
    4: 4,
    5: 3,
    6: 5,
    7: 4,
    8: 4,
    9: 4,
    10: 4,
    11: 5,
}
