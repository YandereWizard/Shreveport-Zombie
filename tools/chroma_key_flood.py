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
    out = fill_interior_rgba(out)
    return drop_orphan_specks(out, max_size=12)


# Strict paper-white for illustrated plates. Cream shirts, white socks, and
# white sneakers sit well below this (sneakers ~248,235,229) so a *border*
# flood never punches interior clothing.
WHITE_MIN = 242
WHITE_CHROMA = 18


def white_screen_mask(rgb: np.ndarray, white_min: int = WHITE_MIN, chroma: int = WHITE_CHROMA) -> np.ndarray:
    """True paper-white pixels. Never matches cream shirts or off-white kicks."""
    pix = rgb.astype(np.int16)
    mn = pix.min(axis=2)
    mx = pix.max(axis=2)
    return (mn >= white_min) & ((mx - mn) <= chroma)


def chroma_key_white_flood(
    rgb: np.ndarray,
    white_min: int = WHITE_MIN,
    chroma: int = WHITE_CHROMA,
    aa_px: int = 0,
) -> np.ndarray:
    """Key a pure-white plate with border flood-fill (no global white RGB key).

    Interior white clothing is *not* connected to the crop border, so it
    stays fully opaque. The 1–2px paper-white AA ring around the ink
    outline is stripped afterward so it cannot glow on dark backdrops.
    """
    pix = rgb.astype(np.float32)
    screen = white_screen_mask(rgb, white_min, chroma)
    bg_mask = flood_from_border(screen)
    alpha = np.ones(screen.shape, dtype=np.float32)
    alpha[bg_mask] = 0.0
    a8 = np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8)
    a8 = np.where(bg_mask, 0, a8)
    out = np.concatenate(
        [np.clip(np.rint(pix), 0, 255).astype(np.uint8), a8[..., None]],
        axis=2,
    )
    out[a8 == 0] = 0
    out = fill_interior_rgba(out)
    out = strip_outer_white_halo(out, dilate_px=2)
    return drop_orphan_specks(out, max_size=16)


def strip_outer_white_halo(rgba: np.ndarray, dilate_px: int = 6) -> np.ndarray:
    """Eat the 1–2px paper-white AA fringe on the exterior silhouette.

    JPEG / illustrator anti-alias mixes the black ink outline with the white
    plate. Those light-grey pixels are not strict paper-white, so a border
    flood stops on them and they glow against dark game backdrops.

    This dilates the *already-transparent exterior* into light-grey /
    near-white / bright-fringe pixels only (never into dark ink, never into
    interior cream clothing sitting behind the outline). Remaining
    semi-transparent outer pixels are un-premultiplied against white so any
    leftover ink+paper mix goes dark instead of bright.
    """
    if rgba.size == 0:
        return rgba
    out = rgba.copy()
    a = out[:, :, 3]
    pix = out[:, :, :3].astype(np.float32)
    luma = 0.2126 * pix[:, :, 0] + 0.7152 * pix[:, :, 1] + 0.0722 * pix[:, :, 2]
    chroma = pix.max(axis=2) - pix.min(axis=2)
    exterior = flood_from_border(a < 8)
    # Paper-mix: high luma, *neutral* chroma. Dark ink / hair / outline skip
    # this. Cream tee, sleeve, socks, and sneakers are warmer (chroma ~20–45)
    # so a 1px clothing edge on the silhouette is not eaten.
    light = (a > 0) & (luma >= 150.0) & (chroma <= 18.0)
    # Semi-transparent pixels that still carry a bright (white-composited) RGB.
    bright_fringe = (a > 0) & (a < 252) & (luma >= 140.0) & (chroma <= 22.0)
    eat = np.zeros(a.shape, dtype=bool)
    ext = exterior.copy()
    steps = max(1, int(dilate_px))
    for i in range(steps):
        ring = binary_dilate(ext, 1) & ~ext
        # Keep eating only neutral paper-mix. Cream clothing (higher chroma)
        # stops the dilation so sneakers / tee / sleeve stay opaque.
        take = ring & (light | (bright_fringe if i == 0 else False))
        if not take.any():
            break
        eat |= take
        ext |= take
    out[eat] = 0

    a_f = out[:, :, 3].astype(np.float32) / 255.0
    pix = out[:, :, :3].astype(np.float32)
    exterior2 = flood_from_border(out[:, :, 3] < 8)
    outer = binary_dilate(exterior2, 2) & (out[:, :, 3] > 0)
    fringe = outer & (a_f > 0.0) & (a_f < 0.97)
    if fringe.any():
        al = np.maximum(a_f, 1e-3)[..., None]
        unmixed = np.clip((pix - (1.0 - al) * 255.0) / al, 0.0, 255.0)
        pix = np.where(fringe[..., None], unmixed, pix)
        luma2 = 0.2126 * pix[:, :, 0] + 0.7152 * pix[:, :, 1] + 0.0722 * pix[:, :, 2]
        still_glow = fringe & (luma2 >= 190.0) & (a_f < 0.70)
        out[:, :, :3] = np.clip(np.rint(pix), 0, 255).astype(np.uint8)
        out[still_glow] = 0
    out[out[:, :, 3] == 0] = 0
    return out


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
        # Snap alpha AND restore RGB from opaque neighbours. The original
        # global key unmixed magenta into these pixels; keeping that RGB
        # (Pass 1) left muddy olive / magenta-tainted skin.
        _inpaint_empty(out, interior_weak, rgba, body_cut, opaque_cut)
    # Snapping the core can newly enclose leftover fringe specks. Keep
    # iterating until alpha < opaque_cut is only reachable from the border.
    for _ in range(6):
        enc = enclosed_transparent_mask(out, opaque_cut)
        if not enc.any():
            break
        _inpaint_empty(out, enc, out, body_cut, opaque_cut)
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


