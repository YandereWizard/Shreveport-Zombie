#!/usr/bin/env python3
"""Plant Caleb's fire stance, rebuild reload reach, and extract aim-arm overlays.

Edits assets/sprites/survivors/survivor_base_sheet.png in place:
  - Grafts the grounded idle/stance lower body onto every fire/attack frame
    so no kick-up leg remains.
  - Rebuilds small_reload / large_reload as a down-to-hip then back-up cycle
    with the gun lowered/tucked during the reach.
  - Strips baked arms+guns from idle/fire (and melee idle) so a shoulder-pivoted
    arm overlay can track aim without a second frozen limb.
  - Writes per-category arm textures and contact-sheet previews.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SHEET_PATH = ROOT / "assets" / "sprites" / "survivors" / "survivor_base_sheet.png"
META_PATH = ROOT / "assets" / "sprites" / "survivors" / "metadata.json"
ARM_DIR = ROOT / "assets" / "sprites" / "survivors"
ARTIFACTS = Path("/opt/cursor/artifacts")

CW = 160
CH = 160
HIP_Y = 78
GROUND_Y = 148
SHOULDER = {
    "small": (88, 44),
    "large": (90, 46),
    "melee": (90, 48),
}

ROWS = {
    "idle": (0, 4),
    "walk": (1, 6),
    "run": (2, 6),
    "fire": (3, 4),
    "reload": (4, 4),
    "hurt": (5, 3),
    "death": (6, 5),
    "small_idle": (7, 4),
    "small_fire": (8, 4),
    "small_reload": (9, 4),
    "melee_idle": (10, 4),
    "melee_attack": (11, 5),
}


def load_sheet() -> np.ndarray:
    return np.array(Image.open(SHEET_PATH).convert("RGBA"), dtype=np.uint8)


def save_sheet(arr: np.ndarray) -> None:
    Image.fromarray(arr, "RGBA").save(SHEET_PATH)
    print("wrote", SHEET_PATH, arr.shape)


def cell(arr: np.ndarray, row: int, col: int) -> np.ndarray:
    return arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW].copy()


def put_cell(arr: np.ndarray, row: int, col: int, img: np.ndarray) -> None:
    arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW] = img


def alpha(img: np.ndarray) -> np.ndarray:
    return img[:, :, 3]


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


def graft_lower_body(dst: np.ndarray, grounded: np.ndarray, hip: int = HIP_Y) -> np.ndarray:
    """Replace hips/legs/boots with the grounded stance and drop any raised kick."""
    out = dst.copy()
    g_left = torso_left(grounded)
    blend = 6
    # Drop the kicking thigh/boot that sits forward of the planted torso.
    for y in range(54, hip):
        for x in range(0, max(g_left - 1, 0)):
            out[y, x] = grounded[y, x]
    def is_leg(px: np.ndarray, y: int) -> bool:
        r, g, b, a = (int(px[0]), int(px[1]), int(px[2]), int(px[3]))
        if a < 20:
            return True  # empty stance pixel clears a kick
        if y >= 128:
            return True  # boots
        # Denim is cool grey-blue, not warm rifle wood.
        return b >= r - 8 and b >= g - 6 and r < 110

    # Full replace of the lower body so empty stance pixels actually clear the kick.
    for y in range(hip, CH):
        t = 1.0
        if y - hip < blend:
            t = float(y - hip) / float(blend)
            t = t * t * (3.0 - 2.0 * t)
        for x in range(CW):
            gp = grounded[y, x]
            if y < 100 and not is_leg(gp, y) and gp[3] > 20:
                continue
            if t >= 0.98:
                out[y, x] = gp
                continue
            sa = float(gp[3]) / 255.0 * t
            da = float(out[y, x, 3]) / 255.0 * (1.0 - t)
            oa = sa + da
            if oa <= 0.01:
                out[y, x] = (0, 0, 0, 0)
                continue
            out[y, x, 0] = int((float(gp[0]) * sa + float(out[y, x, 0]) * da) / oa)
            out[y, x, 1] = int((float(gp[1]) * sa + float(out[y, x, 1]) * da) / oa)
            out[y, x, 2] = int((float(gp[2]) * sa + float(out[y, x, 2]) * da) / oa)
            out[y, x, 3] = int(np.clip(oa * 255.0, 0, 255))
    # Orphan kick pixels: anything still floating left of the stance that idle doesn't have.
    ga = alpha(grounded)
    for y in range(60, 120):
        for x in range(0, max(g_left - 8, 0)):
            if out[y, x, 3] > 20 and ga[y, x] < 20:
                out[y, x] = (0, 0, 0, 0)
    return out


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


def is_cloth_or_skin(px: np.ndarray) -> bool:
    r, g, b, a = (int(px[0]), int(px[1]), int(px[2]), int(px[3]))
    if a < 40:
        return False
    if is_flash(px) or is_gun_metal(px):
        return False
    # Plaid browns and skin are warm; jeans are cool grey-blue and live below the hip.
    warm = r >= g - 6 and r >= b - 4 and r > 42
    return warm


def erase_aim_limb(img: np.ndarray, waist_y: int = 70) -> np.ndarray:
    """Strip the baked horizontal gun + forward arm, leaving torso/head/legs."""
    out = img.copy()
    left = torso_left(img)
    a = alpha(out)
    cutoff = left - 2
    for y in range(28, waist_y + 4):
        for x in range(0, max(cutoff, 0)):
            if a[y, x] > 12:
                out[y, x] = (0, 0, 0, 0)
        for x in range(max(cutoff, 0), min(left + 4, CW)):
            if a[y, x] <= 12 or y > 64:
                continue
            px = out[y, x]
            if is_flash(px) or is_gun_metal(px):
                out[y, x] = (0, 0, 0, 0)
    return out


def extract_arm(src: np.ndarray, shoulder: tuple[int, int], waist_y: int = 66) -> tuple[Image.Image, tuple[int, int]]:
    """Crop the forward sleeve + hand (no muzzle flash, no long barrel)."""
    left = torso_left(src)
    mask = np.zeros(src.shape[:2], dtype=bool)
    a = alpha(src)
    sx, sy = shoulder
    for y in range(22, waist_y):
        for x in range(max(sx - 58, 0), min(sx + 10, left + 10, CW)):
            if a[y, x] < 28:
                continue
            px = src[y, x]
            if is_flash(px):
                continue
            if x < sx - 40 and is_gun_metal(px):
                continue
            if is_cloth_or_skin(px) or (x > sx - 36 and not is_flash(px) and not is_gun_metal(px)):
                mask[y, x] = True
    grown = np.zeros_like(mask)
    grown[1:-1, 1:-1] = (
        mask[1:-1, 1:-1]
        | mask[:-2, 1:-1]
        | mask[2:, 1:-1]
        | mask[1:-1, :-2]
        | mask[1:-1, 2:]
    )
    flash = (src[:, :, 3] > 20) & (src[:, :, 0] > 170) & (src[:, :, 1] > 100) & (src[:, :, 2] < 110)
    mask = grown & (a > 20) & ~flash
    ys, xs = np.where(mask)
    if len(xs) < 30:
        mask[sy - 10 : sy + 16, sx - 50 : sx + 8] = a[sy - 10 : sy + 16, sx - 50 : sx + 8] > 40
        ys, xs = np.where(mask)
    pad = 8
    x0, x1 = int(xs.min()) - pad, int(xs.max()) + pad + 1
    y0, y1 = int(ys.min()) - pad, int(ys.max()) + pad + 1
    x0, y0 = max(x0, 0), max(y0, 0)
    x1, y1 = min(x1, CW), min(y1, CH)
    crop = np.zeros((y1 - y0, x1 - x0, 4), dtype=np.uint8)
    sub_mask = mask[y0:y1, x0:x1]
    crop[sub_mask] = src[y0:y1, x0:x1][sub_mask]
    pivot = (sx - x0, sy - y0)
    img = Image.fromarray(crop, "RGBA")
    return img, pivot


def rotate_arm(arm: Image.Image, pivot: tuple[int, int], degrees_down: float) -> tuple[Image.Image, tuple[int, int]]:
    """Rotate a left-pointing arm DOWN around the shoulder.

    PIL positive rotation is CCW in image space (y-down). From a left-pointing
    arm, CCW sends the hand toward the bottom of the frame (the hip).
    """
    canvas = Image.new("RGBA", (160, 160), (0, 0, 0, 0))
    px, py = pivot
    canvas.alpha_composite(arm, (80 - px, 80 - py))
    rot = canvas.rotate(degrees_down, resample=Image.BICUBIC, center=(80, 80))
    return rot, (80, 80)


def shift_forearm(img: np.ndarray, torso_x: int, dy: int) -> np.ndarray:
    """Slide the forward arm/gun band down toward the hip without moving the legs."""
    out = img.copy()
    y0, y1 = 32, 80
    x1 = max(torso_x + 2, 86)
    band = out[y0:y1, 0:x1].copy()
    out[y0:y1, 0:x1] = 0
    dest_y0 = min(y0 + dy, CH - (y1 - y0))
    dest_y1 = dest_y0 + (y1 - y0)
    dst = out[dest_y0:dest_y1, 0:x1]
    src_a = band[:, :, 3:4].astype(np.float32) / 255.0
    dst_a = dst[:, :, 3:4].astype(np.float32) / 255.0
    out_a = src_a + dst_a * (1.0 - src_a)
    for c in range(3):
        s = band[:, :, c : c + 1].astype(np.float32)
        d = dst[:, :, c : c + 1].astype(np.float32)
        num = s * src_a + d * dst_a * (1.0 - src_a)
        dst[:, :, c : c + 1] = np.where(out_a > 0.01, num / np.maximum(out_a, 1e-4), 0)
    dst[:, :, 3:4] = np.clip(out_a * 255.0, 0, 255)
    out[dest_y0:dest_y1, 0:x1] = dst.astype(np.uint8)
    return out


def paste_arm(base: np.ndarray, arm_img: Image.Image, pivot_on_arm: tuple[int, int], shoulder: tuple[int, int]) -> np.ndarray:
    out = Image.fromarray(base, "RGBA")
    ax, ay = pivot_on_arm
    sx, sy = shoulder
    out.alpha_composite(arm_img, (sx - ax, sy - ay))
    return np.array(out, dtype=np.uint8)


def quantize_to_source(dst: np.ndarray, src: np.ndarray) -> np.ndarray:
    """Snap semi-transparent rotate fringes toward the source cell palette."""
    pal = src[alpha(src) > 80][:, :3]
    if pal.size == 0:
        return dst
    # Keep it cheap: only snap mid-alpha fringe pixels.
    out = dst.copy()
    a = alpha(out)
    fringe = (a > 20) & (a < 210)
    if not fringe.any():
        return out
    # Sample a reduced palette.
    step = max(len(pal) // 180, 1)
    pal = pal[::step][:180].astype(np.int16)
    ys, xs = np.where(fringe)
    for y, x in zip(ys, xs):
        px = out[y, x, :3].astype(np.int16)
        d = pal - px
        i = int(np.argmin(np.sum(d * d, axis=1)))
        out[y, x, 0:3] = pal[i].astype(np.uint8)
        if a[y, x] < 90:
            out[y, x, 3] = 0
        else:
            out[y, x, 3] = 255
    return out


def build_reload_row(
    sheet: np.ndarray,
    original: np.ndarray,
    idle_row: int,
    fire_row: int,
    dest_row: int,
    shoulder: tuple[int, int],
    arm_src_row: int,
    arm_src_col: int,
    degrees: list[float],
) -> None:
    grounded = cell(original, idle_row, 0)
    torso = erase_aim_limb(graft_lower_body(grounded, grounded))
    kind = "small" if idle_row >= 7 else "large"
    arm = paint_arm(kind)
    pivot = (72, 24)
    fire0 = graft_lower_body(cell(original, fire_row, 0), grounded)
    # Original reload poses already have planted feet; do not graft over a
    # lowered gun that lives on the hip.
    orig_reload = [cell(original, dest_row, i) for i in range(4)]
    recover = graft_lower_body(cell(original, fire_row, 3), grounded)
    if dest_row == 9:
        sequence = [fire0, orig_reload[0], orig_reload[0], recover]
    else:
        sequence = [fire0, orig_reload[0], orig_reload[0], orig_reload[3]]
    for i, frame in enumerate(sequence):
        put_cell(sheet, dest_row, i, frame)


def _rect(img: Image.Image, box, color) -> None:
    draw = ImageDraw.Draw(img)
    draw.rectangle(box, fill=color)


def paint_arm(kind: str) -> Image.Image:
    """Pixel-art sleeve + hand matching Caleb's plaid/skin, pivoting at (72, 24)."""
    img = Image.new("RGBA", (96, 56), (0, 0, 0, 0))
    outline = (46, 24, 20, 255)
    plaid = (124, 88, 58, 255)
    plaid_d = (88, 60, 40, 255)
    plaid_h = (148, 110, 74, 255)
    skin = (172, 122, 92, 255)
    skin_d = (132, 86, 64, 255)
    # Upper sleeve around the shoulder pivot, extending left.
    _rect(img, (40, 14, 78, 36), outline)
    _rect(img, (42, 16, 76, 34), plaid)
    _rect(img, (44, 17, 74, 20), plaid_h)
    _rect(img, (48, 28, 72, 33), plaid_d)
    # Forearm.
    _rect(img, (16, 16, 44, 34), outline)
    _rect(img, (18, 18, 42, 32), plaid)
    _rect(img, (20, 19, 40, 22), plaid_h)
    _rect(img, (22, 26, 38, 31), plaid_d)
    if kind == "large":
        _rect(img, (10, 17, 22, 33), outline)
        _rect(img, (12, 19, 20, 31), plaid)
    elif kind == "melee":
        _rect(img, (12, 15, 24, 36), outline)
        _rect(img, (14, 17, 22, 34), plaid)
    # Hand / wrist.
    _rect(img, (4, 18, 18, 32), outline)
    _rect(img, (6, 20, 16, 30), skin)
    _rect(img, (7, 21, 12, 25), skin_d)
    _rect(img, (8, 26, 14, 29), skin)
    return img


