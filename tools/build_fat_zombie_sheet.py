#!/usr/bin/env python3
"""Assemble the fat Black zombie RGBA sprite sheet from the staged chroma-key pose.

Reuses the skinny/heavy cell layout, animation names, frame counts, fps, and
state timings. The Airline Dr. prototype heavyset Black man (stained white tank
top, dark pants) is posed into walk / run / attack / injury / hit / knockdown /
crawl / death / headshot-death clips.

Writes:
  assets/sprites/zombies/fat_zombie_sheet.png
  assets/sprites/zombies/fat_zombie_sheet.json
  /opt/cursor/artifacts/fat_zombie_sheet_preview.png
"""
from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
STORE_SRC = Path("/cursor/stores/bot/fat_zombie_sprite.jpg")
REPO_SRC = ROOT / "art" / "source" / "fat_zombie" / "fat_zombie_sprite.jpg"
OUT_DIR = ROOT / "assets" / "sprites" / "zombies"
PREVIEW_PATH = Path("/opt/cursor/artifacts/fat_zombie_sheet_preview.png")

HEAVY_PY = ROOT / "tools" / "build_heavy_zombie_sheet.py"
_spec = importlib.util.spec_from_file_location("build_heavy_zombie_sheet", HEAVY_PY)
heavy = importlib.util.module_from_spec(_spec)
assert _spec.loader is not None
_spec.loader.exec_module(heavy)

CELL_W = heavy.CELL_W
CELL_H = heavy.CELL_H
BASELINE = heavy.BASELINE
TARGET_STANDING = heavy.TARGET_STANDING
SHEET_COLS = heavy.SHEET_COLS


def src_path() -> Path:
    if STORE_SRC.exists():
        return STORE_SRC
    return REPO_SRC


def extract_standing():
    """Key the RIGHT-facing source still into a 146x128 cell on the baseline."""
    path = src_path()
    print("source", path)
    rgb = heavy.load_rgb(path)
    rgba = heavy.chroma_key_rgba(rgb)
    fringe = heavy.green_fringe_count(rgba)
    print(f"keyed {rgba.shape} fringe={fringe} opaque={int((rgba[:,:,3]>24).sum())}")
    if fringe != 0:
        r = rgba[:, :, 0].astype("int16")
        g = rgba[:, :, 1].astype("int16")
        b = rgba[:, :, 2].astype("int16")
        chroma = (rgba[:, :, 3] > 0) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
        rgba[chroma] = 0
        fringe = heavy.green_fringe_count(rgba)
        print(f"fringe after last-ditch {fringe}")
    bb = heavy.bbox_of(heavy.fg_mask(rgba))
    if bb is None:
        raise RuntimeError("chroma key produced an empty figure")
    cropped = heavy.crop_rgba(rgba, bb, pad=2)
    h = heavy.standing_height(cropped)
    factor = TARGET_STANDING / float(max(h, 1))
    scaled = heavy.scale_frame(cropped, factor)
    cell = heavy.place_on_cell(scaled)
    print(f"standing cell opaque={int((cell[:,:,3]>24).sum())} height={heavy.standing_height(cell)}")
    return cell


def collar_y(cell):
    """Tank-top collar sits a little higher than the maroon heavy shirt."""
    a = heavy.fg_mask(cell)
    bb = heavy.bbox_of(a)
    if bb is None:
        return 50
    _x0, y0, _x1, y1 = bb
    h = y1 - y0 + 1
    return int(y0 + max(10, h * 0.20))