def label_cc8(mask: np.ndarray) -> tuple[np.ndarray, int]:
    """8-connected component labels for a boolean mask."""
    h, w = mask.shape
    lab = np.zeros((h, w), dtype=np.int32)
    n = 0
    ys, xs = np.nonzero(mask)
    for y, x in zip(ys.tolist(), xs.tolist()):
        if lab[y, x]:
            continue
        n += 1
        stack = [(y, x)]
        lab[y, x] = n
        while stack:
            cy, cx = stack.pop()
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    if dy == 0 and dx == 0:
                        continue
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and lab[ny, nx] == 0:
                        lab[ny, nx] = n
                        stack.append((ny, nx))
    return lab, n


def drop_orphan_specks(rgba: np.ndarray, max_size: int = 8, min_main: int = 40) -> np.ndarray:
    """Erase 1–N px dust islands that are not the body silhouette."""
    out = rgba.copy()
    a = out[:, :, 3] > 16
    if not a.any():
        return out
    lab, n = label_cc8(a)
    if n <= 1:
        return out
    sizes = np.bincount(lab.ravel())
    sizes[0] = 0
    main = int(sizes.max())
    if main < min_main:
        return out
    for i in range(1, n + 1):
        if 0 < int(sizes[i]) <= max_size and int(sizes[i]) < main * 0.02:
            out[lab == i] = (0, 0, 0, 0)
    return out


def magenta_fringe_mask(rgba: np.ndarray) -> np.ndarray:
    """Opaque pixels that still look like raspberry chroma spill."""
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    return (
        (a >= 40)
        & (r > 140)
        & (g < 110)
        & (b > 48)
        & (r > g + 40)
        & (b > g - 12)
        & (r - g > (g - b) + 20)
    )


def contaminated_skin_mask(rgba: np.ndarray) -> np.ndarray:
    """Face/neck pixels whose RGB is olive-muddy or magenta-tainted, not hair."""
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    luma = (0.2126 * r + 0.7152 * g + 0.0722 * b).astype(np.float32)
    # Hair / outline ink: very dark, low chroma — leave alone.
    hair = (a >= 80) & (luma < 48) & ((r - b) < 28)
    warm = (a >= 80) & (r > 118) & (g > 72) & (b > 38) & (r > g + 12) & (g > b + 4) & ((r - g) < 80)
    magenta = magenta_fringe_mask(rgba)
    olive = (
        (a >= 80)
        & ~hair
        & (luma >= 48)
        & (luma < 150)
        & (g >= r - 10)
        & (g > b + 6)
        & (r < 150)
    )
    dark_mottle = (
        (a >= 80)
        & ~hair
        & (luma >= 48)
        & (luma < 100)
        & (r < 125)
        & (g > r - 16)
        & (g > b)
        & ((r - b) < 36)
    )
    return (magenta | olive | dark_mottle) & ~warm


