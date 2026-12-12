#!/usr/bin/env python3
"""Chroma-key the four hand-illustrated Last Stand barricade stages.

Each stage is its own #00FF00 studio plate — intact, 60% cracked, 30% collapsing,
and a 0% rubble pile. We key, despill, and slice stages 1–3 on the same six
organic bay seams. Rubble is the illustrated pile scaled into each bay's
ground footprint. Damage is never faked by tinting or squashing the intact art.
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
SRC_INTACT = ROOT / "tools" / "refs" / "illustrated_barricade_intact_chroma.jpg"
SRC_DAMAGED = ROOT / "tools" / "refs" / "illustrated_barricade_damaged_chroma.jpg"
SRC_COLLAPSING = ROOT / "tools" / "refs" / "illustrated_barricade_collapsing_chroma.jpg"
SRC_RUBBLE = ROOT / "tools" / "refs" / "illustrated_barricade_rubble_chroma.jpg"
# Back-compat alias used by older kit JSON.
SRC_ALIAS = ROOT / "tools" / "refs" / "illustrated_barricade_chroma.jpg"
LINE_DIR = ROOT / "assets" / "barricades"
SLICE_DIR = ROOT / "assets" / "sprites" / "barricade"
PLAYABLE_H = 584.0  # PLAYABLE_BOTTOM - PLAYABLE_TOP
OVERLAP_GAME = 18.0
SECTION_COUNT = 6
DEFAULT_SEGMENTS = [
    {"id": "anchor_north", "y0": 0.00, "y1": 0.14, "slot": "anchor_north"},
    {"id": "upper_metal", "y0": 0.14, "y1": 0.30, "slot": "shoot_over"},
    {"id": "upper_sandbag", "y0": 0.30, "y1": 0.46, "slot": "shoot_over"},
    {"id": "mid_metal", "y0": 0.46, "y1": 0.62, "slot": "shoot_over"},
    {"id": "lower_sandbag", "y0": 0.62, "y1": 0.80, "slot": "shoot_over"},
    {"id": "anchor_south", "y0": 0.80, "y1": 1.00, "slot": "anchor_south"},
]


def chroma_key_despill(src: Image.Image, crop: bool = True) -> Image.Image:
    """Key #00FF00, despill G=min(G,max(R,B)) on fringe, morphological alpha."""
    rgb = np.array(src.convert("RGB"), dtype=np.float32)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    excess = g - np.maximum(r, b)
    # JPEG greenscreen: ramp from wood (excess~0) to key (excess~200+).
    t0, t1 = 6.0, 38.0
    alpha = np.clip(1.0 - (excess - t0) / (t1 - t0), 0.0, 1.0)
    pure = (g > 190.0) & (r < 100.0) & (b < 100.0)
    alpha = np.where(pure, 0.0, alpha)

    g_despill = np.minimum(g, np.maximum(r, b))
    fringe = alpha < 0.985
    g = np.where(fringe, g_despill, g)

    still_green = (g > np.maximum(r, b) + 10.0) & (alpha < 0.92)
    alpha = np.where(still_green, 0.0, alpha)
    g = np.minimum(g, np.maximum(r, b))

    a8 = (alpha * 255.0).astype(np.uint8)
    am = Image.fromarray(a8, "L")
    eroded = am.filter(ImageFilter.MinFilter(3))
    opened = eroded.filter(ImageFilter.MaxFilter(3))
    closed = opened.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    a_clean = np.array(closed, dtype=np.float32) / 255.0
    alpha = np.where((a_clean < 0.12) & (alpha < 0.55), 0.0, alpha)

    g = np.minimum(g, np.maximum(r, b))
    rgba = np.dstack(
        [
            np.clip(r, 0, 255),
            np.clip(g, 0, 255),
            np.clip(b, 0, 255),
            np.clip(alpha * 255.0, 0, 255),
        ]
    ).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    if crop:
        return _crop_alpha(im, pad=6, thresh=12)
    return im


def _crop_alpha(im: Image.Image, pad: int = 4, thresh: int = 16) -> Image.Image:
    box = alpha_bbox(im, thresh=thresh, pad=pad)
    if box is None:
        return im
    return im.crop(box)


def alpha_bbox(im: Image.Image, thresh: int = 16, pad: int = 0) -> tuple[int, int, int, int] | None:
    a = np.array(im.split()[-1])
    ys, xs = np.where(a > thresh)
    if xs.size == 0:
        return None
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(im.width, int(xs.max()) + pad + 1)
    y1 = min(im.height, int(ys.max()) + pad + 1)
    return (x0, y0, x1, y1)


