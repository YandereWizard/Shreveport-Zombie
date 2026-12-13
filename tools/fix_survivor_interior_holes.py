#!/usr/bin/env python3
"""Fill enclosed transparent holes in The Convict's survivor sheets.

Applies flood-fill interior repair (see chroma_key_flood.py) to:
  * survivor_base_sheet.png  — The Convict / Caleb gunless master
  * caleb_arm_{small,large,melee}.png — aim-arm overlays
  * survivor_dee_sheet.png / survivor_roland_sheet.png — NPC variants
    that inherit the same keyed master.

Idempotent: a second run is a no-op once every interior pixel is opaque.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from chroma_key_flood import (  # noqa: E402
    CONVICT_ROW_FRAMES,
    OPAQUE_CUT,
    count_enclosed_holes,
    fill_interior_rgba,
    fill_sheet_cells,
)

SURVIVOR_DIR = ROOT / "assets" / "sprites" / "survivors"
SHEETS = [
    SURVIVOR_DIR / "survivor_base_sheet.png",
    SURVIVOR_DIR / "survivor_dee_sheet.png",
    SURVIVOR_DIR / "survivor_roland_sheet.png",
    SURVIVOR_DIR / "survivor_mike_sheet.png",
]
ARMS = [
    SURVIVOR_DIR / "caleb_arm_small.png",
    SURVIVOR_DIR / "caleb_arm_large.png",
    SURVIVOR_DIR / "caleb_arm_melee.png",
    SURVIVOR_DIR / "dee_arm_small.png",
    SURVIVOR_DIR / "dee_arm_large.png",
    SURVIVOR_DIR / "dee_arm_melee.png",
    SURVIVOR_DIR / "roland_arm_small.png",
    SURVIVOR_DIR / "roland_arm_large.png",
    SURVIVOR_DIR / "roland_arm_melee.png",
    SURVIVOR_DIR / "mike_arm_small.png",
    SURVIVOR_DIR / "mike_arm_large.png",
    SURVIVOR_DIR / "mike_arm_melee.png",
]


def _assert_zero_holes(name: str, arr: np.ndarray, row_frames: dict[int, int] | None) -> int:
    if row_frames is None:
        n = count_enclosed_holes(arr)
        if n:
            raise SystemExit(f"{name}: {n} enclosed interior holes remain")
        return 0
    cw = ch = 160
    total = 0
    for row, nfr in row_frames.items():
        for col in range(nfr):
            cell = arr[row * ch : (row + 1) * ch, col * cw : (col + 1) * cw]
            n = count_enclosed_holes(cell)
            if n:
                print(f"  FAIL {name} r{row}c{col}: {n} enclosed px")
            total += n
    if total:
        raise SystemExit(f"{name}: {total} enclosed interior holes remain")
    return total


def process_sheet(path: Path) -> None:
    if not path.exists():
        print("skip missing", path)
        return
    arr = np.array(Image.open(path).convert("RGBA"))
    before = 0
    for row, nfr in CONVICT_ROW_FRAMES.items():
        for col in range(nfr):
            cell = arr[row * 160 : (row + 1) * 160, col * 160 : (col + 1) * 160]
            before += count_enclosed_holes(cell)
    fixed, touched = fill_sheet_cells(arr, row_frames=CONVICT_ROW_FRAMES)
    Image.fromarray(fixed, "RGBA").save(path)
    print(f"wrote {path.name} enclosed_before={before} snapped~={touched}")
    _assert_zero_holes(path.name, fixed, CONVICT_ROW_FRAMES)


def process_arm(path: Path) -> None:
    if not path.exists():
        print("skip missing", path)
        return
    arr = np.array(Image.open(path).convert("RGBA"))
    before = count_enclosed_holes(arr)
    fixed = fill_interior_rgba(arr)
    Image.fromarray(fixed, "RGBA").save(path)
    print(f"wrote {path.name} enclosed_before={before} after={count_enclosed_holes(fixed)}")
    _assert_zero_holes(path.name, fixed, None)


def main() -> int:
    for p in SHEETS:
        process_sheet(p)
    for p in ARMS:
        process_arm(p)
    print("convict interior holes: 0")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
