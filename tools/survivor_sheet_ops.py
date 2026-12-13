#!/usr/bin/env python3
"""Shared pixel ops for survivor sprite sheets."""
from __future__ import annotations

import colorsys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SURV = ROOT / "assets/sprites/survivors"
CW = CH = 160
COLS = 6
ROWS = 12
HIP_Y = 78
GROUND_Y = 148
HEAD_PROTECT_Y = 44

ANIMS = [
    ("idle", 0, 4),
    ("walk", 1, 6),
    ("run", 2, 6),
    ("fire", 3, 4),
    ("reload", 4, 4),
    ("hurt", 5, 3),
    ("death", 6, 5),
    ("small_idle", 7, 4),
    ("small_fire", 8, 4),
    ("small_reload", 9, 4),
    ("melee_idle", 10, 4),
    ("melee_attack", 11, 5),
]
USED = {(r, c) for _n, r, n in ANIMS for c in range(n)}
# Overlay owns the forward gun-arm on these rows (idle/walk/run/fire/reload).
GUNLESS_ROWS = {0, 1, 2, 3, 4, 7, 8, 9, 10}


def load_rgba(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGBA"), dtype=np.uint8)


def save_png(arr: np.ndarray, path: Path) -> None:
    Image.fromarray(arr, "RGBA").save(path)
    print("wrote", path, arr.shape)


def cell(arr: np.ndarray, row: int, col: int) -> np.ndarray:
    return arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW].copy()


def put_cell(arr: np.ndarray, row: int, col: int, img: np.ndarray) -> None:
    arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW] = img


def alpha(img: np.ndarray) -> np.ndarray:
    return img[:, :, 3]


def opaque(img: np.ndarray, t: int = 28) -> np.ndarray:
    return img[:, :, 3] > t