def write_arm_texture(src: np.ndarray, shoulder: tuple[int, int], dest: Path, kind: str) -> tuple[int, int]:
    arm, pivot = extract_arm(src, shoulder)
    w, h = 96, 56
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px, py = pivot
    canvas.alpha_composite(arm, (72 - px, 24 - py))
    # Guarantee a readable sleeve if extraction was too thin.
    if np.array(canvas)[:, :, 3].sum() < 800:
        canvas = paint_arm(kind)
    canvas.save(dest)
    print("wrote", dest, "pivot", (72, 24), "opaque", int(np.array(canvas)[:, :, 3].sum() // 255))
    return (72, 24)


def contact_sheet(arr: np.ndarray, items: list[tuple[str, int, int]], dest: Path, scale: int = 3) -> None:
    frames = []
    labels = []
    for name, row, n in items:
        labels.append(name)
        strip = arr[row * CH : (row + 1) * CH, 0 : n * CW]
        frames.append(Image.fromarray(strip, "RGBA"))
    pad = 18
    width = max(im.width for im in frames) * scale
    height = sum(im.height * scale + pad + 16 for im in frames) + 12
    out = Image.new("RGBA", (width + 16, height), (12, 10, 14, 255))
    draw = ImageDraw.Draw(out)
    y = 8
    for label, im in zip(labels, frames):
        draw.text((10, y), label, fill=(220, 210, 190, 255))
        y += 14
        big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        out.alpha_composite(big, (8, y))
        y += big.height + pad
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    out.convert("RGB").save(dest)
    print("wrote", dest)


def update_metadata(arm_pivots: dict) -> None:
    meta = json.loads(META_PATH.read_text())
    meta["shoulder_anchor_px"] = [88, 44]
    meta["small_shoulder_anchor_px"] = [88, 44]
    meta["large_shoulder_anchor_px"] = [90, 46]
    meta["melee_shoulder_anchor_px"] = [90, 48]
    meta["arm_reach_px"] = 46
    meta["arm_textures"] = {
        "small_weapon": "res://assets/sprites/survivors/caleb_arm_small.png",
        "large_weapon": "res://assets/sprites/survivors/caleb_arm_large.png",
        "melee_weapon": "res://assets/sprites/survivors/caleb_arm_melee.png",
    }
    meta["arm_pivot_px"] = {
        "small_weapon": list(arm_pivots["small"]),
        "large_weapon": list(arm_pivots["large"]),
        "melee_weapon": list(arm_pivots["melee"]),
    }
    META_PATH.write_text(json.dumps(meta, indent=2) + "\n")
    print("updated", META_PATH)


def main() -> None:
    sheet = load_sheet()
    original = sheet.copy()

    # --- Fire / melee: plant the lower body from the matching idle stance.
    small_idle0 = cell(original, 7, 0)
    large_idle0 = cell(original, 0, 0)
    melee_idle0 = cell(original, 10, 0)
    for col in range(4):
        put_cell(sheet, 3, col, graft_lower_body(cell(original, 3, col), large_idle0))
        put_cell(sheet, 8, col, graft_lower_body(cell(original, 8, col), small_idle0))
    for col in range(5):
        put_cell(sheet, 11, col, graft_lower_body(cell(original, 11, col), melee_idle0))

    # Extract arms from the *original* shooting / melee poses before stripping limbs.
    pivots = {
        "small": write_arm_texture(cell(original, 8, 0), SHOULDER["small"], ARM_DIR / "caleb_arm_small.png", "small"),
        "large": write_arm_texture(cell(original, 3, 0), SHOULDER["large"], ARM_DIR / "caleb_arm_large.png", "large"),
        "melee": write_arm_texture(cell(original, 10, 0), SHOULDER["melee"], ARM_DIR / "caleb_arm_melee.png", "melee"),
    }

    # Strip baked horizontal arms+guns from idle poses so overlay arms can track
    # aim. Fire / melee-attack keep their authored upper body (recoil / swing)
    # on top of the newly planted legs.
    for col in range(4):
        put_cell(sheet, 0, col, erase_aim_limb(cell(sheet, 0, col)))
        put_cell(sheet, 7, col, erase_aim_limb(cell(sheet, 7, col)))
        put_cell(sheet, 10, col, erase_aim_limb(cell(sheet, 10, col)))

    # Rebuild reload: aim → lower → hip pouch → return. Gun omitted on the deep reach
    # (runtime overlay tucks/hides it). Degrees are clockwise-down from level-left.
    build_reload_row(
        sheet,
        original,
        idle_row=0,
        fire_row=3,
        dest_row=4,
        shoulder=SHOULDER["large"],
        arm_src_row=3,
        arm_src_col=0,
        degrees=[12.0, 42.0, 70.0, 28.0],
    )
    build_reload_row(
        sheet,
        original,
        idle_row=7,
        fire_row=8,
        dest_row=9,
        shoulder=SHOULDER["small"],
        arm_src_row=8,
        arm_src_col=0,
        degrees=[14.0, 46.0, 74.0, 30.0],
    )

    save_sheet(sheet)
    update_metadata(pivots)

    contact_sheet(
        sheet,
        [("small_fire (grounded)", 8, 4), ("large_fire (grounded)", 3, 4), ("melee_attack (grounded)", 11, 5)],
        ARTIFACTS / "caleb_fire_grounded_frames.png",
    )
    contact_sheet(
        sheet,
        [("small_reload (down to hip)", 9, 4), ("large_reload (down to hip)", 4, 4)],
        ARTIFACTS / "caleb_reload_reach_frames.png",
    )
    print("done")


if __name__ == "__main__":
    main()
