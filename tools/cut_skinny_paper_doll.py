#!/usr/bin/env python3
"""Cut the default skinny zombie into clean paper-doll part textures.

Source: idle cell (head / torso / jeans waist), attack cell (whole arm),
authored skinny_zombie_leg_gib.png (jeans + sneaker). Every part is a
tight silhouette with a bold-ink outline, no background chunks, and a
few extra overlap pixels at joints so rotation never opens a seam.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / "assets/sprites/zombies/skinny_zombie_sheet.png"
LEG_GIB = ROOT / "assets/sprites/zombies/skinny_zombie_leg_gib.png"
OUT = ROOT / "assets/sprites/zombies/paper_doll"
PREVIEW = Path("/opt/cursor/artifacts/paper_doll_parts_preview.png")
ASSEMBLED = Path("/opt/cursor/artifacts/paper_doll_idle_assembled.png")

CELL_W, CELL_H, BASELINE, CX = 146, 128, 120, 73
STANDING = 96
LEG_PX = 46
ALPHA = 28

INK = (8, 6, 6, 255)
SKIN = (104, 78, 62, 255)
SKIN_D = (72, 50, 40, 255)
TANK = (176, 168, 152, 255)
JEANS = (62, 76, 86, 255)
JEANS_L = (88, 100, 108, 255)
JEANS_D = (42, 54, 62, 255)
SHOE = (214, 206, 194, 255)
BLOOD = (110, 22, 18, 255)
BLOOD_D = (52, 10, 10, 255)
BLOOD_L = (148, 36, 28, 255)


def load_rgba(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGBA"))


def cell(sheet: np.ndarray, row: int, col: int) -> np.ndarray:
    y0, x0 = row * CELL_H, col * CELL_W
    return sheet[y0 : y0 + CELL_H, x0 : x0 + CELL_W].copy()


def px(p: np.ndarray) -> tuple[int, int, int, int]:
    return int(p[0]), int(p[1]), int(p[2]), int(p[3])


def is_tank(p) -> bool:
    r, g, b, a = px(p)
    return a > ALPHA and r > 140 and g > 128 and b > 108 and abs(r - g) < 40


def is_jeans(p) -> bool:
    r, g, b, a = px(p)
    return a > ALPHA and g >= r + 2 and b >= r and r < 115 and g < 145 and (g + b) > 90


def is_shoe(p) -> bool:
    r, g, b, a = px(p)
    return a > ALPHA and r > 150 and g > 145 and b > 130 and abs(r - g) < 30


def is_ink(p) -> bool:
    r, g, b, a = px(p)
    return a > ALPHA and r + g + b < 90


def is_skin(p) -> bool:
    r, g, b, a = px(p)
    if a <= ALPHA or is_tank(p) or is_jeans(p) or is_shoe(p):
        return False
    return r >= g - 10 and r > 38 and r < 180 and g < 130 and b < 120


def bbox(img: np.ndarray, cut: int = ALPHA):
    ys, xs = np.where(img[:, :, 3] > cut)
    if ys.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def trim(img: np.ndarray, pad: int = 1) -> np.ndarray:
    bb = bbox(img)
    if bb is None:
        return img
    x0, y0, x1, y1 = bb
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(img.shape[1] - 1, x1 + pad)
    y1 = min(img.shape[0] - 1, y1 + pad)
    return img[y0 : y1 + 1, x0 : x1 + 1].copy()


def outline_opaque(img: np.ndarray) -> None:
    a = img[:, :, 3] > 40
    h, w = a.shape
    edge = np.zeros_like(a)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        shifted = np.zeros_like(a)
        ys = slice(max(0, dy), h + min(0, dy))
        xs = slice(max(0, dx), w + min(0, dx))
        dys = slice(max(0, -dy), h + min(0, -dy))
        dxs = slice(max(0, -dx), w + min(0, -dx))
        shifted[ys, xs] = a[dys, dxs]
        edge |= a & (~shifted)
    # Don't clobber already-inked interiors; only ring the silhouette.
    img[edge] = INK


def ellipse_cap(img: np.ndarray, cx: float, cy: float, rx: float, ry: float, fill, ink: bool = True) -> None:
    h, w = img.shape[:2]
    yy, xx = np.ogrid[:h, :w]
    m = ((xx - cx) / max(rx, 0.5)) ** 2 + ((yy - cy) / max(ry, 0.5)) ** 2 <= 1.0
    ring = ((xx - cx) / max(rx + 0.9, 0.8)) ** 2 + ((yy - cy) / max(ry + 0.9, 0.8)) ** 2 <= 1.0
    if ink:
        img[ring] = INK
    img[m] = fill


def composite(dst: np.ndarray, src: np.ndarray, x: int, y: int) -> None:
    h, w = src.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(dst.shape[1], x + w), min(dst.shape[0], y + h)
    if x1 <= x0 or y1 <= y0:
        return
    sx0, sy0 = x0 - x, y0 - y
    patch = src[sy0 : sy0 + (y1 - y0), sx0 : sx0 + (x1 - x0)]
    d = dst[y0:y1, x0:x1]
    a = patch[:, :, 3:4].astype(np.float32) / 255.0
    out = d.copy()
    out[:, :, :3] = (patch[:, :, :3] * a + d[:, :, :3] * (1.0 - a)).astype(np.uint8)
    out[:, :, 3] = np.maximum(d[:, :, 3], patch[:, :, 3])
    dst[y0:y1, x0:x1] = out


def rotate_nearest(img: np.ndarray, deg: float) -> np.ndarray:
    return np.array(Image.fromarray(img).rotate(deg, expand=True, resample=Image.Resampling.NEAREST))


def scale_to_long(img: np.ndarray, long_px: int) -> np.ndarray:
    h, w = img.shape[:2]
    cur = max(h, w)
    if cur <= 0:
        return img
    f = long_px / float(cur)
    nw, nh = max(1, int(round(w * f))), max(1, int(round(h * f)))
    return np.array(Image.fromarray(img).resize((nw, nh), Image.Resampling.NEAREST))


def tint(img: np.ndarray, mul: tuple[float, float, float]) -> np.ndarray:
    out = img.copy()
    a = out[:, :, 3] > 20
    for i, m in enumerate(mul):
        ch = out[:, :, i].astype(np.float32)
        ch[a] = np.clip(ch[a] * m, 0, 255)
        out[:, :, i] = ch.astype(np.uint8)
    return out


def drop_background_chunks(img: np.ndarray) -> np.ndarray:
    """Zero fully-transparent-adjacent brown specks that aren't ink/skin/cloth."""
    out = img.copy()
    h, w = out.shape[:2]
    a = out[:, :, 3] > ALPHA
    # Keep only pixels that match the character palette (or sit next to them).
    keep = np.zeros((h, w), dtype=bool)
    for y in range(h):
        for x in range(w):
            p = out[y, x]
            if not a[y, x]:
                continue
            keep[y, x] = is_ink(p) or is_skin(p) or is_tank(p) or is_jeans(p) or is_shoe(p) or (
                int(p[0]) > int(p[1]) + 18 and int(p[0]) > 50
            )  # blood
    out[~keep, 3] = 0
    return out


