#!/usr/bin/env python3
"""Cut the default skinny zombie into paper-doll part textures.

Idle cell → head + torso. Attack cell → whole arms (the reach pose isolates
a limb). Authored skinny_zombie_leg_gib.png → vertical jeans+sneaker, then
split into thigh / shin with overlapping joint caps. Parts keep the bold-ink
outline, tank / jeans / sneaker palette, and the 96px standing height of the
sheet so the rig matches other zombies and the Convict.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / "assets/sprites/zombies/skinny_zombie_sheet.png"
LEG_GIB = ROOT / "assets/sprites/zombies/skinny_zombie_leg_gib.png"
OUT = ROOT / "assets/sprites/zombies/paper_doll"
PREVIEW = Path("/opt/cursor/artifacts/paper_doll_parts_preview.png")
ASSEMBLED = Path("/opt/cursor/artifacts/paper_doll_idle_assembled.png")

CELL_W, CELL_H, BASELINE, CX = 146, 128, 120, 73
STANDING = 96
LEG_PX = 45  # hip-to-sole of packed standing idle
ALPHA = 24

INK = (6, 5, 5, 255)
SKIN = (96, 64, 52, 255)
SKIN_D = (62, 40, 34, 255)
TANK = (176, 166, 150, 255)
JEANS = (56, 68, 76, 255)
JEANS_L = (78, 88, 94, 255)
SHOE = (214, 206, 194, 255)
BLOOD = (96, 18, 14, 255)
BLOOD_D = (46, 8, 8, 255)


def load_rgba(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGBA"))


def cell(sheet: np.ndarray, row: int, col: int) -> np.ndarray:
    y0, x0 = row * CELL_H, col * CELL_W
    return sheet[y0 : y0 + CELL_H, x0 : x0 + CELL_W].copy()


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
    img[edge] = INK


def ellipse_cap(img: np.ndarray, cx: float, cy: float, rx: float, ry: float, fill, ink: bool = True) -> None:
    h, w = img.shape[:2]
    yy, xx = np.ogrid[:h, :w]
    m = ((xx - cx) / max(rx, 0.5)) ** 2 + ((yy - cy) / max(ry, 0.5)) ** 2 <= 1.0
    ring = ((xx - cx) / max(rx + 0.85, 0.8)) ** 2 + ((yy - cy) / max(ry + 0.85, 0.8)) ** 2 <= 1.0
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


def verticalize(img: np.ndarray) -> np.ndarray:
    """Long axis vertical, thicker end (hip/shoulder) at the top."""
    if img.shape[1] > img.shape[0] + 2:
        img = rotate_nearest(img, 90)
    # Hip/shoulder is usually the wider, darker-jeans end. If the shoe
    # (bright) is at the top, flip.
    top = img[: max(3, img.shape[0] // 5)]
    bot = img[img.shape[0] - max(3, img.shape[0] // 5) :]
    top_luma = float(top[:, :, :3][top[:, :, 3] > 40].mean()) if (top[:, :, 3] > 40).any() else 0
    bot_luma = float(bot[:, :, :3][bot[:, :, 3] > 40].mean()) if (bot[:, :, 3] > 40).any() else 0
    if bot_luma + 12 < top_luma:
        img = img[::-1].copy()
    return trim(img, 1)


def keep_rect(src: np.ndarray, x0: int, y0: int, x1: int, y1: int) -> np.ndarray:
    out = src.copy()
    mask = np.zeros(out.shape[:2], dtype=bool)
    mask[y0 : y1 + 1, x0 : x1 + 1] = True
    out[~mask, 3] = 0
    return trim(out, 1)


def cut_head(idle: np.ndarray) -> np.ndarray:
    # Crown 23, chin ~47. Tight box around the profile.
    part = keep_rect(idle, 54, 22, 76, 48)
    h, w = part.shape[:2]
    ellipse_cap(part, w * 0.55, h - 1.2, 3.8, 2.2, SKIN)
    outline_opaque(part)
    return trim(part, 1)


def cut_torso(idle: np.ndarray) -> np.ndarray:
    # Shoulders through jeans waist. Tight on the tank, drop hanging arms.
    raw = idle.copy()
    raw[:, :62, 3] = 0
    raw[:, 87:, 3] = 0
    raw[:43, :, 3] = 0
    raw[81:, :, 3] = 0
    part = trim(raw, 1)
    h, w = part.shape[:2]
    ellipse_cap(part, w * 0.32, 3.5, 3.6, 2.8, SKIN)
    ellipse_cap(part, w * 0.72, 4.0, 3.6, 2.8, SKIN)
    ellipse_cap(part, w * 0.50, h - 1.5, 6.5, 3.0, JEANS)
    outline_opaque(part)
    return trim(part, 1)


def cut_arm(atk: np.ndarray) -> np.ndarray:
    # Reaching arm of attack_right: x ~90-138, y ~40-60.
    arm = keep_rect(atk, 90, 40, 142, 60)
    arm = verticalize(arm)
    arm = scale_to_long(arm, 32)
    # Shoulder at top: the hand is brighter/clawed. If claws are at top, flip.
    top = arm[:4]
    if (top[:, :, 3] > 40).sum() > 0:
        # claws tend to be more saturated red/brown at fingertips; hip/shoulder is thicker.
        pass
    h, w = arm.shape[:2]
    # If the top is narrower than the bottom, flip so shoulder (thicker) is top.
    def width_at(img, y0, y1):
        sl = img[y0:y1]
        xs = np.where(sl[:, :, 3] > 40)[1]
        return (xs.max() - xs.min() + 1) if xs.size else 0

    if width_at(arm, 0, max(3, h // 5)) + 2 < width_at(arm, h - max(3, h // 5), h):
        arm = arm[::-1].copy()
    h, w = arm.shape[:2]
    ellipse_cap(arm, w * 0.5, 1.8, 3.4, 2.6, SKIN)
    outline_opaque(arm)
    return trim(arm, 1)


def cut_legs_from_gib() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    gib = load_rgba(LEG_GIB)
    leg = verticalize(gib)
    leg = scale_to_long(leg, LEG_PX)
    outline_opaque(leg)
    leg = trim(leg, 1)
    h = leg.shape[0]
    knee = int(h * 0.42)
    thigh = leg.copy()
    shin = leg.copy()
    thigh[knee + 4 :, :, 3] = 0
    shin[: max(0, knee - 3), :, 3] = 0
    thigh = trim(thigh, 1)
    shin = trim(shin, 1)
    tw, th = thigh.shape[1], thigh.shape[0]
    sw, sh = shin.shape[1], shin.shape[0]
    ellipse_cap(thigh, tw * 0.5, 2.0, 5.2, 3.0, JEANS)
    ellipse_cap(thigh, tw * 0.5, th - 1.6, 4.4, 2.6, JEANS_L)
    ellipse_cap(shin, sw * 0.5, 1.8, 4.4, 2.6, JEANS)
    outline_opaque(thigh)
    outline_opaque(shin)
    return trim(thigh, 1), trim(shin, 1), trim(leg, 1)


def hip_stump() -> np.ndarray:
    img = np.zeros((14, 16, 4), dtype=np.uint8)
    ellipse_cap(img, 8, 7, 6.4, 5.0, BLOOD)
    ellipse_cap(img, 8, 7.4, 3.2, 2.4, BLOOD_D, ink=False)
    outline_opaque(img)
    return trim(img, 1)


def tint(img: np.ndarray, mul: tuple[float, float, float]) -> np.ndarray:
    out = img.copy()
    a = out[:, :, 3] > 20
    for i, m in enumerate(mul):
        ch = out[:, :, i].astype(np.float32)
        ch[a] = np.clip(ch[a] * m, 0, 255)
        out[:, :, i] = ch.astype(np.uint8)
    return out


def pivot_neck(img: np.ndarray) -> list[float]:
    bb = bbox(img)
    return [round(img.shape[1] / 2.0, 2), round(float(bb[3] - 1) if bb else img.shape[0] - 2, 2)]


def pivot_hip(img: np.ndarray) -> list[float]:
    bb = bbox(img)
    return [round(img.shape[1] / 2.0, 2), round(float(bb[3] - 2) if bb else img.shape[0] - 2, 2)]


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


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    sheet = load_rgba(SHEET)
    idle = cell(sheet, 2, 0)
    atk = cell(sheet, 4, 0)

    head = cut_head(idle)
    torso = cut_torso(idle)
    arm_near = cut_arm(atk)
    arm_far = tint(arm_near, (0.88, 0.86, 0.84))
    thigh, shin, whole = cut_legs_from_gib()
    thigh_far = tint(thigh, (0.90, 0.90, 0.92))
    shin_far = tint(shin, (0.90, 0.90, 0.92))
    whole_far = tint(whole, (0.90, 0.90, 0.92))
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
        "leg_near": whole,
        "leg_far": whole_far,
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
        "leg_near": pivot_top(whole),
        "leg_far": pivot_top(whole_far),
        "stump_hip": [stump.shape[1] / 2.0, stump.shape[0] / 2.0],
    }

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
            "hip": [0.0, -42.0],
            "neck": [1.0, -32.0],
            "shoulder_far": [-4.0, -27.0],
            "shoulder_near": [5.0, -25.0],
            "thigh_far": [-3.5, 0.0],
            "thigh_near": [3.5, 0.0],
            "knee": 18.0,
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

    assembled = np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)
    hx, hy = float(CX), float(BASELINE - 42)
    p = pivots
    blit(assembled, thigh_far, hx - 3.5, hy, p["thigh_far"])
    blit(assembled, shin_far, hx - 4.0, hy + 18, p["shin_far"])
    blit(assembled, arm_far, hx - 4.0, hy - 27, p["arm_far"])
    blit(assembled, torso, hx, hy, p["torso"])
    blit(assembled, head, hx + 1.0, hy - 32, p["head"])
    blit(assembled, thigh, hx + 3.5, hy, p["thigh_near"])
    blit(assembled, shin, hx + 4.0, hy + 18, p["shin_near"])
    blit(assembled, arm_near, hx + 5.0, hy - 25, p["arm_near"])
    Image.fromarray(assembled).save(ASSEMBLED)

    names = list(parts.keys())
    col_w = 52
    strip = np.full((150, col_w * (len(names) + 3), 4), (14, 12, 14, 255), dtype=np.uint8)
    for i, name in enumerate(names):
        composite(strip, parts[name], 8 + i * col_w, 24)
    composite(strip, assembled, strip.shape[1] - CELL_W - 4, 10)
    Image.fromarray(strip).save(PREVIEW)
    print("preview", PREVIEW)
    print("assembled", ASSEMBLED)


if __name__ == "__main__":
    main()