def bbox(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.where(mask)
    if len(xs) == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def torso_left(img: np.ndarray, y0: int = 72, y1: int = 100) -> int:
    xs = []
    a = alpha(img)
    for y in range(y0, min(y1, img.shape[0])):
        hit = np.where(a[y] > 40)[0]
        if len(hit):
            xs.append(int(hit.min()))
    if not xs:
        return 70
    xs.sort()
    return int(xs[len(xs) // 2])


def is_flash(px: np.ndarray) -> bool:
    r, g, b, a = (int(px[0]), int(px[1]), int(px[2]), int(px[3]))
    return a > 20 and r > 170 and g > 100 and b < 110 and r + g > b * 3


def is_gun_metal(px: np.ndarray) -> bool:
    r, g, b, a = (int(px[0]), int(px[1]), int(px[2]), int(px[3]))
    if a < 30:
        return False
    mx = max(r, g, b)
    mn = min(r, g, b)
    return mx < 78 and (mx - mn) < 28


def gun_forward_count(img: np.ndarray) -> int:
    left = torso_left(img)
    n = 0
    for y in range(28, 78):
        for x in range(0, max(left - 2, 0)):
            px = img[y, x]
            if px[3] > 24 and (is_gun_metal(px) or is_flash(px)):
                n += 1
    return n


def _is_skin_or_hair(px: np.ndarray, y: int) -> bool:
    r, g, b, a = (int(px[0]), int(px[1]), int(px[2]), int(px[3]))
    if a < 20:
        return False
    h, s, v = rgb_hsv(r, g, b)
    if y < HEAD_PROTECT_Y:
        return True
    warm_skin = (h < 0.12 or h > 0.92) and 0.18 < s < 0.72 and 0.28 < v < 0.85 and r > b + 18
    hair = y < 50 and v < 0.36 and s < 0.58
    return warm_skin or hair


def erase_aim_limb(img: np.ndarray, waist_y: int = 76, body_left: int | None = None) -> np.ndarray:
    """Strip the baked horizontal gun + forward arm, leaving torso/head/legs.

    Never touch the head band (y < HEAD_PROTECT_Y) — run poses lean the face
    forward of the hip line, and a full-column erase clips every variant.
    Skin on the *forward* limb is erased (that was the baked gun-hand);
    only the neck column under the chin is kept.
    """
    out = img.copy()
    left = body_left if body_left is not None else torso_left(img)
    a = alpha(out)
    cutoff = left - 4
    head = head_anchor(out)
    neck_cx = head[0] if head is not None else left + 16
    for y in range(HEAD_PROTECT_Y, waist_y + 4):
        for x in range(0, max(cutoff, 0)):
            if a[y, x] > 12:
                # Keep a thin neck column; drop the baked arm/hand.
                if y < 54 and abs(x - neck_cx) <= 6:
                    continue
                out[y, x] = (0, 0, 0, 0)
        for x in range(max(cutoff, 0), min(left + 2, CW)):
            if a[y, x] <= 12 or y > 70:
                continue
            px = out[y, x]
            # Do not treat dark plaid folds as gunmetal — that punched a
            # 12px bay through the chest on overlay rows.
            if is_flash(px):
                out[y, x] = (0, 0, 0, 0)
    # Drop orphan blobs that sit entirely forward of the torso.
    mask = opaque(out, 24)
    visited = np.zeros(mask.shape, dtype=bool)
    h, w = mask.shape
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or visited[y, x]:
                continue
            stack = [(y, x)]
            visited[y, x] = True
            blob: list[tuple[int, int]] = []
            max_x = x
            while stack:
                cy, cx = stack.pop()
                blob.append((cy, cx))
                if cx > max_x:
                    max_x = cx
                for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        stack.append((ny, nx))
            if max_x < left - 4 and len(blob) < 900:
                for cy, cx in blob:
                    out[cy, cx] = (0, 0, 0, 0)
    return sculpt_chest(out, left)


def sculpt_chest(img: np.ndarray, body_left: int | None = None) -> np.ndarray:
    """Drop nubs forward of the hips and recolor leftover arm-skin as shirt.

    Does not cut the torso silhouette — the chest is wider than the waist.
    """
    out = img.copy()
    left = body_left if body_left is not None else torso_left(out)
    head = head_anchor(out)
    neck_cx = head[0] if head is not None else left + 16
    jacket: list[tuple[int, int, int]] = []
    for y in range(56, 92):
        for x in range(max(left + 10, 78), min(left + 36, 110)):
            r, g, b, a = (int(out[y, x, 0]), int(out[y, x, 1]), int(out[y, x, 2]), int(out[y, x, 3]))
            if a < 80:
                continue
            if classify_px(r, g, b, a, y, x) == "jacket":
                jacket.append((r, g, b))
    med = _median_rgb(jacket, (102, 78, 56))
    jh, js, jv = rgb_hsv(*med)
    nub = max(left - 10, 0)
    for y in range(HEAD_PROTECT_Y, 80):
        for x in range(0, nub):
            if y < 54 and abs(x - neck_cx) <= 6:
                continue
            if out[y, x, 3] > 12:
                out[y, x] = (0, 0, 0, 0)
    for y in range(52, 74):
        for x in range(max(left - 2, 0), min(left + 18, CW)):
            r, g, b, a = (int(out[y, x, 0]), int(out[y, x, 1]), int(out[y, x, 2]), int(out[y, x, 3]))
            if a < 40:
                continue
            if y < 56 and abs(x - neck_cx) <= 8:
                continue
            h, s, v = rgb_hsv(r, g, b)
            warm = (h < 0.12 or h > 0.92) and s > 0.18 and r > b + 18
            if not warm:
                continue
            rr, gg, bb = hsv_rgb(jh, js, min(1.0, v * 0.40 + jv * 0.60))
            out[y, x, 0] = rr
            out[y, x, 1] = gg
            out[y, x, 2] = bb
            out[y, x, 3] = 255
    return drop_islands(inpaint_folded_arm(out, left), 8)


def _best_plaid_tile(img: np.ndarray, left: int) -> np.ndarray | None:
    """Pick the rear-jacket window with the most authored plaid variance."""
    a = alpha(img)
    best = None
    best_std = -1.0
    for y0 in range(58, 70):
        for x0 in range(max(left + 14, 86), 100):
            win = img[y0 : y0 + 12, x0 : x0 + 12]
            wa = win[:, :, 3] > 80
            if int(wa.sum()) < 80:
                continue
            rgb = win[:, :, :3][wa].astype(np.float32)
            std = float(rgb.std())
            if std > best_std:
                best_std = std
                best = win.copy()
    return best if best is not None and best_std > 6.0 else None


def inpaint_folded_arm(img: np.ndarray, body_left: int | None = None) -> np.ndarray:
    """Stamp authored rear plaid across the leftover folded-arm smear.

    Overlay scale 0.60 no longer covers that blob, so the chest has to wear
    the shirt, not a flat rectangle. Also fills the concave armpit bite so
    the forward silhouette is a chest, not a chopped sleeve.
    """
    out = img.copy()
    a = alpha(out)
    left = body_left if body_left is not None else torso_left(out)
    tile = _best_plaid_tile(out, left)
    if tile is None:
        return out
    th, tw = tile.shape[0], tile.shape[1]
    tile_rgb = tile[:, :, :3][tile[:, :, 3] > 80]
    fallback = (
        tuple(int(round(v)) for v in tile_rgb.mean(axis=0))
        if len(tile_rgb)
        else (102, 78, 56)
    )
    head = head_anchor(out)
    neck_cx = head[0] if head is not None else left + 16
    for y in range(50, 76):
        xs = np.where(a[y] > 40)[0]
        if len(xs) < 4:
            continue
        x_lo, x_hi = int(xs.min()), int(xs.max())
        mid = x_lo + int((x_hi - x_lo) * 0.70)
        for x in range(x_lo, mid):
            # Neck only. y 50+ is the chest smear the overlay no longer covers.
            if y < 50 and abs(x - neck_cx) <= 5:
                continue
            aa = int(out[y, x, 3])
            src = tile[(y - 50) % th, (x - x_lo) % tw]
            if src[3] < 80:
                src = np.array([fallback[0], fallback[1], fallback[2], 255], dtype=np.uint8)
            if aa < 40:
                # Close the leftover armpit bite if the torso continues to the right.
                if x_hi <= x or not (a[y, x + 1 : min(x_hi + 1, CW)] > 40).any():
                    continue
                out[y, x, 0] = int(src[0])
                out[y, x, 1] = int(src[1])
                out[y, x, 2] = int(src[2])
                out[y, x, 3] = 255
                continue
            r, g, b = int(out[y, x, 0]), int(out[y, x, 1]), int(out[y, x, 2])
            kind = classify_px(r, g, b, aa, y, x)
            h, s, v = rgb_hsv(r, g, b)
            warm = (h < 0.12 or h > 0.92) and s > 0.18 and r > b + 18
            if kind not in ("jacket", "skin") and not warm:
                continue
            sh, ss, sv = rgb_hsv(int(src[0]), int(src[1]), int(src[2]))
            rr, gg, bb = hsv_rgb(sh, ss, min(1.0, v * 0.12 + sv * 0.88))
            out[y, x, 0] = rr
            out[y, x, 1] = gg
            out[y, x, 2] = bb
            out[y, x, 3] = 255
    return out


def fill_cardinal_pinholes(img: np.ndarray) -> np.ndarray:
    """Fill 1px transparent interiors whose 4 cardinal neighbors are body.

    The chroma flood uses opaque_cut=250, so a hole next to alpha-197 fringe
    is not "enclosed" and stays a see-through pinprick in the face/hair.
    """
    out = img.copy()
    a = out[:, :, 3]
    h, w = a.shape
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if a[y, x] > 24:
                continue
            n = out[y - 1, x]
            s = out[y + 1, x]
            e = out[y, x + 1]
            west = out[y, x - 1]
            if n[3] <= 24 or s[3] <= 24 or e[3] <= 24 or west[3] <= 24:
                continue
            acc = np.zeros(3, dtype=np.float64)
            cnt = 0
            for px in (n, s, e, west):
                if px[3] >= 80:
                    acc += px[:3]
                    cnt += 1
            if cnt == 0:
                for px in (n, s, e, west):
                    acc += px[:3]
                    cnt += 1
            out[y, x, :3] = np.clip(acc / max(cnt, 1), 0, 255).astype(np.uint8)
            out[y, x, 3] = 255
    return out


def leatherize_neon_boots(img: np.ndarray) -> np.ndarray:
    """Force remaining cool/green vamp pixels at y>=108 onto leather.

    Warm boot highlights used to classify as jacket, so Roland/Dee/Mike
    inherited the shirt hue on the shoe. Boots-first classify fixes the
    remap; this catches leftovers after palette + hole-fill.
    """
    out = img.copy()
    for y in range(108, min(152, CH)):
        for x in range(CW):
            r, g, b, a = (
                int(out[y, x, 0]),
                int(out[y, x, 1]),
                int(out[y, x, 2]),
                int(out[y, x, 3]),
            )
            if a < 80:
                continue
            if not (g > r + 8 and g >= b - 4):
                continue
            _h, s, v = rgb_hsv(r, g, b)
            rr, gg, bb = hsv_rgb(0.07, min(0.48, max(0.22, s * 0.55 + 0.18)), min(0.62, v * 0.88))
            out[y, x, 0] = rr
            out[y, x, 1] = gg
            out[y, x, 2] = bb
            out[y, x, 3] = 255
    return out


def denoise_face(img: np.ndarray) -> np.ndarray:
    """Drop 1px chroma specks in the face. Never median-blur the head."""
    return fill_cardinal_pinholes(drop_specks(drop_chroma_magenta(img)))


def erase_guns_anywhere(img: np.ndarray) -> np.ndarray:
    """Drop gunmetal / muzzle-flash pixels (death / leftover barrels)."""
    out = img.copy()
    a = alpha(out)
    for y in range(CH):
        for x in range(CW):
            if a[y, x] < 20:
                continue
            px = out[y, x]
            if is_flash(px) or is_gun_metal(px):
                out[y, x] = (0, 0, 0, 0)
    return out


def erase_forward_gun(img: np.ndarray) -> np.ndarray:
    """Strip a leftover rifle forward of the torso without eating dark jeans."""
    if head_anchor(img) is None:
        return img
    left = torso_left(img)
    out = img.copy()
    a = alpha(out)
    for y in range(CH):
        for x in range(0, max(left - 2, 0)):
            if a[y, x] < 20:
                continue
            px = out[y, x]
            if is_flash(px) or is_gun_metal(px):
                out[y, x] = (0, 0, 0, 0)
    return drop_islands(out, 20)


def harden_alpha(img: np.ndarray, floor: int = 32, solid: int = 96) -> np.ndarray:
    """Kill chroma/halo fringe; snap remaining coverage to opaque."""
    out = img.copy()
    a = out[:, :, 3]
    out[:, :, 3] = np.where(a < floor, 0, np.where(a < solid, 255, a))
    empty = out[:, :, 3] == 0
    out[empty] = (0, 0, 0, 0)
    return out


def drop_specks(img: np.ndarray) -> np.ndarray:
    mask = opaque(img, 24)
    pad = np.pad(mask, 1, constant_values=False)
    n = (
        pad[:-2, :-2]
        | pad[:-2, 1:-1]
        | pad[:-2, 2:]
        | pad[1:-1, :-2]
        | pad[1:-1, 2:]
        | pad[2:, :-2]
        | pad[2:, 1:-1]
        | pad[2:, 2:]
    )
    isolated = mask & ~n
    out = img.copy()
    out[isolated] = (0, 0, 0, 0)
    return out


def drop_islands(img: np.ndarray, max_size: int = 4) -> np.ndarray:
    """Remove tiny disconnected blobs left by gun-arm erases."""
    mask = opaque(img, 24)
    visited = np.zeros(mask.shape, dtype=bool)
    out = img.copy()
    h, w = mask.shape
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or visited[y, x]:
                continue
            stack = [(y, x)]
            visited[y, x] = True
            blob: list[tuple[int, int]] = []
            while stack:
                cy, cx = stack.pop()
                blob.append((cy, cx))
                for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        stack.append((ny, nx))
            if len(blob) <= max_size:
                for cy, cx in blob:
                    out[cy, cx] = (0, 0, 0, 0)
    return out


def prone_head(img: np.ndarray) -> tuple[int, int, int, int] | None:
    """Head of a fallen (wide, short) silhouette: (cx, cy, x0, y0)."""
    m = opaque(img)
    bb = bbox(m)
    if bb is None:
        return None
    x0, y0, x1, y1 = bb
    h = y1 - y0 + 1
    w = x1 - x0 + 1
    if h >= 88 and w <= h + 16:
        return None
    x_hi = min(x0 + 34, CW)
    band = m[y0 : y1 + 1, x0:x_hi]
    bys, bxs = np.where(band)
    if len(bxs) < 8:
        return None
    return int(bxs.mean() + x0), int(y0 + np.percentile(bys, 35)), x0, y0


def clear_unused(arr: np.ndarray) -> int:
    n = 0
    for row in range(ROWS):
        for col in range(COLS):
            if (row, col) in USED:
                continue
            im = cell(arr, row, col)
            if opaque(im).any():
                n += 1
            put_cell(arr, row, col, np.zeros((CH, CW, 4), dtype=np.uint8))
    return n


def head_anchor(img: np.ndarray) -> tuple[int, int, int, int] | None:
    """Return (cx, top, left, right) of the standing/crouching head, or None if prone/empty."""
    m = opaque(img)
    bb = bbox(m)
    if bb is None:
        return None
    x0, y0, x1, y1 = bb
    h = y1 - y0 + 1
    w = x1 - x0 + 1
    if h < 88 or w > h + 16:
        return None
    hip = m[78:112, :]
    _hy, hxs = np.where(hip)
    if len(hxs) < 8:
        body_cx = (x0 + x1) * 0.5
    else:
        body_cx = float(hxs.mean())
    x_lo = max(int(body_cx - 22), 0)
    x_hi = min(int(body_cx + 22), CW)
    # Top of the body column — ignores a raised bat / muzzle flash.
    col = m[:, x_lo:x_hi]
    cys, cxs = np.where(col)
    if len(cys) < 8:
        return None
    top = int(cys.min())
    band = m[top : min(top + 28, CH), x_lo:x_hi]
    bys, bxs = np.where(band)
    if len(bxs) < 8:
        return None
    return int(bxs.mean() + x_lo), top, int(bxs.min() + x_lo), int(bxs.max() + x_lo)


def torso_back_x(img: np.ndarray) -> int:
    m = opaque(img)
    band = m[58:108, :]
    ys, xs = np.where(band)
    if len(xs) == 0:
        return 108
    return int(np.percentile(xs, 92))


def rgb_hsv(r: int, g: int, b: int) -> tuple[float, float, float]:
    return colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)


def hsv_rgb(h: float, s: float, v: float) -> tuple[int, int, int]:
    r, g, b = colorsys.hsv_to_rgb(h % 1.0, max(0.0, min(1.0, s)), max(0.0, min(1.0, v)))
    return int(round(r * 255)), int(round(g * 255)), int(round(b * 255))


def classify_px(r: int, g: int, b: int, a: int, cy: int, cx: int = 80) -> str:
    if a < 16:
        return "empty"
    h, s, v = rgb_hsv(r, g, b)
    mx = max(r, g, b)
    mn = min(r, g, b)
    if a > 20 and r > 170 and g > 100 and b < 110 and r + g > b * 3:
        return "flash"
    if cy >= 108:
        return "boots"
    warm_skin = (h < 0.12 or h > 0.92) and 0.18 < s < 0.72 and 0.28 < v < 0.85 and r > b + 18
    if warm_skin:
        # Face and hands only. Warm plaid stripes on the shirt stay jacket.
        if cy < 42 or (cy > 68 and cx < 68):
            return "skin"
        return "jacket"
    if cy < 50 and v < 0.36 and s < 0.58:
        return "hair"
    dark_flat = mx < 90 and (mx - mn) < 36
    if dark_flat and cx < 64 and 26 <= cy <= 76:
        return "gun"
    if cy >= 108:
        return "boots"
    if cy > 102 and s < 0.32 and 0.08 < v < 0.50:
        return "pants"
    if 34 <= cy <= 106:
        return "jacket"
    return "other"


def apply_palette_spec(h: float, s: float, v: float, spec: dict) -> tuple[int, int, int]:
    nh = float(spec.get("h", h))
    if "h" in spec and spec.get("keep_h_delta"):
        nh = (nh + (h - 0.08) * 0.18) % 1.0
    if "s" in spec:
        ns = s * (float(spec["s"]) / 0.40)
    else:
        ns = s * float(spec.get("s_mul", 1.0)) + float(spec.get("s_add", 0.0))
    nv = v * float(spec.get("v_mul", 1.0)) + float(spec.get("v_add", 0.0))
    return hsv_rgb(nh, ns, nv)


def remap_cell(img: np.ndarray, palette: dict) -> np.ndarray:
    """Hue-shift clothing while keeping Caleb's authored luminance/folds.

    Never changes alpha — holes and sockets stay where the master put them.
    """
    out = img.copy()
    px = out
    for y in range(CH):
        for x in range(CW):
            r, g, b, a = (int(px[y, x, 0]), int(px[y, x, 1]), int(px[y, x, 2]), int(px[y, x, 3]))
            kind = classify_px(r, g, b, a, y, x)
            if kind == "empty" or kind == "flash" or kind == "gun":
                continue
            spec = palette.get(kind)
            if spec is None:
                continue
            h, s, v = rgb_hsv(r, g, b)
            rr, gg, bb = apply_palette_spec(h, s, v, spec)
            out[y, x, 0] = rr
            out[y, x, 1] = gg
            out[y, x, 2] = bb
            if a >= 80:
                out[y, x, 3] = 255
    return out


HEAD_COPY_Y = 52


def apply_head_from_master(dst: np.ndarray, master: np.ndarray, palette: dict) -> np.ndarray:
    """Replace the variant's head with the master's intact silhouette, remapped.

    Palette + hole-fill + widen must not punch the face. Accessories stamp
    on top of this restored head afterwards.
    """
    out = dst.copy()
    for y in range(HEAD_COPY_Y):
        for x in range(CW):
            r, g, b, a = (
                int(master[y, x, 0]),
                int(master[y, x, 1]),
                int(master[y, x, 2]),
                int(master[y, x, 3]),
            )
            if a < 16:
                out[y, x] = (0, 0, 0, 0)
                continue
            kind = classify_px(r, g, b, a, y, x)
            if kind in ("empty", "flash", "gun"):
                out[y, x] = (0, 0, 0, 0)
                continue
            spec = palette.get(kind)
            if spec is None:
                out[y, x, 0] = r
                out[y, x, 1] = g
                out[y, x, 2] = b
            else:
                h, s, v = rgb_hsv(r, g, b)
                rr, gg, bb = apply_palette_spec(h, s, v, spec)
                out[y, x, 0] = rr
                out[y, x, 1] = gg
                out[y, x, 2] = bb
            out[y, x, 3] = 255 if a >= 80 else a
    return out


def drop_chroma_magenta(img: np.ndarray) -> np.ndarray:
    """Erase leftover raspberry chroma-key pixels (not warm skin)."""
    out = img.copy()
    r = out[:, :, 0].astype(np.int16)
    g = out[:, :, 1].astype(np.int16)
    b = out[:, :, 2].astype(np.int16)
    a = out[:, :, 3]
    mag = (
        (a >= 40)
        & (r > 140)
        & (g < 110)
        & (b > 48)
        & (r > g + 40)
        & (b > g - 12)
        & (r - g > (g - b) + 20)
    )
    skin = (a >= 80) & (r > 118) & (g > 72) & (b > 38) & (r > b + 18) & (g > b + 4) & (r > g)
    out[mag & ~skin] = (0, 0, 0, 0)
    return out


def widen_cell(img: np.ndarray, scale: float, foot_x: float = 89.0) -> np.ndarray:
    if abs(scale - 1.0) < 0.01:
        return img
    src = Image.fromarray(img, "RGBA")
    nw = max(1, int(round(CW * scale)))
    nh = CH
    scaled = src.resize((nw, nh), Image.Resampling.NEAREST)
    canvas = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
    new_foot = foot_x * scale
    ox = int(round(foot_x - new_foot))
    canvas.alpha_composite(scaled, (ox, 0))
    return np.array(canvas, dtype=np.uint8)


def _ellipse(draw: ImageDraw.ImageDraw, box, fill, outline=None) -> None:
    draw.ellipse(box, fill=fill, outline=outline)


def stamp_dee(img: np.ndarray) -> np.ndarray:
    hair = (42, 26, 18, 255)
    hair_d = (26, 16, 12, 255)
    out = Image.fromarray(img, "RGBA")
    d = ImageDraw.Draw(out)
    head = head_anchor(img)
    if head is not None:
        cx, top, _left, _right = head
        hx = min(cx + 10, CW - 10)
        hy = top + 10
        _ellipse(d, (hx, hy, hx + 8, hy + 13), hair, hair_d)
        _ellipse(d, (hx + 2, hy + 11, hx + 7, hy + 24), hair_d)
        # Tiny lapel pin — not a belly-square ID badge.
        bx, by = cx - 6, 56
        d.rectangle((bx, by, bx + 2, by + 3), fill=(48, 92, 140, 255))
        return np.array(out, dtype=np.uint8)
    prone = prone_head(img)
    if prone is None:
        return img
    cx, cy, _x0, y0 = prone
    _ellipse(d, (cx + 6, y0 + 1, cx + 14, y0 + 10), hair, hair_d)
    d.rectangle((cx + 2, cy + 2, cx + 6, cy + 6), fill=(220, 222, 226, 255))
    return np.array(out, dtype=np.uint8)


def stamp_roland(img: np.ndarray) -> np.ndarray:
    cap = (56, 62, 40, 255)
    cap_b = (42, 48, 30, 255)
    pack = (74, 56, 36, 255)
    pack_b = (44, 32, 20, 255)
    out = Image.fromarray(img, "RGBA")
    d = ImageDraw.Draw(out)
    head = head_anchor(img)
    if head is not None:
        cx, top, _left, _right = head
        # Tight work cap on the crown — not a helmet spanning the whole skull.
        cap_l, cap_r = cx - 8, cx + 7
        d.ellipse((cap_l, top - 3, cap_r, top + 8), fill=cap, outline=cap_b)
        d.rectangle((cap_l - 6, top + 4, cap_l + 2, top + 8), fill=cap_b)
        # Compact olive ruck overlapping the jacket, not a floating oval.
        pack = (40, 46, 28, 255)
        pack_b = (24, 28, 16, 255)
        bx = min(max(torso_back_x(img) - 6, cx + 10), CW - 10)
        d.ellipse((bx, 68, bx + 8, 80), fill=pack_b)
        d.ellipse((bx + 1, 69, bx + 7, 79), fill=pack)
        d.line((cx + 6, 52, bx + 3, 68), fill=pack_b, width=1)
        return np.array(out, dtype=np.uint8)
    prone = prone_head(img)
    if prone is None:
        return img
    cx, cy, _x0, y0 = prone
    d.ellipse((cx - 7, y0 - 1, cx + 6, y0 + 8), fill=cap, outline=cap_b)
    d.rectangle((cx - 12, y0 + 3, cx - 4, y0 + 7), fill=cap_b)
    d.rounded_rectangle((cx + 18, cy - 2, cx + 30, cy + 12), radius=2, fill=pack, outline=pack_b)
    return np.array(out, dtype=np.uint8)


def stamp_mike(img: np.ndarray) -> np.ndarray:
    """Short beard by darkening existing jaw pixels — never stamp into empty space."""
    head = head_anchor(img)
    if head is None:
        return img
    cx, _top, _left, _right = head
    out = img.copy()
    y0, y1 = 34, 46
    x0, x1 = max(0, cx - 7), min(CW, cx + 8)
    for y in range(y0, y1):
        for x in range(x0, x1):
            r, g, b, a = (int(out[y, x, 0]), int(out[y, x, 1]), int(out[y, x, 2]), int(out[y, x, 3]))
            if a < 80:
                continue
            if max(r, g, b) < 48:
                continue
            out[y, x, 0] = int(r * 0.52)
            out[y, x, 1] = int(g * 0.48)
            out[y, x, 2] = int(b * 0.45)
            out[y, x, 3] = 255
    return out


def recolor_arm(src: Image.Image, jacket_hsv: tuple[float, float, float]) -> Image.Image:
    arr = np.array(src.convert("RGBA"), dtype=np.uint8)
    th, ts, tv = jacket_hsv
    h, w = arr.shape[0], arr.shape[1]
    for y in range(h):
        for x in range(w):
            r, g, b, a = (int(arr[y, x, 0]), int(arr[y, x, 1]), int(arr[y, x, 2]), int(arr[y, x, 3]))
            if a < 16:
                continue
            hh, ss, vv = rgb_hsv(r, g, b)
            skin = (hh < 0.12 or hh > 0.92) and ss > 0.18 and vv > 0.28 and r > b + 18
            if skin:
                continue
            ns = min(1.0, ss * 0.55 + ts * 0.45)
            nv = min(1.0, vv * (0.55 + tv))
            rr, gg, bb = hsv_rgb(th, ns, nv)
            arr[y, x, 0] = rr
            arr[y, x, 1] = gg
            arr[y, x, 2] = bb
            if a >= 80:
                arr[y, x, 3] = 255
    return Image.fromarray(arr, "RGBA")


def _median_rgb(pixels: list[tuple[int, int, int]], fallback: tuple[int, int, int]) -> tuple[int, int, int]:
    if not pixels:
        return fallback
    arr = np.array(pixels, dtype=np.float32)
    return tuple(int(round(v)) for v in np.median(arr, axis=0))


def sample_jacket_and_skin(cell_img: np.ndarray) -> tuple[tuple[int, int, int], tuple[int, int, int]]:
    """Median jacket (torso) and skin (face/hand) from a 160px idle cell."""
    jacket: list[tuple[int, int, int]] = []
    skin: list[tuple[int, int, int]] = []
    for y in range(CH):
        for x in range(CW):
            r, g, b, a = (
                int(cell_img[y, x, 0]),
                int(cell_img[y, x, 1]),
                int(cell_img[y, x, 2]),
                int(cell_img[y, x, 3]),
            )
            kind = classify_px(r, g, b, a, y, x)
            if kind == "skin":
                skin.append((r, g, b))
            elif kind == "jacket":
                jacket.append((r, g, b))
    return _median_rgb(jacket, (102, 78, 56)), _median_rgb(skin, (172, 122, 92))


def recolor_arm_from_body(
    src: Image.Image,
    jacket_rgb: tuple[int, int, int],
    skin_rgb: tuple[int, int, int],
) -> Image.Image:
    """Retint the shared Caleb sleeve/hand so it matches a variant's shirt + skin.

    Geometry (pivot 72,24 / palm 34,25 / 96×56) is unchanged — future characters
    are an art swap of this same layout.
    """
    arr = np.array(src.convert("RGBA"), dtype=np.uint8)
    jh, js, jv = rgb_hsv(*jacket_rgb)
    sh, ss, sv = rgb_hsv(*skin_rgb)
    h, w = arr.shape[0], arr.shape[1]
    for y in range(h):
        for x in range(w):
            r, g, b, a = (int(arr[y, x, 0]), int(arr[y, x, 1]), int(arr[y, x, 2]), int(arr[y, x, 3]))
            if a < 16:
                continue
            hh, ss0, vv = rgb_hsv(r, g, b)
            if max(r, g, b) < 40 or vv < 0.12:
                continue
            # Shared 96×56 layout: palm at (34, 25), sleeve to the right.
            # Warm plaid on the sleeve must NOT count as skin or Mike's
            # overlay keeps Caleb-brown stripes instead of blue flannel.
            in_hand = x < 42
            is_skin = (
                in_hand
                and (hh < 0.12 or hh > 0.92)
                and ss0 > 0.18
                and vv > 0.28
                and r > b + 18
            )
            if is_skin:
                shade = max(0.72, min(1.10, vv / 0.62))
                rr, gg, bb = hsv_rgb(sh, min(1.0, ss * 0.90 + ss0 * 0.10), min(1.0, sv * shade))
            else:
                ns = min(1.0, js * 0.85 + ss0 * 0.15)
                nv = min(1.0, max(0.08, jv * 0.55 + vv * 0.45))
                nh = jh
                rr, gg, bb = hsv_rgb(nh, ns, nv)
            arr[y, x, 0] = rr
            arr[y, x, 1] = gg
            arr[y, x, 2] = bb
            if a >= 80:
                arr[y, x, 3] = 255
    return Image.fromarray(drop_chroma_magenta(arr), "RGBA")


def write_import_if_missing(path: Path, uid: str) -> None:
    dest = path.with_suffix(path.suffix + ".import")
    if dest.exists():
        return
    dest.write_text(
        "\n".join(
            [
                "[remap]",
                "",
                'importer="texture"',
                'type="CompressedTexture2D"',
                f'uid="{uid}"',
                f'path="res://.godot/imported/{path.name}-{uid.split("://")[-1][:8]}.ctex"',
                "metadata={",
                '"vram_texture": false',
                "}",
                "",
                "[deps]",
                "",
                f'source_file="res://assets/sprites/survivors/{path.name}"',
                f'dest_files=["res://.godot/imported/{path.name}-{uid.split("://")[-1][:8]}.ctex"]',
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
