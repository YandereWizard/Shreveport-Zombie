#!/usr/bin/env python3
"""Pack The Convict's magenta chroma plates into a 6×12 authored sheet.

Uses flood-fill magenta key (chroma_key_flood.py) instead of the original
global RGB-distance ramp that punched holes through skin and plaid.

Writes tools/refs/survivor_chroma/authored_sheet.png (WITH baked guns).
Does not overwrite the gunless runtime master — run
rebuild_player_gunless_sheet.py after this if you need a new gunless pass.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from chroma_key_flood import chroma_key_magenta_flood  # noqa: E402

REF = ROOT / "tools" / "refs" / "survivor_chroma"
OUT_SHEET = REF / "authored_sheet.png"
OUT_META = REF / "authored_metadata.json"
OUT_PREVIEW = REF / "authored_preview.png"

CW = CH = 160
GROUND = 148
S0 = 136 / 303.0
COLS = 6
EXTRA = {
    "idle": 1.0,
    "walk": 1.0,
    "run": 1.13,
    "fire": 1.13,
    "reload": 1.2,
    "hurt": 1.2,
    "death": 1.2,
    "small_idle": 303 / 222.5,
    "small_fire": 303 / 222.5,
    "small_reload": 303 / 222.5,
    "melee_idle": 303 / 300.5,
    "melee_attack": 303 / 300.5,
}
ANIMS = [
    ("idle", 4, 6, True),
    ("walk", 6, 10, True),
    ("run", 6, 14, True),
    ("fire", 4, 14, False),
    ("reload", 4, 8, False),
    ("hurt", 3, 10, False),
    ("death", 5, 8, False),
    ("small_idle", 4, 6, True),
    ("small_fire", 4, 14, False),
    ("small_reload", 4, 8, False),
    ("melee_idle", 4, 6, True),
    ("melee_attack", 5, 14, False),
]
SRCS = [
    ("src_idle_walk.jpg", [("idle", 4), ("walk", 6)]),
    ("src_run_fire.jpg", [("run", 6), ("fire", 4)]),
    ("src_reload_hurt_death.jpg", [("reload", 4), ("hurt", 3), ("death", 5)]),
    ("src_small.jpg", [("small_idle", 4), ("small_fire", 4), ("small_reload", 4)]),
    ("src_melee.jpg", [("melee_idle", 4), ("melee_attack", 5)]),
]


def _label(mask: np.ndarray) -> tuple[np.ndarray, int]:
    h, w = mask.shape
    lab = np.zeros((h, w), dtype=np.int32)
    n = 0
    ys, xs = np.nonzero(mask)
    for y, x in zip(ys.tolist(), xs.tolist()):
        if lab[y, x]:
            continue
        n += 1
        stack = [(y, x)]
        lab[y, x] = n
        while stack:
            cy, cx = stack.pop()
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                ny, nx = cy + dy, cx + dx
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and lab[ny, nx] == 0:
                    lab[ny, nx] = n
                    stack.append((ny, nx))
    return lab, n


def _dilate(mask: np.ndarray, n: int) -> np.ndarray:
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


def slice_frames() -> dict[str, list[np.ndarray]]:
    frames: dict[str, list[np.ndarray]] = {}
    for fname, rows in SRCS:
        path = REF / fname
        if not path.exists():
            raise SystemExit(f"missing chroma plate {path}")
        rgb = np.array(Image.open(path).convert("RGB"))
        rgba = chroma_key_magenta_flood(rgb)
        solid = rgba[:, :, 3] > 40
        lab, k = _label(_dilate(solid, 2))
        if k == 0:
            raise SystemExit(f"chroma key produced nothing in {fname}")
        areas = np.bincount(lab.ravel())
        areas[0] = 0
        need = sum(n for _n, n in rows)
        order = np.argsort(-areas)
        big = [int(i) for i in order[:need] if areas[i] > 0]
        if len(big) < need:
            raise SystemExit(f"{fname}: found {len(big)} figures, need {need}")
        objs: dict[int, tuple[float, float]] = {}
        for i in range(1, k + 1):
            ys, xs = np.where(lab == i)
            if len(xs) == 0:
                continue
            objs[i] = (float(xs.mean()), float(ys.mean()))
        groups: dict[int, list[int]] = {b: [b] for b in big}
        for i in range(1, k + 1):
            if i in groups or areas[i] < 60:
                continue
            c = objs.get(i)
            if c is None:
                continue
            best = min(big, key=lambda b: (c[0] - objs[b][0]) ** 2 + (c[1] - objs[b][1]) ** 2)
            groups[best].append(i)
        big_sorted = sorted(big, key=lambda b: objs[b][1])
        pos = 0
        for name, n in rows:
            rb = sorted(big_sorted[pos : pos + n], key=lambda b: objs[b][0])
            pos += n
            fl: list[np.ndarray] = []
            for b in rb:
                mem = np.isin(lab, groups[b])
                mm = _dilate(mem, 3)
                sub = rgba.copy()
                sub[..., 3] = np.where(mm, sub[..., 3], 0)
                ys, xs = np.where(sub[..., 3] > 40)
                fl.append(sub[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1])
            frames[name] = fl
            print(fname, name, [x.shape[:2] for x in fl])
    return frames


def pack(frames: dict[str, list[np.ndarray]]) -> tuple[Image.Image, dict]:
    sheet = Image.new("RGBA", (COLS * CW, len(ANIMS) * CH), (0, 0, 0, 0))
    muz: list[tuple[float, float, float]] = []
    smuz: list[tuple[float, float, float]] = []
    for r, (name, n, _fps, _loop) in enumerate(ANIMS):
        fl = frames[name]
        if len(fl) != n:
            raise SystemExit(f"{name}: {len(fl)} frames, expected {n}")
        for i, a in enumerate(fl):
            s = S0 * EXTRA[name]
            im = Image.fromarray(a, "RGBA")
            nw, nh = max(1, round(im.width * s)), max(1, round(im.height * s))
            im = im.convert("RGBa").resize((nw, nh), Image.LANCZOS).convert("RGBA")
            arr = np.asarray(im)
            al = arr[..., 3] > 40
            if name == "death":
                ys, xs = np.where(al)
                ax = float(xs.mean()) if len(xs) else 90.0
            else:
                h = al.shape[0]
                ys, xs = np.where(al[int(h * 0.7) :])
                ax = float(xs.mean()) if len(xs) else 90.0
            ox = int(round(90 - ax))
            oy = GROUND - nh
            ox = max(2, min(CW - 2 - nw, ox))
            if name == "death" and i == 4:
                oy += 10
            oy = max(0, oy)
            cell = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
            cell.paste(im, (ox, oy), im)
            sheet.paste(cell, (i * CW, r * CH))
            if name == "fire" and i > 0:
                f = arr[..., :3].astype(int)
                m = (f[..., 0] > 235) & (f[..., 1] > 150) & (f[..., 2] < 150) & (arr[..., 3] > 200)
                ys2, xs2 = np.where(m)
                if len(xs2) > 5:
                    muz.append((ox + xs2.max(), oy + float(ys2.mean()), ox + xs2.min()))
            if name == "small_fire" and i < 2:
                f = arr[..., :3].astype(int)
                m = (f[..., 0] > 235) & (f[..., 1] > 150) & (f[..., 2] < 150) & (arr[..., 3] > 200)
                ys2, xs2 = np.where(m)
                if len(xs2) > 5:
                    smuz.append((ox + xs2.max(), oy + float(ys2.mean()), ox + xs2.min()))
            print(name, i, "bbox", ox, oy, nw, nh)
    mx = float(np.median([m[0] for m in muz])) if muz else 34.0
    my = float(np.median([m[1] for m in muz])) if muz else 60.0
    smx = float(np.median([m[0] for m in smuz])) if smuz else mx
    smy = float(np.median([m[1] for m in smuz])) if smuz else my
    meta = {
        "name": "survivor_base",
        "cell_width": CW,
        "cell_height": CH,
        "columns": COLS,
        "rows": len(ANIMS),
        "facing": "left",
        "ground_y_px": GROUND,
        "ground_y_ratio": round(GROUND / CH, 4),
        "character_height_px": 136,
        "muzzle_anchor_px": [round(mx), round(my)],
        "foot_anchor_x_px": 90,
        "source": (
            "AI-generated magenta plates keyed with border flood-fill "
            "(not global RGB-distance); interior skin/plaid stay opaque"
        ),
        "animations": [
            {"name": a, "row": r, "frames": n, "fps": fps, "loop": loop}
            for r, (a, n, fps, loop) in enumerate(ANIMS)
        ],
        "small_muzzle_anchor_px": [round(smx), round(smy)],
        "weapon_classes": {
            "large_weapon": {
                "rows": [0, 1, 2, 3, 4, 5, 6],
                "animations": ["idle", "walk", "run", "fire", "reload", "hurt", "death"],
            },
            "small_weapon": {
                "rows": [7, 8, 9],
                "animations": ["small_idle", "small_fire", "small_reload"],
            },
            "melee_weapon": {
                "rows": [10, 11],
                "animations": ["melee_idle", "melee_attack"],
            },
        },
    }
    return sheet, meta


def write_preview(sheet: Image.Image) -> None:
    scale = 2
    lbl = 130
    pv = Image.new("RGB", (lbl + COLS * CW * scale, len(ANIMS) * CH * scale), (28, 30, 34))
    d = ImageDraw.Draw(pv)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 18)
    except OSError:
        font = ImageFont.load_default()
    big = sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST)
    pv.paste(big, (lbl, 0), big)
    for r, (name, n, fps, _loop) in enumerate(ANIMS):
        y = r * CH * scale
        d.text((8, y + 10), name, fill=(240, 240, 240), font=font)
        d.text((8, y + 32), f"{n}f @{fps}fps", fill=(170, 170, 170))
    pv.save(OUT_PREVIEW)


def main() -> int:
    REF.mkdir(parents=True, exist_ok=True)
    frames = slice_frames()
    sheet, meta = pack(frames)
    sheet.save(OUT_SHEET)
    OUT_META.write_text(json.dumps(meta, indent=2))
    write_preview(sheet)
    print("wrote", OUT_SHEET, sheet.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
