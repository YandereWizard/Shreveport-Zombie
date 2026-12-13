#!/usr/bin/env python3
"""Full contact sheet of every survivor body clip and every aim-arm overlay.

Audits interior holes, magenta fringe, and baseline jumps. Writes:
  /opt/cursor/artifacts/survivor_clip_audit_{caleb,mike,dee,roland}.png
  /opt/cursor/artifacts/survivor_arm_overlay_audit.png
  /opt/cursor/artifacts/survivor_clip_audit_summary.txt
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SURV = ROOT / "assets/sprites/survivors"
OUT = Path("/opt/cursor/artifacts")
CW = CH = 160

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
CHARS = [
    ("caleb", SURV / "survivor_base_sheet.png"),
    ("mike", SURV / "survivor_mike_sheet.png"),
    ("dee", SURV / "survivor_dee_sheet.png"),
    ("roland", SURV / "survivor_roland_sheet.png"),
]
ARMS = [
    ("caleb", "small"),
    ("caleb", "large"),
    ("caleb", "melee"),
    ("mike", "small"),
    ("mike", "large"),
    ("mike", "melee"),
    ("dee", "small"),
    ("dee", "large"),
    ("dee", "melee"),
    ("roland", "small"),
    ("roland", "large"),
    ("roland", "melee"),
]


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def cell(arr: np.ndarray, row: int, col: int) -> np.ndarray:
    return arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW]


def interior_hole_coords(img: np.ndarray) -> list[tuple[int, int]]:
    a = img[:, :, 3] > 24
    if not a.any():
        return []
    pad = np.pad(a, 1, constant_values=False)
    enclosed = (
        ~a
        & pad[1:-1, :-2]
        & pad[1:-1, 2:]
        & pad[:-2, 1:-1]
        & pad[2:, 1:-1]
    )
    ys, xs = np.where(enclosed)
    return list(zip(ys.tolist(), xs.tolist()))


def interior_holes(img: np.ndarray) -> int:
    return len(interior_hole_coords(img))


def torso_mean(img: np.ndarray) -> tuple[float, float, float] | None:
    a = img[50:100, 70:110, 3] > 80
    if not a.any():
        return None
    rgb = img[50:100, 70:110, :3][a].astype(np.float32)
    m = rgb.mean(axis=0)
    return float(m[0]), float(m[1]), float(m[2])


def magenta_count(img: np.ndarray) -> int:
    r = img[:, :, 0].astype(np.int16)
    g = img[:, :, 1].astype(np.int16)
    b = img[:, :, 2].astype(np.int16)
    a = img[:, :, 3]
    mag = (a > 10) & (r > 183) & (b > 158) & (g < 97)
    return int(mag.sum())


def baseline(img: np.ndarray) -> int:
    a = img[:, :, 3] > 40
    ys, _ = np.where(a)
    return int(ys.max()) if len(ys) else -1


def foot_x(img: np.ndarray) -> int:
    a = img[:, :, 3] > 40
    band = a[130:150]
    _ys, xs = np.where(band)
    return int(np.median(xs)) if len(xs) else -1


def audit_sheet(path: Path) -> tuple[Image.Image, list[str]]:
    arr = np.array(Image.open(path).convert("RGBA"), dtype=np.uint8)
    scale = 2
    pad = 6
    label_h = 18
    title_h = 28
    row_h = CH * scale + label_h + pad
    width = pad + 6 * (CW * scale + pad)
    height = title_h + len(ANIMS) * row_h + pad
    canvas = Image.new("RGBA", (width, height), (18, 14, 16, 255))
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 6), path.name, fill=(232, 206, 140, 255), font=_font(16))
    notes: list[str] = []
    y = title_h
    for name, row, n in ANIMS:
        draw.text((pad, y), name, fill=(200, 186, 160, 255), font=_font(12))
        y += 16
        bases = []
        feet = []
        means = []
        x = pad
        for col in range(n):
            im = cell(arr, row, col)
            hole_px = interior_hole_coords(im)
            holes = len(hole_px)
            mag = magenta_count(im)
            b = baseline(im)
            f = foot_x(im)
            bases.append(b)
            feet.append(f)
            means.append(torso_mean(im))
            fr = Image.fromarray(im, "RGBA").resize((CW * scale, CH * scale), Image.NEAREST)
            tile = Image.new("RGBA", fr.size, (40, 34, 32, 255))
            tile.alpha_composite(fr)
            if holes or mag:
                overlay = Image.new("RGBA", fr.size, (0, 0, 0, 0))
                od = ImageDraw.Draw(overlay)
                if holes:
                    od.rectangle((2, 2, fr.width - 3, 10), fill=(220, 40, 40, 180))
                    for hy, hx in hole_px:
                        cx, cy = hx * scale, hy * scale
                        od.ellipse((cx - 4, cy - 4, cx + 4, cy + 4), outline=(255, 220, 40, 255))
                if mag:
                    od.rectangle((2, 12, fr.width - 3, 20), fill=(220, 40, 200, 180))
                tile.alpha_composite(overlay)
            canvas.alpha_composite(tile, (x, y))
            tag = f"{col}"
            if holes:
                tag += f" h{holes}"
                notes.append(f"{path.name} {name}[{col}] holes={holes} {hole_px[:4]}")
            if mag:
                tag += f" m{mag}"
                notes.append(f"{path.name} {name}[{col}] magenta={mag}")
            draw.text((x + 2, y + fr.height + 1), tag, fill=(160, 150, 140, 255), font=_font(10))
            x += CW * scale + pad
        if name != "death" and bases:
            valid = [v for v in bases if v >= 0]
            if valid and max(valid) - min(valid) > 6:
                notes.append(f"{path.name} {name} baseline jump {min(valid)}..{max(valid)}")
        if name not in ("death", "hurt") and means:
            deltas = []
            prev = None
            for m in means:
                if m is None:
                    continue
                if prev is not None:
                    deltas.append(max(abs(m[i] - prev[i]) for i in range(3)))
                prev = m
            if deltas and max(deltas) > 28:
                notes.append(f"{path.name} {name} lighting jump {max(deltas):.1f}")
        y += CH * scale + label_h + pad - 16
    return canvas, notes


def arm_sheet() -> tuple[Image.Image, list[str]]:
    notes: list[str] = []
    scale = 4
    pad = 12
    tile_w, tile_h = 96 * scale, 56 * scale
    cols = 6
    rows = 2
    header = 36
    canvas = Image.new(
        "RGBA",
        (pad + cols * (tile_w + pad), header + rows * (tile_h + 28 + pad)),
        (16, 12, 14, 255),
    )
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 8), "Aim-arm overlays  —  shared 96×56, pivot 72,24 / palm 34,25", fill=(230, 204, 140, 255), font=_font(16))
    for i, (who, kind) in enumerate(ARMS):
        path = SURV / f"{who}_arm_{kind}.png"
        r, c = divmod(i, cols)
        x = pad + c * (tile_w + pad)
        y = header + r * (tile_h + 28 + pad)
        bg = Image.new("RGBA", (tile_w, tile_h), (36, 28, 26, 255))
        canvas.alpha_composite(bg, (x, y))
        if path.exists():
            arm = Image.open(path).convert("RGBA")
            arr = np.array(arm)
            holes = interior_holes(arr)
            mag = magenta_count(arr)
            spr = arm.resize((tile_w, tile_h), Image.NEAREST)
            canvas.alpha_composite(spr, (x, y))
            tag = f"{who} {kind}"
            if holes:
                tag += f" h{holes}"
                notes.append(f"{path.name} holes={holes}")
            if mag:
                tag += f" m{mag}"
                notes.append(f"{path.name} magenta={mag}")
            draw.text((x, y + tile_h + 4), tag, fill=(200, 190, 170, 255), font=_font(12))
            # pivot / palm ticks
            d = ImageDraw.Draw(canvas)
            d.ellipse((x + 72 * scale - 2, y + 24 * scale - 2, x + 72 * scale + 2, y + 24 * scale + 2), outline=(255, 220, 80, 255))
            d.ellipse((x + 34 * scale - 2, y + 25 * scale - 2, x + 34 * scale + 2, y + 25 * scale + 2), outline=(80, 220, 255, 255))
    return canvas, notes


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    all_notes: list[str] = []
    for who, path in CHARS:
        if not path.exists():
            all_notes.append(f"MISSING {path}")
            continue
        canvas, notes = audit_sheet(path)
        dest = OUT / f"survivor_clip_audit_{who}.png"
        canvas.convert("RGB").save(dest)
        print("wrote", dest)
        all_notes.extend(notes)
    arms, arm_notes = arm_sheet()
    dest = OUT / "survivor_arm_overlay_audit.png"
    arms.convert("RGB").save(dest)
    print("wrote", dest)
    all_notes.extend(arm_notes)
    stacked: list[Image.Image] = []
    max_w = 0
    for who, path in CHARS:
        dest = OUT / f"survivor_clip_audit_{who}.png"
        if dest.exists():
            im = Image.open(dest).convert("RGB")
            stacked.append(im)
            max_w = max(max_w, im.width)
    if stacked:
        total_h = sum(im.height for im in stacked) + 12 * (len(stacked) - 1)
        combo = Image.new("RGB", (max_w, total_h), (12, 10, 12))
        yy = 0
        for im in stacked:
            combo.paste(im, (0, yy))
            yy += im.height + 12
        combo_path = OUT / "survivor_clip_audit_all.png"
        combo.save(combo_path)
        print("wrote", combo_path)
    summary = OUT / "survivor_clip_audit_summary.txt"
    if all_notes:
        summary.write_text("\n".join(all_notes) + "\n")
    else:
        summary.write_text("ok: no interior holes, magenta, or baseline jumps\n")
    print("wrote", summary)
    print("issues", len(all_notes))
    for n in all_notes[:40]:
        print(" ", n)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
