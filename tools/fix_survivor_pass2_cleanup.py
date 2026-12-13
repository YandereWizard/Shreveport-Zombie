#!/usr/bin/env python3
"""Pass 2 independent art cleanup for The Convict (and Dee / Roland).

Pass 1 snapped enclosed weak-alpha pixels to 255 but kept the original
global-key *unmixed* RGB. Tan skin that had been pulled toward the raspberry
screen became muddy olive / magenta-tinted, so the filled face looked bruised.

This pass:
  * re-keys the raw chroma plates with border flood-fill (interior RGB intact)
  * copies warm skin / plaid RGB onto the gunless silhouette
  * restores death-row heads that the gunless strip ate (detached f2 head)
  * drops 1–8 px floating dust
  * cleans jagged near-black socket crumbs on overlay rows
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from chroma_key_flood import (  # noqa: E402
    CONVICT_ROW_FRAMES,
    binary_dilate,
    binary_erode,
    contaminated_skin_mask,
    count_enclosed_holes,
    drop_orphan_specks,
    fill_interior_rgba,
    inpaint_rgb_mask,
    label_cc8,
    magenta_fringe_mask,
    reattach_or_drop_islands,
)
from pack_survivor_sheet import GROUND, pack, slice_frames  # noqa: E402
import build_rescued_survivor_sheets as rescued  # noqa: E402

SURVIVOR_DIR = ROOT / "assets" / "sprites" / "survivors"
SHEET_PATH = SURVIVOR_DIR / "survivor_base_sheet.png"
AUTH_PATH = ROOT / "tools" / "refs" / "survivor_chroma" / "authored_sheet.png"
PASS1_PATH = Path("/tmp/convict_pass1/survivor_base_sheet.png")
CW = CH = 160
HIP_Y = 78
IDLE_HEAD_Y = 56


def cell(arr: np.ndarray, row: int, col: int) -> np.ndarray:
    return arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW].copy()


def put(arr: np.ndarray, row: int, col: int, img: np.ndarray) -> None:
    arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW] = img


def is_skin(r: int, g: int, b: int, a: int) -> bool:
    if a < 50:
        return False
    return r > 118 and g > 72 and b > 38 and r > b + 18 and g > b + 4 and r > g


def is_plaid(r: int, g: int, b: int, a: int) -> bool:
    if a < 50:
        return False
    if r < 28 and g < 24:
        return False
    return 28 < r < 150 and 18 < g < 120 and r >= g - 6 and (r - b) > 4 and g >= b - 12


def is_jeans(r: int, g: int, b: int, a: int) -> bool:
    if a < 50:
        return False
    return b >= g - 4 and b >= r - 2 and 40 < b < 110 and (max(r, g, b) - min(r, g, b)) < 36


def is_dark_gun(r: int, g: int, b: int, a: int) -> bool:
    if a < 40:
        return False
    mx = max(r, g, b)
    mn = min(r, g, b)
    if mx < 52 and (mx - mn) < 30:
        return True
    if mx < 78 and r >= g and r >= b and r - b >= 6 and g < 46 and (mx - mn) < 40:
        return True
    return False


def is_flash(r: int, g: int, b: int, a: int) -> bool:
    if a < 40:
        return False
    return r > 150 and g > 100 and b < 120 and (r + g) > (2 * b + 70)


def is_warm_hair(r: int, g: int, b: int, a: int) -> bool:
    """Dark brown hair / ink — not neutral-gray rifle metal."""
    if a < 40:
        return False
    mx = max(r, g, b)
    mn = min(r, g, b)
    if mx >= 78:
        return False
    return r >= g - 2 and r >= b + 4 and (mx - mn) >= 6


def body_keep_pixel(r: int, g: int, b: int, a: int) -> bool:
    if a < 40:
        return False
    if is_skin(r, g, b, a) or is_plaid(r, g, b, a) or is_jeans(r, g, b, a):
        return True
    return is_warm_hair(r, g, b, a)


def ensure_authored_sheet() -> np.ndarray:
    """Pack flood-keyed chroma plates into a 6×12 authored sheet (with guns)."""
    if AUTH_PATH.exists():
        arr = np.array(Image.open(AUTH_PATH).convert("RGBA"))
        if arr.shape[0] >= 12 * CH and arr.shape[1] >= 6 * CW:
            return arr
    print("packing authored sheet from chroma plates…")
    frames = slice_frames()
    sheet, _meta = pack(frames)
    AUTH_PATH.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(AUTH_PATH)
    print("wrote", AUTH_PATH, sheet.size)
    return np.array(sheet.convert("RGBA"))


def best_offset(dst: np.ndarray, src: np.ndarray, max_off: int = 10, y1: int = 70) -> tuple[int, int]:
    """Maximize opaque-silhouette overlap of src onto dst (upper body)."""
    da = dst[:y1, :, 3] > 40
    sa = src[:y1, :, 3] > 40
    best = (0, 0)
    best_s = -1
    h, w = da.shape
    for dy in range(-max_off, max_off + 1):
        for dx in range(-max_off, max_off + 1):
            y0d, y0s = max(0, dy), max(0, -dy)
            x0d, x0s = max(0, dx), max(0, -dx)
            hh = min(h - y0d, h - y0s)
            ww = min(w - x0d, w - x0s)
            if hh < 8 or ww < 8:
                continue
            score = int(np.logical_and(da[y0d : y0d + hh, x0d : x0d + ww], sa[y0s : y0s + hh, x0s : x0s + ww]).sum())
            if score > best_s:
                best_s = score
                best = (dy, dx)
    return best


def copy_rgb_aligned(
    dst: np.ndarray,
    src: np.ndarray,
    dy: int,
    dx: int,
    y_lo: int = 0,
    y_hi: int = IDLE_HEAD_Y,
) -> np.ndarray:
    """Copy authored RGB onto gunless-opaque pixels in [y_lo, y_hi)."""
    out = dst.copy()
    h, w = dst.shape[:2]
    y0 = max(0, y_lo)
    y1 = min(h, y_hi)
    band = out[y0:y1]
    yy, xx = np.where(band[:, :, 3] >= 80)
    if len(yy) == 0:
        return out
    sy = yy + y0 - dy
    sx = xx - dx
    valid = (sy >= 0) & (sy < h) & (sx >= 0) & (sx < w)
    yy, xx, sy, sx = yy[valid], xx[valid], sy[valid], sx[valid]
    src_px = src[sy, sx]
    keep = src_px[:, 3] >= 80
    rr, gg, bb, aa = src_px[:, 0], src_px[:, 1], src_px[:, 2], src_px[:, 3]
    gun = keep & (
        ((aa >= 40) & (rr > 150) & (gg > 100) & (bb < 120) & ((rr.astype(np.int16) + gg) > (2 * bb + 70)))
        | ((aa >= 40) & (np.maximum(np.maximum(rr, gg), bb) < 52) & ((np.maximum(np.maximum(rr, gg), bb) - np.minimum(np.minimum(rr, gg), bb)) < 30))
    )
    keep = keep & ~gun
    if not keep.any():
        return out
    out[y0 + yy[keep], xx[keep], :3] = src_px[keep, :3]
    return out


def idle_donor_col(row: int, col: int) -> int:
    """Which idle frame the gunless rebuild stamped onto this cell's upper body."""
    if row in (3, 4, 5, 11):
        return 0
    if row in (1, 2):
        return min(col, 3)
    return min(col, 3)


