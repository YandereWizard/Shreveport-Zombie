#!/usr/bin/env python3
"""Idle-aim vs mid-recoil stills: overlay arm + weapon as one locked unit.

Composites the gunless idle body, aim-arm overlay, and weapon so a recoil
kick is visible and the grip stays on the palm. Used for The Convict plus
rescued survivors (Dee, Roland). Also stitches Godot captures when present.
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = Path("/opt/cursor/artifacts")
SURV = ROOT / "assets" / "sprites" / "survivors"
ART = ROOT / "art" / "weapons"
CW = CH = 160
ARM_PIVOT = (90.0, 27.0)
ARM_PALM = (8.0, 28.0)
SHOULDER_LARGE = (96.0, 43.0)
KICK_PX = 18.0
KICK_DEG = KICK_PX / 2.2

SUBJECTS = [
    ("The Convict", SURV / "survivor_base_sheet.png", ART / "hunting_rifle.png", "large"),
    ("Dee", SURV / "survivor_dee_sheet.png", ART / "pistol.png", "small"),
    ("Roland", SURV / "survivor_roland_sheet.png", ART / "hunting_rifle.png", "large"),
]


def _font(size: int) -> ImageFont.ImageFont:
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ):
        try:
            return ImageFont.truetype(p, size)
        except OSError:
            continue
    return ImageFont.load_default()


def visual_aim(aim: float, kick_px: float, facing: float) -> float:
    if kick_px <= 0.001:
        return aim
    direction = 1.0 if facing >= 0.0 else -1.0
    return aim - math.radians(kick_px / 2.2) * direction


def rotate_about(arr: np.ndarray, pivot: tuple[float, float], angle: float) -> np.ndarray:
    """Rotate RGBA around pivot (clockwise, Godot/Y-down) via inverse map."""
    h, w = arr.shape[:2]
    cy, cx = pivot[1], pivot[0]
    ca, sa = math.cos(angle), math.sin(angle)
    yy, xx = np.mgrid[0:h, 0:w]
    dx = xx.astype(np.float32) - cx
    dy = yy.astype(np.float32) - cy
    # inverse rotation so source <- dest
    sx = ca * dx + sa * dy + cx
    sy = -sa * dx + ca * dy + cy
    sxi = np.rint(sx).astype(np.int32)
    syi = np.rint(sy).astype(np.int32)
    valid = (sxi >= 0) & (sxi < w) & (syi >= 0) & (syi < h)
    out = np.zeros_like(arr)
    out[valid] = arr[syi[valid], sxi[valid]]
    return out


def alpha_over(dst: np.ndarray, src: np.ndarray, x: int, y: int) -> None:
    h, w = src.shape[:2]
    dh, dw = dst.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(dw, x + w), min(dh, y + h)
    if x1 <= x0 or y1 <= y0:
        return
    sx0, sy0 = x0 - x, y0 - y
    patch = src[sy0 : sy0 + (y1 - y0), sx0 : sx0 + (x1 - x0)].astype(np.float32)
    base = dst[y0:y1, x0:x1].astype(np.float32)
    a = patch[:, :, 3:4] / 255.0
    base[:, :, :3] = patch[:, :, :3] * a + base[:, :, :3] * (1.0 - a)
    base[:, :, 3:4] = np.clip(patch[:, :, 3:4] + base[:, :, 3:4] * (1.0 - a), 0, 255)
    dst[y0:y1, x0:x1] = base.astype(np.uint8)


WEAPON_SPEC = {
    "hunting_rifle.png": {"grip": (22.0, 22.0), "on_screen": 41.0, "native_w": 108.0},
    "pistol.png": {"grip": (145.0, 228.0), "on_screen": 30.0, "native_w": 648.0},
}


def _scale_rgba(arr: np.ndarray, scale: float) -> np.ndarray:
    im = Image.fromarray(arr, "RGBA")
    nw = max(1, int(round(im.width * scale)))
    nh = max(1, int(round(im.height * scale)))
    return np.array(im.resize((nw, nh), Image.NEAREST))


def pose_frame(body: np.ndarray, arm: np.ndarray, weapon: np.ndarray, aim: float, kick_px: float, wep_name: str) -> np.ndarray:
    vis = visual_aim(aim, kick_px, -1.0)
    arm_rot = vis - math.pi
    canvas = np.zeros((CH + 40, CW + 40, 4), dtype=np.uint8)
    canvas[:, :, 0] = 236
    canvas[:, :, 1] = 196
    canvas[:, :, 2] = 42
    canvas[:, :, 3] = 255
    ox, oy = 20, 20
    alpha_over(canvas, body, ox, oy)
    pad = 48
    arm_pad = np.zeros((arm.shape[0] + pad * 2, arm.shape[1] + pad * 2, 4), dtype=np.uint8)
    arm_pad[pad : pad + arm.shape[0], pad : pad + arm.shape[1]] = arm
    ap = (ARM_PIVOT[0] + pad, ARM_PIVOT[1] + pad)
    arm_r = rotate_about(arm_pad, ap, arm_rot)
    shx = ox + SHOULDER_LARGE[0]
    shy = oy + SHOULDER_LARGE[1]
    alpha_over(canvas, arm_r, int(round(shx - ap[0])), int(round(shy - ap[1])))
    lx = ARM_PALM[0] - ARM_PIVOT[0]
    ly = ARM_PALM[1] - ARM_PIVOT[1]
    ca, sa = math.cos(arm_rot), math.sin(arm_rot)
    palm_x = shx + ca * lx - sa * ly
    palm_y = shy + sa * lx + ca * ly
    spec = WEAPON_SPEC.get(wep_name, {"grip": (22.0, 22.0), "on_screen": 41.0, "native_w": float(weapon.shape[1])})
    scale = float(spec["on_screen"]) / max(float(spec["native_w"]), 1.0)
    wep = _scale_rgba(weapon[::-1, :, :], scale)  # facing-left vertical flip, then shrink
    grip = (spec["grip"][0] * scale, (weapon.shape[0] - 1 - spec["grip"][1]) * scale)
    wpad = 48
    wep_pad = np.zeros((wep.shape[0] + wpad * 2, wep.shape[1] + wpad * 2, 4), dtype=np.uint8)
    wep_pad[wpad : wpad + wep.shape[0], wpad : wpad + wep.shape[1]] = wep
    gp = (grip[0] + wpad, grip[1] + wpad)
    wep_r = rotate_about(wep_pad, gp, vis)
    alpha_over(canvas, wep_r, int(round(palm_x - gp[0])), int(round(palm_y - gp[1])))
    return canvas


def _on_yellow(cell: np.ndarray) -> np.ndarray:
    bg = np.zeros_like(cell)
    bg[:, :, 0] = 236
    bg[:, :, 1] = 196
    bg[:, :, 2] = 42
    bg[:, :, 3] = 255
    a = cell[:, :, 3:4].astype(np.float32) / 255.0
    out = cell.copy()
    out[:, :, :3] = (cell[:, :, :3].astype(np.float32) * a + bg[:, :, :3] * (1.0 - a)).astype(np.uint8)
    out[:, :, 3] = 255
    return out


def compose_sheet() -> Path:
    tiles: list[tuple[str, Image.Image, Image.Image]] = []
    for name, sheet_path, wep_path, _kind in SUBJECTS:
        sheet = np.array(Image.open(sheet_path).convert("RGBA"))
        body = sheet[0:CH, 0:CW]
        arm_name = "caleb_arm_large.png" if wep_path.name != "pistol.png" else "caleb_arm_small.png"
        arm = np.array(Image.open(SURV / arm_name).convert("RGBA"))
        weapon = np.array(Image.open(wep_path).convert("RGBA"))
        idle = pose_frame(body, arm, weapon, math.pi, 0.0, wep_path.name)
        kick = pose_frame(body, arm, weapon, math.pi, KICK_PX, wep_path.name)
        tiles.append((name, Image.fromarray(idle), Image.fromarray(kick)))

    scale = 3
    pad, label_h, gap, title_h = 16, 28, 14, 56
    tw = tiles[0][1].width * scale
    th = tiles[0][1].height * scale
    w = pad * 2 + tw * 2 + gap
    h = title_h + len(tiles) * (th + label_h + pad) + pad
    canvas = Image.new("RGB", (w, h), (16, 14, 14))
    d = ImageDraw.Draw(canvas)
    title = _font(20)
    sub = _font(14)
    d.text(
        (pad, 10),
        "Aim-arm + weapon recoil lock  —  idle aim vs mid-recoil kick (arm/hand/gun one unit)",
        fill=(240, 220, 170),
        font=title,
    )
    d.text(
        (pad, 32),
        f"kick = {KICK_PX:g} px  ({KICK_DEG:.1f}°)  ·  yellow fill shows any grip gap",
        fill=(180, 168, 150),
        font=sub,
    )
    y = title_h
    for name, idle, kick in tiles:
        d.text((pad, y), f"{name}  idle aim", fill=(140, 210, 150), font=sub)
        d.text((pad + tw + gap, y), f"{name}  mid-recoil shot", fill=(240, 160, 90), font=sub)
        y += label_h
        canvas.paste(idle.resize((tw, th), Image.NEAREST), (pad, y))
        canvas.paste(kick.resize((tw, th), Image.NEAREST), (pad + tw + gap, y))
        y += th + pad
    dest = OUT / "convict_review_aim_recoil.png"
    OUT.mkdir(parents=True, exist_ok=True)
    canvas.save(dest)
    print("wrote", dest, canvas.size)
    player = tiles[0]
    pdest = OUT / "convict_review_aim_recoil_player.png"
    stitch_pair(player[1], player[2], "The Convict  idle aim", "The Convict  mid-recoil").save(pdest)
    print("wrote", pdest)
    sdest = OUT / "convict_review_aim_recoil_survivors.png"
    stitch_grid(
        [
            (tiles[1][1], "Dee idle"),
            (tiles[1][2], "Dee recoil"),
            (tiles[2][1], "Roland idle"),
            (tiles[2][2], "Roland recoil"),
        ]
    ).save(sdest)
    print("wrote", sdest)
    return dest


def stitch_pair(a: Image.Image, b: Image.Image, la: str, lb: str) -> Image.Image:
    scale = 3
    aa = a.resize((a.width * scale, a.height * scale), Image.NEAREST)
    bb = b.resize((b.width * scale, b.height * scale), Image.NEAREST)
    pad, label_h = 14, 32
    canvas = Image.new("RGB", (pad * 3 + aa.width + bb.width, pad * 2 + label_h + aa.height), (16, 14, 14))
    d = ImageDraw.Draw(canvas)
    f = _font(16)
    d.text((pad, 8), la, fill=(140, 210, 150), font=f)
    d.text((pad * 2 + aa.width, 8), lb, fill=(240, 160, 90), font=f)
    canvas.paste(aa, (pad, pad + label_h))
    canvas.paste(bb, (pad * 2 + aa.width, pad + label_h))
    return canvas


def stitch_grid(items: list[tuple[Image.Image, str]]) -> Image.Image:
    scale = 3
    imgs = [(im.resize((im.width * scale, im.height * scale), Image.NEAREST), lab) for im, lab in items]
    tw, th = imgs[0][0].size
    pad, label_h = 14, 28
    cols = 2
    rows = (len(imgs) + 1) // 2
    canvas = Image.new(
        "RGB",
        (pad + cols * (tw + pad), pad + rows * (th + label_h + pad)),
        (16, 14, 14),
    )
    d = ImageDraw.Draw(canvas)
    f = _font(15)
    for i, (im, lab) in enumerate(imgs):
        c, r = i % cols, i // cols
        x = pad + c * (tw + pad)
        y = pad + r * (th + label_h + pad)
        d.text((x, y), lab, fill=(230, 214, 180), font=f)
        canvas.paste(im, (x, y + label_h))
    return canvas


def stitch_godot_captures() -> None:
    pairs = [
        ("aim_recoil_player_idle.png", "aim_recoil_player_kick.png", "convict_review_aim_recoil_player_ingame.png"),
        ("aim_recoil_dee_idle.png", "aim_recoil_dee_kick.png", "convict_review_aim_recoil_dee_ingame.png"),
        ("aim_recoil_roland_idle.png", "aim_recoil_roland_kick.png", "convict_review_aim_recoil_roland_ingame.png"),
    ]
    for a, b, dest in pairs:
        pa, pb = OUT / a, OUT / b
        if not pa.exists() or not pb.exists():
            continue
        ia = Image.open(pa).convert("RGB")
        ib = Image.open(pb).convert("RGB")
        h = min(ia.height, ib.height)
        ia = ia.crop((0, 0, ia.width, h))
        ib = ib.crop((0, 0, ib.width, h))
        canvas = Image.new("RGB", (ia.width + ib.width, h), (0, 0, 0))
        canvas.paste(ia, (0, 0))
        canvas.paste(ib, (ia.width, 0))
        canvas.save(OUT / dest)
        print("wrote", OUT / dest)


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    compose_sheet()
    stitch_godot_captures()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
