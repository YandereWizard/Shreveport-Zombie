#!/usr/bin/env python3
"""Clean the shared survivor master and rebuild every visual variant.

Caleb's 12-row sheet is the animation source. Overlay arms own the forward
gun-hand on idle / walk / run / fire, so those rows are kept gunless.

Every character shares the same clip layout, shoulder pivot (72, 24), palm
(34, 25), and 96×56 aim-arm PNG. Dee, Roland, and Big Mike are palette +
silhouette variants of that master. Adding a future character is an art
swap of the 6×12 sheet plus three arm overlays — no per-character code.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from chroma_key_flood import CONVICT_ROW_FRAMES, fill_sheet_cells  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import survivor_sheet_ops as ops  # noqa: E402

SURV = ops.SURV
BASE = SURV / "survivor_base_sheet.png"
META = SURV / "metadata.json"

DEE_PALETTE = {
    "jacket": {"h": 0.52, "s": 0.45, "v_mul": 1.0, "keep_h_delta": True},
    "pants": {"h": 0.60, "s": 0.30, "v_mul": 0.96},
    "hair": {"h": 0.07, "s": 0.40, "v_mul": 0.72},
    "skin": {"h": 0.07, "s_mul": 1.05, "s_add": 0.02, "v_mul": 1.03},
    "boots": {"h": 0.07, "s": 0.36, "v_mul": 0.88},
}
ROLAND_PALETTE = {
    "jacket": {"h": 0.30, "s": 0.52, "v_mul": 0.92, "keep_h_delta": True},
    "pants": {"h": 0.09, "s": 0.44, "v_mul": 0.90},
    "hair": {"h": 0.10, "s": 0.12, "v_mul": 1.22},
    "skin": {"h": 0.06, "s_mul": 1.08, "v_mul": 0.94},
    "boots": {"h": 0.07, "s": 0.40, "v_mul": 0.82},
}
MIKE_PALETTE = {
    # Blue plaid flannel — not the magenta/brown leftover from hue 0.02.
    "jacket": {"h": 0.60, "s": 0.42, "v_mul": 0.92, "keep_h_delta": True},
    "pants": {"h": 0.62, "s": 0.22, "v_mul": 0.88},
    "hair": {"h": 0.07, "s": 0.28, "v_mul": 0.55},
    "skin": {"h": 0.07, "s_mul": 1.05, "v_mul": 0.72},
    "boots": {"h": 0.07, "s": 0.35, "v_mul": 0.85},
}


def _sheet_from_git(rev: str) -> np.ndarray | None:
    import subprocess
    from io import BytesIO

    try:
        raw = subprocess.check_output(
            ["git", "show", f"{rev}:assets/sprites/survivors/survivor_base_sheet.png"],
            cwd=ROOT,
        )
        return np.array(Image.open(BytesIO(raw)).convert("RGBA"), dtype=np.uint8)
    except (subprocess.CalledProcessError, OSError, ValueError):
        return None


def _run_head_top(arr: np.ndarray) -> int:
    tops = []
    for col in range(6):
        im = ops.cell(arr, 2, col)
        m = ops.opaque(im)
        if not m.any():
            continue
        ys, _xs = np.where(m)
        tops.append(int(ys.min()))
    return min(tops) if tops else 99


def _original_sheet() -> np.ndarray | None:
    """Prefer origin/main's gunless master (intact run heads) over a
    previously-stripped HEAD that clipped faces off the lean-forward run."""
    candidates: list[np.ndarray] = []
    for rev in ("origin/main", "HEAD"):
        arr = _sheet_from_git(rev)
        if arr is not None:
            candidates.append(arr)
    if not candidates:
        return None
    return min(candidates, key=_run_head_top)


def clean_base(arr: np.ndarray) -> np.ndarray:
    orig = _original_sheet()
    # Prefer the working copy (pass2 chroma restore) unless run heads are clipped.
    src = arr
    if orig is not None and _run_head_top(orig) + 2 < _run_head_top(arr):
        src = orig
        print("clean_base: git master has more intact run heads")
    out = src.copy()
    idle_left = ops.torso_left(ops.cell(src, 0, 0))
    small_idle_left = ops.torso_left(ops.cell(src, 7, 0))
    melee_idle_left = ops.torso_left(ops.cell(src, 10, 0))
    stripped = 0
    for row in range(ops.ROWS):
        n = 6
        for _name, r, frames in ops.ANIMS:
            if r == row:
                n = frames
                break
        if row < 7:
            body_left = idle_left
        elif row < 10:
            body_left = small_idle_left
        else:
            body_left = melee_idle_left
        for col in range(n):
            im = ops.cell(out, row, col)
            if not ops.opaque(im).any():
                continue
            if row in ops.GUNLESS_ROWS:
                im = ops.erase_aim_limb(im, body_left=body_left)
                im = ops.drop_islands(im, 4)
                stripped += 1
            elif row == 6:
                im = ops.erase_forward_gun(im)
                from chroma_key_flood import fill_interior_rgba

                im = fill_interior_rgba(im)
            im = ops.denoise_face(im)
            im = ops.leatherize_neon_boots(im)
            im = ops.drop_chroma_magenta(im)
            im = ops.drop_specks(ops.harden_alpha(im))
            im = ops.fill_cardinal_pinholes(im)
            ops.put_cell(out, row, col, im)
    cleared = ops.clear_unused(out)
    print(f"base: stripped_gun_rows={stripped} unused_cleared={cleared} body_left={idle_left}")
    return out


def build_variant(src: np.ndarray, palette: dict, stamp, widen: float = 1.0) -> np.ndarray:
    out = np.zeros_like(src)
    for row in range(ops.ROWS):
        for col in range(ops.COLS):
            if (row, col) not in ops.USED:
                continue
            master = ops.cell(src, row, col)
            if not ops.opaque(master).any():
                continue
            im = master
            if widen != 1.0:
                im = ops.widen_cell(im, widen)
            im = ops.remap_cell(im, palette)
            im = ops.apply_head_from_master(im, master, palette)
            im = stamp(im)
            im = ops.leatherize_neon_boots(im)
            im = ops.drop_chroma_magenta(im)
            im = ops.drop_specks(ops.harden_alpha(im))
            im = ops.fill_cardinal_pinholes(im)
            ops.put_cell(out, row, col, im)
    return out


def write_matching_arms(prefix: str, sheet: np.ndarray) -> None:
    """Recolor the shared Caleb sleeve from this character's idle torso/face."""
    idle = ops.cell(sheet, 0, 0)
    jacket, skin = ops.sample_jacket_and_skin(idle)
    print(f"{prefix} arm samples jacket={jacket} skin={skin}")
    for kind in ("small", "large", "melee"):
        src_path = SURV / f"caleb_arm_{kind}.png"
        if not src_path.exists():
            continue
        src = Image.open(src_path).convert("RGBA")
        dest = SURV / f"{prefix}_arm_{kind}.png"
        ops.recolor_arm_from_body(src, jacket, skin).save(dest)
        ops.write_import_if_missing(dest, f"uid://{prefix}arm{kind}xx")
        print("wrote", dest)