def _px(img: np.ndarray, y: int, x: int) -> tuple[int, int, int, int]:
    return (int(img[y, x, 0]), int(img[y, x, 1]), int(img[y, x, 2]), int(img[y, x, 3]))


def flood_erase_metal(img: np.ndarray) -> np.ndarray:
    """Erase gunmetal reachable from the left / lower-left (held rifle, ground gun)."""
    from collections import deque

    out = img.copy()
    h, w, _ = out.shape
    erase = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()

    def seed(y: int, x: int) -> None:
        r, g, b, a = _px(out, y, x)
        if a < 30 or erase[y, x]:
            return
        if body_keep_pixel(r, g, b, a):
            return
        if is_dark_gun(r, g, b, a) or is_flash(r, g, b, a):
            erase[y, x] = True
            q.append((y, x))

    for y in range(h):
        for x in range(0, 10):
            seed(y, x)
    for y in range(100, h):
        for x in range(0, 64):
            seed(y, x)
    while q:
        y, x = q.popleft()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            ny, nx = y + dy, x + dx
            if not (0 <= ny < h and 0 <= nx < w) or erase[ny, nx]:
                continue
            r, g, b, a = _px(out, ny, nx)
            if a < 24 or body_keep_pixel(r, g, b, a):
                continue
            mx = max(r, g, b)
            mn = min(r, g, b)
            metal = is_dark_gun(r, g, b, a) or is_flash(r, g, b, a) or (mx < 70 and (mx - mn) < 22)
            if metal:
                erase[ny, nx] = True
                q.append((ny, nx))
    out[erase] = (0, 0, 0, 0)
    return out