def build() -> dict:
    # Patch collar_y so headshot stumps sit on the tank-top neck, not the belly.
    heavy.collar_y = collar_y

    stand_right = extract_standing()
    stand_left = heavy.flip_h(stand_right)

    walk_right = [heavy.pose_walk(stand_right, i, 6, run=False) for i in range(6)]
    walk_left = [heavy.flip_h(f) for f in walk_right]
    idle = [heavy.pose_idle(stand_right, i, 4) for i in range(4)]
    attack_right = [heavy.pose_attack(stand_right, i, 4) for i in range(4)]
    attack_left = [heavy.flip_h(f) for f in attack_right]
    inj_torso = [heavy.stain_region(heavy.pose_hunch(stand_right, i), 52, 86, 50, 100, 0.5) for i in range(4)]
    inj_arm = [heavy.stain_region(heavy.pose_hunch(stand_right, i), 48, 78, 78, 120, 0.55) for i in range(4)]
    inj_leg = [heavy.stain_region(heavy.pose_hunch(stand_right, i, limp=True), 88, 120, 60, 110, 0.5) for i in range(4)]
    hit_recoil = [heavy.pose_recoil(stand_right, i, 4, head=False) for i in range(4)]
    hit_body_right = [heavy.stain_region(heavy.pose_recoil(stand_right, i), 54, 88, 52, 98, 0.35) for i in range(4)]
    hit_body_left = [heavy.flip_h(f) for f in hit_body_right]
    hit_head_right = [heavy.pose_recoil(stand_right, i, 4, head=True) for i in range(4)]
    hit_head_left = [heavy.flip_h(f) for f in hit_head_right]
    death = heavy.death_frames(stand_left)
    leg_stun = heavy.leg_stun_frames(stand_left)
    fall_down = heavy.fall_down_frames(stand_left)
    crawl_right = heavy.crawl_frames(stand_right, attack=False)
    crawl_left = [heavy.flip_h(f) for f in crawl_right]
    crawl_attack_right = heavy.crawl_frames(stand_right, attack=True)
    crawl_attack_left = [heavy.flip_h(f) for f in crawl_attack_right]
    crawl_death = heavy.crawl_death_frames(crawl_left[0] if crawl_left else stand_left)
    headshot = heavy.headshot_frames(stand_left, high_overkill=True)
    headshot_partial = heavy.headshot_frames(stand_left, high_overkill=False)

    rows_frames = {
        "walk_left": walk_left,
        "walk_right": walk_right,
        "run_left": walk_left,
        "run_right": walk_right,
        "idle": idle,
        "attack_left": attack_left,
        "attack_right": attack_right,
        "injured_torso": inj_torso,
        "injured_arm": inj_arm,
        "injured_leg": inj_leg,
        "walk_one_arm": inj_arm,
        "run_one_arm": inj_arm,
        "idle_one_arm": inj_arm,
        "attack_one_arm_left": [heavy.flip_h(f) for f in inj_arm],
        "attack_one_arm_right": inj_arm,
        "hit_recoil": hit_recoil,
        "hit_body_left": hit_body_left,
        "hit_body_right": hit_body_right,
        "hit_head_left": hit_head_left,
        "hit_head_right": hit_head_right,
        "death": death,
        "fall": death,
        "leg_stun": leg_stun,
        "fall_down": fall_down,
        "crawl_left": crawl_left,
        "crawl_right": crawl_right,
        "crawl_attack_left": crawl_attack_left,
        "crawl_attack_right": crawl_attack_right,
        "crawl_death": crawl_death,
        "headshot_death": headshot,
        "headshot_death_partial": headshot_partial,
    }

    skinny = heavy.skinny_anim_table()
    n_rows = 23
    import numpy as np

    sheet = np.zeros((n_rows * CELL_H, SHEET_COLS * CELL_W, 4), dtype=np.uint8)
    packed: dict[str, dict] = {}
    for name, info in skinny.items():
        frames = rows_frames.get(name)
        if not frames:
            print("missing clip", name)
            continue
        row = int(info.get("row", 0))
        n = int(info.get("frames", len(frames)))
        collapse = name in ("death", "fall", "crawl_death", "headshot_death", "headshot_death_partial")
        for i in range(n):
            fr = frames[min(i, len(frames) - 1)]
            cell = fr if fr.shape[0] == CELL_H and fr.shape[1] == CELL_W else heavy.place_on_cell(fr, collapse=collapse)
            y = row * CELL_H
            x = i * CELL_W
            sheet[y : y + CELL_H, x : x + CELL_W] = cell
        packed[name] = {
            "row": row,
            "col": 0,
            "frames": n,
            "fps": float(info.get("fps", 8.0)),
            "loop": bool(info.get("loop", False)),
        }
        if "alias_of" in info:
            packed[name]["alias_of"] = info["alias_of"]
        if "source" in info:
            packed[name]["source"] = info["source"]

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sheet_img = Image.fromarray(sheet, "RGBA")
    png_path = OUT_DIR / "fat_zombie_sheet.png"
    sheet_img.save(png_path, "PNG", optimize=True)
    print("wrote", png_path, sheet_img.size)

    meta = {
        "set_id": "fat",
        "sheet": "res://assets/sprites/zombies/fat_zombie_sheet.png",
        "cell_width": CELL_W,
        "cell_height": CELL_H,
        "columns": SHEET_COLS,
        "rows": n_rows,
        "baseline": BASELINE,
        "target_standing": TARGET_STANDING,
        "animations": packed,
    }
    json_path = OUT_DIR / "fat_zombie_sheet.json"
    json_path.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", json_path)

    fringe = heavy.green_fringe_count(sheet)
    opaque = int((sheet[:, :, 3] > 24).sum())
    print(f"sheet opaque={opaque} green_fringe={fringe}")
    if fringe != 0:
        raise RuntimeError(f"green fringe pixels remain: {fringe}")

    preview = heavy.render_sheet_preview(sheet_img, packed)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)
    return meta


def main() -> int:
    build()
    return 0


if __name__ == "__main__":
    sys.exit(main())
