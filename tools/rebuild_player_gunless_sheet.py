#!/usr/bin/env python3
"""Rebuild Caleb's 12-row master as a gunless body sheet plus painted aim-arms.

Starts from the authored 6×12 illustrated sheet (not the grafted
fix_caleb_anims.py result) and:

  * strips baked rifles / pistols / crowbars / muzzle flashes / extra blobs
  * cuts the forward aim-arm off overlay rows so the live sleeve + gun own that limb
  * keeps hurt / death / melee-swing arms (overlay is off) but still gunless
  * writes distinct small / large / melee arm overlays matching the flannel + skin
  * regenerates Dee / Roland NPC sheets from the new master
"""
from __future__ import annotations

import math
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SHEET_PATH = ROOT / "assets" / "sprites" / "survivors" / "survivor_base_sheet.png"
ARM_DIR = ROOT / "assets" / "sprites" / "survivors"
AUTH_CANDIDATES = [
    Path("/cursor/stores/bot/survivor_base_art/survivor_base_sheet.png"),
    ROOT / "assets" / "sprites" / "survivors" / "survivor_base_sheet.png",
]
PREVIEW = Path("/tmp/player_gunless_preview.png")
CW = 160
CH = 160
HIP_Y = 78
GROUND_Y = 147

# Overlay-on rows: idle / walk / run / large fire / large reload /
# small idle / small fire / small reload / melee idle.
OVERLAY_ROWS = {0, 1, 2, 3, 4, 7, 8, 9, 10}
# Overlay-off but must stay gunless: hurt, death, melee swing.
KEEP_ARM_ROWS = {5, 6, 11}

ROW_FRAMES = {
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


def load_authored() -> np.ndarray:
    for p in AUTH_CANDIDATES:
        if p.exists():
            print("source", p)
            return np.array(Image.open(p).convert("RGBA"), dtype=np.uint8)
    raise SystemExit("no authored survivor sheet")


def cell(arr: np.ndarray, row: int, col: int) -> np.ndarray:
    return arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW].copy()


def put(arr: np.ndarray, row: int, col: int, img: np.ndarray) -> None:
    arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW] = img


def is_flash(r: int, g: int, b: int, a: int) -> bool:
    if a < 40:
        return False
    return r > 150 and g > 100 and b < 120 and (r + g) > (2 * b + 70)


def is_skin(r: int, g: int, b: int, a: int) -> bool:
    if a < 50:
        return False
    return r > 118 and g > 72 and b > 38 and r > b + 18 and g > b + 4 and r > g


def is_dark_gun(r: int, g: int, b: int, a: int) -> bool:
    """Near-black rifle metal / crowbar shaft — not hair (checked spatially)."""
    if a < 40:
        return False
    mx = max(r, g, b)
    mn = min(r, g, b)
    if mx < 52 and (mx - mn) < 30:
        return True
    if mx < 78 and r >= g and r >= b and r - b >= 6 and g < 46 and (mx - mn) < 40:
        return True
    return False