def union_bbox(boxes: list[tuple[int, int, int, int]]) -> tuple[int, int, int, int]:
    x0 = min(b[0] for b in boxes)
    y0 = min(b[1] for b in boxes)
    x1 = max(b[2] for b in boxes)
    y1 = max(b[3] for b in boxes)
    return (x0, y0, x1, y1)


def crop_to(im: Image.Image, box: tuple[int, int, int, int]) -> Image.Image:
    x0, y0, x1, y1 = box
    x0 = max(0, x0)
    y0 = max(0, y0)
    x1 = min(im.width, x1)
    y1 = min(im.height, y1)
    return im.crop((x0, y0, x1, y1))


def _kit_rgb(kit: dict | None, key: str, default: list[float]) -> np.ndarray:
    raw = (kit or {}).get(key, default)
    vals = [float(v) for v in list(raw)[:3]]
    while len(vals) < 3:
        vals.append(default[len(vals)])
    return np.array(vals, dtype=np.float32)


def dusk_modulate(im: Image.Image, kit: dict | None = None) -> Image.Image:
    """Match the dusky map plate. Kits may override the RGB scale."""
    px = np.array(im, dtype=np.float32)
    a = px[:, :, 3:4]
    rgb = px[:, :, :3]
    rgb *= _kit_rgb(kit, "dusk_rgb", [0.82, 0.78, 0.72])
    rgb = (rgb - 128.0) * 1.06 + 118.0
    px[:, :, :3] = np.clip(rgb, 0, 255)
    px[:, :, 3:4] = a
    return Image.fromarray(px.astype(np.uint8), "RGBA")


def add_contact_shadow(im: Image.Image, kit: dict | None = None) -> Image.Image:
    """Soft grounded shadow along the zombie-facing (left) foot of the wall."""
    w, h = im.size
    pad_l, pad_b = 18, 14
    canvas = Image.new("RGBA", (w + pad_l, h + pad_b), (0, 0, 0, 0))
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    sr, sg, sb = [int(v) for v in _kit_rgb(kit, "shadow_rgb", [6.0, 4.0, 3.0])]
    arr = np.array(im)
    alpha = arr[:, :, 3]
    for y in range(h):
        xs = np.where(alpha[y] > 40)[0]
        if xs.size == 0:
            continue
        x_left = int(xs.min()) + pad_l
        x_right = int(xs.max()) + pad_l
        foot = 10 if y > h * 0.82 else 6
        d.ellipse(
            [x_left - 7, y + 2, x_left + 10, y + foot],
            fill=(sr, sg, sb, 78 if y > h * 0.75 else 52),
        )
        if y > h * 0.88 and x_right - 8 > x_left - 4:
            d.ellipse(
                [x_left - 4, y + 4, x_right - 8, y + pad_b - 1],
                fill=(sr, sg, sb, 70),
            )
    sh = sh.filter(ImageFilter.GaussianBlur(3.2))
    canvas.alpha_composite(sh, (0, 0))
    canvas.alpha_composite(im, (pad_l, 0))
    return canvas


def _force_no_green(im: Image.Image) -> Image.Image:
    px = np.array(im)
    r, g, b, a = px[:, :, 0], px[:, :, 1], px[:, :, 2], px[:, :, 3]
    cap = np.maximum(r, b)
    g2 = np.minimum(g, cap)
    px[:, :, 1] = g2
    still = (a > 20) & (g2.astype(np.int16) > cap.astype(np.int16) + 8)
    px[:, :, 3] = np.where(still, 0, a)
    px = np.ascontiguousarray(px)
    px[0, 0, 3] = 0
    if px.shape[1] > 1:
        px[0, 1, 3] = 0
    if px.shape[0] > 1:
        px[1, 0, 3] = 0
    return Image.fromarray(px, "RGBA")


def kit_segments(kit: dict | None) -> list[dict]:
    if kit and kit.get("segments"):
        return list(kit["segments"])
    return list(DEFAULT_SEGMENTS)