def cut_head(idle: np.ndarray) -> np.ndarray:
    part = idle.copy()
    part[47:, :, 3] = 0
    h, w = part.shape[:2]
    for y in range(h):
        for x in range(w):
            if is_tank(part[y, x]) or is_jeans(part[y, x]) or is_shoe(part[y, x]):
                part[y, x, 3] = 0
    part = drop_background_chunks(part)
    part = trim(part, 1)
    # Neck overlap pad tucked under the torso.
    hh, ww = part.shape[:2]
    ellipse_cap(part, ww * 0.62, hh - 0.4, 4.2, 2.4, SKIN)
    outline_opaque(part)
    return trim(part, 1)


def cut_torso(idle: np.ndarray) -> np.ndarray:
    part = idle.copy()
    part[:45, :, 3] = 0
    part[86:, :, 3] = 0
    part[:, :66, 3] = 0
    part[:, 82:, 3] = 0
    h, w = part.shape[:2]
    # Keep tank + jeans + ink + a little shoulder skin at the top.
    # Drop the hanging near-arm (skin column on the right) and far forearm.
    for y in range(h):
        for x in range(w):
            p = part[y, x]
            if p[3] <= ALPHA:
                continue
            keep = is_tank(p) or is_jeans(p) or is_ink(p)
            if y < 58:
                keep = keep or is_skin(p)
            if not keep:
                part[y, x, 3] = 0
    part = drop_background_chunks(part)
    part = trim(part, 1)
    hh, ww = part.shape[:2]
    # Hip overlap: extra jeans under the thighs (pad, don't overwrite folds).
    padded = np.zeros((hh + 4, ww + 2, 4), dtype=np.uint8)
    padded[:hh, 1 : 1 + ww] = part
    ellipse_cap(padded, (ww + 2) * 0.52, hh + 1.5, 6.4, 3.2, JEANS)
    ellipse_cap(padded, (ww + 2) * 0.52, hh + 0.4, 4.0, 1.6, JEANS_D, ink=False)
    # Shoulder overlap pads — arms tuck under these.
    ellipse_cap(padded, 3.5, 4.2, 3.4, 2.8, SKIN)
    ellipse_cap(padded, ww - 1.5, 4.6, 3.2, 2.6, SKIN)
    outline_opaque(padded)
    return trim(padded, 1)