def inpaint_rgb_mask(
    out: np.ndarray,
    mask: np.ndarray,
    donor: np.ndarray | None = None,
    donor_cut: int = 200,
) -> np.ndarray:
    """Replace RGB (keep alpha) of mask pixels from nearby donor-opaque pixels."""
    src = donor if donor is not None else out
    h, w = mask.shape
    ys, xs = np.where(mask)
    for y, x in zip(ys.tolist(), xs.tolist()):
        acc = np.zeros(3, dtype=np.float64)
        n = 0
        for rad in (2, 4, 6):
            for dy in range(-rad, rad + 1):
                for dx in range(-rad, rad + 1):
                    ny, nx = y + dy, x + dx
                    if not (0 <= ny < h and 0 <= nx < w):
                        continue
                    if mask[ny, nx]:
                        continue
                    if src[ny, nx, 3] < donor_cut:
                        continue
                    acc += src[ny, nx, :3]
                    n += 1
            if n:
                break
        if n:
            out[y, x, :3] = np.clip(acc / n, 0, 255).astype(np.uint8)
    return out


def reattach_or_drop_islands(
    rgba: np.ndarray,
    min_keep: int = 80,
    max_gap: int = 18,
) -> np.ndarray:
    """Translate a detached mid-size island toward the body, else drop it.

    Death-row packing left a 100-px head hovering above-left of the corpse.
    If the island is a plausible body piece, slide it until it 8-connects;
    tiny dust is dropped by drop_orphan_specks instead.
    """
    out = rgba.copy()
    a = out[:, :, 3] > 40
    if not a.any():
        return out
    lab, n = label_cc8(a)
    if n <= 1:
        return out
    sizes = np.bincount(lab.ravel())
    sizes[0] = 0
    main_id = int(np.argmax(sizes))
    main_size = int(sizes[main_id])
    my, mx = np.where(lab == main_id)
    main_cy, main_cx = float(my.mean()), float(mx.mean())
    for i in range(1, n + 1):
        if i == main_id:
            continue
        sz = int(sizes[i])
        if sz <= 8 or sz >= main_size:
            continue
        ys, xs = np.where(lab == i)
        cy, cx = float(ys.mean()), float(xs.mean())
        # Too small / too far: drop (dust, leftover gun nub).
        dist = abs(cy - main_cy) + abs(cx - main_cx)
        if sz < min_keep or dist > 70:
            out[lab == i] = (0, 0, 0, 0)
            continue
        # Slide toward the main body up to max_gap+size steps.
        blob = out[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1].copy()
        out[lab == i] = (0, 0, 0, 0)
        ty = int(round(main_cy - cy))
        tx = int(round(main_cx - cx))
        steps = max(abs(ty), abs(tx), 1)
        placed = False
        h, w = out.shape[:2]
        bh, bw = blob.shape[:2]
        y0, x0 = int(ys.min()), int(xs.min())
        for s in range(1, min(steps, 48) + 1):
            dy = int(round(ty * s / steps))
            dx = int(round(tx * s / steps))
            ny0, nx0 = y0 + dy, x0 + dx
            if ny0 < 0 or nx0 < 0 or ny0 + bh > h or nx0 + bw > w:
                continue
            dest = out[ny0 : ny0 + bh, nx0 : nx0 + bw]
            # Collision / adjacency with remaining body?
            body = dest[:, :, 3] > 40
            island = blob[:, :, 3] > 40
            if not island.any():
                continue
            dil = binary_dilate(island, 1)
            if (dil & body).any() or (island & body).any():
                # Composite island, body wins on overlap.
                mix = island & ~body
                dest_rgba = dest.copy()
                dest_rgba[mix] = blob[mix]
                out[ny0 : ny0 + bh, nx0 : nx0 + bw] = dest_rgba
                placed = True
                break
        if not placed:
            # Put it back if we failed; caller may replace the whole frame.
            out[ys, xs] = rgba[ys, xs]
    return out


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
            fixed = drop_orphan_specks(fixed, max_size=8)
            out[y0 : y0 + cell_h, x0 : x0 + cell_w] = fixed
            if after:
                # Second pass in case inpaint left a 1 px gap.
                out[y0 : y0 + cell_h, x0 : x0 + cell_w] = drop_orphan_specks(
                    fill_interior_rgba(fixed), max_size=8
                )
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