def jagged_seam(w: int, y_center: float, amp: float, seed: int) -> np.ndarray:
    """Organic plank/sandbag seam — not a razor-straight horizontal cut."""
    xs = np.arange(w, dtype=np.float32)
    wave = np.sin(xs * 0.051 + seed * 0.37) * amp * 0.55
    wave2 = np.sin(xs * 0.13 + seed * 1.1) * amp * 0.22
    step = (((xs.astype(int) // 6 + seed * 3) % 4) - 1.5) * (amp * 0.28)
    n = ((xs.astype(int) * 131 + seed * 917) & 0xFFFF) / 65535.0
    jag = (n - 0.5) * 2.0 * amp * 0.7
    return y_center + wave + wave2 + step + jag


def _segment_mask(w: int, h: int, seams: list[np.ndarray], index: int, overlap: float) -> np.ndarray:
    top = seams[index]
    bot = seams[index + 1]
    yy = np.arange(h, dtype=np.float32)[:, None]
    top_off = 0.0 if index == 0 else overlap
    bot_off = 0.0 if index == len(seams) - 2 else overlap
    y0 = top[None, :] - top_off
    y1 = bot[None, :] + bot_off
    mask = np.clip(np.minimum(yy - y0 + 1.5, y1 - yy + 1.5), 0.0, 1.0)
    return mask


def compute_seams(w: int, h: int, overlap_px: int, kit: dict | None = None) -> list[np.ndarray]:
    segs = kit_segments(kit)
    n = max(1, len(segs))
    bounds = [0.0]
    for s in segs:
        bounds.append(float(s.get("y1", bounds[-1] + 1.0 / n)))
    bounds[0] = float(segs[0].get("y0", 0.0)) if segs else 0.0
    bounds[-1] = 1.0
    seams = [
        jagged_seam(w, bounds[i] * (h - 1), amp=max(6.0, overlap_px * 0.45), seed=11 + i * 9)
        for i in range(n + 1)
    ]
    seams[0] = np.zeros(w, dtype=np.float32)
    seams[-1] = np.full(w, float(h - 1), dtype=np.float32)
    return seams


def slice_sections(
    im: Image.Image,
    overlap_px: int,
    kit: dict | None = None,
    seams: list[np.ndarray] | None = None,
) -> list[Image.Image]:
    """Full-canvas masked segments with jagged overlapping seams."""
    w, h = im.size
    if seams is None:
        seams = compute_seams(w, h, overlap_px, kit)
    n = len(seams) - 1
    src = np.array(im)
    slices: list[Image.Image] = []
    for i in range(n):
        mask = _segment_mask(w, h, seams, i, float(overlap_px))
        out = src.copy()
        out[:, :, 3] = (out[:, :, 3].astype(np.float32) * mask).astype(np.uint8)
        slices.append(_force_no_green(Image.fromarray(out, "RGBA")))
    return slices


def median_row_width(im: Image.Image) -> float:
    a = np.array(im.split()[-1])
    widths = []
    for y in range(a.shape[0]):
        xs = np.where(a[y] > 40)[0]
        if xs.size > 6:
            widths.append(int(xs.max() - xs.min() + 1))
    return float(np.median(widths)) if widths else float(im.width)


def front_u(im: Image.Image) -> float:
    a = np.array(im.split()[-1])
    h = a.shape[0]
    y = h // 2
    xs = np.where(a[y] > 40)[0]
    if xs.size == 0:
        return 0.12
    return float(xs.min()) / max(1, im.width)


def opaque_footprint(im: Image.Image, thresh: int = 40) -> tuple[int, int, int, int] | None:
    a = np.array(im.split()[-1])
    ys, xs = np.where(a > thresh)
    if xs.size == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1


def place_rubble_in_band(pile: Image.Image, canvas_w: int, canvas_h: int, footprint: tuple[int, int, int, int]) -> Image.Image:
    """Scale the illustrated pile into one segment's ground footprint."""
    out = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    x0, y0, x1, y1 = footprint
    band_w = max(16, x1 - x0)
    band_h = max(16, y1 - y0)
    aspect = pile.height / max(1, pile.width)
    target_w = max(20, int(band_w * 1.12))
    target_h = max(16, int(target_w * aspect))
    if target_h > band_h * 0.95:
        target_h = max(14, int(band_h * 0.95))
        target_w = max(16, int(target_h / max(0.2, aspect)))
    pile_s = pile.resize((target_w, target_h), Image.LANCZOS)
    px = int(x0 + (band_w - target_w) * 0.15)
    py = int(y1 - target_h + 2)
    px = max(0, min(canvas_w - target_w, px))
    py = max(0, min(canvas_h - target_h, py))
    sh = Image.new("RGBA", (target_w, max(8, target_h // 3)), (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.ellipse([2, 0, target_w - 3, sh.height - 1], fill=(6, 4, 3, 90))
    sh = sh.filter(ImageFilter.GaussianBlur(3.0))
    out.alpha_composite(sh, (px, py + target_h - sh.height + 2))
    out.alpha_composite(pile_s, (px, py))
    return _force_no_green(out)


def _open_stage(path: Path, fallback: Path) -> Image.Image:
    p = path if path.exists() else fallback
    return Image.open(p)


def _kit_path(kit: dict | None, key: str, default: Path) -> Path:
    if not kit:
        return default
    raw = str(kit.get(key, "")).strip()
    if not raw:
        return default
    raw = raw.replace("res://", "")
    p = Path(raw)
    return p if p.is_absolute() else ROOT / p


def finish_wall(
    im: Image.Image,
    x_boost: float,
    kit: dict | None = None,
    dusk: bool | None = None,
) -> Image.Image:
    if dusk is None:
        dusk = bool((kit or {}).get("dusk_modulate", True))
    if dusk:
        im = dusk_modulate(im, kit)
    if x_boost != 1.0:
        nw = max(8, int(im.width * x_boost))
        im = im.resize((nw, im.height), Image.LANCZOS)
    im = add_contact_shadow(im, kit)
    return _force_no_green(im)


def bake_kit(kit: dict | None = None) -> dict:
    kit = kit or {}
    line_dir = _kit_path(kit, "line_dir", LINE_DIR)
    slice_dir = _kit_path(kit, "sprite_dir", SLICE_DIR)
    line_dir.mkdir(parents=True, exist_ok=True)
    slice_dir.mkdir(parents=True, exist_ok=True)

    src_intact = _kit_path(kit, "source", SRC_INTACT if SRC_INTACT.exists() else SRC_ALIAS)
    src_damaged = _kit_path(kit, "source_damaged", SRC_DAMAGED)
    src_collapsing = _kit_path(kit, "source_collapsing", SRC_COLLAPSING)
    src_rubble = _kit_path(kit, "source_rubble", SRC_RUBBLE)
    if not src_intact.exists():
        src_intact = SRC_ALIAS if SRC_ALIAS.exists() else src_intact
    intact_raw = chroma_key_despill(_open_stage(src_intact, SRC_ALIAS), crop=False)
    damaged_raw = chroma_key_despill(_open_stage(src_damaged, src_intact), crop=False)
    collapsing_raw = chroma_key_despill(_open_stage(src_collapsing, src_intact), crop=False)
    rubble_raw = chroma_key_despill(_open_stage(src_rubble, src_intact), crop=True)

    boxes = []
    for im in (intact_raw, damaged_raw, collapsing_raw):
        b = alpha_bbox(im, thresh=12, pad=6)
        if b:
            boxes.append(b)
    if not boxes:
        raise SystemExit("chroma key produced empty walls")
    shared = union_bbox(boxes)
    intact = crop_to(intact_raw, shared)
    damaged = crop_to(damaged_raw, shared)
    collapsing = crop_to(collapsing_raw, shared)

    med = median_row_width(intact)
    natural_thick = med * (PLAYABLE_H / max(1, intact.height))
    target_thick = float(kit.get("target_thickness", 82.0))
    x_boost = 1.0
    target_w = float(kit.get("visual_width", 0.0) or 0.0)
    fit_w = bool(kit.get("fit_visual_width", kit.get("id") == "casino"))
    if fit_w and target_w > 0.0:
        x_boost = float(np.clip(target_w / max(1.0, natural_thick), 0.45, 1.45))
    elif natural_thick < 75.0:
        x_boost = min(1.45, target_thick / max(1.0, natural_thick))
    elif natural_thick > 95.0:
        x_boost = max(0.55, target_thick / max(1.0, natural_thick))

    dusk = bool(kit.get("dusk_modulate", True))
    intact = finish_wall(intact, x_boost, kit, dusk=dusk)
    damaged = finish_wall(damaged, x_boost, kit, dusk=dusk)
    collapsing = finish_wall(collapsing, x_boost, kit, dusk=dusk)
    rubble = _force_no_green(dusk_modulate(rubble_raw, kit) if dusk else rubble_raw)

    intact_out = _kit_path(kit, "intact", line_dir / "default_barricade_intact.png")
    damaged_out = _kit_path(kit, "damaged", line_dir / "default_barricade_damaged.png")
    collapsing_out = _kit_path(kit, "collapsing", line_dir / "default_barricade_collapsing.png")
    rubble_out = _kit_path(kit, "rubble", line_dir / "default_barricade_rubble.png")
    names = {
        1: (intact_out, intact),
        2: (damaged_out, damaged),
        3: (collapsing_out, collapsing),
        0: (rubble_out, rubble),
    }
    for _stage, (path, img) in names.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        img.save(path)
        print("wrote", path, img.size)

    overlap_game = float(kit.get("visual_overlap", OVERLAP_GAME))
    overlap_src = int(round(overlap_game * intact.height / PLAYABLE_H))
    seams = compute_seams(intact.width, intact.height, overlap_src, kit)
    intact_slices = slice_sections(intact, overlap_src, kit, seams)
    damaged_slices = slice_sections(damaged, overlap_src, kit, seams)
    collapsing_slices = slice_sections(collapsing, overlap_src, kit, seams)
    n_seg = len(intact_slices)
    for i in range(n_seg):
        fp = opaque_footprint(intact_slices[i])
        if fp is None:
            fp = (
                0,
                int(seams[i].mean()),
                intact.width,
                int(seams[i + 1].mean()) + 1,
            )
        rubble_sl = place_rubble_in_band(rubble, intact.width, intact.height, fp)
        pairs = (
            (1, intact_slices[i]),
            (2, damaged_slices[i]),
            (3, collapsing_slices[i]),
            (0, rubble_sl),
        )
        for stage, sl in pairs:
            dest = (
                slice_dir / f"section_{i}_rubble.png"
                if stage <= 0
                else slice_dir / f"section_{i}_stage_{stage}.png"
            )
            sl.save(dest)
            print("wrote", dest, sl.size)

    thick = median_row_width(intact) * (PLAYABLE_H / intact.height)
    info = {
        "id": str(kit.get("id", "residential")),
        "width": intact.width,
        "height": intact.height,
        "game_width": intact.width * (PLAYABLE_H / intact.height),
        "game_thickness": thick,
        "front_u": front_u(intact),
        "overlap_src": overlap_src,
        "drawn_stages": True,
        "line_dir": str(line_dir.relative_to(ROOT)),
        "sprite_dir": str(slice_dir.relative_to(ROOT)),
    }
    print("bake info", json.dumps(info, indent=2))
    return info


def green_fringe_count(im: Image.Image) -> int:
    px = np.array(im)
    r, g, b, a = px[:, :, 0].astype(int), px[:, :, 1].astype(int), px[:, :, 2].astype(int), px[:, :, 3]
    return int(((a > 20) & (g > np.maximum(r, b) + 8)).sum())


def _report_stages(intact_path: Path, damaged_path: Path, collapsing_path: Path, rubble_path: Path) -> None:
    intact = Image.open(intact_path)
    damaged = Image.open(damaged_path)
    collapsing = Image.open(collapsing_path)
    rubble = Image.open(rubble_path)
    print("green fringe intact", green_fringe_count(intact), intact_path.name)
    print("green fringe damaged", green_fringe_count(damaged), damaged_path.name)
    print("green fringe collapsing", green_fringe_count(collapsing), collapsing_path.name)
    print("green fringe rubble", green_fringe_count(rubble), rubble_path.name)
    a1 = np.array(intact)
    a2 = np.array(damaged)
    a3 = np.array(collapsing)
    # Stages must be distinct drawings, not a tint of the same pixels.
    d12 = int(np.mean(np.abs(a1.astype(int) - a2.astype(int))))
    d13 = int(np.mean(np.abs(a1.astype(int) - a3.astype(int))))
    print("mean abs diff intact-damaged", d12, "intact-collapsing", d13)


if __name__ == "__main__":
    kit_dir = ROOT / "data" / "barricade_kits"
    kits = []
    if kit_dir.exists():
        for p in sorted(kit_dir.glob("*.json")):
            kits.append(json.loads(p.read_text()))
    if not kits:
        kits = [None]
    for kit in kits:
        info = bake_kit(kit)
        line = ROOT / str(info.get("line_dir", "assets/barricades"))
        prefix = "default_barricade"
        intact_rel = str((kit or {}).get("intact", str(line.relative_to(ROOT) / f"{prefix}_intact.png")))
        damaged_rel = str((kit or {}).get("damaged", str(line.relative_to(ROOT) / f"{prefix}_damaged.png")))
        collapsing_rel = str((kit or {}).get("collapsing", str(line.relative_to(ROOT) / f"{prefix}_collapsing.png")))
        rubble_rel = str((kit or {}).get("rubble", str(line.relative_to(ROOT) / f"{prefix}_rubble.png")))
        _report_stages(ROOT / intact_rel, ROOT / damaged_rel, ROOT / collapsing_rel, ROOT / rubble_rel)