def keep_component_from_left(img: np.ndarray) -> np.ndarray:
    """Keep the connected blob that owns the leftmost opaque pixels (the claws)."""
    h, w = img.shape[:2]
    a = img[:, :, 3] > ALPHA
    ys, xs = np.where(a)
    if xs.size == 0:
        return img
    minx = int(xs.min())
    seen = np.zeros((h, w), dtype=bool)
    stack = []
    for y, x in zip(ys.tolist(), xs.tolist()):
        if x <= minx + 2:
            seen[y, x] = True
            stack.append((y, x))
    while stack:
        y, x = stack.pop()
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and a[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True
                stack.append((ny, nx))
    out = img.copy()
    out[~seen, 3] = 0
    return out


def _band_width(img: np.ndarray, y0: int, y1: int) -> int:
    sl = img[max(0, y0) : max(y0 + 1, y1)]
    xs = np.where(sl[:, :, 3] > 40)[1]
    return (int(xs.max() - xs.min()) + 1) if xs.size else 0


def cut_arm(atk: np.ndarray) -> np.ndarray:
    part = atk.copy()
    # Forward reaching arm of attack_left lives in the left half.
    part[:, 72:, 3] = 0
    part[:28, :, 3] = 0
    part[90:, :, 3] = 0
    h, w = part.shape[:2]
    for y in range(h):
        for x in range(w):
            p = part[y, x]
            if p[3] <= ALPHA:
                continue
            if is_tank(p) or is_jeans(p) or is_shoe(p):
                part[y, x, 3] = 0
    part = drop_background_chunks(part)
    part = keep_component_from_left(part)
    part = trim(part, 1)
    # Reaching arm is diagonal; +48° puts the shoulder on top and claws at the bottom.
    part = rotate_nearest(part, 48)
    part = trim(part, 0)
    if part.shape[0] < part.shape[1] + 2:
        part = rotate_nearest(part, 90)
        part = trim(part, 0)
    hh = part.shape[0]
    tw = _band_width(part, 0, max(3, hh // 5))
    bw = _band_width(part, hh - max(3, hh // 5), hh)
    # Claws are the narrower, darker-tipped end — they belong at the bottom.
    if bw > tw + 1:
        part = part[::-1].copy()
    part = scale_to_long(part, 30)
    part = trim(part, 1)
    # Shoulder overlap pad tucked under the tank.
    hh, ww = part.shape[:2]
    padded = np.zeros((hh + 4, ww + 2, 4), dtype=np.uint8)
    padded[4:, 1 : 1 + ww] = part
    ellipse_cap(padded, (ww + 2) * 0.50, 4.0, 3.8, 3.0, SKIN)
    ellipse_cap(padded, (ww + 2) * 0.50, 4.6, 2.2, 1.6, SKIN_D, ink=False)
    outline_opaque(padded)
    return trim(padded, 1)


def cut_legs_from_gib() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    gib = load_rgba(LEG_GIB)
    # Authored gib is hip (left, ragged cut) → sneaker (right).
    # Rotate so hip is at the TOP.
    leg = rotate_nearest(gib, -90)
    leg = trim(leg, 1)
    # If the sneaker (bright) ended up on top, flip.
    top = leg[: max(3, leg.shape[0] // 6)]
    bot = leg[leg.shape[0] - max(3, leg.shape[0] // 6) :]
    def luma(sl):
        m = sl[:, :, 3] > 40
        if not m.any():
            return 0.0
        rgb = sl[:, :, :3][m].astype(np.float32)
        return float((0.3 * rgb[:, 0] + 0.59 * rgb[:, 1] + 0.11 * rgb[:, 2]).mean())

    if luma(top) > luma(bot) + 14:
        leg = leg[::-1].copy()
    leg = scale_to_long(leg, LEG_PX)
    leg = trim(leg, 1)
    outline_opaque(leg)
    leg = trim(leg, 1)
    h = leg.shape[0]
    # Knee sits just below the mid-thigh hole on the authored gib (~42%).
    knee = int(round(h * 0.40))
    overlap = 5
    thigh = leg.copy()
    shin = leg.copy()
    thigh[knee + overlap :, :, 3] = 0
    shin[: max(0, knee - overlap), :, 3] = 0
    thigh = trim(thigh, 0)
    shin = trim(shin, 0)
    # Repeat the hip/knee edge rows as hidden overlap instead of painting discs.
    thigh = _pad_rows(thigh, top=3, bot=2)
    shin = _pad_rows(shin, top=3, bot=0)
    outline_opaque(thigh)
    outline_opaque(shin)
    return trim(thigh, 1), trim(shin, 1), trim(leg, 1)


def _pad_rows(img: np.ndarray, top: int = 0, bot: int = 0) -> np.ndarray:
    h, w = img.shape[:2]
    out = np.zeros((h + top + bot, w, 4), dtype=np.uint8)
    out[top : top + h] = img
    if top and h:
        src = img[0]
        for i in range(top):
            row = src.copy()
            # Fade slightly so the tuck reads as overlap, not a second hem.
            row[:, 3] = (row[:, 3].astype(np.uint16) * (180 + i * 20) // 255).clip(0, 255).astype(np.uint8)
            out[top - 1 - i] = row
    if bot and h:
        src = img[h - 1]
        for i in range(bot):
            out[top + h + i] = src
    return out


def paint_blood_stump_on_leg(leg: np.ndarray) -> np.ndarray:
    """Bloody cut on the hip end of the whole-leg gib (same pixels as the rig)."""
    out = leg.copy()
    w = out.shape[1]
    ellipse_cap(out, w * 0.50, 2.2, 6.0, 3.4, BLOOD)
    ellipse_cap(out, w * 0.50, 2.6, 3.4, 1.8, BLOOD_D, ink=False)
    ellipse_cap(out, w * 0.38, 5.0, 1.4, 2.2, BLOOD, ink=False)
    ellipse_cap(out, w * 0.62, 4.4, 1.2, 1.8, BLOOD_L, ink=False)
    outline_opaque(out)
    return trim(out, 1)


def hip_stump() -> np.ndarray:
    """Short jeans remnant + bloody cut face (crawler trailing stump)."""
    img = np.zeros((16, 18, 4), dtype=np.uint8)
    ellipse_cap(img, 9, 10, 7.0, 5.4, JEANS)
    ellipse_cap(img, 9, 11, 4.4, 3.2, JEANS_D, ink=False)
    ellipse_cap(img, 9, 4.5, 6.2, 3.6, BLOOD)
    ellipse_cap(img, 9, 4.2, 3.0, 1.8, BLOOD_D, ink=False)
    ellipse_cap(img, 6.5, 7.5, 1.3, 2.0, BLOOD_L, ink=False)
    outline_opaque(img)
    return trim(img, 1)


def pivot_neck(img: np.ndarray) -> list[float]:
    bb = bbox(img)
    return [round(img.shape[1] * 0.62, 2), round(float(bb[3] - 1) if bb else img.shape[0] - 2, 2)]


def pivot_hip(img: np.ndarray) -> list[float]:
    bb = bbox(img)
    return [round(img.shape[1] / 2.0, 2), round(float(bb[3] - 1) if bb else img.shape[0] - 2, 2)]


def pivot_top(img: np.ndarray) -> list[float]:
    bb = bbox(img)
    if bb is None:
        return [img.shape[1] / 2.0, 1.5]
    return [round((bb[0] + bb[2]) / 2.0, 2), round(float(bb[1] + 1.5), 2)]


def write_import(path: Path) -> None:
    rel = "res://" + str(path.relative_to(ROOT)).replace("\\", "/")
    path.with_suffix(path.suffix + ".import").write_text(
        f"""[remap]

importer="texture"
type="CompressedTexture2D"
path="res://.godot/imported/{path.name}-paperdoll.ctex"
metadata={{
"vram_texture": false
}}

[deps]

source_file="{rel}"
dest_files=["res://.godot/imported/{path.name}-paperdoll.ctex"]

[params]

compress/mode=0
mipmaps/generate=false
process/fix_alpha_border=true
process/premult_alpha=false
detect_3d/compress_to=1
"""
    )


def blit(canvas, img, x, y, pivot):
    composite(canvas, img, int(round(x - pivot[0])), int(round(y - pivot[1])))


def opaque_max_y(img: np.ndarray) -> int:
    bb = bbox(img)
    return 0 if bb is None else bb[3]


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    sheet = load_rgba(SHEET)
    idle = cell(sheet, 2, 0)
    atk = cell(sheet, 4, 0)

    head = cut_head(idle)
    torso = cut_torso(idle)
    arm_near = cut_arm(atk)
    arm_far = tint(arm_near, (0.86, 0.84, 0.82))
    thigh, shin, whole = cut_legs_from_gib()
    whole_bloody = paint_blood_stump_on_leg(whole)
    thigh_far = tint(thigh, (0.90, 0.91, 0.93))
    shin_far = tint(shin, (0.90, 0.91, 0.93))
    whole_far = tint(whole, (0.90, 0.91, 0.93))
    stump = hip_stump()

    parts = {
        "head": head,
        "torso": torso,
        "arm_near": arm_near,
        "arm_far": arm_far,
        "thigh_near": thigh,
        "shin_near": shin,
        "thigh_far": thigh_far,
        "shin_far": shin_far,
        "leg_near": whole_bloody,
        "leg_far": tint(whole_bloody, (0.90, 0.91, 0.93)),
        "stump_hip": stump,
    }
    pivots = {
        "head": pivot_neck(head),
        "torso": pivot_hip(torso),
        "arm_near": pivot_top(arm_near),
        "arm_far": pivot_top(arm_far),
        "thigh_near": pivot_top(thigh),
        "shin_near": pivot_top(shin),
        "thigh_far": pivot_top(thigh_far),
        "shin_far": pivot_top(shin_far),
        "leg_near": pivot_top(whole_bloody),
        "leg_far": pivot_top(tint(whole_bloody, (0.90, 0.91, 0.93))),
        "stump_hip": [stump.shape[1] / 2.0, 3.0],
    }

    knee = float(thigh.shape[0] - 3)
    # Assemble at hip (0,0) to measure sole and plant hip Y so feet sit on origin.
    assembled = np.zeros((CELL_H + 16, CELL_W, 4), dtype=np.uint8)
    hx, hy = float(CX), 80.0
    p = pivots
    blit(assembled, thigh_far, hx - 3.5, hy, p["thigh_far"])
    blit(assembled, shin_far, hx - 3.5, hy + knee, p["shin_far"])
    blit(assembled, arm_far, hx - 5.0, hy - 26.0, p["arm_far"])
    blit(assembled, torso, hx, hy, p["torso"])
    blit(assembled, head, hx + 1.0, hy - 31.0, p["head"])
    blit(assembled, thigh, hx + 3.5, hy, p["thigh_near"])
    blit(assembled, shin, hx + 3.5, hy + knee, p["shin_near"])
    blit(assembled, arm_near, hx + 6.0, hy - 24.0, p["arm_near"])
    sole = opaque_max_y(assembled)
    hip_y = -(sole - hy)
    # Positive hip_y would mean the sole is above the hip (shouldn't happen).
    print(f"assembled sole={sole} hip_row={hy} => rest hip_y={hip_y:.2f}")

    meta = {
        "set_id": "skinny",
        "source_sheet": "res://assets/sprites/zombies/skinny_zombie_sheet.png",
        "cell_width": CELL_W,
        "cell_height": CELL_H,
        "baseline": BASELINE,
        "target_standing": STANDING,
        "leg_px": LEG_PX,
        "facing": "left",
        "parts": {},
        "rest_local": {
            "hip": [0.0, round(float(hip_y), 2)],
            "neck": [1.0, -31.0],
            "shoulder_far": [-5.0, -26.0],
            "shoulder_near": [6.0, -24.0],
            "thigh_far": [-3.5, 0.0],
            "thigh_near": [3.5, 0.0],
            "knee": knee,
        },
    }

    for name, img in parts.items():
        path = OUT / f"{name}.png"
        Image.fromarray(img).save(path)
        write_import(path)
        meta["parts"][name] = {
            "path": f"res://assets/sprites/zombies/paper_doll/{name}.png",
            "size": [int(img.shape[1]), int(img.shape[0])],
            "pivot": [float(pivots[name][0]), float(pivots[name][1])],
        }
        print(f"  {name:12s} {img.shape[1]:3d}x{img.shape[0]:3d} pivot={pivots[name]}")

    (OUT / "paper_doll.json").write_text(json.dumps(meta, indent=2) + "\n")

    # Re-assemble with the planted hip for the preview.
    preview_body = np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)
    hx, hy = float(CX), float(BASELINE + hip_y)
    blit(preview_body, thigh_far, hx - 3.5, hy, p["thigh_far"])
    blit(preview_body, shin_far, hx - 3.5, hy + knee, p["shin_far"])
    blit(preview_body, arm_far, hx - 5.0, hy - 26.0, p["arm_far"])
    blit(preview_body, torso, hx, hy, p["torso"])
    blit(preview_body, head, hx + 1.0, hy - 31.0, p["head"])
    blit(preview_body, thigh, hx + 3.5, hy, p["thigh_near"])
    blit(preview_body, shin, hx + 3.5, hy + knee, p["shin_near"])
    blit(preview_body, arm_near, hx + 6.0, hy - 24.0, p["arm_near"])
    Image.fromarray(preview_body).save(ASSEMBLED)

    names = list(parts.keys())
    col_w = 56
    strip = np.full((160, col_w * (len(names) + 3), 4), (16, 14, 16, 255), dtype=np.uint8)
    for i, name in enumerate(names):
        composite(strip, parts[name], 8 + i * col_w, 28)
    composite(strip, preview_body, strip.shape[1] - CELL_W - 4, 16)
    Image.fromarray(strip).save(PREVIEW)
    print("preview", PREVIEW)
    print("assembled", ASSEMBLED)


if __name__ == "__main__":
    main()
