#!/usr/bin/env python3
"""Append leg-stun / fall-down / crawl / crawl-death rows to the skinny sheet.

Existing rows 0–13 (standing clips) are copied byte-for-byte. New rows 14–20
are built from those standing/death cells so the crawl set matches the
Last-Stand pixel art without shifting any standing frame indices.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHEET_PATH = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
JSON_PATH = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.json"
PREVIEW_PATH = Path("/opt/cursor/artifacts/skinny_zombie_crawl_sheet_preview.png")

CELL_W = 146
CELL_H = 128
BASELINE = 120
ORIG_ROWS = 14
NEW_ROWS = 7
SHEET_COLS = 6

NEW_ANIMS = [
    {"name": "leg_stun", "frames": 4, "fps": 12.0, "loop": False, "row": 14},
    {"name": "fall_down", "frames": 6, "fps": 10.0, "loop": False, "row": 15},
    {"name": "crawl_left", "frames": 6, "fps": 6.0, "loop": True, "row": 16},
    {"name": "crawl_right", "frames": 6, "fps": 6.0, "loop": True, "row": 17},
    {"name": "crawl_attack_left", "frames": 4, "fps": 8.0, "loop": False, "row": 18},
    {"name": "crawl_attack_right", "frames": 4, "fps": 8.0, "loop": False, "row": 19},
    {"name": "crawl_death", "frames": 6, "fps": 8.0, "loop": False, "row": 20},
]


def fg(arr: np.ndarray) -> np.ndarray:
    return arr[:, :, 3] > 24


def bbox(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.nonzero(mask)
    if ys.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def crop(arr: np.ndarray, box: tuple[int, int, int, int], pad: int = 0) -> np.ndarray:
    x0, y0, x1, y1 = box
    h, w = arr.shape[:2]
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(w - 1, x1 + pad)
    y1 = min(h - 1, y1 + pad)
    return arr[y0 : y1 + 1, x0 : x1 + 1].copy()


def paste(dst: np.ndarray, src: np.ndarray, x: int, y: int) -> None:
    dh, dw = dst.shape[:2]
    sh, sw = src.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(dw, x + sw), min(dh, y + sh)
    if x1 <= x0 or y1 <= y0:
        return
    sx0, sy0 = x0 - x, y0 - y
    patch = src[sy0 : sy0 + (y1 - y0), sx0 : sx0 + (x1 - x0)]
    view = dst[y0:y1, x0:x1]
    a = patch[:, :, 3:4].astype(np.float32) / 255.0
    view[:] = np.clip(patch.astype(np.float32) * a + view.astype(np.float32) * (1.0 - a), 0, 255).astype(np.uint8)


def cell_at(sheet: np.ndarray, row: int, col: int) -> np.ndarray:
    y = row * CELL_H
    x = col * CELL_W
    return sheet[y : y + CELL_H, x : x + CELL_W].copy()


def flip_h(arr: np.ndarray) -> np.ndarray:
    return arr[:, ::-1].copy()


def empty_cell() -> np.ndarray:
    return np.zeros((CELL_H, CELL_W, 4), dtype=np.uint8)


def figure_crop(cell: np.ndarray) -> np.ndarray:
    bb = bbox(fg(cell))
    if bb is None:
        return cell
    return crop(cell, bb, pad=1)


def place_feet(figure: np.ndarray, dx: int = 0, lift: int = 0) -> np.ndarray:
    cell = empty_cell()
    dest_y = BASELINE - figure.shape[0] + 1 - lift
    dest_x = int(CELL_W * 0.5 - figure.shape[1] * 0.5) + dx
    paste(cell, figure, dest_x, dest_y)
    return cell


def rotate_nearest(arr: np.ndarray, deg: float) -> np.ndarray:
    img = Image.fromarray(arr, "RGBA")
    return np.array(img.rotate(deg, resample=Image.Resampling.NEAREST, expand=True))


def scale_nearest(arr: np.ndarray, sx: float, sy: float) -> np.ndarray:
    h, w = arr.shape[:2]
    nw = max(1, int(round(w * sx)))
    nh = max(1, int(round(h * sy)))
    img = Image.fromarray(arr, "RGBA")
    return np.array(img.resize((nw, nh), Image.Resampling.NEAREST))


def shift_cell(cell: np.ndarray, dx: int, dy: int) -> np.ndarray:
    out = empty_cell()
    paste(out, cell, dx, dy)
    return out


def dab_blood(cell: np.ndarray, local: tuple[int, int] | None = None, radius: int = 3) -> np.ndarray:
    """Small dull blood spot — never recolor a whole limb."""
    out = cell.copy()
    mask = fg(out)
    bb = bbox(mask)
    if bb is None:
        return out
    x0, y0, x1, y1 = bb
    if local is None:
        cx = (x0 + x1) // 2
        cy = y0 + int((y1 - y0) * 0.72)
    else:
        cx, cy = local
    yy, xx = np.ogrid[: out.shape[0], : out.shape[1]]
    blob = ((xx - cx) ** 2 + (yy - cy) ** 2) <= radius * radius
    keep = blob & mask
    out[keep, 0] = np.clip(out[keep, 0].astype(np.int16) // 2 + 96, 0, 255).astype(np.uint8)
    out[keep, 1] = np.clip(out[keep, 1].astype(np.int16) // 3 + 22, 0, 255).astype(np.uint8)
    out[keep, 2] = np.clip(out[keep, 2].astype(np.int16) // 3 + 20, 0, 255).astype(np.uint8)
    return out


def extract_head(cell: np.ndarray) -> np.ndarray:
    fig = figure_crop(cell)
    h = max(8, int(fig.shape[0] * 0.24))
    w = fig.shape[1]
    x0 = max(0, w // 2 - 10)
    x1 = min(w, w // 2 + 10)
    return fig[:h, x0:x1].copy()


def raise_head_on_prone(prone_cell: np.ndarray, head: np.ndarray, facing_left: bool, lift: int, reach: int) -> np.ndarray:
    """Take a prone death frame and rest the standing head at the leading end, slightly raised."""
    cell = prone_cell.copy()
    mask = fg(cell)
    bb = bbox(mask)
    if bb is None:
        return cell
    x0, y0, x1, y1 = bb
    if facing_left:
        hx = x0 - 2 + reach
    else:
        hx = x1 - head.shape[1] + 2 - reach
    hy = y0 - lift
    paste(cell, head, hx, hy)
    return cell


def crawl_cycle(prone: np.ndarray, facing_left: bool, n: int = 6) -> list[np.ndarray]:
    frames: list[np.ndarray] = []
    # Horizontal pull + slight body bob. The death-4 prone already has a head.
    pulls = [0, 5, 10, 7, 3, -2]
    for i in range(n):
        pull = pulls[i]
        dx = -pull if facing_left else pull
        body = shift_cell(prone, dx, 1 if i % 2 else 0)
        frames.append(dab_blood(body))
    return frames


def crawl_attack(prone: np.ndarray, facing_left: bool) -> list[np.ndarray]:
    frames: list[np.ndarray] = []
    reaches = [2, 10, 16, 6]
    for i, r in enumerate(reaches):
        dx = -r if facing_left else r
        body = shift_cell(prone, dx, -1 if i == 2 else 0)
        mask = fg(body)
        bb = bbox(mask)
        if bb is not None:
            x0, y0, x1, y1 = bb
            band_x0 = x0 if facing_left else max(x0, x1 - 10)
            band_x1 = min(x0 + 10, x1) if facing_left else x1
            arm = body[y0 : y0 + max(6, (y1 - y0) // 3), band_x0 : band_x1 + 1].copy()
            extra = -r if facing_left else r
            paste(body, arm, band_x0 + extra, y0 - 2)
        frames.append(dab_blood(body))
    return frames


def leg_stun_frames(injured: list[np.ndarray]) -> list[np.ndarray]:
    # Brief hitch: dip the standing limp, don't collapse yet.
    dips = [0, 4, 9, 3]
    out: list[np.ndarray] = []
    for i, dip in enumerate(dips):
        src = injured[min(i, len(injured) - 1)]
        out.append(dab_blood(shift_cell(src, 2 if i in (1, 2) else 0, dip)))
    return out


def fall_down_frames(
    injured: np.ndarray,
    death: list[np.ndarray],
    crawl_ready: np.ndarray,
) -> list[np.ndarray]:
    """Knee buckle → drop to a head-up crawl pose. Last frames are NOT the standing-death corpse."""
    frames = [
        dab_blood(shift_cell(injured, 0, 6)),
        dab_blood(shift_cell(injured, 4, 16)),
        dab_blood(death[1]),
        dab_blood(death[2]),
        dab_blood(death[3]),
        crawl_ready,
    ]
    return frames


def crawl_death_frames(crawl: np.ndarray) -> list[np.ndarray]:
    """From crawling posture, slump face-first into the pavement — not a standing collapse."""
    frames: list[np.ndarray] = []
    crawl_fig = figure_crop(crawl)
    for i in range(6):
        t = i / 5.0
        flat = scale_nearest(crawl_fig, 1.0 + 0.16 * t, 1.0 - 0.48 * t)
        cell = place_feet(flat, dx=int(-5 * t), lift=-int(3 * t))
        frames.append(dab_blood(cell))
    return frames


def build() -> dict:
    # Always start from the original 14-row sheet if the file was already extended.
    sheet_img = Image.open(SHEET_PATH).convert("RGBA")
    orig = np.array(sheet_img)
    standing = orig[: ORIG_ROWS * CELL_H, : SHEET_COLS * CELL_W].copy()

    injured_leg = [cell_at(standing, 7, c) for c in range(4)]
    death = [cell_at(standing, 13, c) for c in range(6)]
    idle = [cell_at(standing, 2, c) for c in range(4)]
    walk_left = cell_at(standing, 0, 1)

    # Death frame 4 is prone but not the pancake corpse (that's frame 5).
    prone_left = death[4]
    prone_right = flip_h(death[4])

    crawl_left = crawl_cycle(prone_left, True)
    crawl_right = crawl_cycle(prone_right, False)
    atk_left = crawl_attack(prone_left, True)
    atk_right = crawl_attack(prone_right, False)
    stun = leg_stun_frames(injured_leg)
    fall = fall_down_frames(injured_leg[2], death, crawl_right[0])
    cdeath = crawl_death_frames(crawl_left[1])

    rows_frames = {
        "leg_stun": stun,
        "fall_down": fall,
        "crawl_left": crawl_left,
        "crawl_right": crawl_right,
        "crawl_attack_left": atk_left,
        "crawl_attack_right": atk_right,
        "crawl_death": cdeath,
    }

    out = np.zeros(((ORIG_ROWS + NEW_ROWS) * CELL_H, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    out[: ORIG_ROWS * CELL_H] = standing
    for spec in NEW_ANIMS:
        frames = rows_frames[spec["name"]]
        row = int(spec["row"])
        for i, fr in enumerate(frames):
            cell = fr if fr.shape == (CELL_H, CELL_W, 4) else place_feet(figure_crop(fr))
            y = row * CELL_H
            x = i * CELL_W
            out[y : y + CELL_H, x : x + CELL_W] = cell

    Image.fromarray(out, "RGBA").save(SHEET_PATH, "PNG", optimize=True)
    print("wrote", SHEET_PATH, out.shape[1], "x", out.shape[0])

    meta = json.loads(JSON_PATH.read_text())
    meta["rows"] = ORIG_ROWS + NEW_ROWS
    packed = meta.setdefault("animations", {})
    for spec in NEW_ANIMS:
        packed[spec["name"]] = {
            "row": int(spec["row"]),
            "col": 0,
            "frames": int(spec["frames"]),
            "fps": float(spec["fps"]),
            "loop": bool(spec["loop"]),
        }
    JSON_PATH.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", JSON_PATH)

    preview = render_preview(out, packed)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)
    return meta


def render_preview(sheet: np.ndarray, packed: dict) -> Image.Image:
    img = Image.fromarray(sheet, "RGBA")
    bg = Image.new("RGBA", img.size, (16, 12, 14, 255))
    bg.paste(img, (0, 0), img)
    draw = ImageDraw.Draw(bg)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    name_by_row = {}
    for name, spec in packed.items():
        if "alias_of" in spec:
            continue
        name_by_row[int(spec["row"])] = name
    for r, name in sorted(name_by_row.items()):
        y = r * CELL_H
        draw.line([(0, y), (bg.size[0], y)], fill=(60, 50, 40, 255), width=1)
        color = (255, 210, 120, 255) if r >= ORIG_ROWS else (210, 190, 150, 255)
        draw.text((6, y + 4), name, fill=color, font=font)
    return bg


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