def erase_magenta_screen(img: np.ndarray) -> np.ndarray:
    """Drop leftover raspberry chroma (not warm skin) — death-row under-body spill."""
    out = img.copy()
    mag = magenta_fringe_mask(out)
    if not mag.any():
        return out
    r, g, b, a = out[:, :, 0], out[:, :, 1], out[:, :, 2], out[:, :, 3]
    skin = (
        (a >= 80)
        & (r > 118)
        & (g > 72)
        & (b > 38)
        & (r > b + 18)
        & (g > b + 4)
        & (r > g)
    )
    out[mag & ~skin] = (0, 0, 0, 0)
    return out


def strip_guns_keep_body(src: np.ndarray) -> np.ndarray:
    """Remove rifle / pistol blobs from a death cell; keep head + clothes."""
    out = erase_magenta_screen(src)
    out = flood_erase_metal(out)
    h, w, _ = out.shape
    body = np.zeros((h, w), dtype=bool)
    gun = np.zeros((h, w), dtype=bool)
    for y in range(h):
        for x in range(w):
            r, g, b, a = _px(out, y, x)
            if a < 30:
                continue
            if is_flash(r, g, b, a):
                gun[y, x] = True
                continue
            if body_keep_pixel(r, g, b, a):
                body[y, x] = True
            elif is_dark_gun(r, g, b, a):
                gun[y, x] = True
    body = binary_dilate(body, 1)
    out[gun & ~body] = (0, 0, 0, 0)
    a = out[:, :, 3] > 40
    lab, n = label_cc8(a)
    if n > 1:
        sizes = np.bincount(lab.ravel())
        sizes[0] = 0
        main = int(sizes.max())
        for i in range(1, n + 1):
            sz = int(sizes[i])
            if sz == 0 or sz >= main:
                continue
            ys, xs = np.where(lab == i)
            keep_n = 0
            for y, x in zip(ys.tolist(), xs.tolist()):
                r, g, b, aa = _px(out, y, x)
                if body_keep_pixel(r, g, b, aa):
                    keep_n += 1
            if keep_n < sz * 0.28:
                out[lab == i] = (0, 0, 0, 0)
    return drop_orphan_specks(out, max_size=10)