def write_variant_arms(prefix: str, jacket_hsv: tuple[float, float, float]) -> None:
    for kind in ("small", "large", "melee"):
        src_path = SURV / f"caleb_arm_{kind}.png"
        if not src_path.exists():
            continue
        src = Image.open(src_path).convert("RGBA")
        dest = SURV / f"{prefix}_arm_{kind}.png"
        ops.recolor_arm(src, jacket_hsv).save(dest)
        ops.write_import_if_missing(dest, f"uid://{prefix}arm{kind}xx")
        print("wrote", dest)


def update_metadata() -> None:
    meta = json.loads(META.read_text())
    meta["source"] = (
        "Shared 6×12 gunless master + matching aim-arm overlays. "
        "Variants are palette/art swaps (same clips, pivot 72,24, palm 34,25). "
        "Mike blue plaid; overlay scale 0.60 (human arm); guns follow actor scale."
    )
    META.write_text(json.dumps(meta, indent=2) + "\n")
    print("updated", META)


def _fill_holes(arr: np.ndarray) -> np.ndarray:
    filled, _stats = fill_sheet_cells(arr, row_frames=CONVICT_ROW_FRAMES)
    return filled


def resculpt_gunless(arr: np.ndarray) -> np.ndarray:
    """fill_interior can pour neck-skin into the gun cut — resculpt after."""
    out = arr.copy()
    idle_left = ops.torso_left(ops.cell(out, 0, 0))
    small_left = ops.torso_left(ops.cell(out, 7, 0))
    melee_left = ops.torso_left(ops.cell(out, 10, 0))
    for row in ops.GUNLESS_ROWS:
        n = 6
        for _name, r, frames in ops.ANIMS:
            if r == row:
                n = frames
                break
        if row < 7:
            body_left = idle_left
        elif row < 10:
            body_left = small_left
        else:
            body_left = melee_left
        for col in range(n):
            im = ops.cell(out, row, col)
            if not ops.opaque(im).any():
                continue
            im = ops.sculpt_chest(im, body_left)
            im = ops.leatherize_neon_boots(im)
            im = ops.denoise_face(im)
            ops.put_cell(out, row, col, im)
    return out


def main() -> None:
    illustrated = ROOT / "tools" / "refs" / "survivor_illustrated" / "body_sheet.jpg"
    if illustrated.exists():
        print("illustrated Convict template present — skip palette-shift variants")
        return
    if not BASE.exists():
        raise SystemExit(f"missing {BASE}")
    src = ops.load_rgba(BASE)
    cleaned = resculpt_gunless(_fill_holes(clean_base(src)))
    ops.save_png(cleaned, BASE)
    update_metadata()

    dee = resculpt_gunless(_fill_holes(build_variant(cleaned, DEE_PALETTE, ops.stamp_dee)))
    roland = resculpt_gunless(_fill_holes(build_variant(cleaned, ROLAND_PALETTE, ops.stamp_roland)))
    # No widen: 1.10× + hole-fill shredded Mike's face. Broader frame is
    # the roster scale 1.05 on the shared rig, not a per-cell stretch.
    mike = resculpt_gunless(_fill_holes(build_variant(cleaned, MIKE_PALETTE, ops.stamp_mike, widen=1.0)))
    dee_path = SURV / "survivor_dee_sheet.png"
    roland_path = SURV / "survivor_roland_sheet.png"
    mike_path = SURV / "survivor_mike_sheet.png"
    ops.save_png(dee, dee_path)
    ops.save_png(roland, roland_path)
    ops.save_png(mike, mike_path)
    ops.write_import_if_missing(mike_path, "uid://bmikesurvivorsh")

    write_matching_arms("dee", dee)
    write_matching_arms("roland", roland)
    write_matching_arms("mike", mike)
    print("done")


if __name__ == "__main__":
    main()
