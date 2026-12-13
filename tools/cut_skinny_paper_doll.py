#!/usr/bin/env python3
"""Cut paper-doll textures from the purpose-drawn magenta parts sheet.

Chroma-keys JPEG magenta (with tolerance + 1px erode + despill), then picks
ONE consistent set:

  head          isolated head (top row, 4th) — pivots on the neck stub
  torso         col-1 tank + neck stub + jeans waist + hip ball
  upper/forearm far-right flesh arm, split at the elbow
  thigh/shin    clean jeans leg (bottom row col 1), split at the knee
  leg_*         severed gib (bottom row col 4, torn red top)
  stump_hip     red hip cap from bottom-row col 5

All parts are uniformly scaled so the assembled figure is 96px tall
(matching the skinny sheet / PR #65 silhouette before world_scale).
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets/sprites/zombies/paper_doll/source_parts_sheet.jpg"
OUT = ROOT / "assets/sprites/zombies/paper_doll"
PREVIEW = Path("/opt/cursor/artifacts/paper_doll_parts_preview.png")
ASSEMBLED = Path("/opt/cursor/artifacts/paper_doll_idle_assembled.png")

MAGENTA = (199, 19, 110)
TARGET_STANDING = 96
ALPHA_CUT = 28


def load_rgb(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGB"))


def chroma_key(rgb: np.ndarray) -> np.ndarray:
    """Soft-key magenta, despill the fringe, erode 1px so no pink halo."""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    dist = np.sqrt((r - MAGENTA[0]) ** 2 + (g - MAGENTA[1]) ** 2 + (b - MAGENTA[2]) ** 2)
    # Tight key for obvious bg, soft ramp for JPEG fringe.
    alpha = np.clip((dist - 28.0) * (255.0 / 32.0), 0, 255).astype(np.uint8)
    out = np.zeros((rgb.shape[0], rgb.shape[1], 4), dtype=np.uint8)
    out[:, :, :3] = rgb
    out[:, :, 3] = alpha
    # Despill: pull remaining magenta out of edge pixels.
    fringe = (alpha > 0) & (alpha < 250)
    if fringe.any():
        spill = np.maximum(r - g, 0.0) * 0.55
        out[:, :, 0] = np.clip(r - spill * fringe, 0, 255).astype(np.uint8)
        out[:, :, 2] = np.clip(b - spill * 0.35 * fringe, 0, 255).astype(np.uint8)
    # 1px erode of the opaque mask.
    opaque = out[:, :, 3] > 40
    keep = opaque.copy()
    keep[1:, :] &= opaque[:-1, :]
    keep[:-1, :] &= opaque[1:, :]
    keep[:, 1:] &= opaque[:, :-1]
    keep[:, :-1] &= opaque[:, 1:]
    out[~keep, 3] = 0
    return out


def bbox(img: np.ndarray, cut: int = ALPHA_CUT):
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


def connected_components(alpha: np.ndarray, min_pix: int = 80) -> list[tuple]:
    h, w = alpha.shape
    vis = np.zeros((h, w), dtype=bool)
    fg = alpha > 40
    ccs = []
    ys, xs = np.where(fg)
    for y, x in zip(ys.tolist(), xs.tolist()):
        if vis[y, x]:
            continue
        stack = [(y, x)]
        vis[y, x] = True
        pix = 0
        x0 = x1 = x
        y0 = y1 = y
        while stack:
            cy, cx = stack.pop()
            pix += 1
            if cx < x0:
                x0 = cx
            if cx > x1:
                x1 = cx
            if cy < y0:
                y0 = cy
            if cy > y1:
                y1 = cy
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < h and 0 <= nx < w and fg[ny, nx] and not vis[ny, nx]:
                    vis[ny, nx] = True
                    stack.append((ny, nx))
        if pix >= min_pix:
            ccs.append((pix, x0, y0, x1, y1))
    ccs.sort(key=lambda t: (t[2], t[1]))
    return ccs


def crop_cc(img: np.ndarray, cc, pad: int = 1) -> np.ndarray:
    _pix, x0, y0, x1, y1 = cc
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(img.shape[1] - 1, x1 + pad)
    y1 = min(img.shape[0] - 1, y1 + pad)
    return trim(img[y0 : y1 + 1, x0 : x1 + 1].copy(), 0)


def slice_rows(img: np.ndarray, y0: int, y1: int) -> np.ndarray:
    y0 = max(0, y0)
    y1 = min(img.shape[0], y1)
    return trim(img[y0:y1].copy(), 1)


def scale_uniform(img: np.ndarray, f: float) -> np.ndarray:
    if abs(f - 1.0) < 0.001:
        return img
    h, w = img.shape[:2]
    nw, nh = max(1, int(round(w * f))), max(1, int(round(h * f)))
    return np.array(Image.fromarray(img).resize((nw, nh), Image.Resampling.LANCZOS))


def tint(img: np.ndarray, mul: float) -> np.ndarray:
    out = img.copy()
    a = out[:, :, 3] > 20
    for i in range(3):
        ch = out[:, :, i].astype(np.float32)
        ch[a] = np.clip(ch[a] * mul, 0, 255)
        out[:, :, i] = ch.astype(np.uint8)
    return out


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


def blit(canvas, img, x, y, pivot):
    composite(canvas, img, int(round(x - pivot[0])), int(round(y - pivot[1])))


def opaque_max_y(img: np.ndarray) -> int:
    bb = bbox(img)
    return 0 if bb is None else bb[3]


def opaque_min_y(img: np.ndarray) -> int:
    bb = bbox(img)
    return 0 if bb is None else bb[1]


def pivot_bottom(img: np.ndarray) -> list[float]:
    bb = bbox(img)
    if bb is None:
        return [img.shape[1] / 2.0, float(img.shape[0] - 2)]
    return [round((bb[0] + bb[2]) / 2.0, 2), round(float(bb[3] - 1), 2)]


def pivot_top(img: np.ndarray) -> list[float]:
    bb = bbox(img)
    if bb is None:
        return [img.shape[1] / 2.0, 1.5]
    return [round((bb[0] + bb[2]) / 2.0, 2), round(float(bb[1] + 1.5), 2)]


def pivot_neck(img: np.ndarray) -> list[float]:
    """Head sits on the neck: pivot at the bottom of the head silhouette."""
    return pivot_bottom(img)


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


def pick_ccs(ccs: list[tuple]) -> dict:
    """Identify parts by position on the 1280x720 sheet, not list order."""
    def cx(c):
        return 0.5 * (c[1] + c[3])

    def cy(c):
        return 0.5 * (c[2] + c[4])

    def h(c):
        return c[4] - c[2] + 1

    top = [c for c in ccs if cy(c) < 280]
    bot = [c for c in ccs if cy(c) >= 280]
    torsos = sorted([c for c in top if h(c) > 250], key=lambda c: c[1])
    heads = sorted([c for c in top if 80 < h(c) < 140], key=lambda c: c[1])
    arms = sorted([c for c in top if 150 < h(c) < 250], key=lambda c: c[1])
    legs = sorted(bot, key=lambda c: c[1])
    if len(torsos) < 1 or len(heads) < 1 or len(arms) < 1 or len(legs) < 5:
        raise SystemExit(f"layout mismatch torsos={len(torsos)} heads={len(heads)} arms={len(arms)} legs={len(legs)}")
    flesh = max(arms, key=lambda c: c[1])  # far-right flesh arm, not skeleton/capsule
    return {
        "torso_head": torsos[0],  # column 1 tank + hip ball
        "head": heads[-1],  # isolated head, no extra neck
        "flesh_arm": flesh,
        "leg": legs[0],  # clean jeans col 1
        "gib": legs[3],  # torn red top
        "stump_leg": legs[4],  # red hip cap source
    }


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    rgba = chroma_key(load_rgb(SRC))
    ccs = connected_components(rgba[:, :, 3])
    print("ccs", [(c[0], c[1], c[2], c[4] - c[2] + 1, c[3] - c[1] + 1) for c in ccs])
    ids = pick_ccs(ccs)

    full = crop_cc(rgba, ids["torso_head"])
    # Neck is the thin column around y=104 of the 316px figure. Keep it on the torso.
    torso = slice_rows(full, 100, full.shape[0])
    head = trim(crop_cc(rgba, ids["head"]), 1)
    arm = trim(crop_cc(rgba, ids["flesh_arm"]), 1)
    # Elbow: arm starts angling / width dips around y=108 of 223.
    elbow = int(round(arm.shape[0] * 0.48))
    overlap_a = 10
    upper = slice_rows(arm, 0, elbow + overlap_a)
    forearm = slice_rows(arm, elbow - overlap_a, arm.shape[0])
    leg = trim(crop_cc(rgba, ids["leg"]), 1)
    knee = int(round(leg.shape[0] * 0.42))
    overlap_k = 10
    thigh = slice_rows(leg, 0, knee + overlap_k)
    shin = slice_rows(leg, knee - overlap_k, leg.shape[0])
    gib = trim(crop_cc(rgba, ids["gib"]), 1)
    stump_src = trim(crop_cc(rgba, ids["stump_leg"]), 1)
    # Red hip cap only (top ~18% of the torn-flesh leg).
    stump = slice_rows(stump_src, 0, int(round(stump_src.shape[0] * 0.20)))

    # Assemble at native size to measure crown→sole, then scale to 96px.
    p_head = pivot_neck(head)
    p_torso = pivot_bottom(torso)
    p_upper = pivot_top(upper)
    p_fore = pivot_top(forearm)
    p_thigh = pivot_top(thigh)
    p_shin = pivot_top(shin)
    neck_y = -float(torso.shape[0] - 8)  # neck tip near top of torso
    # Shoulder: visible cap on the upper-left of the tank (near, camera).
    sh_near = (-torso.shape[1] * 0.18, -torso.shape[0] * 0.78)
    sh_far = (torso.shape[1] * 0.08, -torso.shape[0] * 0.80)
    elbow_len = float(upper.shape[0] - 8)
    knee_len = float(thigh.shape[0] - 6)

    native = np.zeros((900, 320, 4), dtype=np.uint8)
    hx, hy = 160.0, 420.0
    blit(native, tint(thigh, 0.75), hx - 8, hy, p_thigh)
    blit(native, tint(shin, 0.75), hx - 8, hy + knee_len, p_shin)
    blit(native, tint(upper, 0.75), hx + sh_far[0], hy + sh_far[1], p_upper)
    blit(native, tint(forearm, 0.75), hx + sh_far[0], hy + sh_far[1] + elbow_len, p_fore)
    blit(native, torso, hx, hy, p_torso)
    blit(native, head, hx + 4, hy + neck_y, p_head)
    blit(native, thigh, hx + 8, hy, p_thigh)
    blit(native, shin, hx + 8, hy + knee_len, p_shin)
    blit(native, upper, hx + sh_near[0], hy + sh_near[1], p_upper)
    blit(native, forearm, hx + sh_near[0], hy + sh_near[1] + elbow_len, p_fore)
    crown = opaque_min_y(native)
    sole = opaque_max_y(native)
    native_h = max(1, sole - crown)
    f = TARGET_STANDING / float(native_h)
    print(f"native crown={crown} sole={sole} h={native_h} scale={f:.4f}")

    def sc(img):
        return trim(scale_uniform(img, f), 1)

    head, torso = sc(head), sc(torso)
    upper, forearm = sc(upper), sc(forearm)
    thigh, shin, gib, stump = sc(thigh), sc(shin), sc(gib), sc(stump)
    # Gib must match the standing leg length (thigh+shin with overlap).
    stand_leg_h = thigh.shape[0] + shin.shape[0] - 8
    if gib.shape[0] > 0:
        gf = stand_leg_h / float(gib.shape[0])
        gib = trim(scale_uniform(gib, gf), 1)

    arm_far_u = tint(upper, 0.75)
    arm_far_f = tint(forearm, 0.75)
    thigh_far = tint(thigh, 0.75)
    shin_far = tint(shin, 0.75)
    gib_far = tint(gib, 0.75)

    p_head, p_torso = pivot_neck(head), pivot_bottom(torso)
    p_upper, p_fore = pivot_top(upper), pivot_top(forearm)
    p_thigh, p_shin = pivot_top(thigh), pivot_top(shin)
    p_gib = pivot_top(gib)
    p_stump = pivot_top(stump)
    neck_y = -float(torso.shape[0] - 4)
    sh_near = (-torso.shape[1] * 0.18, -torso.shape[0] * 0.78)
    sh_far = (torso.shape[1] * 0.08, -torso.shape[0] * 0.80)
    elbow_len = float(upper.shape[0] - 4)
    knee_len = float(thigh.shape[0] - 4)

    parts = {
        "head": head,
        "torso": torso,
        "arm_near": upper,
        "forearm_near": forearm,
        "arm_far": arm_far_u,
        "forearm_far": arm_far_f,
        "thigh_near": thigh,
        "shin_near": shin,
        "thigh_far": thigh_far,
        "shin_far": shin_far,
        "leg_near": gib,
        "leg_far": gib_far,
        "stump_hip": stump,
    }
    pivots = {
        "head": p_head,
        "torso": p_torso,
        "arm_near": p_upper,
        "forearm_near": p_fore,
        "arm_far": pivot_top(arm_far_u),
        "forearm_far": pivot_top(arm_far_f),
        "thigh_near": p_thigh,
        "shin_near": p_shin,
        "thigh_far": pivot_top(thigh_far),
        "shin_far": pivot_top(shin_far),
        "leg_near": p_gib,
        "leg_far": pivot_top(gib_far),
        "stump_hip": p_stump,
    }

    assembled = np.zeros((140, 90, 4), dtype=np.uint8)
    hx, hy = 45.0, 70.0
    blit(assembled, thigh_far, hx - 3.0, hy, pivots["thigh_far"])
    blit(assembled, shin_far, hx - 3.0, hy + knee_len, pivots["shin_far"])
    blit(assembled, arm_far_u, hx + sh_far[0], hy + sh_far[1], pivots["arm_far"])
    blit(assembled, arm_far_f, hx + sh_far[0], hy + sh_far[1] + elbow_len, pivots["forearm_far"])
    blit(assembled, torso, hx, hy, p_torso)
    blit(assembled, head, hx + 1.5, hy + neck_y, p_head)
    blit(assembled, thigh, hx + 3.0, hy, p_thigh)
    blit(assembled, shin, hx + 3.0, hy + knee_len, p_shin)
    blit(assembled, upper, hx + sh_near[0], hy + sh_near[1], p_upper)
    blit(assembled, forearm, hx + sh_near[0], hy + sh_near[1] + elbow_len, p_fore)
    sole = opaque_max_y(assembled)
    hip_y = -(sole - hy)
    print(f"assembled sole={sole} hip_row={hy} => rest hip_y={hip_y:.2f}")
    print(f"  knee={knee_len:.1f} elbow={elbow_len:.1f} neck={neck_y:.1f}")

    meta = {
        "set_id": "skinny",
        "source_sheet": "res://assets/sprites/zombies/paper_doll/source_parts_sheet.jpg",
        "cell_width": 146,
        "cell_height": 128,
        "baseline": 120,
        "target_standing": TARGET_STANDING,
        "facing": "right",
        "parts": {},
        "rest_local": {
            "hip": [0.0, round(float(hip_y), 2)],
            "neck": [1.5, round(float(neck_y), 2)],
            "shoulder_far": [round(float(sh_far[0]), 2), round(float(sh_far[1]), 2)],
            "shoulder_near": [round(float(sh_near[0]), 2), round(float(sh_near[1]), 2)],
            "thigh_far": [-3.0, 0.0],
            "thigh_near": [3.0, 0.0],
            "knee": round(float(knee_len), 2),
            "elbow": round(float(elbow_len), 2),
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
        print(f"  {name:14s} {img.shape[1]:3d}x{img.shape[0]:3d} pivot={pivots[name]}")

    (OUT / "paper_doll.json").write_text(json.dumps(meta, indent=2) + "\n")

    preview_body = np.zeros((128, 146, 4), dtype=np.uint8)
    hx, hy = 73.0, 120.0 + hip_y
    blit(preview_body, thigh_far, hx - 3.0, hy, pivots["thigh_far"])
    blit(preview_body, shin_far, hx - 3.0, hy + knee_len, pivots["shin_far"])
    blit(preview_body, arm_far_u, hx + sh_far[0], hy + sh_far[1], pivots["arm_far"])
    blit(preview_body, arm_far_f, hx + sh_far[0], hy + sh_far[1] + elbow_len, pivots["forearm_far"])
    blit(preview_body, torso, hx, hy, p_torso)
    blit(preview_body, head, hx + 1.5, hy + neck_y, p_head)
    blit(preview_body, thigh, hx + 3.0, hy, p_thigh)
    blit(preview_body, shin, hx + 3.0, hy + knee_len, p_shin)
    blit(preview_body, upper, hx + sh_near[0], hy + sh_near[1], p_upper)
    blit(preview_body, forearm, hx + sh_near[0], hy + sh_near[1] + elbow_len, p_fore)
    Image.fromarray(preview_body).save(ASSEMBLED)

    names = list(parts.keys())
    col_w = 56
    strip = np.full((160, col_w * (len(names) + 3), 4), (16, 14, 16, 255), dtype=np.uint8)
    for i, name in enumerate(names):
        composite(strip, parts[name], 8 + i * col_w, 28)
    composite(strip, preview_body, strip.shape[1] - 150, 16)
    Image.fromarray(strip).save(PREVIEW)
    print("preview", PREVIEW)
    print("assembled", ASSEMBLED)


if __name__ == "__main__":
    main()