def plant_on_ground(src: np.ndarray) -> np.ndarray:
    """Place a (possibly cropped) figure into a 160×160 cell on the shared baseline."""
    a = src[:, :, 3] > 40
    if not a.any():
        return np.zeros((CH, CW, 4), dtype=np.uint8)
    ys, xs = np.where(a)
    crop = src[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    ca = crop[:, :, 3] > 40
    # Foot centroid in the lower 30%.
    h = ca.shape[0]
    band = ca[int(h * 0.7) :]
    bys, bxs = np.where(band)
    ax = float(bxs.mean()) if len(bxs) else crop.shape[1] / 2.0
    ox = int(round(90 - ax))
    oy = GROUND - crop.shape[0]
    ox = max(2, min(CW - 2 - crop.shape[1], ox))
    oy = max(0, min(CH - crop.shape[0], oy))
    cell_out = np.zeros((CH, CW, 4), dtype=np.uint8)
    cell_out[oy : oy + crop.shape[0], ox : ox + crop.shape[1]] = crop
    return cell_out


def clean_socket_crumbs(img: np.ndarray) -> np.ndarray:
    """Erase 1–3 px near-black jaggies hanging into the gunless arm socket."""
    out = img.copy()
    h, w, _ = out.shape
    for y in range(44, 92):
        for x in range(20, 86):
            r, g, b, a = (int(out[y, x, 0]), int(out[y, x, 1]), int(out[y, x, 2]), int(out[y, x, 3]))
            if a < 30:
                continue
            mx = max(r, g, b)
            mn = min(r, g, b)
            maroon = r < 90 and g < 42 and b < 42 and r >= g
            near_black = mx < 32 and (mx - mn) < 18
            if not (maroon or near_black):
                continue
            if is_plaid(r, g, b, a) or is_skin(r, g, b, a):
                continue
            # Only if a transparent neighbour exists toward the cut (left / down-left).
            trans = False
            for dy, dx in ((0, -1), (1, -1), (-1, -1), (0, -2), (1, 0)):
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and out[ny, nx, 3] < 20:
                    trans = True
                    break
            if trans:
                out[y, x] = (0, 0, 0, 0)
    return out


def crop_hires_head(fig: np.ndarray) -> np.ndarray:
    """Tight opaque crop of the top ~28% of a full-res keyed figure."""
    hh = max(8, int(fig.shape[0] * 0.28))
    head = fig[:hh]
    a = head[:, :, 3] > 40
    if not a.any():
        return head
    ys, xs = np.where(a)
    head = head[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    core = binary_erode(head[:, :, 3] > 80, 1)
    out = head.copy()
    out[~core & (head[:, :, 3] < 200)] = (0, 0, 0, 0)
    return out


def blit_hires_skin(dst: np.ndarray, hires_fig: np.ndarray) -> np.ndarray:
    """Paint warm high-res skin RGB onto the gunless head (keep hair / silhouette)."""
    out = dst.copy()
    a = out[:IDLE_HEAD_Y, :, 3] > 40
    if not a.any():
        return out
    ys, xs = np.where(a)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()), int(min(ys.max(), IDLE_HEAD_Y - 1))
    nw, nh = max(4, x1 - x0 + 1), max(4, y1 - y0 + 1)
    head = crop_hires_head(hires_fig)
    if head.size == 0:
        return out
    scaled = np.array(Image.fromarray(head, "RGBA").resize((nw, nh), Image.LANCZOS))
    band = out[y0 : y0 + nh, x0 : x0 + nw]
    dst_a = band[:, :, 3] >= 80
    src_a = scaled[:, :, 3] >= 80
    sr = scaled[:, :, 0].astype(np.int16)
    sg = scaled[:, :, 1].astype(np.int16)
    sb = scaled[:, :, 2].astype(np.int16)
    src_skin = src_a & (sr > 110) & (sg > 68) & (sr > sg) & (sr > sb + 8) & (sg > sb)
    dr = band[:, :, 0].astype(np.int16)
    dg = band[:, :, 1].astype(np.int16)
    db = band[:, :, 2].astype(np.int16)
    luma = 0.2126 * dr + 0.7152 * dg + 0.0722 * db
    dst_hair = dst_a & (luma < 52)
    replace = dst_a & src_skin & ~dst_hair
    if replace.any():
        band = band.copy()
        band[replace, 0] = scaled[replace, 0]
        band[replace, 1] = scaled[replace, 1]
        band[replace, 2] = scaled[replace, 2]
        out[y0 : y0 + nh, x0 : x0 + nw] = band
    # Remaining muddy face pixels: inpaint from the newly painted warm skin.
    dirty = contaminated_skin_mask(out) | magenta_fringe_mask(out)
    face = np.zeros(out.shape[:2], dtype=bool)
    face[:IDLE_HEAD_Y, x0 : x1 + 1] = True
    dirty &= face
    dirty[:IDLE_HEAD_Y] &= out[:IDLE_HEAD_Y, :, 3] >= 80
    # Don't inpaint hair.
    luma_full = (
        0.2126 * out[:, :, 0].astype(np.float32)
        + 0.7152 * out[:, :, 1].astype(np.float32)
        + 0.0722 * out[:, :, 2].astype(np.float32)
    )
    dirty &= luma_full >= 52
    if dirty[:IDLE_HEAD_Y].any():
        out = inpaint_rgb_mask(out, dirty, donor=out, donor_cut=200)
    return out


def restore_standing_cell(
    gunless: np.ndarray,
    hires_idle: list[np.ndarray],
    row: int,
    col: int,
) -> np.ndarray:
    idle_c = idle_donor_col(row, col)
    dst = gunless.copy()
    dst = blit_hires_skin(dst, hires_idle[idle_c])
    dst = warm_profile_face(dst)
    dst = drop_orphan_specks(dst, max_size=8)
    if row in (0, 1, 2, 3, 4, 7, 8, 9, 10):
        dst = clean_socket_crumbs(dst)
    return fill_interior_rgba(dst)


def strip_death_firearm(img: np.ndarray, col: int) -> np.ndarray:
    """Spatially cut baked rifles; wood grain matches plaid so color filters fail."""
    out = erase_magenta_screen(img)
    h, w, _ = out.shape
    if col >= 2:
        last_jeans = 0
        for y in range(h):
            for x in range(w):
                if is_jeans(*_px(out, y, x)):
                    last_jeans = max(last_jeans, y)
        cutoff = last_jeans + 4 if last_jeans else h
        for y in range(cutoff, h):
            for x in range(w):
                r, g, b, a = _px(out, y, x)
                if a < 20 or is_skin(r, g, b, a) or is_jeans(r, g, b, a):
                    continue
                out[y, x] = (0, 0, 0, 0)
    else:
        xs_skin: list[int] = []
        for y in range(56, h):
            for x in range(w):
                if is_skin(*_px(out, y, x)):
                    xs_skin.append(x)
        cut = (min(xs_skin) - 2) if xs_skin else 40
        cut = int(np.clip(cut, 8, 80))
        for y in range(48, h):
            for x in range(0, cut):
                r, g, b, a = _px(out, y, x)
                if a < 20 or is_skin(r, g, b, a) or is_jeans(r, g, b, a):
                    continue
                out[y, x] = (0, 0, 0, 0)
    return drop_orphan_specks(out, max_size=10)


def warm_profile_face(img: np.ndarray) -> np.ndarray:
    """Push muddy olive / magenta cheek-jaw-neck toward warm tan skin."""
    out = img.copy()
    h, w, _ = out.shape
    r = out[:, :, 0].astype(np.float32)
    g = out[:, :, 1].astype(np.float32)
    b = out[:, :, 2].astype(np.float32)
    a = out[:, :, 3]
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    yy, xx = np.ogrid[:h, :w]
    # Profile face (facing left) + neck.
    face = (((yy - 32) / 18.0) ** 2 + ((xx - 80) / 16.0) ** 2 <= 1.05) & (a >= 80)
    neck = (yy >= 44) & (yy < 58) & (xx >= 70) & (xx <= 94) & (a >= 80) & (luma >= 48)
    region = face | neck
    hair = region & (luma < 50) & (yy < 32)
    good = region & (r > 140) & (g > 92) & (r > g + 16) & (g > b + 6) & (luma >= 70)
    if int(good.sum()) >= 6:
        target = np.array(
            [float(r[good].mean()), float(g[good].mean()), float(b[good].mean())],
            dtype=np.float32,
        )
    else:
        target = np.array([158.0, 116.0, 86.0], dtype=np.float32)
    t_luma = float(0.2126 * target[0] + 0.7152 * target[1] + 0.0722 * target[2])
    muddy = region & ~hair & ~good
    ys, xs = np.where(muddy)
    for y, x in zip(ys.tolist(), xs.tolist()):
        shade = float(luma[y, x] / max(t_luma, 1.0))
        shade = min(1.18, max(0.52, shade))
        # Keep a little of the original so beard grain isn't a flat fill.
        blended = 0.28 * out[y, x, :3].astype(np.float32) + 0.72 * (target * shade)
        # Enforce warm ordering r > g > b.
        br, bg, bb = [float(v) for v in np.clip(blended, 0, 255)]
        if bg > br - 8:
            br = min(255.0, bg + 18.0)
        if bb > bg - 4:
            bb = max(0.0, bg - 12.0)
        out[y, x, 0] = int(round(br))
        out[y, x, 1] = int(round(bg))
        out[y, x, 2] = int(round(bb))
    return out


def restore_death_cell(gunless: np.ndarray, authored: np.ndarray, col: int) -> np.ndarray:
    donor = strip_guns_keep_body(cell(authored, 6, col))
    planted = plant_on_ground(donor)
    planted = drop_orphan_specks(planted, max_size=8)
    planted = reattach_or_drop_islands(planted, min_keep=60, max_gap=22)
    planted = erase_magenta_screen(planted)
    planted = flood_erase_metal(planted)
    planted = strip_death_firearm(planted, col)
    planted = fill_interior_rgba(planted)
    if (planted[:, :, 3] > 40).sum() < 400:
        fallback = strip_guns_keep_body(gunless)
        fallback = drop_orphan_specks(fallback, max_size=8)
        fallback = reattach_or_drop_islands(fallback, min_keep=60, max_gap=22)
        return fill_interior_rgba(erase_magenta_screen(fallback))
    dirty = magenta_fringe_mask(planted)
    if dirty.any():
        planted = erase_magenta_screen(planted)
    return planted


def process_sheet(
    path: Path,
    authored: np.ndarray,
    is_master: bool,
    hires_idle: list[np.ndarray] | None,
    pass1: np.ndarray | None,
) -> None:
    arr = np.array(Image.open(path).convert("RGBA"))
    out = arr.copy()
    for row, nfr in CONVICT_ROW_FRAMES.items():
        for col in range(nfr):
            g = cell(arr, row, col)
            if pass1 is not None and row != 6:
                g = cell(pass1, row, col)
            if g[:, :, 3].max() < 8:
                continue
            if row == 6 and is_master:
                fixed = restore_death_cell(g, authored, col)
            elif is_master and hires_idle is not None:
                fixed = restore_standing_cell(g, hires_idle, row, col)
            else:
                fixed = drop_orphan_specks(g, max_size=8)
                if row == 6:
                    fixed = reattach_or_drop_islands(fixed, min_keep=60, max_gap=22)
                fixed = erase_magenta_screen(fixed)
                if row in (0, 1, 2, 3, 4, 7, 8, 9, 10):
                    fixed = clean_socket_crumbs(fixed)
                fixed = fill_interior_rgba(fixed)
            put(out, row, col, fixed)
            holes = count_enclosed_holes(fixed)
            if holes:
                print(f"  warn {path.name} r{row}c{col} still {holes} holes")
    Image.fromarray(out, "RGBA").save(path)
    print("wrote", path.name)


def process_arm(path: Path, chroma_restore: bool = True) -> None:
    arr = np.array(Image.open(path).convert("RGBA"))
    mag = magenta_fringe_mask(arr)
    if mag.any():
        arr = arr.copy()
        arr[mag] = (0, 0, 0, 0)
    arr = fill_interior_rgba(arr)
    arr = drop_orphan_specks(arr, max_size=6)
    # Caleb-only: olive/magenta leftover from the chroma plates. Variant arms
    # are a recolor of that geometry — do not inpaint them back toward peach.
    if chroma_restore:
        dirty = magenta_fringe_mask(arr) | contaminated_skin_mask(arr)
        if dirty.any():
            arr = inpaint_rgb_mask(arr, dirty, donor=arr, donor_cut=200)
            leftover = magenta_fringe_mask(arr)
            if leftover.any():
                arr = arr.copy()
                arr[leftover] = (0, 0, 0, 0)
    Image.fromarray(arr, "RGBA").save(path)
    print("wrote", path.name, "opaque", int((arr[:, :, 3] > 20).sum()))


def load_hires_idle() -> list[np.ndarray]:
    cache = AUTH_PATH.parent / "hires_idle.npz"
    if cache.exists():
        data = np.load(cache, allow_pickle=True)
        return [data[str(i)] for i in range(4)]
    print("slicing high-res chroma figures for skin restore…")
    hires = slice_frames()
    idle = hires["idle"]
    np.savez(cache, **{str(i): idle[i] for i in range(4)})
    return idle


def main() -> int:
    illustrated = ROOT / "tools" / "refs" / "survivor_illustrated" / "body_sheet.jpg"
    if illustrated.exists():
        print("illustrated Convict template present — skip magenta pass2 / palette variants")
        return 0
    authored = ensure_authored_sheet()
    hires_idle = load_hires_idle()
    pass1 = np.array(Image.open(PASS1_PATH).convert("RGBA")) if PASS1_PATH.exists() else None
    process_sheet(SHEET_PATH, authored, True, hires_idle, pass1)
    for name in ("caleb_arm_small.png", "caleb_arm_large.png", "caleb_arm_melee.png"):
        process_arm(SURVIVOR_DIR / name)
    rescued.main()
    # Variants are the last writer. Do not re-process Dee/Roland/Mike here —
    # fill_interior on palette-swapped cells used to flood arm sockets and
    # punch accessory stamps into empty space.
    for name in (
        "dee_arm_small.png",
        "dee_arm_large.png",
        "dee_arm_melee.png",
        "roland_arm_small.png",
        "roland_arm_large.png",
        "roland_arm_melee.png",
        "mike_arm_small.png",
        "mike_arm_large.png",
        "mike_arm_melee.png",
    ):
        path = SURVIVOR_DIR / name
        if path.exists():
            process_arm(path, chroma_restore=False)
    print("pass2 cleanup: done")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
