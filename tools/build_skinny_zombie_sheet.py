#!/usr/bin/env python3
"""Assemble the skinny-zombie master RGBA sprite sheet.

Reads Last-Stand-style chroma-key strips, keys out #00FF00 with green
despill, normalizes standing height, plants every frame on a shared
feet baseline, mirrors directional cycles, and writes:

  assets/sprites/zombies/skinny_zombie_sheet.png
  assets/sprites/zombies/skinny_zombie_sheet.json
  /opt/cursor/artifacts/skinny_zombie_sheet_preview.png
"""
from __future__ import annotations

import json
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
STORE_SRC = Path("/cursor/stores/bot/skinny_zombie_art")
REPO_SRC = ROOT / "art" / "source" / "skinny_zombie"
OUT_DIR = ROOT / "assets" / "sprites" / "zombies"
PREVIEW_PATH = Path("/opt/cursor/artifacts/skinny_zombie_sheet_preview.png")

TARGET_STANDING = 96  # pixels, top-of-head to soles for an upright frame
PAD_X = 28
PAD_TOP = 20
PAD_BOTTOM = 8
SHEET_COLS = 6

# Master animation table — keep in lockstep with ZombieAnimationLibrary.
ANIMATIONS: list[dict] = [
    {"name": "walk_left", "frames": 6, "fps": 8.0, "loop": True, "row": 0},
    {"name": "walk_right", "frames": 6, "fps": 8.0, "loop": True, "row": 1},
    {"name": "idle", "frames": 4, "fps": 4.0, "loop": True, "row": 2},
    {"name": "attack_left", "frames": 4, "fps": 10.0, "loop": False, "row": 3},
    {"name": "attack_right", "frames": 4, "fps": 10.0, "loop": False, "row": 4},
    {"name": "injured_torso", "frames": 4, "fps": 6.0, "loop": True, "row": 5},
    {"name": "injured_arm", "frames": 4, "fps": 6.0, "loop": True, "row": 6},
    {"name": "injured_leg", "frames": 4, "fps": 6.0, "loop": True, "row": 7},
    {"name": "hit_recoil", "frames": 4, "fps": 12.0, "loop": False, "row": 8},
    {"name": "hit_body_left", "frames": 4, "fps": 12.0, "loop": False, "row": 9},
    {"name": "hit_body_right", "frames": 4, "fps": 12.0, "loop": False, "row": 10},
    {"name": "hit_head_left", "frames": 4, "fps": 12.0, "loop": False, "row": 11},
    {"name": "hit_head_right", "frames": 4, "fps": 12.0, "loop": False, "row": 12},
    {"name": "death", "frames": 6, "fps": 8.0, "loop": False, "row": 13},
    {"name": "fall", "frames": 6, "fps": 8.0, "loop": False, "row": 13, "alias_of": "death"},
    # Rows 14–20 are appended by tools/extend_skinny_zombie_crawl.py after this pack.
]


def src_dir() -> Path:
    if STORE_SRC.exists() and (STORE_SRC / "idle_4frames.jpg").exists():
        return STORE_SRC
    return REPO_SRC


