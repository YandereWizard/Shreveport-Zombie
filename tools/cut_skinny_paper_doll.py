#!/usr/bin/env python3
"""Cut paper-doll textures from the purpose-drawn magenta parts sheet.

Chroma-keys JPEG magenta (flood-fill + 2px erode + despill), then picks
ONE consistent set:

  head          isolated head (top row, 4th) — pivots on the neck stub
  torso         col-1 tank + neck stub + jeans waist + hip ball
  upper/forearm far-right flesh arm, split at the elbow with overlap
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
ASSEMBLED_4X = Path("/opt/cursor/artifacts/paper_doll_idle_assembled_4x.png")
CRAWL_PREV = Path("/opt/cursor/artifacts/paper_doll_crawl_assembled.png")

MAGENTA = (199, 19, 110)
TARGET_STANDING = 96
ALPHA_CUT = 28
FAR_TINT = 0.88
# Native overlap so scaled joints still cover ~6–8px (LANCZOS to 96px is ~0.16).
OVERLAP_NATIVE = 48


def load_rgb(path: Path) -> np.ndarray:
    return np.array(Image.open(path).convert("RGB"))


def _magenta_dist(rgb: np.ndarray) -> np.ndarray:
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    return np.sqrt((r - MAGENTA[0]) ** 2 + (g - MAGENTA[1]) ** 2 + (b - MAGENTA[2]) ** 2)


def chroma_key(rgb: np.ndarray) -> np.ndarray:
    """Flood-fill magenta, punch JPEG fringe, 2px erode, despill pink/cyan."""
    h, w = rgb.shape[:2]
    dist = _magenta_dist(rgb)
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    # Hue-ish helpers: magenta/pink has R and B >> G; cyan has G and B >> R.
    pink = (r > g + 25) & (b > g + 10) & (r > 80)
    cyan = (b > r + 25) & (g > r + 10) & (b > 70)

    bg = np.zeros((h, w), dtype=bool)
    # Seed: every border pixel that looks like plate, plus obvious magenta.
    seeds: list[tuple[int, int]] = []
    for x in range(w):
        for y in (0, h - 1):
            if dist[y, x] < 90 or pink[y, x] or cyan[y, x]:
                seeds.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if dist[y, x] < 90 or pink[y, x] or cyan[y, x]:
                seeds.append((y, x))
    stack = seeds
    vis = np.zeros((h, w), dtype=bool)
    for y, x in stack:
        vis[y, x] = True
    while stack:
        y, x = stack.pop()
        bg[y, x] = True
        for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
            if ny < 0 or ny >= h or nx < 0 or nx >= w or vis[ny, nx]:
                continue
            if dist[ny, nx] < 55 or (dist[ny, nx] < 85 and (pink[ny, nx] or cyan[ny, nx])):
                vis[ny, nx] = True
                stack.append((ny, nx))

    fg = ~bg
    # 2px erode so JPEG halo around the silhouette is gone.
    for _ in range(2):
        keep = fg.copy()
        keep[1:, :] &= fg[:-1, :]
        keep[:-1, :] &= fg[1:, :]
        keep[:, 1:] &= fg[:, :-1]
        keep[:, :-1] &= fg[:, 1:]
        fg = keep

    # Drop specks.
    vis = np.zeros((h, w), dtype=bool)
    cleaned = np.zeros_like(fg)
    ys, xs = np.where(fg)
    for y, x in zip(ys.tolist(), xs.tolist()):
        if vis[y, x]:
            continue
        stack = [(y, x)]
        vis[y, x] = True
        pix = [(y, x)]
        while stack:
            cy, cx = stack.pop()
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < h and 0 <= nx < w and fg[ny, nx] and not vis[ny, nx]:
                    vis[ny, nx] = True
                    stack.append((ny, nx))
                    pix.append((ny, nx))
        if len(pix) >= 80:
            for py, px in pix:
                cleaned[py, px] = True
    fg = cleaned

    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[:, :, :3] = rgb
    out[:, :, 3] = np.where(fg, 255, 0).astype(np.uint8)

    # Despill remaining fringe (1px ring).
    opaque = fg
    ring = opaque.copy()
    inner = opaque.copy()
    inner[1:, :] &= opaque[:-1, :]
    inner[:-1, :] &= opaque[1:, :]
    inner[:, 1:] &= opaque[:, :-1]
    inner[:, :-1] &= opaque[:, 1:]
    ring &= ~inner
    if ring.any():
        spill_p = np.maximum(r - g, 0.0) * 0.65
        spill_c = np.maximum(b - r, 0.0) * 0.55
        out[:, :, 0] = np.clip(r - spill_p * ring, 0, 255).astype(np.uint8)
        out[:, :, 2] = np.clip(b - spill_p * 0.40 * ring - spill_c * ring, 0, 255).astype(np.uint8)
        out[:, :, 1] = np.clip(g - spill_c * 0.25 * ring, 0, 255).astype(np.uint8)
        leftover = ring & (pink | cyan) & (dist < 70)
        out[leftover, 3] = 0
    # Transparent pixels must not keep magenta RGB — LINEAR sampling in
    # Godot would otherwise fringe the silhouette pink.
    out[out[:, :, 3] == 0, :3] = 0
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


def row_width(img: np.ndarray) -> np.ndarray:
    return (img[:, :, 3] > 40).sum(axis=1).astype(np.int32)


def find_neck_cut(full: np.ndarray) -> int:
    """Keep the wooden neck stub on the torso; drop the illustrated head.

    Hairline is narrow, then the head is wide, then the peg is narrow, then
    the tank is wide. Skip the hairline so we don't mistake it for the neck.
    """
    widths = row_width(full)
    h = full.shape[0]
    max_w = int(widths.max()) if widths.size else 0
    if max_w < 8:
        return max(8, int(h * 0.32))
    head_thresh = max(8, int(max_w * 0.42))
    i = 0
    while i < h and widths[i] < head_thresh:
        i += 1
    while i < h and widths[i] >= head_thresh:
        i += 1
    neck_start = i
    while i < h and widths[i] < head_thresh:
        i += 1
    if i - neck_start < 6 or i < 20:
        return max(8, int(h * 0.32))
    # Keep ~12px of peg above the tank so the isolated head has a seat.
    return max(0, i - 12)


def find_joint(img: np.ndarray, lo: float, hi: float) -> int:
    """Row of minimum silhouette width in [lo, hi] of height."""
    widths = row_width(img)
    h = img.shape[0]
    a = int(h * lo)
    b = max(a + 1, int(h * hi))
    band = widths[a:b]
    if band.size == 0:
        return int(h * 0.45)
    return a + int(np.argmin(band))


def scale_uniform(img: np.ndarray, f: float) -> np.ndarray:
    if abs(f - 1.0) < 0.001:
        return img
    h, w = img.shape[:2]
    nw, nh = max(1, int(round(w * f))), max(1, int(round(h * f)))
    rgba = Image.fromarray(img)
    rgb = rgba.convert("RGB").resize((nw, nh), Image.Resampling.LANCZOS)
    alpha = rgba.split()[-1].resize((nw, nh), Image.Resampling.BILINEAR)
    out = np.array(Image.merge("RGBA", (*rgb.split(), alpha)))
    # Punch soft fringe so LINEAR upsample in-game cannot resurrect magenta.
    out[out[:, :, 3] < 96, 3] = 0
    out[out[:, :, 3] >= 96, 3] = 255
    out[out[:, :, 3] == 0, :3] = 0
    return out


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
    ## Godot owns .import (hashed ctex path + uid). Do not clobber it.
    _ = path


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
        raise SystemExit(
            f"layout mismatch torsos={len(torsos)} heads={len(heads)} "
            f"arms={len(arms)} legs={len(legs)}"
        )
    flesh = max(arms, key=lambda c: c[1])  # far-right flesh arm, not skeleton/capsule
    return {
        "torso_head": torsos[0],  # column 1 tank + hip ball
        "head": heads[-1],  # isolated head, no extra neck
        "flesh_arm": flesh,
        "leg": legs[0],  # clean jeans col 1
        "gib": legs[3],  # torn red top
        "stump_leg": legs[4],  # red hip cap source
    }


def crop_stump_cap(stump_src: np.ndarray) -> np.ndarray:
    """Keep only the round bloody hip cap, not the torn-flesh thigh."""
    h = stump_src.shape[0]
    # The cap is the top bulb; cut before the jeans resume.
    cap = slice_rows(stump_src, 0, max(12, int(round(h * 0.14))))
    # Punch non-red leftovers so the cap is a tight blood circle.
    r = cap[:, :, 0].astype(np.int16)
    g = cap[:, :, 1].astype(np.int16)
    b = cap[:, :, 2].astype(np.int16)
    a = cap[:, :, 3]
    redish = (r > g + 15) & (r > 70) & (a > 40)
    # Keep a few denim pixels under the cap so it tucks into the hip.
    denim = (b > r) & (a > 40) & (np.arange(cap.shape[0])[:, None] > cap.shape[0] * 0.45)
    keep = redish | denim
    cap = cap.copy()
    cap[~keep, 3] = 0
    return trim(cap, 1)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    rgba = chroma_key(load_rgb(SRC))
    ccs = connected_components(rgba[:, :, 3])
    print("ccs", [(c[0], c[1], c[2], c[4] - c[2] + 1, c[3] - c[1] + 1) for c in ccs])
    ids = pick_ccs(ccs)

    full = crop_cc(rgba, ids["torso_head"])
    cut = find_neck_cut(full)
    print(f"neck_cut y={cut} of {full.shape[0]}")
    torso = slice_rows(full, cut, full.shape[0])
    head = trim(crop_cc(rgba, ids["head"]), 1)
    arm = trim(crop_cc(rgba, ids["flesh_arm"]), 1)
    elbow = find_joint(arm, 0.36, 0.58)
    print(f"elbow y={elbow} of {arm.shape[0]}")
    upper = slice_rows(arm, 0, elbow + OVERLAP_NATIVE)
    forearm = slice_rows(arm, max(0, elbow - OVERLAP_NATIVE), arm.shape[0])
    leg = trim(crop_cc(rgba, ids["leg"]), 1)
    knee = find_joint(leg, 0.34, 0.52)
    print(f"knee y={knee} of {leg.shape[0]}")
    thigh = slice_rows(leg, 0, knee + OVERLAP_NATIVE)
    shin = slice_rows(leg, max(0, knee - OVERLAP_NATIVE), leg.shape[0])
    gib = trim(crop_cc(rgba, ids["gib"]), 1)
    stump_src = trim(crop_cc(rgba, ids["stump_leg"]), 1)
    stump = crop_stump_cap(stump_src)

    p_head = pivot_neck(head)
    p_torso = pivot_bottom(torso)
    p_upper = pivot_top(upper)
    p_fore = pivot_top(forearm)
    p_thigh = pivot_top(thigh)
    p_shin = pivot_top(shin)
    neck_y = -float(torso.shape[0] - 6)
    sh_near = (-torso.shape[1] * 0.16, -torso.shape[0] * 0.80)
    sh_far = (torso.shape[1] * 0.10, -torso.shape[0] * 0.82)
    elbow_len = float(max(4, elbow - 2))
    knee_len = float(max(4, knee - 2))

    native = np.zeros((900, 320, 4), dtype=np.uint8)
    hx, hy = 160.0, 420.0
    blit(native, tint(thigh, FAR_TINT), hx - 8, hy, p_thigh)
    blit(native, tint(shin, FAR_TINT), hx - 8, hy + knee_len, p_shin)
    blit(native, tint(upper, FAR_TINT), hx + sh_far[0], hy + sh_far[1], p_upper)
    blit(native, tint(forearm, FAR_TINT), hx + sh_far[0], hy + sh_far[1] + elbow_len, p_fore)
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
        return trim(scale_uniform(img, f), 0)

    head, torso = sc(head), sc(torso)
    upper, forearm = sc(upper), sc(forearm)
    thigh, shin, gib, stump = sc(thigh), sc(shin), sc(gib), sc(stump)
    stand_leg_h = thigh.shape[0] + shin.shape[0] - int(round(OVERLAP_NATIVE * f))
    if gib.shape[0] > 0:
        gf = stand_leg_h / float(gib.shape[0])
        gib = trim(scale_uniform(gib, gf), 0)
    ## Axis-aligned rest plate: rotate at pixel size so the grounded gib
    ## is not LINEAR-sampled through a GPU 90° spin.
    gib_flat = trim(
        np.array(Image.fromarray(gib).rotate(90, expand=True, resample=Image.Resampling.NEAREST)),
        0,
    )

    arm_far_u = tint(upper, FAR_TINT)
    arm_far_f = tint(forearm, FAR_TINT)
    thigh_far = tint(thigh, FAR_TINT)
    shin_far = tint(shin, FAR_TINT)
    gib_far = tint(gib, FAR_TINT)

    p_head, p_torso = pivot_neck(head), pivot_bottom(torso)
    p_upper, p_fore = pivot_top(upper), pivot_top(forearm)
    p_thigh, p_shin = pivot_top(thigh), pivot_top(shin)
    p_gib = pivot_top(gib)
    p_stump = pivot_top(stump)
    neck_y = -float(torso.shape[0] - 3)
    sh_near = (-torso.shape[1] * 0.16, -torso.shape[0] * 0.80)
    sh_far = (torso.shape[1] * 0.10, -torso.shape[0] * 0.82)
    elbow_len = float(max(4, int(round((elbow - 2) * f))))
    knee_len = float(max(4, int(round((knee - 2) * f))))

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
        "leg_flat": gib_flat,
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
        "leg_flat": [round(gib_flat.shape[1] / 2.0, 2), round(float(gib_flat.shape[0] - 1), 2)],
        "stump_hip": p_stump,
    }

    assembled = np.zeros((140, 90, 4), dtype=np.uint8)
    hx, hy = 45.0, 70.0
    blit(assembled, thigh_far, hx - 3.0, hy, pivots["thigh_far"])
    blit(assembled, shin_far, hx - 3.0, hy + knee_len, pivots["shin_far"])
    blit(assembled, arm_far_u, hx + sh_far[0], hy + sh_far[1], pivots["arm_far"])
    blit(assembled, arm_far_f, hx + sh_far[0], hy + sh_far[1] + elbow_len, pivots["forearm_far"])
    blit(assembled, torso, hx, hy, p_torso)
    blit(assembled, head, hx + 1.2, hy + neck_y, p_head)
    blit(assembled, thigh, hx + 3.0, hy, p_thigh)
    blit(assembled, shin, hx + 3.0, hy + knee_len, p_shin)
    blit(assembled, upper, hx + sh_near[0], hy + sh_near[1], pivots["arm_near"])
    blit(assembled, forearm, hx + sh_near[0], hy + sh_near[1] + elbow_len, pivots["forearm_near"])
    sole = opaque_max_y(assembled)
    hip_y = -(sole - hy)
    print(f"assembled sole={sole} hip_row={hy} => rest hip_y={hip_y:.2f}")
    print(f"  knee={knee_len:.1f} elbow={elbow_len:.1f} neck={neck_y:.1f}")

    # Crawl preview: hide legs, rotate 90° CW, arms reaching toward +X (head).
    crawl = np.zeros((110, 160, 4), dtype=np.uint8)
    body = np.zeros((140, 90, 4), dtype=np.uint8)
    blit(body, arm_far_u, hx + sh_far[0], hy + sh_far[1], pivots["arm_far"])
    blit(body, arm_far_f, hx + sh_far[0], hy + sh_far[1] + elbow_len, pivots["forearm_far"])
    blit(body, torso, hx, hy, p_torso)
    blit(body, head, hx + 1.2, hy + neck_y, p_head)
    blit(body, upper, hx + sh_near[0], hy + sh_near[1], pivots["arm_near"])
    blit(body, forearm, hx + sh_near[0], hy + sh_near[1] + elbow_len, pivots["forearm_near"])
    bb = bbox(body)
    if bb:
        crop = body[bb[1] : bb[3] + 1, bb[0] : bb[2] + 1]
        rot = np.array(Image.fromarray(crop).rotate(-90, expand=True, resample=Image.Resampling.NEAREST))
        gx = (crawl.shape[1] - rot.shape[1]) // 2
        gy = crawl.shape[0] - rot.shape[0] - 8
        composite(crawl, rot, gx, gy)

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
            "neck": [1.2, round(float(neck_y), 2)],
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

    Image.fromarray(assembled).save(ASSEMBLED)
    Image.fromarray(assembled).resize(
        (assembled.shape[1] * 4, assembled.shape[0] * 4), Image.Resampling.NEAREST
    ).save(ASSEMBLED_4X)
    Image.fromarray(crawl).resize(
        (crawl.shape[1] * 4, crawl.shape[0] * 4), Image.Resampling.NEAREST
    ).save(CRAWL_PREV)

    names = list(parts.keys())
    col_w = 56
    strip = np.full((160, col_w * (len(names) + 3), 4), (16, 14, 16, 255), dtype=np.uint8)
    for i, name in enumerate(names):
        composite(strip, parts[name], 8 + i * col_w, 28)
    composite(strip, assembled, strip.shape[1] - 150, 16)
    Image.fromarray(strip).save(PREVIEW)
    print("preview", PREVIEW)
    print("assembled", ASSEMBLED)
    print("crawl", CRAWL_PREV)


if __name__ == "__main__":
    main()
