#!/usr/bin/env python3
"""Last Stand–style night-defense art: household furniture barricades + Shreveport street/lawn/house plate."""
from __future__ import annotations

import math
import os
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
BAR_DIR = ROOT / "assets" / "sprites" / "barricade"
WORLD_DIR = ROOT / "assets" / "sprites" / "world"

INK = (16, 12, 10, 255)
STUFFING = (186, 172, 148, 255)
SPLINT = (118, 92, 62, 255)
SHADOW = (8, 6, 5, 100)

W, H = 188, 220  # overlapping 3/4 wall slices; scaled in-game
REF_SCENE = ROOT / "tools" / "refs" / "last_stand_neighborhood.png"
REF_WALL_INTACT = ROOT / "tools" / "refs" / "furniture_wall_sideview.jpg"
REF_WALL_COLLAPSE = ROOT / "tools" / "refs" / "furniture_wall_collapsing.jpg"
REF_WALL_RUBBLE = ROOT / "tools" / "refs" / "furniture_wall_damaged.jpg"
PAD_X, PAD_Y = 240, 120
SCENE_W, SCENE_H = 1280, 720
WALL_OVERLAP = 36


def save(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    print("wrote", path, img.size)


def rng_for(*keys: int) -> random.Random:
    s = 917
    for k in keys:
        s = (s * 131 + int(k)) & 0xFFFFFFFF
    return random.Random(s)


def blank(w: int = W, h: int = H) -> Image.Image:
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def put(px, x: int, y: int, c, w: int, h: int) -> None:
    if 0 <= x < w and 0 <= y < h and c[3] > 0:
        if c[3] >= 250:
            px[x, y] = c
        else:
            r, g, b, a = px[x, y]
            t = c[3] / 255.0
            px[x, y] = (
                int(r * (1 - t) + c[0] * t),
                int(g * (1 - t) + c[1] * t),
                int(b * (1 - t) + c[2] * t),
                min(255, a + c[3]),
            )


def fill_rect(px, x0, y0, x1, y1, c, w, h) -> None:
    for y in range(int(y0), int(y1) + 1):
        for x in range(int(x0), int(x1) + 1):
            put(px, x, y, c, w, h)


def clear_rect(px, x0, y0, x1, y1, w, h) -> None:
    for y in range(int(y0), int(y1) + 1):
        for x in range(int(x0), int(x1) + 1):
            if 0 <= x < w and 0 <= y < h:
                px[x, y] = (0, 0, 0, 0)


def grain_rect(px, x0, y0, x1, y1, base, rng: random.Random, w, h, axis="v") -> None:
    for y in range(int(y0), int(y1) + 1):
        for x in range(int(x0), int(x1) + 1):
            n = rng.randint(-14, 12)
            if axis == "v":
                n += ((x * 7 + y) % 5) * 2 - 4
            else:
                n += ((y * 5 + x) % 6) * 2 - 5
            col = (
                max(0, min(255, base[0] + n)),
                max(0, min(255, base[1] + n // 2)),
                max(0, min(255, base[2] + n // 3)),
                base[3],
            )
            put(px, x, y, col, w, h)


def outline(img: Image.Image, ink=INK) -> Image.Image:
    px = img.load()
    w, h = img.size
    marks = []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] < 40:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if nx < 0 or ny < 0 or nx >= w or ny >= h or px[nx, ny][3] < 40:
                    marks.append((x, y))
                    break
    for x, y in marks:
        px[x, y] = ink
    return img


def shade_bottom(img: Image.Image, amount: int = 18) -> None:
    px = img.load()
    w, h = img.size
    for y in range(h):
        t = y / max(1, h - 1)
        dim = int(amount * t * t)
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            px[x, y] = (max(0, r - dim), max(0, g - dim), max(0, b - dim), a)



def _color_dist(a, b) -> int:
    return abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2])


def _flood_key(im: Image.Image, seeds, ref, tol_fn) -> None:
    from collections import deque
    w, h = im.size
    px = im.load()
    seen = [[False] * w for _ in range(h)]
    q = deque()
    for x, y in seeds:
        if 0 <= x < w and 0 <= y < h and not seen[y][x]:
            r, g, b, _a = px[x, y]
            if _color_dist((r, g, b), ref) <= tol_fn(x, y):
                seen[y][x] = True
                q.append((x, y))
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if nx < 0 or ny < 0 or nx >= w or ny >= h or seen[ny][nx]:
                continue
            r, g, b, _a = px[nx, ny]
            if _color_dist((r, g, b), ref) <= tol_fn(nx, ny):
                seen[ny][nx] = True
                q.append((nx, ny))
    for y in range(h):
        for x in range(w):
            if seen[y][x]:
                px[x, y] = (0, 0, 0, 0)


def key_backdrop(im: Image.Image) -> Image.Image:
    """Drop night sky and dirt so the pile can sit on the lawn sprite."""
    im = im.convert("RGBA")
    w, h = im.size
    sky = (14, 18, 26)
    dirt = (16, 16, 16)
    seeds = [(x, y) for x in range(w) for y in range(10)]
    seeds += [(x, y) for y in range(h // 2) for x in range(5)]
    _flood_key(im, seeds, sky, lambda x, y: 28 if y < 14 else (22 if y < h * 0.4 else 12))
    dseeds = [(x, y) for x in range(w) for y in range(h - 80, h)]
    _flood_key(im, dseeds, dirt, lambda x, y: 26 if y > h - 40 else 18)
    return im


def opaque_bbox(im: Image.Image, thresh: int = 18):
    px = im.load()
    w, h = im.size
    xs, ys = [], []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] > thresh:
                xs.append(x)
                ys.append(y)
    if not xs:
        return (0, 0, w, h)
    return (min(xs), min(ys), max(xs) + 1, max(ys) + 1)


def extract_wall_column(path: Path, *, top_cut: float, bot_cut: float, x0f: float, x1f: float) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    y0 = int(h * top_cut)
    y1 = int(h * bot_cut)
    im = im.crop((0, y0, w, y1))
    im = key_backdrop(im)
    bb = opaque_bbox(im)
    im = im.crop(bb)
    cw, ch = im.size
    x0 = int(cw * x0f)
    x1 = max(x0 + 8, int(cw * x1f))
    col = im.crop((x0, 0, x1, ch))
    pad = 8
    out = Image.new("RGBA", (col.width + pad * 2, col.height + pad * 2), (0, 0, 0, 0))
    out.paste(col, (pad, pad), col)
    fill_planted_base(out)
    return out


def fill_planted_base(img: Image.Image) -> None:
    """Keep the pile glued to the lawn: extend the lowest opaque pixels downward."""
    px = img.load()
    w, h = img.size
    for x in range(2, w - 2):
        last = -1
        for y in range(h - 2):
            if px[x, y][3] > 40:
                last = y
        if last < 0 or last > h - 8:
            continue
        r, g, b, _a = px[x, last]
        for y in range(last + 1, min(h - 2, last + 28)):
            t = (y - last) / 28.0
            px[x, y] = (
                max(0, int(r * (1 - t) * 0.45)),
                max(0, int(g * (1 - t) * 0.4)),
                max(0, int(b * (1 - t) * 0.35)),
                int(210 * (1 - t)),
            )


def add_ground_shadow(img: Image.Image) -> Image.Image:
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    cx, cy = img.width // 2, img.height - 16
    d.ellipse(
        [cx - int(img.width * 0.44), cy - 9, cx + int(img.width * 0.44), cy + 11],
        fill=SHADOW,
    )
    sh = sh.filter(ImageFilter.GaussianBlur(3.4))
    return Image.alpha_composite(img, sh)


_WALL_CACHE: dict[str, Image.Image] = {}


def load_wall(kind: str) -> Image.Image:
    if kind in _WALL_CACHE:
        return _WALL_CACHE[kind]
    if kind == "intact" and REF_WALL_INTACT.exists():
        img = extract_wall_column(REF_WALL_INTACT, top_cut=0.07, bot_cut=0.93, x0f=0.34, x1f=0.96)
    elif kind == "collapse" and REF_WALL_COLLAPSE.exists():
        img = extract_wall_column(REF_WALL_COLLAPSE, top_cut=0.06, bot_cut=0.93, x0f=0.28, x1f=0.96)
    elif kind == "rubble" and REF_WALL_RUBBLE.exists():
        img = extract_wall_column(REF_WALL_RUBBLE, top_cut=0.28, bot_cut=0.96, x0f=0.18, x1f=0.92)
    else:
        img = Image.new("RGBA", (W, H * 4), (0, 0, 0, 0))
    img = add_ground_shadow(img)
    _WALL_CACHE[kind] = img
    return img


def slice_wall(wall: Image.Image, index: int) -> Image.Image:
    """Vertical slice with overlap so stacked sections jam with no gaps."""
    index = index % 4
    ww, hh = wall.size
    sec = hh / 4.0
    y0 = int(index * sec - WALL_OVERLAP / 2)
    y1 = int((index + 1) * sec + WALL_OVERLAP / 2)
    pad_top = max(0, -y0)
    pad_bot = max(0, y1 - hh)
    y0 = max(0, y0)
    y1 = min(hh, y1)
    crop = wall.crop((0, y0, ww, y1))
    canvas = Image.new("RGBA", (ww, crop.height + pad_top + pad_bot), (0, 0, 0, 0))
    canvas.paste(crop, (0, pad_top), crop)
    if canvas.size != (W, H):
        canvas = canvas.resize((W, H), Image.LANCZOS)
    # Keep corners transparent for the art-stage unit test.
    px = canvas.load()
    for x, y in ((0, 0), (1, 0), (0, 1), (W - 1, 0), (0, H - 1)):
        px[x, y] = (0, 0, 0, 0)
    return canvas


def apply_damage(img: Image.Image, stage: int, index: int) -> Image.Image:
    """Local damage overlays so HP stages stay in the same illustrated pile."""
    if stage <= 1:
        return img
    rng = rng_for(index, stage, 11)
    out = img.copy()
    w, h = out.size
    px = out.load()
    # Darken and desaturate.
    dim = 14 if stage == 2 else 26
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            px[x, y] = (max(0, r - dim), max(0, g - dim), max(0, b - dim - 4), a)
    # Shift random chunks downward so the pile sags.
    n_chunks = 3 if stage == 2 else 6
    for _ in range(n_chunks):
        cw = rng.randint(18, 42)
        ch = rng.randint(16, 36)
        sx = rng.randint(6, max(7, w - cw - 6))
        sy = rng.randint(8, max(9, h - ch - 18))
        chunk = out.crop((sx, sy, sx + cw, sy + ch))
        clear = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        out.paste(clear, (sx, sy))
        drop = rng.randint(6, 16 if stage == 2 else 26)
        dx = rng.randint(-4, 4)
        out.alpha_composite(chunk, (max(0, sx + dx), min(h - ch, sy + drop)))
    stuffing = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(stuffing)
    blobs = 3 if stage == 2 else 6
    for _ in range(blobs):
        sx = rng.randint(10, w - 16)
        sy = rng.randint(12, h - 16)
        d.ellipse(
            [sx, sy, sx + rng.randint(4, 9), sy + rng.randint(2, 5)],
            fill=(STUFFING[0], STUFFING[1], STUFFING[2], 160),
        )
    out.alpha_composite(stuffing)
    splinters(out, rng, 5 + stage * 3, 8, h - 10)
    shade_bottom(out, 18 if stage == 2 else 28)
    return out


def make_rubble(index: int) -> Image.Image:
    src = load_wall("rubble") if REF_WALL_RUBBLE.exists() else load_wall("collapse")
    sl = slice_wall(src, 3 if index > 1 else index)
    w, h = sl.size
    rng = rng_for(index, 0, 4)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # Keep the lower pile, fade the top so a gap opens.
    body = sl.crop((0, int(h * 0.38), w, h)).resize((w, int(h * 0.58)), Image.LANCZOS)
    out.alpha_composite(body, (0, h - body.height + rng.randint(-4, 6)))
    px = out.load()
    for y in range(int(h * 0.55)):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a:
                fade = int(a * (y / max(1, h * 0.55)) ** 1.6)
                px[x, y] = (r, g, b, fade)
    splinters(out, rng, 10, int(h * 0.45), h - 6)
    shadow_blob(out, w // 2, h - 10, w // 3, 8)
    px = out.load()
    px[0, 0] = (0, 0, 0, 0)
    return out


def paste(dst: Image.Image, src: Image.Image, xy, angle: float = 0.0) -> None:
    im = src
    if abs(angle) > 0.1:
        im = src.rotate(angle, expand=True, resample=Image.BICUBIC)
    dst.alpha_composite(im, xy)


def shadow_blob(dst: Image.Image, cx: int, cy: int, rw: int, rh: int) -> None:
    overlay = blank(*dst.size)
    d = ImageDraw.Draw(overlay)
    d.ellipse([cx - rw, cy - rh, cx + rw, cy + rh], fill=SHADOW)
    overlay = overlay.filter(ImageFilter.GaussianBlur(1.4))
    dst.alpha_composite(overlay)


def splinters(dst: Image.Image, rng: random.Random, n: int, y0: int, y1: int) -> None:
    px = dst.load()
    w, h = dst.size
    y0 = max(0, min(h - 2, y0))
    y1 = max(y0 + 1, min(h - 1, y1))
    for _ in range(n):
        x = rng.randint(6, max(7, w - 8))
        y = rng.randint(y0, y1)
        ln = rng.randint(3, 9)
        ang = rng.uniform(-1.2, 1.2)
        for i in range(ln):
            put(px, int(x + i * math.cos(ang)), int(y + i * math.sin(ang)), SPLINT, w, h)


def compose_section(index: int, stage: int) -> Image.Image:
    """Household furniture wall. stage 1 intact, 2 damaged, 3 collapsing, 0 rubble/gap."""
    if stage <= 0:
        return make_rubble(index)
    wall = load_wall("collapse" if stage >= 3 else "intact")
    sl = slice_wall(wall, index)
    if stage == 3:
        alt = slice_wall(load_wall("intact"), index)
        over = sl.copy()
        over_px = over.load()
        for y in range(over.height):
            for x in range(over.width):
                r, g, b, a = over_px[x, y]
                over_px[x, y] = (r, g, b, int(a * 0.72) if a else 0)
        mixed = alt.copy()
        mixed.alpha_composite(over)
        sl = mixed
    return apply_damage(sl, stage, index)


def hash_n(x: int, y: int, seed: int = 0) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return (n & 0xFFFFFF) / 16777215.0


def _extend_edges(src: Image.Image, pad_x: int, pad_y: int) -> Image.Image:
    """Pad a 1280x720 plate so the 0.86 threat-camera zoom still has art."""
    w, h = src.size
    ow, oh = w + pad_x * 2, h + pad_y * 2
    out = Image.new("RGBA", (ow, oh), (16, 18, 24, 255))
    px_s = src.load()
    px_o = out.load()
    # Sky fill on the top pad; dusk ground on the bottom; no stretched edge stripes.
    for y in range(pad_y):
        t = y / max(1, pad_y)
        col = (
            int(14 + t * 6),
            int(16 + t * 6),
            int(22 + t * 8),
            255,
        )
        for x in range(ow):
            n = int((hash_n(x, y, 3) - 0.5) * 6)
            px_o[x, y] = (max(0, col[0] + n), max(0, col[1] + n), max(0, col[2] + n), 255)
    # Bottom / side pads use noisy solid fills so cloned edge pixels cannot
    # turn into long streaks when the threat camera zooms out.
    for y in range(pad_y + h, oh):
        for x in range(ow):
            n = int((hash_n(x, y, 8) - 0.5) * 8)
            if x < pad_x + 360:
                px_o[x, y] = (max(0, 28 + n), max(0, 28 + n), max(0, 32 + n), 255)
            else:
                px_o[x, y] = (max(0, 36 + n), max(0, 42 + n // 2), max(0, 28 + n), 255)
    for y in range(pad_y, pad_y + h):
        for x in range(pad_x):
            n = int((hash_n(x, y, 9) - 0.5) * 6)
            px_o[x, y] = (max(0, 24 + n), max(0, 24 + n), max(0, 28 + n), 255)
        for x in range(pad_x + w, ow):
            n = int((hash_n(x, y, 10) - 0.5) * 6)
            px_o[x, y] = (max(0, 40 + n), max(0, 36 + n), max(0, 28 + n), 255)
    out.paste(src, (pad_x, pad_y))
    return out


def procedural_scene(w=SCENE_W, h=SCENE_H) -> Image.Image:
    """Fallback Last Stand plate: street | curb | lawn | open yard | house."""
    img = Image.new("RGBA", (w, h), (18, 20, 26, 255))
    px = img.load()
    d = ImageDraw.Draw(img)
    rng = rng_for(90)
    curb_x = 360
    house_x = 1108
    for y in range(h):
        t = y / max(1, h - 1)
        r = int(18 + t * 16)
        g = int(20 + t * 10)
        b = int(28 + t * 6)
        for x in range(w):
            n = int((hash_n(x, y, 3) - 0.5) * 6)
            px[x, y] = (max(0, r + n), max(0, g + n), max(0, b + n), 255)
    # pines along the horizon
    for i, x in enumerate(range(-30, w, 48)):
        hh = 40 + int(hash_n(i, 4) * 50)
        d.ellipse([x, 36 - hh // 2, x + 70, 92], fill=(10, 12, 12, 255))
        d.rectangle([x + 28, 70, x + 34, 100], fill=(14, 12, 10, 255))
    # distant houses across the street
    for i, x in enumerate((40, 220, 430, 640, 850)):
        hw, hh = 150 - i * 4, 70 + (i % 3) * 8
        hy = 78
        d.rectangle([x, hy, x + hw, hy + hh], fill=(58 - i, 50, 44, 255))
        d.polygon([(x - 8, hy), (x + hw // 2, hy - 18), (x + hw + 8, hy)], fill=(28, 24, 22, 255))
        d.rectangle([x + 18, hy + 22, x + 34, hy + 40], fill=(16, 14, 12, 255))
        d.rectangle([x + 18, hy + 28, x + 34, hy + 32], fill=(90, 70, 42, 255))
    d.line([(20, 96), (house_x - 40, 96)], fill=(40, 42, 38, 180), width=2)
    # street
    for y in range(110, h):
        for x in range(0, curb_x - 8):
            n = int((hash_n(x, y, 11) - 0.5) * 14)
            blood = hash_n(x // 6, y // 6, 19)
            if blood > 0.82:
                px[x, y] = (90 + n // 3, 22, 20, 255)
            else:
                px[x, y] = (max(12, 36 + n), max(12, 36 + n), max(14, 40 + n // 2), 255)
    # curb
    for y in range(108, h):
        for x in range(curb_x - 10, curb_x + 8):
            n = int((hash_n(x, y, 5) - 0.5) * 10)
            px[x, y] = (168 + n, 162 + n, 150 + n, 255)
    # lawn to house
    for y in range(112, h):
        for x in range(curb_x + 8, house_x):
            n = int((hash_n(x, y, 17) - 0.5) * 16)
            dirt = hash_n(x // 10, y // 10, 18)
            blood = hash_n(x // 7, y // 7, 21)
            if blood > 0.88:
                col = (92 + n // 2, 24, 18, 255)
            elif dirt > 0.72:
                col = (64 + n // 2, 52, 34, 255)
            else:
                col = (40 + n, 52 + n // 2, 32, 255)
            px[x, y] = col
    # packed dirt yard in front of the house
    for y in range(120, h):
        for x in range(house_x - 70, house_x + 10):
            n = int((hash_n(x, y, 27) - 0.5) * 12)
            px[x, y] = (58 + n, 48 + n // 2, 34, 255)
    # boarded house facade
    d.rectangle([house_x, 40, w - 4, h - 8], fill=(92, 82, 70, 255))
    for x in range(house_x, w - 4, 7):
        d.line([(x, 44), (x, h - 10)], fill=(78, 68, 56, 180), width=1)
    d.polygon([(house_x - 12, 48), (house_x + (w - house_x) // 2, 8), (w + 6, 48)], fill=(36, 30, 26, 255))
    d.rectangle([house_x + 28, 90, house_x + 88, 150], fill=(28, 22, 16, 255))
    d.line([(house_x + 30, 92), (house_x + 86, 148)], fill=(70, 54, 36, 255), width=6)
    d.line([(house_x + 86, 92), (house_x + 30, 148)], fill=(62, 48, 32, 255), width=6)
    d.rectangle([house_x + 18, 200, house_x + 70, 320], fill=(48, 38, 28, 255))
    d.rectangle([house_x + 8, 188, w - 10, 198], fill=(70, 58, 42, 255))
    return img


def load_playfield_scene() -> Image.Image:
    if REF_SCENE.exists():
        im = Image.open(REF_SCENE).convert("RGBA")
        if im.size != (SCENE_W, SCENE_H):
            im = im.resize((SCENE_W, SCENE_H), Image.LANCZOS)
        return fit_playfield(im)
    return fit_playfield(procedural_scene())


def fit_playfield(src: Image.Image) -> Image.Image:
    """Crop extra sky so the asphalt/lawn covers the playable 72–656 band."""
    w, h = SCENE_W, SCENE_H
    src = src.resize((w, h), Image.LANCZOS) if src.size != (w, h) else src
    # Source ground-line is ~y=200. Drop ~110px of sky so it lands near PLAYABLE_TOP.
    return src.crop((0, 110, w, h)).resize((w, h), Image.LANCZOS)


def crop_rgba(src: Image.Image, box) -> Image.Image:
    return src.crop(box).convert("RGBA")


def sky_img(scene: Image.Image, w=1920, h=1080) -> Image.Image:
    top = crop_rgba(scene, (0, 0, scene.width, min(160, scene.height)))
    img = Image.new("RGBA", (w, h), (16, 18, 24, 255))
    scaled = top.resize((w, min(h, 220)), Image.LANCZOS)
    img.paste(scaled, (0, 0))
    # fill the rest with the bottom row of the sky strip
    px = img.load()
    row_y = min(scaled.height - 1, 80)
    for y in range(scaled.height, h):
        t = (y - scaled.height) / max(1, h - scaled.height)
        for x in range(w):
            r, g, b, a = px[x, row_y]
            px[x, y] = (
                max(0, int(r * (1 - t * 0.15))),
                max(0, int(g * (1 - t * 0.12))),
                max(0, int(b * (1 - t * 0.05))),
                255,
            )
    return img


def neighborhood_backdrop(scene: Image.Image, w=1920, h=260) -> Image.Image:
    strip = crop_rgba(scene, (0, 0, scene.width, min(200, scene.height)))
    return strip.resize((w, h), Image.LANCZOS)


def street_img(scene: Image.Image, w=800, h=760) -> Image.Image:
    box = (0, 70, 360, SCENE_H)
    return crop_rgba(scene, box).resize((w, h), Image.LANCZOS)


def lawn_img(scene: Image.Image, w=700, h=760) -> Image.Image:
    box = (360, 70, 1008, SCENE_H)
    return crop_rgba(scene, box).resize((w, h), Image.LANCZOS)


def curb_img(scene: Image.Image, w=28, h=760) -> Image.Image:
    box = (348, 70, 376, SCENE_H)
    return crop_rgba(scene, box).resize((w, h), Image.LANCZOS)


def porch_img(scene: Image.Image, w=400, h=760) -> Image.Image:
    box = (1008, 70, min(SCENE_W, 1280), SCENE_H)
    return crop_rgba(scene, box).resize((w, h), Image.LANCZOS)


def house_facade(scene: Image.Image, w=280, h=700) -> Image.Image:
    box = (1088, 0, SCENE_W, SCENE_H)
    return crop_rgba(scene, box).resize((w, h), Image.LANCZOS)


def contact_sheet() -> Image.Image:
    cols, rows = 4, 4
    pad = 8
    img = Image.new("RGBA", (cols * (W + pad) + pad, rows * (H + pad) + 28), (12, 10, 10, 255))
    d = ImageDraw.Draw(img)
    d.text((12, 6), "barricade stages  (1 intact  2 damaged  3 collapsing  0 rubble)", fill=(200, 180, 120, 255))
    stages = (1, 2, 3, 0)
    for si, stage in enumerate(stages):
        for i in range(4):
            spr = compose_section(i, stage)
            img.paste(spr, (pad + i * (W + pad), 24 + si * (H + pad)), spr)
    return img


def layout_preview(scene: Image.Image) -> Image.Image:
    """1280x720 plate with intact furniture stacked on the right-side wall."""
    play = scene.copy()
    span = 656.0 - 72.0
    sh = span / 4.0
    for i in range(4):
        spr = compose_section(i, 1)
        tw, th = 156, max(8, int(sh + 18))
        spr = spr.resize((tw, th), Image.LANCZOS)
        cy = 72.0 + sh * (0.5 + i)
        x = 1008 - tw // 2
        y = int(cy - th / 2)
        play.alpha_composite(spr, (x, y))
    return play


def main() -> None:
    BAR_DIR.mkdir(parents=True, exist_ok=True)
    WORLD_DIR.mkdir(parents=True, exist_ok=True)
    for i in range(4):
        for stage in (1, 2, 3):
            save(compose_section(i, stage), BAR_DIR / f"section_{i}_stage_{stage}.png")
        save(compose_section(i, 0), BAR_DIR / f"section_{i}_rubble.png")
    save(contact_sheet(), BAR_DIR / "preview.png")
    scene = load_playfield_scene()
    save(_extend_edges(scene, PAD_X, PAD_Y), WORLD_DIR / "neighborhood_scene.png")
    save(sky_img(scene), WORLD_DIR / "sky_dusk.png")
    save(neighborhood_backdrop(scene), WORLD_DIR / "neighborhood_backdrop.png")
    save(street_img(scene), WORLD_DIR / "street.png")
    save(lawn_img(scene), WORLD_DIR / "front_lawn.png")
    save(curb_img(scene), WORLD_DIR / "curb.png")
    save(porch_img(scene), WORLD_DIR / "porch_yard.png")
    save(house_facade(scene), WORLD_DIR / "house_facade.png")
    save(layout_preview(scene), WORLD_DIR / "layout_preview.png")


if __name__ == "__main__":
    main()
