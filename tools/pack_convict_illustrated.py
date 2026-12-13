#!/usr/bin/env python3
"""Pack The Convict's illustrated plates into the shared 6×12 160×160 template.

Source plates (pure white paper, never magenta):
  tools/refs/survivor_illustrated/body_sheet.jpg
    Row 1 = 4 idle, row 2 = 6 walk, row 3 = 6 run, row 4 = 5 death-fall.
    Source faces RIGHT — every body frame is horizontally flipped so The
    Convict faces LEFT (zombies arrive from the left) and falls backwards
    to the right onto his back.
  tools/refs/survivor_illustrated/arm_sheet.jpg
    3 stacked left-pointing arms (sleeve on the right, fist on the left).
    Do NOT flip.

Background removal is a *border flood-fill* of paper-white from each
sliced-frame crop. Never a global white RGB key — the white t-shirt, socks,
sneakers, and sleeve cap must stay 100% opaque.

Mike / Dee / Roland inherit this crisp template (sheet + arm_prefix copies)
until dedicated illustrated plates land. No palette/shirt-shift hacks.
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from chroma_key_flood import (  # noqa: E402
    chroma_key_white_flood,
    drop_orphan_specks,
    enclosed_transparent_mask,
    fill_interior_rgba,
    flood_from_border,
    strip_outer_white_halo,
    white_screen_mask,
)
from survivor_sheet_ops import fill_cardinal_pinholes, write_import_if_missing  # noqa: E402

REF = ROOT / "tools" / "refs" / "survivor_illustrated"
BODY_SRC = REF / "body_sheet.jpg"
ARM_SRC = REF / "arm_sheet.jpg"
SURV = ROOT / "assets" / "sprites" / "survivors"
OUT_SHEET = SURV / "survivor_base_sheet.png"
OUT_META = SURV / "metadata.json"
ARTIFACTS = Path("/opt/cursor/artifacts")

CW = CH = 160
COLS = 6
ROWS = 12
GROUND = 148
FOOT_X = 90
STANDING_H = 136
PAD = 18

ANIMS = [
    ("idle", 4, 6.0, True),
    ("walk", 6, 10.0, True),
    ("run", 6, 14.0, True),
    ("fire", 4, 14.0, False),
    ("reload", 4, 8.0, False),
    ("hurt", 3, 10.0, False),
    ("death", 5, 8.0, False),
    ("small_idle", 4, 6.0, True),
    ("small_fire", 4, 14.0, False),
    ("small_reload", 4, 8.0, False),
    ("melee_idle", 4, 6.0, True),
    ("melee_attack", 5, 14.0, False),
]
ARM_TEX = (96, 56)
VARIANT_SHEETS = {
    "mike": SURV / "survivor_mike_sheet.png",
    "dee": SURV / "survivor_dee_sheet.png",
    "roland": SURV / "survivor_roland_sheet.png",
}
VARIANT_UIDS = {
    "mike": "uid://bmikesurvivorsh",
    "dee": "uid://bdeesurvivorsh",
    "roland": "uid://brolandsurvivorsh",
}


def _label(mask: np.ndarray) -> tuple[np.ndarray, int]:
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
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                ny, nx = cy + dy, cx + dx
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and lab[ny, nx] == 0:
                    lab[ny, nx] = n
                    stack.append((ny, nx))
    return lab, n


def _dilate(mask: np.ndarray, n: int) -> np.ndarray:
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


def keep_largest_cc(rgba: np.ndarray) -> np.ndarray:
    """Drop neighboring-figure crumbs that landed inside the padded crop."""
    al = rgba[:, :, 3] > 24
    if not al.any():
        return rgba
    lab, n = _label(al)
    if n <= 1:
        return rgba
    sizes = np.bincount(lab.ravel())
    sizes[0] = 0
    main = int(sizes.argmax())
    out = rgba.copy()
    out[lab != main] = 0
    return out


def _crop_and_key(rgb: np.ndarray, ys: np.ndarray, xs: np.ndarray, pad: int = PAD) -> np.ndarray:
    h, w = rgb.shape[:2]
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(h, int(ys.max()) + pad + 1)
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(w, int(xs.max()) + pad + 1)
    crop = rgb[y0:y1, x0:x1]
    return keep_largest_cc(chroma_key_white_flood(crop))


def slice_body_frames() -> dict[str, list[np.ndarray]]:
    if not BODY_SRC.exists():
        raise SystemExit(f"missing illustrated body plate {BODY_SRC}")
    rgb = np.array(Image.open(BODY_SRC).convert("RGB"))
    solid = ~white_screen_mask(rgb)
    lab, k = _label(_dilate(solid, 2))
    if k == 0:
        raise SystemExit("body plate: no figures")
    areas = np.bincount(lab.ravel())
    areas[0] = 0
    need = 4 + 6 + 6 + 5
    order = np.argsort(-areas)
    big = [int(i) for i in order[:need] if areas[i] > 80]
    if len(big) < need:
        raise SystemExit(f"body plate: found {len(big)} figures, need {need}")
    objs: dict[int, tuple[float, float]] = {}
    for i in big:
        ys, xs = np.where(lab == i)
        objs[i] = (float(xs.mean()), float(ys.mean()))
    # Four authored rows by y, then left-to-right within the row.
    by_y = sorted(big, key=lambda i: objs[i][1])
    groups = [(4, "idle"), (6, "walk"), (6, "run"), (5, "death")]
    frames: dict[str, list[np.ndarray]] = {}
    pos = 0
    for n, name in groups:
        row_ids = sorted(by_y[pos : pos + n], key=lambda i: objs[i][0])
        pos += n
        fl: list[np.ndarray] = []
        for i in row_ids:
            ys, xs = np.where(lab == i)
            rgba = _crop_and_key(rgb, ys, xs)
            # Source faces RIGHT. Flip so The Convict faces LEFT and the
            # death fall travels backwards to the right onto his back.
            rgba = np.ascontiguousarray(rgba[:, ::-1, :])
            fl.append(rgba)
        frames[name] = fl
        print("body", name, [f.shape[:2] for f in fl])
    return frames


def slice_arm_frames() -> list[np.ndarray]:
    if not ARM_SRC.exists():
        raise SystemExit(f"missing illustrated arm plate {ARM_SRC}")
    rgb = np.array(Image.open(ARM_SRC).convert("RGB"))
    solid = ~white_screen_mask(rgb)
    lab, k = _label(_dilate(solid, 2))
    areas = np.bincount(lab.ravel())
    areas[0] = 0
    order = np.argsort(-areas)
    big = [int(i) for i in order[:3] if areas[i] > 200]
    if len(big) < 3:
        raise SystemExit(f"arm plate: found {len(big)} arms, need 3")
    objs = {}
    for i in big:
        ys, xs = np.where(lab == i)
        objs[i] = float(ys.mean())
    arms: list[np.ndarray] = []
    for i in sorted(big, key=lambda j: objs[j]):
        ys, xs = np.where(lab == i)
        rgba = _crop_and_key(rgb, ys, xs, pad=12)
        # Already pointing LEFT — do not flip.
        arms.append(rgba)
        print("arm", rgba.shape[:2])
    return arms


def _opaque(arr: np.ndarray, cut: int = 40) -> np.ndarray:
    return arr[:, :, 3] > cut


def _resize_rgba(arr: np.ndarray, scale: float) -> np.ndarray:
    im = Image.fromarray(arr, "RGBA")
    nw = max(1, int(round(im.width * scale)))
    nh = max(1, int(round(im.height * scale)))
    out = np.array(im.resize((nw, nh), Image.Resampling.LANCZOS), dtype=np.uint8)
    # LANCZOS can reintroduce a 1px paper-mix fringe; strip it again.
    return strip_outer_white_halo(out, dilate_px=1)


def _foot_x(arr: np.ndarray) -> float:
    al = _opaque(arr)
    if not al.any():
        return arr.shape[1] * 0.5
    h = al.shape[0]
    band = al[int(h * 0.72) :]
    ys, xs = np.where(band)
    if len(xs) == 0:
        ys, xs = np.where(al)
    return float(xs.mean())


def place_standing(arr: np.ndarray, target_h: int = STANDING_H) -> np.ndarray:
    al = _opaque(arr)
    ys, xs = np.where(al)
    if len(xs) == 0:
        return np.zeros((CH, CW, 4), dtype=np.uint8)
    cropped = arr[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    src_h = cropped.shape[0]
    s = target_h / max(src_h, 1)
    scaled = _resize_rgba(cropped, s)
    # Re-crop after resize AA fringe.
    al2 = _opaque(scaled)
    ys2, xs2 = np.where(al2)
    scaled = scaled[ys2.min() : ys2.max() + 1, xs2.min() : xs2.max() + 1]
    nh, nw = scaled.shape[:2]
    cell = np.zeros((CH, CW, 4), dtype=np.uint8)
    ax = _foot_x(scaled)
    ox = int(round(FOOT_X - ax))
    oy = GROUND - nh
    ox = max(1, min(CW - 1 - nw, ox))
    oy = max(0, min(CH - nh, oy))
    cell[oy : oy + nh, ox : ox + nw] = scaled
    return cell


def place_death(arr: np.ndarray) -> np.ndarray:
    al = _opaque(arr)
    ys, xs = np.where(al)
    if len(xs) == 0:
        return np.zeros((CH, CW, 4), dtype=np.uint8)
    cropped = arr[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    # Fit inside the cell with a 6px gutter; keep the same standing scale
    # when it already fits so the fall reads as the same character.
    max_w, max_h = CW - 8, GROUND - 4
    s = min(max_w / max(cropped.shape[1], 1), max_h / max(cropped.shape[0], 1), STANDING_H / max(cropped.shape[0], 1) * 1.15)
    scaled = _resize_rgba(cropped, s)
    al2 = _opaque(scaled)
    ys2, xs2 = np.where(al2)
    scaled = scaled[ys2.min() : ys2.max() + 1, xs2.min() : xs2.max() + 1]
    nh, nw = scaled.shape[:2]
    cell = np.zeros((CH, CW, 4), dtype=np.uint8)
    # After the H-flip the body falls to the right; keep the hip near FOOT_X.
    ax = float(np.where(al2[ys2.min() : ys2.max() + 1, xs2.min() : xs2.max() + 1])[1].mean())
    ox = int(round(FOOT_X - ax))
    oy = GROUND - nh
    ox = max(2, min(CW - 2 - nw, ox))
    oy = max(0, min(CH - nh, oy))
    cell[oy : oy + nh, ox : ox + nw] = scaled
    return cell


def _is_shirt(r: int, g: int, b: int, a: int) -> bool:
    if a < 50:
        return False
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    chroma = max(r, g, b) - min(r, g, b)
    # Cream / white tee (not paper-white, not gold chain).
    return luma >= 165 and chroma <= 55 and r >= g - 6 and g >= b - 8


def _finish_cell(cell: np.ndarray) -> np.ndarray:
    cell = fill_interior_rgba(cell)
    cell = fill_cardinal_pinholes(cell)
    cell = _fill_weak_pinholes(cell)
    cell = drop_orphan_specks(cell, max_size=40)
    # Halo strip last — pinhole fill would restore diagonal-touch paper mix.
    cell = strip_outer_white_halo(cell)
    cell = _fill_true_interior_holes(cell)
    cell = _fill_dark_outline_notches(cell)
    # White tee/sock/sneaker 1px notches are 4-connected but high-luma, so
    # the dark-outline pass skips them. Fill those clothing pinholes last.
    cell = _fill_clothing_pinholes(cell)
    # Godot clip audit floods alpha<250 from the border (4-connected) and
    # flags leftover sneaker notches even when they 8-touch the exterior.
    cell = _fill_enclosed_alpha_holes(cell)
    return cell


def _fill_dark_outline_notches(img: np.ndarray) -> np.ndarray:
    """Fill 4-connected 1px outline notches with dark ink, never paper-white."""
    out = img.copy()
    a = out[:, :, 3]
    h, w = a.shape
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if a[y, x] > 24:
                continue
            neigh = (out[y - 1, x], out[y + 1, x], out[y, x - 1], out[y, x + 1])
            if any(int(px[3]) <= 24 for px in neigh):
                continue
            acc = np.zeros(3, dtype=np.float64)
            cnt = 0
            for px in neigh:
                if int(px[3]) >= 80:
                    acc += px[:3]
                    cnt += 1
            if cnt < 3:
                continue
            rgb = acc / cnt
            luma = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]
            if luma >= 140:
                continue
            out[y, x, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
            out[y, x, 3] = 255
    return out


def _fill_enclosed_alpha_holes(img: np.ndarray, opaque_cut: int = 250) -> np.ndarray:
    """Fill every 4-connected enclosed pixel with alpha < opaque_cut.

    Matches tests/unit_tests.gd `_count_enclosed_alpha_holes` so sneaker
    notches that diagonally touch the background still count as holes.
    """
    enc = enclosed_transparent_mask(img, opaque_cut)
    if not enc.any():
        return img
    out = img.copy()
    h, w = enc.shape
    ys, xs = np.where(enc)
    for y, x in zip(ys.tolist(), xs.tolist()):
        acc = np.zeros(3, dtype=np.float64)
        cnt = 0
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                if dy == 0 and dx == 0:
                    continue
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and out[ny, nx, 3] >= opaque_cut:
                    acc += out[ny, nx, :3]
                    cnt += 1
        if cnt:
            out[y, x, :3] = np.clip(acc / cnt, 0, 255).astype(np.uint8)
            out[y, x, 3] = 255
    return out


def _fill_clothing_pinholes(img: np.ndarray) -> np.ndarray:
    """Fill 4-connected 1px holes in clothing (tee, socks, sneakers) too.

    Unlike the dark-outline pass this keeps high-luma neighbor averages, so
    a 1px sneaker notch does not stay as a clip-audit hole.
    """
    out = img.copy()
    a = out[:, :, 3]
    h, w = a.shape
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if a[y, x] > 24:
                continue
            neigh = (out[y - 1, x], out[y + 1, x], out[y, x - 1], out[y, x + 1])
            if any(int(px[3]) <= 24 for px in neigh):
                continue
            acc = np.zeros(3, dtype=np.float64)
            cnt = 0
            for px in neigh:
                if int(px[3]) >= 80:
                    acc += px[:3]
                    cnt += 1
            if cnt < 4:
                continue
            out[y, x, :3] = np.clip(acc / cnt, 0, 255).astype(np.uint8)
            out[y, x, 3] = 255
    return out


def _fill_weak_pinholes(img: np.ndarray) -> np.ndarray:
    """Fill 1px holes whose neighbors are body, including weak-AA (alpha 18–24)."""
    out = img.copy()
    a = out[:, :, 3]
    h, w = a.shape
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if a[y, x] > 23:
                continue
            neigh = (out[y - 1, x], out[y + 1, x], out[y, x - 1], out[y, x + 1])
            if any(int(px[3]) <= 18 for px in neigh):
                continue
            acc = np.zeros(3, dtype=np.float64)
            cnt = 0
            for px in neigh:
                if int(px[3]) >= 40:
                    acc += px[:3]
                    cnt += 1
            if cnt == 0:
                continue
            out[y, x, :3] = np.clip(acc / cnt, 0, 255).astype(np.uint8)
            out[y, x, 3] = 255
    return out


def _is_gold_chain(r: int, g: int, b: int) -> bool:
    return r >= 140 and r > g + 12 and g > 70 and b < g + 10


def _is_skin_tone(r: int, g: int, b: int) -> bool:
    return r > 70 and r < 200 and g < r and b < g and (r - b) > 30 and g > 30


def _luma(r: float, g: float, b: float) -> float:
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def _sample_tee_cream(cell: np.ndarray, y: int, left: int, right: int) -> np.ndarray | None:
    """Median cream at this row, just left of the hanging-sleeve box."""
    h, w = cell.shape[:2]
    x0 = max(left + 12, right - 42)
    x1 = max(x0 + 1, right - 26)
    acc: list[np.ndarray] = []
    for x in range(x0, min(x1, w)):
        r, g, b, a = map(int, cell[y, x])
        if a < 80 or _is_gold_chain(r, g, b) or _is_skin_tone(r, g, b):
            continue
        lu = _luma(r, g, b)
        # Mid-tone tee, not the brightest highlight — a 248 fill reads as a
        # bright rectangle in the shape of the old sleeve box.
        if 198 <= lu <= 230:
            acc.append(cell[y, x, :3].astype(np.float64))
    if len(acc) >= 3:
        return np.median(np.stack(acc), axis=0)
    # Fallback: nearby rows.
    for dy in (-3, -2, -1, 1, 2, 3):
        ny = y + dy
        if 0 <= ny < h:
            got = _sample_tee_cream_row(cell, ny, left, right)
            if got is not None:
                return got
    return None


def _sample_tee_cream_row(cell: np.ndarray, y: int, left: int, right: int) -> np.ndarray | None:
    h, w = cell.shape[:2]
    x0 = max(left + 12, right - 42)
    x1 = max(x0 + 1, right - 26)
    acc: list[np.ndarray] = []
    for x in range(x0, min(x1, w)):
        r, g, b, a = map(int, cell[y, x])
        if a < 80 or _is_gold_chain(r, g, b) or _is_skin_tone(r, g, b):
            continue
        lu = _luma(r, g, b)
        if 198 <= lu <= 230:
            acc.append(cell[y, x, :3].astype(np.float64))
    if len(acc) >= 3:
        return np.median(np.stack(acc), axis=0)
    return None


def erase_empty_sleeve(cell: np.ndarray) -> np.ndarray:
    """Wipe the leftover hanging-sleeve L-box off the armless tee.

    The overlay owns the near-side sleeve. Idle/walk/run still carry an
    illustrated short-sleeve: a vertical front edge plus a horizontal cuff
    inside the white t-shirt. Flatten that whole box to surrounding tee
    cream so nothing peeks when the overlay rotates. Keep the outer shirt
    silhouette, gold chain, skin, and death-fall frames.
    """
    out = cell.copy()
    h, w = out.shape[:2]
    a0 = out[:, :, 3]
    # Global cream fallback from the torso core.
    cream_px: list[np.ndarray] = []
    for y in range(48, 78):
        hit = np.where(a0[y] > 80)[0]
        if len(hit) < 10:
            continue
        left, right = int(hit[0]), int(hit[-1])
        for x in range(left + 14, max(left + 15, right - 28)):
            r, g, b, al = map(int, out[y, x])
            if al < 80 or _is_gold_chain(r, g, b) or _is_skin_tone(r, g, b):
                continue
            if 198 <= _luma(r, g, b) <= 230:
                cream_px.append(out[y, x, :3].astype(np.float64))
    global_cream = np.median(np.stack(cream_px), axis=0) if cream_px else np.array([232.0, 213.0, 203.0])

    for _pass in range(8):
        cur = out.copy()
        changed = 0
        a = cur[:, :, 3]
        for y in range(32, 84):
            hit = np.where(a[y] > 80)[0]
            if len(hit) < 10:
                continue
            left, right = int(hit[0]), int(hit[-1])
            cream = _sample_tee_cream(cur, y, left, right)
            if cream is None:
                cream = global_cream
            # Hanging-sleeve box: right ~30px of the torso, inside the outline.
            x0 = max(left + 10, right - 30)
            x1 = right - 2
            for x in range(x0, x1 + 1):
                r, g, b, al = map(int, cur[y, x])
                if al < 80:
                    continue
                # Neck/face only. Brown cuff / vertical sleeve-edge false-positive
                # as skin and as gold (warm grey). Real chain is yellow: g>>b.
                if _is_skin_tone(r, g, b) and y < 38:
                    continue
                if r >= 145 and (r - b) > 50 and (g - b) > 18 and b < 120 and x < left + 16:
                    continue
                # Keep the 1px outer ink silhouette.
                if x >= right - 1:
                    continue
                lu = _luma(r, g, b)
                cream_lu = _luma(*cream)
                # Flatten the L-box AND any leftover highlight rectangle from a
                # previous pass so the hanging-sleeve region matches local tee.
                if abs(lu - cream_lu) <= 6 and lu >= 198:
                    continue
                out[y, x, :3] = np.clip(cream, 0, 255).astype(np.uint8)
                out[y, x, 3] = 255
                changed += 1
        if changed == 0:
            break

    # Second pass: any remaining dark L-strokes (luma < 195) in a slightly
    # wider band, inpainted from cream neighbours so a 1px leftover line dies.
    for _pass in range(4):
        cur = out.copy()
        changed = 0
        a = cur[:, :, 3]
        for y in range(34, 80):
            hit = np.where(a[y] > 80)[0]
            if len(hit) < 10:
                continue
            left, right = int(hit[0]), int(hit[-1])
            for x in range(max(left + 10, right - 32), right - 1):
                r, g, b, al = map(int, cur[y, x])
                if al < 80:
                    continue
                if _is_skin_tone(r, g, b) and y < 38:
                    continue
                if r >= 145 and (r - b) > 50 and (g - b) > 18 and b < 120 and x < left + 16:
                    continue
                if _luma(r, g, b) >= 220:
                    continue
                acc = np.zeros(3, dtype=np.float64)
                cnt = 0
                for dy in range(-2, 3):
                    for dx in range(-2, 3):
                        ny, nx = y + dy, x + dx
                        if 0 <= ny < h and 0 <= nx < w:
                            rr, gg, bb, aa = map(int, cur[ny, nx])
                            if aa < 80 or _is_gold_chain(rr, gg, bb) or _is_skin_tone(rr, gg, bb):
                                continue
                            if _luma(rr, gg, bb) >= 205:
                                acc += (rr, gg, bb)
                                cnt += 1
                if cnt >= 2:
                    out[y, x, :3] = np.clip(acc / cnt, 0, 255).astype(np.uint8)
                    out[y, x, 3] = 255
                    changed += 1
        if changed == 0:
            break
    return out


def torso_tee_cream_rgb(cell: np.ndarray) -> tuple[float, float, float]:
    """Highlight/mid cream of the idle t-shirt (for overlay colour match)."""
    a = cell[:, :, 3]
    acc: list[np.ndarray] = []
    for y in range(50, 76):
        hit = np.where(a[y] > 80)[0]
        if len(hit) < 10:
            continue
        left, right = int(hit[0]), int(hit[-1])
        for x in range(left + 14, max(left + 15, right - 28)):
            r, g, b, al = map(int, cell[y, x])
            if al < 80 or _is_gold_chain(r, g, b) or _is_skin_tone(r, g, b):
                continue
            if 198 <= _luma(r, g, b) <= 230:
                acc.append(cell[y, x, :3].astype(np.float64))
    if not acc:
        return (236.0, 216.0, 206.0)
    med = np.median(np.stack(acc), axis=0)
    return float(med[0]), float(med[1]), float(med[2])


def polish_overlay_sleeve(arm: np.ndarray, cream: tuple[float, float, float]) -> np.ndarray:
    """Match sleeve cream to the torso tee and melt the shoulder-socket cap.

    Recolours the white short-sleeve to the body's cream. On the right
    (torso-overlapping) end only: drop the hard dark outline, round the
    square cut, and feather alpha ~4px so the sleeve melts into the tee.
    Top/bottom sleeve edges and the tattooed forearm stay crisp.
    """
    out = arm.copy()
    h, w = out.shape[:2]
    a = out[:, :, 3]
    luma = 0.2126 * out[:, :, 0] + 0.7152 * out[:, :, 1] + 0.0722 * out[:, :, 2]
    cr, cg, cb = cream

    # Sleeve fabric: right cylinder, not fist skin, not near-black ink.
    sleeve = np.zeros((h, w), dtype=bool)
    for y in range(h):
        for x in range(62, w):
            r, g, b, al = map(int, out[y, x])
            if al < 40 or _is_skin_tone(r, g, b):
                continue
            lu = _luma(r, g, b)
            if lu < 70:
                continue
            sleeve[y, x] = True
    if not sleeve.any():
        return out

    src_rgb = out[:, :, :3][sleeve].astype(np.float64)
    src_mean = src_rgb.mean(axis=0)
    src_mean = np.maximum(src_mean, 1.0)
    gain = np.array([cr, cg, cb], dtype=np.float64) / src_mean
    # Keep a little of the original shading; lift toward the tee.
    gain = 0.82 * gain + 0.18 * 1.0

    ys, xs = np.where(sleeve)
    for y, x in zip(ys.tolist(), xs.tolist()):
        rgb = out[y, x, :3].astype(np.float64) * gain
        # Extra lift on dim greys so they don't read as a seam.
        lu = _luma(*out[y, x, :3])
        if lu < 190:
            t = (190.0 - lu) / 190.0
            rgb = rgb * (1.0 - 0.55 * t) + np.array([cr, cg, cb]) * (0.55 * t)
        out[y, x, :3] = np.clip(rgb, 0, 255).astype(np.uint8)

    # Right-end socket: replace leftover dark outline with cream.
    x_max = int(np.where(a.max(0) > 40)[0].max()) if (a > 40).any() else w - 1
    for y in range(h):
        for x in range(max(0, x_max - 8), w):
            r, g, b, al = map(int, out[y, x])
            if al < 20 or _is_skin_tone(r, g, b):
                continue
            lu = _luma(r, g, b)
            if lu < 150:
                out[y, x, :3] = np.clip([cr, cg, cb], 0, 255).astype(np.uint8)

    # Round the square shoulder cap (right-end corners only).
    opaque = out[:, :, 3] > 40
    rows = np.where(opaque.any(axis=1))[0]
    if len(rows):
        y0, y1 = int(rows.min()), int(rows.max())
        # Only round the sleeve band (right half), not the fist.
        cap_y0, cap_y1 = y0, y1
        sleeve_rows = np.where(sleeve.any(axis=1))[0]
        if len(sleeve_rows):
            cap_y0, cap_y1 = int(sleeve_rows.min()), int(sleeve_rows.max())
        cy = 0.5 * (cap_y0 + cap_y1)
        rad = 0.5 * (cap_y1 - cap_y0) + 0.6
        for y in range(cap_y0, cap_y1 + 1):
            # How far the right edge may extend at this y (ellipse cap).
            dy = (y - cy) / max(rad, 1.0)
            if abs(dy) >= 1.0:
                max_x = x_max - 3
            else:
                max_x = int(round(x_max - 0.5 - (1.0 - np.sqrt(max(0.0, 1.0 - dy * dy))) * 3.2))
            for x in range(max_x + 1, w):
                if out[y, x, 3] > 0 and x >= 70:
                    out[y, x, 3] = 0

    # Feather alpha on the torso-overlapping (right) edge only. Keep the
    # top/bottom rows of the sleeve fully opaque so the outline stays crisp.
    a = out[:, :, 3]
    opaque = a > 40
    sleeve_rows = np.where((opaque[:, 62:]).any(axis=1))[0]
    if len(sleeve_rows):
        cap_y0, cap_y1 = int(sleeve_rows.min()), int(sleeve_rows.max())
        inner_y0 = cap_y0 + 2
        inner_y1 = cap_y1 - 2
        for y in range(inner_y0, inner_y1 + 1):
            hit = np.where(a[y] > 20)[0]
            if len(hit) == 0:
                continue
            right = int(hit[-1])
            if right < 70:
                continue
            # ~4px source fade ≈ 3px on-screen at 0.64 overlay scale.
            fades = (0.18, 0.40, 0.62, 0.82, 0.94)
            for i, fade in enumerate(fades):
                x = right - i
                if x < 70:
                    break
                if _is_skin_tone(*map(int, out[y, x, :3])):
                    continue
                out[y, x, 3] = np.clip(int(round(out[y, x, 3] * fade)), 0, 255).astype(np.uint8)
                if out[y, x, 3] > 0 and _luma(*out[y, x, :3]) < 180:
                    out[y, x, :3] = np.clip([cr, cg, cb], 0, 255).astype(np.uint8)
    # Feather can leave a 1px alpha<250 pocket; Godot's hole flood flags it.
    return _fill_enclosed_alpha_holes(out)


def pack_sheet(body: dict[str, list[np.ndarray]]) -> tuple[np.ndarray, dict]:
    idle = [place_standing(f) for f in body["idle"]]
    walk = [place_standing(f) for f in body["walk"]]
    run = [place_standing(f) for f in body["run"]]
    death = [place_death(f) for f in body["death"]]
    # Overlay owns the near-side sleeve. Death keeps both illustrated arms.
    idle = [erase_empty_sleeve(_finish_cell(c)) for c in idle]
    walk = [erase_empty_sleeve(_finish_cell(c)) for c in walk]
    run = [erase_empty_sleeve(_finish_cell(c)) for c in run]
    death = [_finish_cell(c) for c in death]
    # Fire / melee-attack are planted gunless idle poses — the overlay owns
    # the aim twitch / swing. Reload is a walk cycle so f1≠f2.
    idle0 = idle[0]
    fire = [idle0.copy() for _ in range(4)]
    reload = walk[:4]
    # Hurt = first stagger / lean-back (death frame 0), with idle recovery.
    hurt = [_finish_cell(death[0].copy()), _finish_cell(death[0].copy()), _finish_cell(idle0.copy())]
    small_idle = list(idle)
    small_fire = [idle0.copy() for _ in range(4)]
    small_reload = walk[:4]
    melee_idle = list(idle)
    melee_attack = [idle0.copy() for _ in range(5)]
    packed = {
        "idle": idle,
        "walk": walk,
        "run": run,
        "fire": fire,
        "reload": reload,
        "hurt": hurt,
        "death": death,
        "small_idle": small_idle,
        "small_fire": small_fire,
        "small_reload": small_reload,
        "melee_idle": melee_idle,
        "melee_attack": melee_attack,
    }
    sheet = np.zeros((ROWS * CH, COLS * CW, 4), dtype=np.uint8)
    for r, (name, n, _fps, _loop) in enumerate(ANIMS):
        fl = packed[name]
        if len(fl) < n:
            raise SystemExit(f"{name}: packed {len(fl)} frames, need {n}")
        for i in range(n):
            cell = _fill_enclosed_alpha_holes(
                _fill_clothing_pinholes(_fill_true_interior_holes(strip_outer_white_halo(fl[i])))
            )
            fl[i] = cell
            sheet[r * CH : (r + 1) * CH, i * CW : (i + 1) * CW] = cell
    return sheet, packed


def measure_shoulder(idle: np.ndarray) -> tuple[int, int]:
    """Near-side (right) shoulder socket on a left-facing torso.

    The overlay arm is the camera-facing sleeve. Pivot sits inside the
    right-hand shirt outline so the overlay sleeve cap is flush with the
    back/top of the near-side shoulder, not the chest/gold-chain front.
    Walk frames re-measure X because the torso leans while feet stay at FOOT_X.
    """
    al = idle[:, :, 3] > 40
    rights: list[int] = []
    for y in range(40, 50):
        hit = np.where(al[y])[0]
        if len(hit):
            rights.append(int(hit.max()))
    if not rights:
        return 96, 43
    sx = int(round(float(np.median(rights)))) - 8
    return sx, 43


def measure_shoulders(frames: list[np.ndarray]) -> list[list[int]]:
    return [[int(x), int(y)] for x, y in (measure_shoulder(f) for f in frames)]


def pack_arm(src: np.ndarray, kind: str) -> tuple[np.ndarray, tuple[int, int], tuple[int, int]]:
    """Fit a left-pointing illustrated arm into 96×56. No horizontal flip.

    Sleeve (right) sits near the pivot; fist (left) is the palm. Large is a
    hair longer, melee a hair thicker, so the three overlays stay distinct.
    """
    al = _opaque(src)
    ys, xs = np.where(al)
    cropped = src[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    aw, ah = ARM_TEX
    gutter = 3
    s = min((aw - 2 * gutter) / max(cropped.shape[1], 1), (ah - 2 * gutter) / max(cropped.shape[0], 1))
    if kind == "large":
        s *= 1.10
    elif kind == "melee":
        s *= 1.04
    scaled = _resize_rgba(cropped, s)
    if kind == "melee":
        # Slightly thicker sleeve / forearm.
        nh = min(ah - 2, int(round(scaled.shape[0] * 1.12)))
        nw = scaled.shape[1]
        scaled = np.array(
            Image.fromarray(scaled, "RGBA").resize((nw, max(1, nh)), Image.Resampling.LANCZOS),
            dtype=np.uint8,
        )
    # If large overflowed, crop equally from empty margins after placing.
    al2 = _opaque(scaled)
    ys2, xs2 = np.where(al2)
    scaled = scaled[ys2.min() : ys2.max() + 1, xs2.min() : xs2.max() + 1]
    nh, nw = scaled.shape[:2]
    if nw > aw:
        # Keep the sleeve (right) when trimming a too-wide large arm.
        scaled = scaled[:, nw - aw :]
        nw = scaled.shape[1]
    if nh > ah:
        extra = nh - ah
        scaled = scaled[extra // 2 : extra // 2 + ah]
        nh = scaled.shape[0]
    nw, nh = scaled.shape[1], scaled.shape[0]
    canvas = np.zeros((ah, aw, 4), dtype=np.uint8)
    # Sleeve on the right, vertically centered around y=28 (near pivot 24).
    ox = max(0, aw - nw - 2)
    oy = max(0, (ah - nh) // 2)
    if ox + nw > aw:
        ox = max(0, aw - nw)
    if oy + nh > ah:
        oy = max(0, ah - nh)
    canvas[oy : oy + nh, ox : ox + nw] = scaled
    canvas = fill_interior_rgba(canvas)
    canvas = fill_cardinal_pinholes(canvas)
    canvas = drop_orphan_specks(canvas, max_size=6)
    canvas = strip_outer_white_halo(canvas)
    canvas = _fill_dark_outline_notches(canvas)
    # Measure sleeve (right 12%) and fist (left 18% of opaque, prefer darker).
    al3 = canvas[:, :, 3] > 40
    rys, rxs = np.where(al3)
    x_hi = float(np.percentile(rxs, 92))
    sleeve_m = al3 & (np.arange(aw)[None, :] >= x_hi - 2)
    if sleeve_m.any():
        sys_, sxs = np.where(sleeve_m)
        pivot = (int(round(float(sxs.mean()))), int(round(float(sys_.mean()))))
    else:
        pivot = (aw - 8, ah // 2)
    x_lo = float(np.percentile(rxs, 12))
    fist_m = al3 & (np.arange(aw)[None, :] <= x_lo + 3)
    # Prefer the darker (skin) cluster in that band — skip cream sleeve.
    if fist_m.any():
        fy, fx = np.where(fist_m)
        weights = []
        for y, x in zip(fy.tolist(), fx.tolist()):
            r, g, b, a = canvas[y, x]
            luma = 0.2126 * float(r) + 0.7152 * float(g) + 0.0722 * float(b)
            weights.append(max(1.0, 220.0 - luma))
        weights = np.array(weights, dtype=np.float64)
        palm = (
            int(round(float(np.average(fx, weights=weights)))),
            int(round(float(np.average(fy, weights=weights)))),
        )
    else:
        palm = (8, ah // 2)
    return canvas, pivot, palm


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", size)
    except OSError:
        return ImageFont.load_default()


def write_contact_sheets(sheet: np.ndarray, packed: dict, arms: dict[str, np.ndarray]) -> None:
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    # Death-fall strip (the clip the user asked to inspect).
    death = packed["death"]
    scale = 3
    pad = 12
    header = 40
    canvas = Image.new(
        "RGBA",
        (pad + 5 * (CW * scale + pad), header + CH * scale + pad),
        (18, 16, 18, 255),
    )
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 10), "The Convict — backwards death fall (5 frames, onto his back)", fill=(230, 204, 140, 255), font=_font(18))
    for i, cell in enumerate(death):
        im = Image.fromarray(cell, "RGBA").resize((CW * scale, CH * scale), Image.Resampling.NEAREST)
        canvas.alpha_composite(im, (pad + i * (CW * scale + pad), header))
    dest = ARTIFACTS / "convict_death_fall_contact_halo_fix.png"
    canvas.convert("RGB").save(dest)
    print("wrote", dest)

    # Full clip contact for Caleb.
    labels = [a[0] for a in ANIMS]
    rows = len(labels)
    col_n = 6
    cell_s = 2
    left = 110
    top = 36
    full = Image.new(
        "RGB",
        (left + col_n * CW * cell_s + 8, top + rows * CH * cell_s + 8),
        (22, 20, 22),
    )
    d = ImageDraw.Draw(full)
    d.text((8, 8), "The Convict — packed 6x12 illustrated template", fill=(230, 204, 140), font=_font(16))
    font = _font(12)
    for r, name in enumerate(labels):
        d.text((8, top + r * CH * cell_s + 8), name, fill=(220, 220, 220), font=font)
        n = ANIMS[r][1]
        for c in range(n):
            cell = sheet[r * CH : (r + 1) * CH, c * CW : (c + 1) * CW]
            im = Image.fromarray(cell, "RGBA").resize((CW * cell_s, CH * cell_s), Image.Resampling.NEAREST)
            full.paste(im, (left + c * CW * cell_s, top + r * CH * cell_s), im)
    dest2 = ARTIFACTS / "convict_illustrated_sheet_contact_halo_fix.png"
    full.save(dest2)
    print("wrote", dest2)

    # Arms.
    arm_canvas = Image.new("RGB", (40 + 3 * (96 * 4 + 24), 56 * 4 + 70), (22, 20, 22))
    ad = ImageDraw.Draw(arm_canvas)
    ad.text((12, 10), "Illustrated aim-arms (no flip, left-pointing)", fill=(230, 204, 140), font=_font(16))
    for i, kind in enumerate(("small", "large", "melee")):
        im = Image.fromarray(arms[kind], "RGBA").resize((96 * 4, 56 * 4), Image.Resampling.NEAREST)
        arm_canvas.paste(im, (20 + i * (96 * 4 + 24), 48), im)
        ad.text((20 + i * (96 * 4 + 24), 56 * 4 + 50), kind, fill=(200, 200, 200), font=font)
    dest3 = ARTIFACTS / "convict_illustrated_arms_contact_halo_fix.png"
    arm_canvas.save(dest3)
    print("wrote", dest3)


def write_meta(
    shoulder: tuple[int, int],
    pivot: tuple[int, int],
    palm: tuple[int, int],
    idle_shoulders: list[list[int]] | None = None,
    walk_shoulders: list[list[int]] | None = None,
) -> dict:
    meta = {
        "name": "survivor_base",
        "cell_width": CW,
        "cell_height": CH,
        "columns": COLS,
        "rows": ROWS,
        "facing": "left",
        "ground_y_px": GROUND,
        "ground_y_ratio": round(GROUND / CH, 4),
        "character_height_px": STANDING_H,
        "muzzle_anchor_px": [34, 60],
        "muzzle_anchor_note": "chest-forward combat origin; overlay palm seats the visible gun",
        "foot_anchor_x_px": FOOT_X,
        "source": (
            "Illustrated Convict plates packed with border flood-fill of "
            "paper-white (never a global white RGB key). Body frames H-flipped "
            "to face LEFT; aim-arms already point left. Mike/Dee/Roland inherit "
            "this template until dedicated illustrated sheets land."
        ),
        "animations": [
            {"name": a, "row": r, "frames": n, "fps": fps, "loop": loop}
            for r, (a, n, fps, loop) in enumerate(ANIMS)
        ],
        "small_muzzle_anchor_px": [34, 60],
        "weapon_classes": {
            "large_weapon": {
                "rows": [0, 1, 2, 3, 4, 5, 6],
                "animations": ["idle", "walk", "run", "fire", "reload", "hurt", "death"],
                "note": "walk / run / hurt / death are shared unarmed rows; overlay guns provide per-weapon identity",
            },
            "small_weapon": {
                "rows": [7, 8, 9],
                "animations": ["small_idle", "small_fire", "small_reload"],
            },
            "melee_weapon": {
                "rows": [10, 11],
                "animations": ["melee_idle", "melee_attack"],
            },
        },
        "shoulder_anchor_px": [shoulder[0], shoulder[1]],
        "small_shoulder_anchor_px": [shoulder[0], shoulder[1]],
        "large_shoulder_anchor_px": [shoulder[0], shoulder[1]],
        "melee_shoulder_anchor_px": [shoulder[0], shoulder[1]],
        "idle_shoulder_anchor_px": idle_shoulders or [[shoulder[0], shoulder[1]]],
        "walk_shoulder_anchor_px": walk_shoulders or [[shoulder[0], shoulder[1]]],
        "arm_reach_px": abs(palm[0] - pivot[0]),
        "arm_pivot_px": {
            "small_weapon": [pivot[0], pivot[1]],
            "large_weapon": [pivot[0], pivot[1]],
            "melee_weapon": [pivot[0], pivot[1]],
        },
        "arm_palm_px": [palm[0], palm[1]],
        "arm_textures": {
            "small_weapon": "res://assets/sprites/survivors/caleb_arm_small.png",
            "large_weapon": "res://assets/sprites/survivors/caleb_arm_large.png",
            "melee_weapon": "res://assets/sprites/survivors/caleb_arm_melee.png",
        },
    }
    OUT_META.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", OUT_META)
    return meta


def copy_inherited_template(sheet_path: Path, arms: dict[str, np.ndarray]) -> None:
    """Mike / Dee / Roland share the illustrated Convict template for now.

    Distinct files + arm_prefix keep the drop-in-dedicated-art contract.
    """
    for prefix, dest in VARIANT_SHEETS.items():
        shutil.copy2(sheet_path, dest)
        write_import_if_missing(dest, VARIANT_UIDS[prefix])
        for kind, arr in arms.items():
            ap = SURV / f"{prefix}_arm_{kind}.png"
            Image.fromarray(arr, "RGBA").save(ap)
            print("wrote", ap)
        print("inherited template ->", dest)


def _near_exterior(cell: np.ndarray) -> np.ndarray:
    empty = cell[:, :, 3] < 8
    p = np.pad(empty, 1, constant_values=True)
    return (
        p[:-2, :-2] | p[:-2, 1:-1] | p[:-2, 2:]
        | p[1:-1, :-2] | p[1:-1, 2:]
        | p[2:, :-2] | p[2:, 1:-1] | p[2:, 2:]
    )


def _true_interior_holes(cell: np.ndarray) -> int:
    """4-connected enclosed empty pixels that are not 8-adjacent to the exterior.

    A 1px outline notch that diagonally touches transparent background is
    not a clothing hole.
    """
    enc = enclosed_transparent_mask(cell)
    if not enc.any():
        return 0
    return int((enc & ~_near_exterior(cell)).sum())


def _fill_true_interior_holes(img: np.ndarray) -> np.ndarray:
    """Inpaint clothing holes that are not on the exterior silhouette."""
    enc = enclosed_transparent_mask(img)
    if not enc.any():
        return img
    true = enc & ~_near_exterior(img)
    if not true.any():
        return img
    out = img.copy()
    h, w = true.shape
    ys, xs = np.where(true)
    for y, x in zip(ys.tolist(), xs.tolist()):
        acc = np.zeros(3, dtype=np.float64)
        cnt = 0
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if dy == 0 and dx == 0:
                    continue
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and out[ny, nx, 3] >= 80:
                    acc += out[ny, nx, :3]
                    cnt += 1
        if cnt:
            out[y, x, :3] = np.clip(acc / cnt, 0, 255).astype(np.uint8)
            out[y, x, 3] = 255
    return out


def assert_no_white_key_holes(sheet: np.ndarray, packed: dict) -> None:
    idle = packed["idle"][0]
    h, w = idle.shape[:2]
    core_weak = 0
    core_n = 0
    # Sample the cream-tee core (eroded) — fringe AA is allowed, interior
    # clothing holes are not.
    shirt = np.zeros((h, w), dtype=bool)
    for y in range(h):
        for x in range(w):
            r, g, b, a = map(int, idle[y, x])
            if a >= 80 and _is_shirt(r, g, b, 255):
                shirt[y, x] = True
    core = shirt
    for _ in range(3):
        p = np.pad(core, 1, constant_values=False)
        core = (
            p[1:-1, 1:-1]
            & p[:-2, 1:-1]
            & p[2:, 1:-1]
            & p[1:-1, :-2]
            & p[1:-1, 2:]
        )
    ys, xs = np.where(core)
    for y, x in zip(ys.tolist(), xs.tolist()):
        core_n += 1
        if int(idle[y, x, 3]) < 250:
            core_weak += 1
    print(f"shirt core px={core_n} weak={core_weak}")
    if core_n < 40:
        raise SystemExit("shirt interior vanished — white-key too aggressive")
    if core_weak:
        raise SystemExit(f"shirt core has {core_weak} weak-alpha pixels — interior clothing punched")
    row_frames = [n for _n, n, _f, _l in ANIMS]
    total = 0
    for r, n in enumerate(row_frames):
        for c in range(n):
            cell = sheet[r * CH : (r + 1) * CH, c * CW : (c + 1) * CW]
            holes = _true_interior_holes(cell)
            if holes:
                print(f"  enclosed holes r{r}c{c}: {holes}")
            total += holes
    if total:
        raise SystemExit(f"{total} enclosed interior holes after pack")
    print("zero enclosed interior holes")
    glow = 0
    for name in ("idle", "walk", "run", "death"):
        for cell in packed[name]:
            a = cell[:, :, 3]
            exterior = flood_from_border(a < 8)
            ring = _dilate(exterior, 1) & (a >= 8)
            pix = cell[:, :, :3].astype(np.float32)
            luma = 0.2126 * pix[:, :, 0] + 0.7152 * pix[:, :, 1] + 0.0722 * pix[:, :, 2]
            chroma = pix.max(axis=2) - pix.min(axis=2)
            # Neutral paper-white mix on the 1px exterior ring (cream clothing
            # is warmer chroma and sits behind the ink outline).
            glow += int((ring & (luma >= 180.0) & (chroma <= 16.0)).sum())
    print(f"outer paper-white halo px={glow}")
    if glow:
        raise SystemExit(f"{glow} paper-white outer-halo pixels remain against dark")


def main() -> int:
    REF.mkdir(parents=True, exist_ok=True)
    SURV.mkdir(parents=True, exist_ok=True)
    body = slice_body_frames()
    arm_src = slice_arm_frames()
    sheet, packed = pack_sheet(body)
    kinds = ("small", "large", "melee")
    arms: dict[str, np.ndarray] = {}
    pivots = []
    palms = []
    cream = torso_tee_cream_rgb(packed["idle"][0])
    print("torso tee cream", tuple(round(c) for c in cream))
    for src, kind in zip(arm_src, kinds):
        arr, pivot, palm = pack_arm(src, kind)
        arr = polish_overlay_sleeve(arr, cream)
        arms[kind] = arr
        pivots.append(pivot)
        palms.append(palm)
        dest = SURV / f"caleb_arm_{kind}.png"
        Image.fromarray(arr, "RGBA").save(dest)
        print("wrote", dest, "pivot", pivot, "palm", palm, "opaque", int((arr[:, :, 3] > 20).sum()))
    # Shared pivot/palm = median of the three so every category seats the same.
    pivot = (
        int(round(float(np.median([p[0] for p in pivots])))),
        int(round(float(np.median([p[1] for p in pivots])))),
    )
    palm = (
        int(round(float(np.median([p[0] for p in palms])))),
        int(round(float(np.median([p[1] for p in palms])))),
    )
    idle_shoulders = measure_shoulders(packed["idle"])
    walk_shoulders = measure_shoulders(packed["walk"])
    shoulder = tuple(idle_shoulders[0])
    print("shoulder", shoulder, "idle", idle_shoulders, "walk", walk_shoulders, "shared pivot", pivot, "shared palm", palm)
    Image.fromarray(sheet, "RGBA").save(OUT_SHEET)
    print("wrote", OUT_SHEET, sheet.shape[1], "x", sheet.shape[0])
    write_meta(shoulder, pivot, palm, idle_shoulders, walk_shoulders)
    copy_inherited_template(OUT_SHEET, arms)
    write_contact_sheets(sheet, packed, arms)
    assert_no_white_key_holes(sheet, packed)
    # Persist measured overlay constants for the GDScript sync helper.
    const_path = REF / "overlay_constants.json"
    const_path.write_text(
        json.dumps(
            {
                "shoulder_anchor_px": list(shoulder),
                "idle_shoulder_anchor_px": idle_shoulders,
                "walk_shoulder_anchor_px": walk_shoulders,
                "arm_pivot_px": list(pivot),
                "arm_palm_px": list(palm),
                "arm_hand_reach_px": abs(palm[0] - pivot[0]),
                "arm_overlay_scale": 0.64,
            },
            indent=2,
        )
        + "\n"
    )
    print("wrote", const_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