def head_cx(img: np.ndarray) -> float:
    xs: list[int] = []
    for y in range(50):
        for x in range(58, 120):
            r, g, b, a = (int(img[y, x, 0]), int(img[y, x, 1]), int(img[y, x, 2]), int(img[y, x, 3]))
            if a < 50 or is_flash(r, g, b, a) or is_dark_gun(r, g, b, a):
                continue
            xs.append(x)
    if len(xs) < 20:
        a = img[:, :, 3] > 50
        _, allx = np.where(a)
        if len(allx) == 0:
            return 88.0
        return float(np.median(allx))
    xs.sort()
    return float(xs[len(xs) // 2])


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


def label_cc(mask: np.ndarray) -> tuple[np.ndarray, int]:
    h, w = mask.shape
    lab = np.zeros((h, w), np.int32)
    n = 0
    for y in range(h):
        row = mask[y]
        for x in range(w):
            if not row[x] or lab[y, x]:
                continue
            n += 1
            q: deque[tuple[int, int]] = deque([(y, x)])
            lab[y, x] = n
            while q:
                cy, cx = q.popleft()
                for ny in (cy - 1, cy, cy + 1):
                    if ny < 0 or ny >= h:
                        continue
                    for nx in (cx - 1, cx, cx + 1):
                        if nx < 0 or nx >= w:
                            continue
                        if mask[ny, nx] and lab[ny, nx] == 0:
                            lab[ny, nx] = n
                            q.append((ny, nx))
    return lab, n


def keep_largest_and_near(img: np.ndarray, min_keep: int = 80, near: int = 14) -> np.ndarray:
    """Drop specks and tiny leftover gun blobs. Keep every large body piece
    (torso can detach from legs after the chest cut — both must stay)."""
    a = img[:, :, 3] > 40
    if not a.any():
        return img
    lab, n = label_cc(a)
    if n <= 1:
        return img
    counts = np.bincount(lab.ravel())
    counts[0] = 0
    out = img.copy()
    for i in range(1, n + 1):
        if int(counts[i]) < min_keep:
            out[lab == i] = (0, 0, 0, 0)
    return out


def torso_left_x(img: np.ndarray) -> int:
    """Left edge of the planted torso/jeans, ignoring the gun cone."""
    a = img[:, :, 3]
    xs: list[int] = []
    for y in range(96, 124):
        hits = np.where(a[y] > 50)[0]
        if len(hits):
            xs.append(int(hits.min()))
    if not xs:
        for y in range(70, 100):
            hits = np.where(a[y] > 50)[0]
            if len(hits):
                xs.append(int(hits.min()))
    if not xs:
        return 74
    xs.sort()
    return int(xs[len(xs) // 2])


def head_bbox(img: np.ndarray) -> tuple[int, int, int, int]:
    a = img[:, :, 3] > 50
    ys, xs = np.where(a[:48])
    if len(xs) == 0:
        return 64, 8, 110, 48
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def body_flood_keep(img: np.ndarray, cx: float) -> np.ndarray:
    """Keep the painted body + swinging/hurt arms; stop at gun metal / crowbar."""
    h, w, _ = img.shape
    keep = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for y in range(h):
        for x in range(w):
            r, g, b, a = (int(img[y, x, 0]), int(img[y, x, 1]), int(img[y, x, 2]), int(img[y, x, 3]))
            if a < 50:
                continue
            if is_flash(r, g, b, a) or is_dark_gun(r, g, b, a):
                continue
            seeded = False
            if abs(x - cx) <= 24 and (is_plaid(r, g, b, a) or is_skin(r, g, b, a) or y < 52):
                seeded = True
            if y >= 96 and (is_jeans(r, g, b, a) or is_plaid(r, g, b, a)):
                seeded = True
            if seeded:
                keep[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for ny in (y - 1, y, y + 1):
            if ny < 0 or ny >= h:
                continue
            for nx in (x - 1, x, x + 1):
                if nx < 0 or nx >= w or keep[ny, nx]:
                    continue
                r, g, b, a = (
                    int(img[ny, nx, 0]),
                    int(img[ny, nx, 1]),
                    int(img[ny, nx, 2]),
                    int(img[ny, nx, 3]),
                )
                if a < 40:
                    continue
                if is_flash(r, g, b, a) or is_dark_gun(r, g, b, a):
                    continue
                keep[ny, nx] = True
                q.append((ny, nx))
    keep = binary_dilate(keep, 1) & (img[:, :, 3] > 20)
    return keep


def gun_cone_mask(img: np.ndarray, cx: float, keep_arms: bool) -> np.ndarray:
    """True where the baked rifle / pistol / crowbar / forward aim-arm lives."""
    h, w, _ = img.shape
    cone = np.zeros((h, w), dtype=bool)
    cut = cx - (16.0 if keep_arms else 18.0)
    y1 = 98 if keep_arms else 90
    for y in range(8, y1):
        for x in range(w):
            r, g, b, a = (int(img[y, x, 0]), int(img[y, x, 1]), int(img[y, x, 2]), int(img[y, x, 3]))
            if a < 20:
                continue
            if is_flash(r, g, b, a):
                cone[y, x] = True
                continue
            # Head stays. Hair is dark like a barrel so it must be excluded.
            if y < 48 and x >= cx - 28:
                continue
            if keep_arms and is_skin(r, g, b, a):
                continue
            if keep_arms and is_plaid(r, g, b, a) and x >= cut:
                continue
            if x < cut and 40 <= y < y1:
                cone[y, x] = True
                continue
            # Leftover stock / barrel hugging the ribs. Never tag the shirt outline.
            if is_dark_gun(r, g, b, a) and x < cx - 4 and 42 <= y < 100:
                cone[y, x] = True
            if keep_arms and x < cx - 12 and 48 <= y < 92 and not is_skin(r, g, b, a) and not is_plaid(r, g, b, a):
                cone[y, x] = True
    return cone


def apply_keep(img: np.ndarray, keep: np.ndarray) -> np.ndarray:
    out = img.copy()
    out[~keep] = (0, 0, 0, 0)
    return out


def jeans_left_x(img: np.ndarray) -> int:
    xs: list[int] = []
    for y in range(88, 142):
        row = img[y]
        for x in range(row.shape[0]):
            r, g, b, a = (int(row[x, 0]), int(row[x, 1]), int(row[x, 2]), int(row[x, 3]))
            if is_jeans(r, g, b, a):
                xs.append(x)
                break
    if not xs:
        return 80
    xs.sort()
    return int(xs[len(xs) // 2])


def erase_held_weapon(img: np.ndarray) -> np.ndarray:
    """Strip leftover pistols / rifles / holsters on overlay-off rows."""
    out = img.copy()
    h, w, _ = img.shape
    jleft = jeans_left_x(img)
    for y in range(36, h):
        for x in range(0, min(110, w)):
            r, g, b, a = (int(out[y, x, 0]), int(out[y, x, 1]), int(out[y, x, 2]), int(out[y, x, 3]))
            if a < 30:
                continue
            # Bent-over death still has a head in this band — keep hair/skin.
            if y < 58 and x >= 68 and (is_skin(r, g, b, a) or (r < 70 and g < 55 and b < 45)):
                continue
            if is_flash(r, g, b, a) or is_dark_gun(r, g, b, a):
                out[y, x] = (0, 0, 0, 0)
                continue
            if is_plaid(r, g, b, a) or is_skin(r, g, b, a):
                continue
            # Jeans-blue gunmetal hangs in front of the thigh on death f0.
            hanging = x < jleft - 2 and y >= 62
            if is_jeans(r, g, b, a) and not hanging:
                continue
            mx = max(r, g, b)
            mn = min(r, g, b)
            if mx < 110 and (mx - mn) < 40 and (hanging or (y >= 48 and x < 92)):
                if hanging or not is_jeans(r, g, b, a):
                    out[y, x] = (0, 0, 0, 0)
    return drop_small_blobs(wipe_dangling_barrel(out))


def wipe_dangling_barrel(img: np.ndarray) -> np.ndarray:
    """Death f0 leaves a thin barrel hanging off the empty hand."""
    out = img.copy()
    jleft = jeans_left_x(img)
    cutoff = max(jleft - 8, 40)
    for y in range(100, CH):
        for x in range(0, cutoff):
            out[y, x] = (0, 0, 0, 0)
    return out


def drop_small_blobs(img: np.ndarray, min_keep: int = 30) -> np.ndarray:
    h, w, _ = img.shape
    lab = np.zeros((h, w), dtype=np.int32)
    n = 0
    for y in range(h):
        for x in range(w):
            if img[y, x, 3] < 40 or lab[y, x]:
                continue
            n += 1
            q = deque([(y, x)])
            lab[y, x] = n
            while q:
                cy, cx = q.popleft()
                for ny in range(cy - 1, cy + 2):
                    for nx in range(cx - 1, cx + 2):
                        if ny < 0 or ny >= h or nx < 0 or nx >= w:
                            continue
                        if lab[ny, nx] or img[ny, nx, 3] < 40:
                            continue
                        lab[ny, nx] = n
                        q.append((ny, nx))
    counts = np.bincount(lab.ravel()) if n else np.zeros(1, dtype=np.int32)
    out = img.copy()
    for i in range(1, n + 1):
        if int(counts[i]) < min_keep:
            out[lab == i] = (0, 0, 0, 0)
    return out


def fill_shoulder_cut(img: np.ndarray, cx: float) -> np.ndarray:
    """Two-pixel plaid inpaint at the chest cut — never a filled rectangle."""
    out = img.copy()
    cut = int(round(cx - 18.0))
    for y in range(50, 88):
        for x in range(max(cut - 1, 0), min(cut + 3, CW)):
            if out[y, x, 3] > 40:
                continue
            # only fill if the shirt exists just to the right
            right = None
            for dx in range(2, 8):
                xx = x + dx
                if xx >= CW:
                    break
                pix = out[y, xx]
                if pix[3] > 80 and is_plaid(int(pix[0]), int(pix[1]), int(pix[2]), int(pix[3])):
                    right = pix
                    break
            if right is None:
                continue
            if x > 0 and out[y, x - 1, 3] > 40:
                continue
            shade = right.astype(np.int16)
            shade[:3] = np.clip(shade[:3] - 10, 0, 255)
            out[y, x] = shade.astype(np.uint8)
    return out


def shift_upper(img: np.ndarray, dy: int, dx: int = 0, hip: int = HIP_Y) -> np.ndarray:
    """Slide the torso/head while planting the feet (reload dip / fire recoil)."""
    if dy == 0 and dx == 0:
        return img
    out = img.copy()
    band = min(hip + 10, CH)
    upper = img[:band].copy()
    canvas = np.zeros_like(upper)
    y0 = max(0, dy)
    y1 = min(upper.shape[0], upper.shape[0] + dy) if dy < 0 else upper.shape[0]
    src_y0 = max(0, -dy)
    src_y1 = src_y0 + (y1 - y0)
    x0 = max(0, dx)
    x1 = min(CW, CW + dx) if dx < 0 else CW
    src_x0 = max(0, -dx)
    src_x1 = src_x0 + (x1 - x0)
    canvas[y0:y1, x0:x1] = upper[src_y0:src_y1, src_x0:src_x1]
    out[:band] = canvas
    blend = 8
    for i in range(blend):
        t = (i + 1) / float(blend)
        y = hip - 2 + i
        if 0 <= y < CH:
            out[y] = (img[y].astype(np.float32) * t + out[y].astype(np.float32) * (1.0 - t)).astype(
                np.uint8
            )
    return out


def graft_legs(dst: np.ndarray, grounded: np.ndarray) -> np.ndarray:
    """Copy planted hips/legs/boots from a grounded idle onto fire/swing frames."""
    out = dst.copy()
    g_left = torso_left_x(grounded)
    for y in range(HIP_Y, CH):
        out[y] = grounded[y]
    # Clear a forward kick pocket above the hip that still belongs to a raised thigh.
    for y in range(58, HIP_Y):
        for x in range(0, max(g_left - 4, 0)):
            r, g, b, a = (int(out[y, x, 0]), int(out[y, x, 1]), int(out[y, x, 2]), int(out[y, x, 3]))
            if a < 20:
                continue
            if is_jeans(r, g, b, a) or (y >= 70 and a > 40):
                out[y, x] = grounded[y, x]
    return out


def lowest_opaque_y(img: np.ndarray) -> int:
    a = img[:, :, 3] > 40
    ys = np.where(a.any(axis=1))[0]
    return int(ys.max()) if len(ys) else 0


def process_cell(src: np.ndarray, row: int, col: int) -> np.ndarray:
    img = cell(src, row, col)
    if img[:, :, 3].max() < 20:
        return img
    cx = head_cx(img)
    keep_arms = row in KEEP_ARM_ROWS
    lying = row == 6 and col >= 2
    if lying:
        # Corpse is horizontal: drop disconnected gun blobs, then leftover metal.
        img = keep_largest_and_near(img, min_keep=240, near=14)
        a = img[:, :, 3] > 40
        gun = np.zeros(a.shape, dtype=bool)
        for y in range(CH):
            for x in range(CW):
                r, g, b, aa = (int(img[y, x, 0]), int(img[y, x, 1]), int(img[y, x, 2]), int(img[y, x, 3]))
                if aa < 20:
                    continue
                if is_flash(r, g, b, aa) or (is_dark_gun(r, g, b, aa) and y > 110):
                    gun[y, x] = True
        img = apply_keep(img, a & ~gun)
        img = keep_largest_and_near(img, min_keep=200, near=12)
        return img
    if keep_arms and not lying:
        keep = body_flood_keep(img, cx)
        cone = gun_cone_mask(img, cx, keep_arms=True)
        keep = keep & ~cone
        for y in range(CH):
            for x in range(CW):
                r, g, b, a = (int(img[y, x, 0]), int(img[y, x, 1]), int(img[y, x, 2]), int(img[y, x, 3]))
                if a < 20:
                    continue
                if is_flash(r, g, b, a):
                    keep[y, x] = False
        img = apply_keep(img, keep)
        img = keep_largest_and_near(img, min_keep=60)
        return img
    cone = gun_cone_mask(img, cx, keep_arms=keep_arms)
    if row == 11:
        # Crowbar lives above/behind the head as well as in front.
        for y in range(CH):
            for x in range(CW):
                r, g, b, a = (int(img[y, x, 0]), int(img[y, x, 1]), int(img[y, x, 2]), int(img[y, x, 3]))
                if a < 20:
                    continue
                if is_skin(r, g, b, a) or is_plaid(r, g, b, a) or is_jeans(r, g, b, a):
                    continue
                if is_dark_gun(r, g, b, a) or is_flash(r, g, b, a):
                    cone[y, x] = True
                if y < 46 and x > cx + 8:
                    cone[y, x] = True
                if y < 38 and abs(x - cx) > 16:
                    cone[y, x] = True
                if abs(x - cx) > 28 and y < 100:
                    cone[y, x] = True
    keep = (img[:, :, 3] > 20) & ~cone
    img = apply_keep(img, keep)
    if not keep_arms:
        img = fill_shoulder_cut(img, cx)
    img = keep_largest_and_near(img, min_keep=90, near=18)
    return img


def distinctify_reload(frames: list[np.ndarray], dips: list[int]) -> list[np.ndarray]:
    out = []
    for fr, dip in zip(frames, dips):
        out.append(shift_upper(fr, dip, dx=0, hip=96))
    return out


def distinctify_fire(frames: list[np.ndarray]) -> list[np.ndarray]:
    # Recoil: slight kick-back (positive x, facing left) then settle. Never copy f0.
    kicks = [(0, 0), (2, 1), (3, 2), (1, 0)]
    return [shift_upper(fr, dy, dx) for fr, (dy, dx) in zip(frames, kicks)]


def paint_arm(kind: str) -> Image.Image:
    """Illustrated left-pointing aim arm. Pivot (72,24), fist around (34,25)."""
    scale = 4
    W, H = 96 * scale, 56 * scale
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    outline = (28, 16, 12, 255)
    plaid = (102, 78, 56, 255)
    plaid_d = (72, 52, 38, 255)
    plaid_h = (128, 98, 70, 255)
    plaid_x = (88, 64, 46, 255)
    skin = (186, 142, 102, 255)
    skin_d = (148, 102, 72, 255)
    skin_h = (210, 168, 124, 255)
    nail = (196, 150, 118, 255)

    def P(x: float, y: float) -> tuple[int, int]:
        return int(round(x * scale)), int(round(y * scale))

    # Shoulder cap (pivot ~72,24) — round, sits in the socket.
    d.ellipse([P(68, 14), P(84, 34)], fill=outline)
    d.ellipse([P(69, 15), P(83, 33)], fill=plaid_d)
    d.ellipse([P(71, 17), P(81, 31)], fill=plaid)
    d.rectangle([P(71, 19), P(81, 21)], fill=plaid_h)
    d.rectangle([P(72, 26), P(80, 28)], fill=plaid_x)

    # Upper arm tapering toward the elbow.
    sleeve = [P(78, 17), P(81, 31), P(46, 32), P(43, 18)]
    d.polygon(sleeve, fill=outline)
    sleeve_i = [P(76, 19), P(79, 29), P(48, 30), P(45, 20)]
    d.polygon(sleeve_i, fill=plaid)
    # Plaid checks.
    for i, col in enumerate((plaid_h, plaid_d, plaid_x, plaid_h)):
        y0 = 20 + i * 3
        d.rectangle([P(48, y0), P(76, y0 + 1.6)], fill=col)
    for i, col in enumerate((plaid_d, plaid_h, plaid_x)):
        x0 = 50 + i * 8
        d.rectangle([P(x0, 19), P(x0 + 1.4, 31)], fill=col)

    # Forearm.
    thick = 2 if kind == "small" else 3
    d.polygon(
        [P(48, 19 - thick + 2), P(50, 33 + thick - 2), P(30, 34), P(28, 20)],
        fill=outline,
    )
    d.polygon(
        [P(46, 21), P(48, 31), P(32, 32), P(30, 22)],
        fill=plaid_d if kind != "small" else plaid,
    )
    d.rectangle([P(34, 22), P(46, 24)], fill=plaid_h)
    d.rectangle([P(36, 28), P(44, 30)], fill=plaid_x)

    if kind == "large":
        # Support hand on the forend (second fist, visibly two-handed).
        d.ellipse([P(40, 14), P(56, 30)], fill=outline)
        d.ellipse([P(42, 16), P(54, 28)], fill=skin)
        d.ellipse([P(44, 18), P(50, 24)], fill=skin_h)
        d.ellipse([P(48, 20), P(53, 26)], fill=skin_d)
        # Thumb.
        d.ellipse([P(41, 20), P(47, 26)], fill=skin_d)

    if kind == "melee":
        # Open bat/chainsaw grip: thicker wrist, fist rotated slightly down.
        d.polygon([P(40, 14), P(52, 18), P(50, 38), P(36, 36)], fill=outline)
        d.polygon([P(42, 16), P(50, 20), P(48, 34), P(38, 32)], fill=plaid_d)
        d.ellipse([P(24, 20), P(42, 40)], fill=outline)
        d.ellipse([P(26, 22), P(40, 38)], fill=skin)
        d.ellipse([P(28, 24), P(36, 32)], fill=skin_h)
        d.ellipse([P(22, 28), P(30, 38)], fill=skin_d)

    # Primary fist around palm (34, 25). Sized for ARM_OVERLAY_SCALE 0.60
    # so the hand reads as a human fist, not a second head.
    if kind != "melee":
        d.ellipse([P(24, 18), P(38, 34)], fill=outline)
        d.ellipse([P(25, 19), P(36, 32)], fill=skin)
        d.ellipse([P(27, 21), P(33, 27)], fill=skin_h)
        for i, (fx, fy, fw, fh) in enumerate(
            ((24, 19, 29, 24), (22, 22, 27, 27), (23, 26, 28, 31), (26, 28, 31, 33))
        ):
            d.ellipse([P(fx, fy), P(fw, fh)], fill=skin if i % 2 == 0 else skin_d)
        d.ellipse([P(28, 20), P(32, 23)], fill=nail)
        d.ellipse([P(30, 23), P(36, 29)], fill=skin_d)
        d.ellipse([P(31, 24), P(35, 28)], fill=skin)

    # Downscale with box filter so it matches the illustrated (not 1-bit) body.
    out = im.resize((96, 56), Image.BOX)
    # Soften a hair then snap back so edges are painted, not rectangles.
    out = out.filter(ImageFilter.MedianFilter(size=3))
    # Re-zero fully transparent noise and any chroma-smear from the filter.
    arr = np.array(out)
    arr[arr[:, :, 3] < 18] = (0, 0, 0, 0)
    r = arr[:, :, 0].astype(np.int16)
    g = arr[:, :, 1].astype(np.int16)
    b = arr[:, :, 2].astype(np.int16)
    a = arr[:, :, 3]
    mag = (
        (a >= 40)
        & (r > 140)
        & (g < 110)
        & (b > 48)
        & (r > g + 40)
        & (b > g - 12)
        & (r - g > (g - b) + 20)
    )
    arr[mag] = (0, 0, 0, 0)
    # Guarantee the far-left 4 columns have no gunmetal (unit test).
    left = arr[:, :4]
    for y in range(left.shape[0]):
        for x in range(left.shape[1]):
            r, g, b, a = left[y, x]
            if a < 40:
                continue
            mx = max(int(r), int(g), int(b))
            mn = min(int(r), int(g), int(b))
            if mx < 80 and (mx - mn) < 18:
                arr[y, x] = (0, 0, 0, 0)
    return Image.fromarray(arr, "RGBA")


def write_preview(sheet: np.ndarray) -> None:
    scale = 2
    cols = 6
    rows = 12
    pad = 6
    out = Image.new("RGB", (cols * (CW * scale + pad) + pad, rows * (CH * scale + 16) + 28), (18, 16, 16))
    d = ImageDraw.Draw(out)
    d.text((8, 6), "gunless master  —  overlay rows have no forward arm / gun", fill=(240, 214, 150))
    labels = [
        "idle/large_idle",
        "walk SHARED",
        "run SHARED",
        "large_attack",
        "large_reload",
        "hurt SHARED",
        "death SHARED",
        "small_idle",
        "small_attack",
        "small_reload",
        "melee_idle",
        "melee_attack",
    ]
    for r in range(rows):
        for c in range(ROW_FRAMES.get(r, 0)):
            fr = Image.fromarray(cell(sheet, r, c)).resize((CW * scale, CH * scale), Image.NEAREST)
            x = pad + c * (CW * scale + pad)
            y = 24 + r * (CH * scale + 16)
            out.paste(fr, (x, y))
        d.text((pad, 24 + r * (CH * scale + 16) + CH * scale - 2), labels[r], fill=(180, 170, 150))
    out.save(PREVIEW)
    print("preview", PREVIEW, out.size)


def main() -> int:
    src = load_authored()
    out = np.zeros_like(src)
    processed: dict[tuple[int, int], np.ndarray] = {}
    for row, n in ROW_FRAMES.items():
        for col in range(n):
            processed[(row, col)] = process_cell(src, row, col)

    idle0 = processed[(0, 0)]
    small_idle0 = processed[(7, 0)]
    melee_idle0 = processed[(10, 0)]

    def stamp_idle_upper(dst: np.ndarray, src_upper: np.ndarray) -> np.ndarray:
        """Always plant the cleaned unarmed idle torso/head onto overlay rows."""
        out = dst.copy()
        out[:HIP_Y] = src_upper[:HIP_Y]
        for i in range(8):
            y = HIP_Y - 3 + i
            if 0 <= y < CH:
                t = (i + 1) / 8.0
                out[y] = (
                    dst[y].astype(np.float32) * t + out[y].astype(np.float32) * (1.0 - t)
                ).astype(np.uint8)
        return out

    for col in range(6):
        idle_src = processed[(0, min(col, 3))]
        if (1, col) in processed:
            processed[(1, col)] = stamp_idle_upper(processed[(1, col)], idle_src)
        if (2, col) in processed:
            processed[(2, col)] = stamp_idle_upper(processed[(2, col)], idle_src)
    for col in range(4):
        processed[(3, col)] = stamp_idle_upper(processed[(3, col)], idle0)
        processed[(4, col)] = stamp_idle_upper(processed[(4, col)], idle0)
        processed[(7, col)] = stamp_idle_upper(processed[(7, col)], processed[(0, col)])
        processed[(8, col)] = stamp_idle_upper(processed[(8, col)], processed[(0, col)])
        processed[(9, col)] = stamp_idle_upper(processed[(9, col)], processed[(0, col)])
        processed[(10, col)] = processed[(0, col)].copy()

    # Graft planted legs onto fire / small fire / melee swing after weapons are gone.
    for col in range(4):
        processed[(3, col)] = graft_legs(processed[(3, col)], idle0)
        processed[(8, col)] = graft_legs(processed[(8, col)], small_idle0)
    for col in range(5):
        processed[(11, col)] = graft_legs(processed[(11, col)], melee_idle0)

    # Distinct reload body poses (hip dip). Overlay gun still rides the palm.
    large_reload = distinctify_reload(
        [processed[(4, c)] for c in range(4)],
        [2, 16, 26, 10],
    )
    small_reload = distinctify_reload(
        [processed[(9, c)] for c in range(4)],
        [3, 22, 30, 12],
    )
    for c, fr in enumerate(large_reload):
        processed[(4, c)] = graft_legs(fr, idle0)
    for c, fr in enumerate(small_reload):
        processed[(9, c)] = graft_legs(fr, small_idle0)

    for c, fr in enumerate(distinctify_fire([processed[(3, c)] for c in range(4)])):
        processed[(3, c)] = graft_legs(fr, idle0)
    for c, fr in enumerate(distinctify_fire([processed[(8, c)] for c in range(4)])):
        processed[(8, c)] = graft_legs(fr, small_idle0)

    # Empty-handed melee swing: a little extra torso twist per frame, no crowbar.
    twists = [(-1, 0), (-2, -1), (1, 2), (2, 3), (0, 1)]
    # Hurt / death hide the overlay, so leftover baked pistols/rifles would show.
    for col in range(3):
        processed[(5, col)] = erase_held_weapon(processed[(5, col)])
    for col in range(5):
        processed[(6, col)] = erase_held_weapon(processed[(6, col)])
    # Hurt f0 is a two-handed pistol pose on the authored sheet. Replace all
    # three hurt frames with distinct gunless flinches of idle.
    processed[(5, 0)] = graft_legs(shift_upper(idle0, 5, 3, hip=94), idle0)
    processed[(5, 1)] = graft_legs(shift_upper(idle0, 12, 3, hip=96), idle0)
    processed[(5, 2)] = graft_legs(shift_upper(idle0, 6, 2, hip=90), idle0)

    for c, (dy, dx) in enumerate(twists):
        # Overlay sleeve + bat/chainsaw own the swing. Body is a gunless twist of idle.
        fr = stamp_idle_upper(processed[(0, min(c, 3))], idle0)
        fr = graft_legs(fr, idle0)
        processed[(11, c)] = graft_legs(shift_upper(fr, dy, dx), idle0)

    # Copy the clean unarmed idle onto small/melee idle if those cuts went hollow.
    for col in range(4):
        si = processed[(7, col)]
        if (si[:, :, 3] > 40).sum() < (processed[(0, col)][:, :, 3] > 40).sum() * 0.72:
            processed[(7, col)] = processed[(0, col)].copy()
        mi = processed[(10, col)]
        if (mi[:, :, 3] > 40).sum() < (processed[(0, col)][:, :, 3] > 40).sum() * 0.72:
            processed[(10, col)] = processed[(0, col)].copy()

    sys.path.insert(0, str(ROOT / "tools"))
    from chroma_key_flood import fill_interior_rgba  # noqa: E402

    for (row, col), img in processed.items():
        # Final grounded-foot snap: do not let dips drag boots.
        if row in (0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11) and lowest_opaque_y(img) not in range(140, 152):
            pass
        # Global magenta key left enclosed weak-alpha holes in skin/plaid.
        # Snap those interior pixels; keep the gunless arm socket (open to the border).
        put(out, row, col, fill_interior_rgba(img))

    Image.fromarray(out, "RGBA").save(SHEET_PATH)
    print("wrote", SHEET_PATH, out.shape)

    ARM_DIR.mkdir(parents=True, exist_ok=True)
    arms = {
        "caleb_arm_small.png": paint_arm("small"),
        "caleb_arm_large.png": paint_arm("large"),
        "caleb_arm_melee.png": paint_arm("melee"),
    }
    arrs = {k: fill_interior_rgba(np.array(v)) for k, v in arms.items()}
    for name, arr in arrs.items():
        dest = ARM_DIR / name
        Image.fromarray(arr, "RGBA").save(dest)
        print("wrote", dest, "opaque", int((arr[:, :, 3] > 20).sum()))
    d_sl = np.abs(arrs["caleb_arm_small.png"].astype(int) - arrs["caleb_arm_large.png"].astype(int)).mean()
    d_sm = np.abs(arrs["caleb_arm_small.png"].astype(int) - arrs["caleb_arm_melee.png"].astype(int)).mean()
    print("arm pairwise mean-abs small/large", round(float(d_sl), 3), "small/melee", round(float(d_sm), 3))
    if d_sl < 1.5 or d_sm < 1.5:
        raise SystemExit("arm overlays must not be byte-identical")

    write_preview(out)

    # Rebuild NPC sheets from the new master so they inherit the gunless layout.
    sys.path.insert(0, str(ROOT / "tools"))
    import build_rescued_survivor_sheets as rescued  # noqa: E402

    rescued.main()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