def load_rgb(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGB"))


def chroma_key_rgba(rgb: np.ndarray) -> np.ndarray:
    """Key #00FF00 with a soft edge and green-despill on ink outlines."""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    greenness = g - max_rb
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b

    # Soft key: greenness 10 -> opaque, 42 -> transparent.
    soft = np.clip((greenness - 10.0) / 32.0, 0.0, 1.0)
    alpha = 1.0 - soft
    hard_bg = (greenness > 42.0) & (g > 110.0)
    alpha = np.where(hard_bg, 0.0, alpha)

    # Blood spray is red on green; JPEG fringes it with lime. Never key red out.
    is_blood = (r > 48.0) & (r > g + 18.0) & (r > b + 10.0)
    alpha = np.where(is_blood, np.maximum(alpha, 0.92), alpha)

    # Keep dark ink even if JPEG leaked a little green into the outline.
    ink = (luma < 58.0) & (greenness < 75.0) & (~hard_bg)
    alpha = np.where(ink, np.maximum(alpha, 0.94), alpha)

    # Despill: pull leftover G down toward max(R, B).
    spill = np.maximum(0.0, g - max_rb)
    spill_k = np.clip(greenness / 22.0, 0.0, 1.0)
    g2 = g - spill * spill_k
    edge = (alpha > 0.04) & (alpha < 0.97)
    g2 = np.where(edge, np.minimum(g2, max_rb + 3.0), g2)
    # Extra despill on near-transparent fringe so no lime halo survives.
    g2 = np.where(alpha < 0.35, np.minimum(g2, max_rb), g2)
    g2 = np.clip(g2, 0.0, 255.0)

    a8 = np.clip(np.rint(alpha * 255.0), 0, 255).astype(np.uint8)
    out = np.stack(
        [
            np.clip(np.rint(r), 0, 255).astype(np.uint8),
            np.clip(np.rint(g2), 0, 255).astype(np.uint8),
            np.clip(np.rint(b), 0, 255).astype(np.uint8),
            a8,
        ],
        axis=2,
    )
    out[a8 == 0] = 0
    return out


def _cleanup_alpha(rgba: np.ndarray) -> np.ndarray:
    """Drop isolated specks; fill 1-px holes inside the figure."""
    a = rgba[:, :, 3] > 24
    h, w = a.shape
    # Remove tiny components (< 18 px) that are not near a large blob.
    labels, comps = _label(a)
    keep = np.zeros_like(a)
    large = [i for i, pix in comps.items() if len(pix) >= 18]
    if not large:
        large = list(comps.keys())
    large_set = set(large)
    for i, pix in comps.items():
        if i in large_set:
            for y, x in pix:
                keep[y, x] = True
            continue
        # Keep blood specks near a large component.
        ys = [p[0] for p in pix]
        xs = [p[1] for p in pix]
        cy, cx = float(np.mean(ys)), float(np.mean(xs))
        near = False
        for j in large:
            jys = [p[0] for p in comps[j]]
            jxs = [p[1] for p in comps[j]]
            if abs(cy - float(np.mean(jys))) < 90 and abs(cx - float(np.mean(jxs))) < 90:
                near = True
                break
        mean_r = float(np.mean([rgba[y, x, 0] for y, x in pix])) if pix else 0.0
        if near or mean_r > 90.0:
            for y, x in pix:
                keep[y, x] = True
    # Vectorized 4-neighbor hole fill for 1px interior gaps.
    n = np.zeros(keep.shape, dtype=np.uint8)
    n[1:-1, 1:-1] = (
        keep[:-2, 1:-1].astype(np.uint8)
        + keep[2:, 1:-1].astype(np.uint8)
        + keep[1:-1, :-2].astype(np.uint8)
        + keep[1:-1, 2:].astype(np.uint8)
    )
    filled = keep | ((~keep) & (n >= 3))
    out = rgba.copy()
    out[~filled] = 0
    return out


def _label(mask: np.ndarray) -> tuple[np.ndarray, dict[int, list[tuple[int, int]]]]:
    h, w = mask.shape
    labels = np.zeros((h, w), dtype=np.int32)
    comps: dict[int, list[tuple[int, int]]] = {}
    lid = 0
    ys, xs = np.nonzero(mask)
    for y, x in zip(ys.tolist(), xs.tolist()):
        if labels[y, x] != 0:
            continue
        lid += 1
        q: deque[tuple[int, int]] = deque([(y, x)])
        labels[y, x] = lid
        pix: list[tuple[int, int]] = []
        while q:
            cy, cx = q.popleft()
            pix.append((cy, cx))
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                ny, nx = cy + dy, cx + dx
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and labels[ny, nx] == 0:
                    labels[ny, nx] = lid
                    q.append((ny, nx))
        comps[lid] = pix
    return labels, comps


def fg_mask(rgba: np.ndarray) -> np.ndarray:
    return rgba[:, :, 3] > 24


def bbox_of(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.nonzero(mask)
    if ys.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def row_bands(rgba: np.ndarray, expected: int) -> list[tuple[int, int]]:
    occ = fg_mask(rgba).any(axis=1)
    runs: list[tuple[int, int]] = []
    inside = False
    start = 0
    for i, v in enumerate(occ.tolist()):
        if v and not inside:
            inside = True
            start = i
        elif not v and inside:
            inside = False
            runs.append((start, i - 1))
    if inside:
        runs.append((start, occ.size - 1))
    # Merge thin gaps (blood droplets).
    merged: list[tuple[int, int]] = []
    for a, b in runs:
        if merged and a - merged[-1][1] <= 6:
            merged[-1] = (merged[-1][0], b)
        else:
            merged.append((a, b))
    long = [r for r in merged if r[1] - r[0] >= 40]
    if len(long) == expected:
        return long
    h = rgba.shape[0]
    rh = h // expected
    return [(i * rh, min(h - 1, (i + 1) * rh - 1)) for i in range(expected)]


def occupancy_runs(mask: np.ndarray, min_w: int = 8) -> list[tuple[int, int]]:
    occ = mask.any(axis=0)
    runs: list[tuple[int, int]] = []
    inside = False
    start = 0
    for i, v in enumerate(occ.tolist()):
        if v and not inside:
            inside = True
            start = i
        elif not v and inside:
            inside = False
            if i - 1 - start + 1 >= min_w:
                runs.append((start, i - 1))
    if inside and occ.size - 1 - start + 1 >= min_w:
        runs.append((start, occ.size - 1))
    return runs


def merge_runs_to_count(
    runs: list[tuple[int, int]], expected: int, band_w: int
) -> list[tuple[int, int]]:
    if len(runs) == expected:
        return runs
    if len(runs) > expected:
        # Merge the closest pair until we hit expected (blood specks).
        cur = list(runs)
        while len(cur) > expected:
            gaps = [(cur[i + 1][0] - cur[i][1], i) for i in range(len(cur) - 1)]
            _gap, i = min(gaps)
            cur[i] = (cur[i][0], cur[i + 1][1])
            del cur[i + 1]
        return cur
    # Too few — overlapping figures. Fall back to even split.
    cw = band_w / expected
    return [(int(i * cw), int((i + 1) * cw) - 1) for i in range(expected)]


def crop_rgba(rgba: np.ndarray, box: tuple[int, int, int, int], pad: int = 2) -> np.ndarray:
    x0, y0, x1, y1 = box
    h, w = rgba.shape[:2]
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(w - 1, x1 + pad)
    y1 = min(h - 1, y1 + pad)
    return rgba[y0 : y1 + 1, x0 : x1 + 1].copy()


def _component_centroid(pix: list[tuple[int, int]]) -> tuple[float, float]:
    ys = [p[0] for p in pix]
    xs = [p[1] for p in pix]
    return float(np.mean(ys)), float(np.mean(xs))


def extract_row_frames(
    band: np.ndarray, expected: int, attach_particles: bool = False
) -> list[np.ndarray]:
    mask = fg_mask(band)
    runs = occupancy_runs(mask, min_w=6)
    mains = [r for r in runs if r[1] - r[0] >= 28]
    tiny = [r for r in runs if r[1] - r[0] < 28]
    separated = len(mains) == expected
    if separated:
        spans = list(mains)
        if attach_particles:
            for tx0, tx1 in tiny:
                tcx = 0.5 * (tx0 + tx1)
                j = min(
                    range(len(spans)),
                    key=lambda i: abs(tcx - 0.5 * (spans[i][0] + spans[i][1])),
                )
                sx0, sx1 = spans[j]
                spans[j] = (min(sx0, tx0), max(sx1, tx1))
        overlap = 8 if attach_particles else 2
    else:
        spans = merge_runs_to_count(runs if runs else mains, expected, band.shape[1])
        overlap = 30

    frames: list[np.ndarray] = []
    w = band.shape[1]
    for _i, (sx0, sx1) in enumerate(spans):
        x0 = max(0, sx0 - overlap)
        x1 = min(w - 1, sx1 + overlap)
        cell = band[:, x0 : x1 + 1]
        cm = fg_mask(cell)
        _labels, comps = _label(cm)
        if not comps:
            frames.append(_cleanup_alpha(cell))
            continue
        sizes = {k: len(v) for k, v in comps.items()}
        max_sz = max(sizes.values())
        inner_left = sx0 - x0
        inner_right = sx1 - x0
        inner_mid = 0.5 * (inner_left + inner_right)
        best_id = None
        best_score = -1e18
        for k, pix in comps.items():
            if sizes[k] < max_sz * 0.12:
                continue
            _cy, cx = _component_centroid(pix)
            in_inner = inner_left <= cx <= inner_right
            score = sizes[k] - abs(cx - inner_mid) * (4.0 if in_inner else 40.0)
            if in_inner:
                score += max_sz
            if score > best_score:
                best_score = score
                best_id = k
        keep = np.zeros_like(cm)
        for y, x in comps[best_id]:
            keep[y, x] = True
        if attach_particles:
            my, mx = _component_centroid(comps[best_id])
            for k, pix in comps.items():
                if k == best_id or sizes[k] > max_sz * 0.28:
                    continue
                cy, cx = _component_centroid(pix)
                # Blood hangs around head/torso, not a neighbour shoe on the ground.
                if abs(cx - mx) < 130 and cy < my + 24:
                    for y, x in pix:
                        keep[y, x] = True
        cut = cell.copy()
        cut[~keep] = 0
        bb = bbox_of(keep)
        fr = crop_rgba(cut, bb) if bb else cut
        frames.append(_cleanup_alpha(fr))
    if len(frames) != expected:
        raise RuntimeError(f"expected {expected} frames, got {len(frames)}")
    return frames


def extract_sheet_rows(path: Path, n_rows: int, frames_per_row: list[int]) -> list[list[np.ndarray]]:
    rgb = load_rgb(path)
    rgba = chroma_key_rgba(rgb)
    bands = row_bands(rgba, n_rows)
    out: list[list[np.ndarray]] = []
    for (y0, y1), n in zip(bands, frames_per_row):
        pad = 2
        y0p = max(0, y0 - pad)
        y1p = min(rgba.shape[0] - 1, y1 + pad)
        attach = n_rows >= 2 or "hit" in path.name or "death" in path.name or "attack" in path.name
        # Idle/run locomotion should not glue neighbouring stride feet together.
        if "idle" in path.name or "run" in path.name:
            attach = False
        out.append(extract_row_frames(rgba[y0p : y1p + 1], n, attach_particles=attach))
    return out


def standing_height(frame: np.ndarray) -> int:
    bb = bbox_of(fg_mask(frame))
    if bb is None:
        return 1
    return bb[3] - bb[1] + 1


def scale_frame(frame: np.ndarray, factor: float) -> np.ndarray:
    if abs(factor - 1.0) < 0.001:
        return frame
    h, w = frame.shape[:2]
    nw = max(1, int(round(w * factor)))
    nh = max(1, int(round(h * factor)))
    img = Image.fromarray(frame, "RGBA")
    return np.array(img.resize((nw, nh), Image.Resampling.LANCZOS))


def faces_left(frame: np.ndarray) -> bool:
    """Profile heuristic: skin in the head sits toward the facing direction."""
    mask = fg_mask(frame)
    bb = bbox_of(mask)
    if bb is None:
        return True
    x0, y0, x1, y1 = bb
    h = y1 - y0 + 1
    head = frame[y0 : y0 + max(6, h // 4), x0 : x1 + 1]
    ha = head[:, :, 3] > 40
    r = head[:, :, 0].astype(np.int16)
    g = head[:, :, 1].astype(np.int16)
    b = head[:, :, 2].astype(np.int16)
    skin = ha & (r > 70) & (r >= g - 8) & (r > b) & (g < 180)
    if int(skin.sum()) < 12:
        skin = ha
    if not skin.any() or not ha.any():
        return True
    skin_cx = float(np.mean(np.where(skin)[1]))
    head_cx = float(np.mean(np.where(ha)[1]))
    return skin_cx <= head_cx + 0.5


def flip_h(frame: np.ndarray) -> np.ndarray:
    return frame[:, ::-1].copy()


def feet_anchor(frame: np.ndarray) -> tuple[float, int]:
    """Return (feet_x_centroid, sole_y) in frame pixel space."""
    mask = fg_mask(frame)
    bb = bbox_of(mask)
    if bb is None:
        h, w = frame.shape[:2]
        return w * 0.5, h - 1
    x0, y0, x1, y1 = bb
    band_h = max(3, int((y1 - y0 + 1) * 0.18))
    feet = mask[max(y0, y1 - band_h + 1) : y1 + 1, x0 : x1 + 1]
    if not feet.any():
        return (x0 + x1) * 0.5, y1
    fy, fx = np.where(feet)
    return x0 + float(fx.mean()), y1


def place_on_cell(
    frame: np.ndarray, cell_w: int, cell_h: int, baseline: int, collapse: bool = False
) -> np.ndarray:
    cell = np.zeros((cell_h, cell_w, 4), dtype=np.uint8)
    mask = fg_mask(frame)
    bb = bbox_of(mask)
    if bb is None:
        return cell
    cropped = crop_rgba(frame, bb, pad=0)
    fx, sole = feet_anchor(cropped)
    dest_y = baseline - sole
    if collapse:
        dest_x = int(round(cell_w * 0.5 - cropped.shape[1] * 0.5))
    else:
        dest_x = int(round(cell_w * 0.5 - fx))
    dest_y = int(dest_y)
    paste(cell, cropped, dest_x, dest_y)
    return cell


def paste(dst: np.ndarray, src: np.ndarray, x: int, y: int) -> None:
    dh, dw = dst.shape[:2]
    sh, sw = src.shape[:2]
    x0 = max(0, x)
    y0 = max(0, y)
    x1 = min(dw, x + sw)
    y1 = min(dh, y + sh)
    if x1 <= x0 or y1 <= y0:
        return
    sx0 = x0 - x
    sy0 = y0 - y
    patch = src[sy0 : sy0 + (y1 - y0), sx0 : sx0 + (x1 - x0)]
    dst_view = dst[y0:y1, x0:x1]
    a = patch[:, :, 3:4].astype(np.float32) / 255.0
    dst_view[:] = np.clip(patch.astype(np.float32) * a + dst_view.astype(np.float32) * (1.0 - a), 0, 255).astype(
        np.uint8
    )


def normalize_strip(frames: list[np.ndarray], ref_height: int | None = None) -> list[np.ndarray]:
    heights = [standing_height(f) for f in frames]
    src_h = int(np.median(heights if ref_height is None else [ref_height]))
    src_h = max(src_h, 1)
    factor = TARGET_STANDING / float(src_h)
    return [scale_frame(f, factor) for f in frames]


def build() -> dict:
    src = src_dir()
    print("source", src)

    idle = extract_sheet_rows(src / "idle_4frames.jpg", 1, [4])[0]
    run = extract_sheet_rows(src / "run_6frames.jpg", 1, [6])[0]
    hit_death = extract_sheet_rows(src / "hit_death_sheet.jpg", 2, [4, 6])
    hit_recoil = hit_death[0]
    death = hit_death[1]
    bha = extract_sheet_rows(src / "body_head_attack_sheet.jpg", 3, [4, 4, 4])
    hit_body, hit_head, attack = bha
    inj = extract_sheet_rows(src / "injured_states_sheet.jpg", 3, [4, 4, 4])
    inj_torso, inj_arm, inj_leg = inj

    # Death frames 1-2 must face left like the collapse (head toward the left).
    flipped_death = 0
    for i in range(min(2, len(death))):
        if not faces_left(death[i]):
            death[i] = flip_h(death[i])
            flipped_death += 1
            print(f"flipped death frame {i + 1} to face left")
    if flipped_death == 0:
        print("death frames 1-2 already face left")

    idle_n = normalize_strip(idle)
    run_n = normalize_strip(run)
    # Recoil/death come from the same illustration scale; lock to standing recoil.
    recoil_h = int(np.median([standing_height(f) for f in hit_recoil]))
    hit_recoil_n = normalize_strip(hit_recoil, recoil_h)
    death_n = normalize_strip(death, standing_height(death[0]))
    hit_body_n = normalize_strip(hit_body)
    hit_head_n = normalize_strip(hit_head)
    attack_n = normalize_strip(attack)
    inj_torso_n = normalize_strip(inj_torso)
    inj_arm_n = normalize_strip(inj_arm)
    inj_leg_n = normalize_strip(inj_leg)

    walk_right = [flip_h(f) for f in run_n]
    attack_right = [flip_h(f) for f in attack_n]
    hit_body_right = [flip_h(f) for f in hit_body_n]
    hit_head_right = [flip_h(f) for f in hit_head_n]

    rows_frames = {
        "walk_left": run_n,
        "walk_right": walk_right,
        "idle": idle_n,
        "attack_left": attack_n,
        "attack_right": attack_right,
        "injured_torso": inj_torso_n,
        "injured_arm": inj_arm_n,
        "injured_leg": inj_leg_n,
        "hit_recoil": hit_recoil_n,
        "hit_body_left": hit_body_n,
        "hit_body_right": hit_body_right,
        "hit_head_left": hit_head_n,
        "hit_head_right": hit_head_right,
        "death": death_n,
        "fall": death_n,
    }

    max_w = 1
    max_h = 1
    for frames in rows_frames.values():
        for fr in frames:
            max_w = max(max_w, fr.shape[1])
            max_h = max(max_h, fr.shape[0])
    cell_w = int(max_w + PAD_X * 2)
    cell_h = int(max(max_h + PAD_TOP + PAD_BOTTOM, TARGET_STANDING + PAD_TOP + PAD_BOTTOM))
    # Even sizes play nicer with GPU atlases.
    if cell_w % 2:
        cell_w += 1
    if cell_h % 2:
        cell_h += 1
    baseline = cell_h - PAD_BOTTOM
    print(f"cell {cell_w}x{cell_h} baseline={baseline} max_src={max_w}x{max_h}")

    n_rows = 14
    sheet = np.zeros((n_rows * cell_h, SHEET_COLS * cell_w, 4), dtype=np.uint8)
    packed: dict[str, dict] = {}
    for spec in ANIMATIONS:
        name = spec["name"]
        frames = rows_frames[name]
        row = int(spec["row"])
        collapse = name in ("death", "fall")
        for i, fr in enumerate(frames):
            cell = place_on_cell(fr, cell_w, cell_h, baseline, collapse=collapse)
            y = row * cell_h
            x = i * cell_w
            sheet[y : y + cell_h, x : x + cell_w] = cell
        packed[name] = {
            "row": row,
            "col": 0,
            "frames": int(spec["frames"]),
            "fps": float(spec["fps"]),
            "loop": bool(spec["loop"]),
            **({"alias_of": spec["alias_of"]} if "alias_of" in spec else {}),
        }

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sheet_img = Image.fromarray(sheet, "RGBA")
    png_path = OUT_DIR / "skinny_zombie_sheet.png"
    sheet_img.save(png_path, "PNG", optimize=True)
    print("wrote", png_path, sheet_img.size)

    meta = {
        "set_id": "skinny",
        "sheet": "res://assets/sprites/zombies/skinny_zombie_sheet.png",
        "cell_width": cell_w,
        "cell_height": cell_h,
        "columns": SHEET_COLS,
        "rows": n_rows,
        "baseline": baseline,
        "target_standing": TARGET_STANDING,
        "animations": packed,
    }
    json_path = OUT_DIR / "skinny_zombie_sheet.json"
    json_path.write_text(json.dumps(meta, indent=2) + "\n")
    print("wrote", json_path)

    preview = render_preview(sheet_img, cell_w, cell_h, packed)
    PREVIEW_PATH.parent.mkdir(parents=True, exist_ok=True)
    preview.save(PREVIEW_PATH, "PNG")
    print("wrote", PREVIEW_PATH)

    opaque = int((sheet[:, :, 3] > 24).sum())
    print(f"opaque_pixels={opaque} flipped_death={flipped_death}")
    return meta


def render_preview(sheet: Image.Image, cell_w: int, cell_h: int, packed: dict) -> Image.Image:
    bg = Image.new("RGBA", sheet.size, (18, 14, 16, 255))
    bg.paste(sheet, (0, 0), sheet)
    # Checker-ish dark grain already solid; draw guides + labels.
    draw = ImageDraw.Draw(bg)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 14)
    except OSError:
        font = ImageFont.load_default()
    rows = sorted({v["row"]: k for k, v in packed.items() if "alias_of" not in v}.items())
    name_by_row = {row: name for row, name in rows}
    for r, name in name_by_row.items():
        y = r * cell_h
        draw.line([(0, y), (bg.size[0], y)], fill=(60, 50, 40, 255), width=1)
        draw.text((6, y + 4), name, fill=(230, 200, 140, 255), font=font)
    for c in range(SHEET_COLS + 1):
        x = c * cell_w
        draw.line([(x, 0), (x, bg.size[1])], fill=(40, 34, 30, 180), width=1)
    return bg


def main() -> int:
    build()
    # Standing pack must not clobber crawl rows — append them after.
    from extend_skinny_zombie_crawl import build as build_crawl

    build_crawl()
    return 0


if __name__ == "__main__":
    sys.exit(main())
