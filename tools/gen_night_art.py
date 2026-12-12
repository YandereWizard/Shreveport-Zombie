#!/usr/bin/env python3
"""Last Stand–style night-defense art: illustrated barricade kits + Shreveport street/lawn/house plate."""
from __future__ import annotations

import json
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

W, H = 176, 190  # one section: interlocking props fill lane + overlap
REF_SCENE = ROOT / "tools" / "refs" / "last_stand_neighborhood.png"
REF_FARM = ROOT / "tools" / "refs" / "rural_louisiana_farm.png"
KIT_DIR = ROOT / "data" / "barricade_kits"
PROP_DIR = ROOT / "tools" / "refs" / "props"
PAD_X, PAD_Y = 240, 120
SCENE_W, SCENE_H = 1280, 720
CURRENT_KIT: dict | None = None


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



def _is_key_bg(r: int, g: int, b: int) -> bool:
    """White studio, pale gray, or checkerboard key — never furniture paint."""
    mx, mn = max(r, g, b), min(r, g, b)
    luma = 0.299 * r + 0.587 * g + 0.114 * b
    chroma = mx - mn
    if luma >= 210 and chroma < 28:
        return True
    if luma >= 188 and chroma < 14:
        return True
    return False


def key_white_studio(im: Image.Image) -> Image.Image:
    """Flood-key studio white from every edge so the silhouette stays irregular."""
    from collections import deque

    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    seen = [[False] * w for _ in range(h)]
    q: deque = deque()
    for x in range(w):
        for y in (0, 1, h - 2, h - 1):
            q.append((x, y))
    for y in range(h):
        for x in (0, 1, w - 2, w - 1):
            q.append((x, y))
    while q:
        x, y = q.popleft()
        if x < 0 or y < 0 or x >= w or y >= h or seen[y][x]:
            continue
        seen[y][x] = True
        r, g, b, _a = px[x, y]
        if not _is_key_bg(r, g, b):
            continue
        px[x, y] = (0, 0, 0, 0)
        q.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    return im


def defringe(im: Image.Image) -> Image.Image:
    """Kill pale floor ovals and 1px light halos around the cutout."""
    w, h = im.size
    px = im.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            luma = 0.299 * r + 0.587 * g + 0.114 * b
            chroma = max(r, g, b) - min(r, g, b)
            if luma >= 165 and chroma < 38:
                px[x, y] = (0, 0, 0, 0)
    kill = []
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            luma = 0.299 * r + 0.587 * g + 0.114 * b
            if luma < 125:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if nx < 0 or ny < 0 or nx >= w or ny >= h or px[nx, ny][3] < 8:
                    kill.append((x, y))
                    break
    for x, y in kill:
        px[x, y] = (0, 0, 0, 0)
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


def dusk_modulate(img: Image.Image) -> None:
    """Pull the cluster into the dusky neighborhood palette without flattening it."""
    px = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            px[x, y] = (
                max(0, min(255, int(r * 0.80))),
                max(0, min(255, int(g * 0.74))),
                max(0, min(255, int(b * 0.62))),
                a,
            )


def add_ground_shadow(img: Image.Image) -> Image.Image:
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    cx, cy = img.width // 2, img.height - 8
    d.ellipse(
        [cx - int(img.width * 0.42), cy - 6, cx + int(img.width * 0.42), cy + 8],
        fill=SHADOW,
    )
    sh = sh.filter(ImageFilter.GaussianBlur(2.4))
    return Image.alpha_composite(sh, img)


_PROP_CACHE: dict[str, Image.Image] = {}


def load_kit_files() -> list[dict]:
    kits: list[dict] = []
    if KIT_DIR.exists():
        for p in sorted(KIT_DIR.glob("*.json")):
            kits.append(json.loads(p.read_text()))
    return kits


def set_kit(kit: dict) -> None:
    global CURRENT_KIT, W, H, PROP_DIR, _PROP_CACHE
    CURRENT_KIT = kit
    W = int(kit.get("canvas_w", 176))
    H = int(kit.get("canvas_h", 190))
    PROP_DIR = ROOT / str(kit.get("prop_dir", "tools/refs/props"))
    _PROP_CACHE = {}


def kit_prop_files() -> dict:
    return dict(CURRENT_KIT.get("props", {})) if CURRENT_KIT else {}


def kit_layouts() -> list:
    return list(CURRENT_KIT.get("sections", [])) if CURRENT_KIT else []


def load_prop(name: str) -> Image.Image:
    if name in _PROP_CACHE:
        return _PROP_CACHE[name]
    path = PROP_DIR / kit_prop_files()[name]
    im = Image.open(path)
    im = key_white_studio(im)
    im = defringe(im)
    bb = opaque_bbox(im)
    im = im.crop(bb)
    dusk_modulate(im)
    _PROP_CACHE[name] = im
    return im


def sized_prop(name: str, target_h: int, angle: float = 0.0, flip: bool = False) -> Image.Image:
    im = load_prop(name)
    s = target_h / max(1, im.height)
    nw = max(8, int(im.width * s))
    nh = max(8, int(im.height * s))
    im = im.resize((nw, nh), Image.LANCZOS)
    if flip:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    if abs(angle) > 0.2:
        im = im.rotate(angle, expand=True, resample=Image.BICUBIC)
    return im


def paste_prop(dst: Image.Image, src: Image.Image, x: int, y: int) -> None:
    # Clip to canvas; allow partial overflow so silhouettes stay jagged.
    dx, dy = x, y
    sx0 = sy0 = 0
    sw, sh = src.size
    if dx < 0:
        sx0 = -dx
        sw -= sx0
        dx = 0
    if dy < 0:
        sy0 = -dy
        sh -= sy0
        dy = 0
    if dx + sw > dst.width:
        sw = dst.width - dx
    if dy + sh > dst.height:
        sh = dst.height - dy
    if sw <= 0 or sh <= 0:
        return
    crop = src.crop((sx0, sy0, sx0 + sw, sy0 + sh))
    dst.alpha_composite(crop, (dx, dy))


def _prop_shadow(src: Image.Image) -> Image.Image:
    sh = Image.new("RGBA", src.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.ellipse(
        [6, src.height - 12, src.width - 6, src.height - 1],
        fill=(8, 6, 5, 90),
    )
    return sh.filter(ImageFilter.GaussianBlur(1.8))


def compose_stack(index: int) -> Image.Image:
    """Many overlapping transparent props filling one section with no Y-gap."""
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layouts = kit_layouts()
    layout = layouts[index % max(1, len(layouts))] if layouts else []
    for p in layout:
        name = str(p["prop"])
        th = int(p.get("h", 54))
        x = int(p.get("x", 0))
        y = int(p.get("y", 0))
        ang = float(p.get("angle", 0))
        flip = bool(p.get("flip", False))
        prop = sized_prop(name, th, ang, flip)
        px = (W - prop.width) // 2 + x
        paste_prop(canvas, _prop_shadow(prop), px, y + 2)
        paste_prop(canvas, prop, px, y)
    canvas = add_ground_shadow(canvas)
    px = canvas.load()
    for x, y in ((0, 0), (1, 0), (0, 1), (W - 1, 0), (0, H - 1)):
        px[x, y] = (0, 0, 0, 0)
    return canvas


def apply_damage(img: Image.Image, stage: int, index: int) -> Image.Image:
    """Local damage overlays so HP stages stay in the same pile."""
    if stage <= 1:
        return img
    rng = rng_for(index, stage, 11)
    out = img.copy()
    w, h = out.size
    px = out.load()
    dim = 14 if stage == 2 else 26
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 8:
                continue
            px[x, y] = (max(0, r - dim), max(0, g - dim), max(0, b - dim - 4), a)
    n_chunks = 3 if stage == 2 else 6
    for _ in range(n_chunks):
        cw = rng.randint(14, 32)
        ch = rng.randint(12, 26)
        sx = rng.randint(8, max(9, w - cw - 8))
        sy = rng.randint(12, max(13, h - ch - 16))
        chunk = out.crop((sx, sy, sx + cw, sy + ch))
        clear = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        out.paste(clear, (sx, sy))
        drop = rng.randint(6, 14 if stage == 2 else 22)
        dx = rng.randint(-4, 4)
        out.alpha_composite(chunk, (max(0, sx + dx), min(h - ch, sy + drop)))
    stuffing = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(stuffing)
    blobs = 3 if stage == 2 else 5
    for _ in range(blobs):
        sx = rng.randint(12, max(13, w - 16))
        sy = rng.randint(16, max(17, h - 16))
        d.ellipse(
            [sx, sy, sx + rng.randint(3, 7), sy + rng.randint(2, 4)],
            fill=(STUFFING[0], STUFFING[1], STUFFING[2], 150),
        )
    out.alpha_composite(stuffing)
    splinters(out, rng, 5 + stage * 2, 10, h - 10)
    shade_bottom(out, 14 if stage == 2 else 22)
    return out


def make_rubble(index: int) -> Image.Image:
    """Collapsed section: lower debris only, so a gap can open in the line."""
    src = compose_stack(index)
    w, h = src.size
    rng = rng_for(index, 0, 4)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    body = src.crop((0, int(h * 0.48), w, h)).resize((w, int(h * 0.40)), Image.LANCZOS)
    out.alpha_composite(body, (0, h - body.height + rng.randint(-2, 4)))
    px = out.load()
    for y in range(int(h * 0.58)):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a:
                fade = int(a * (y / max(1, h * 0.58)) ** 1.6)
                px[x, y] = (r, g, b, fade)
    splinters(out, rng, 10, int(h * 0.5), h - 6)
    shadow_blob(out, w // 2, h - 10, w // 3, 7)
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
    """Interlocking furniture stack for one HP section. 1 intact .. 0 rubble."""
    if stage <= 0:
        return make_rubble(index)
    return apply_damage(compose_stack(index), stage, index)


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


def load_farm_scene() -> Image.Image:
    """Rural Louisiana dusk plate — already framed for the 1280x720 playfield."""
    if REF_FARM.exists():
        im = Image.open(REF_FARM).convert("RGBA")
        if im.size != (SCENE_W, SCENE_H):
            im = im.resize((SCENE_W, SCENE_H), Image.LANCZOS)
        return im
    return load_playfield_scene()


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
        n_seg = 4
        for i in range(n_seg):
            spr = compose_section(i, stage)
            img.paste(spr, (pad + i * (W + pad), 24 + si * (H + pad)), spr)
    return img


def layout_preview(scene: Image.Image, kit: dict | None = None) -> Image.Image:
    """1280x720 plate with the illustrated Last Stand wall."""
    play = scene.copy()
    kit = kit if kit is not None else (CURRENT_KIT or {})
    intact_rel = str(kit.get("intact", "assets/barricades/default_barricade_intact.png"))
    intact_path = ROOT / intact_rel
    if intact_path.exists():
        spr = Image.open(intact_path).convert("RGBA")
        span = 656.0 - 72.0
        s = span / max(1, spr.height)
        tw, th = max(8, int(spr.width * s)), max(8, int(spr.height * s))
        spr = spr.resize((tw, th), Image.LANCZOS)
        fu = float(kit.get("front_u", 0.247))
        front_x = 1008.0 - 52.0 * 0.5
        x = int(front_x - fu * tw)
        y = 72
        play.alpha_composite(spr, (x, y))
        return play
    span = 656.0 - 72.0
    n_seg = max(1, int(kit.get("segment_count", len(kit.get("segments", [])) or 6)))
    sh = span / float(n_seg)
    stagger = tuple(kit.get("stagger_x", (0,) * n_seg))
    overlap = int(kit.get("visual_overlap", 18))
    target_h = int(sh + overlap)
    for i in range(n_seg):
        spr = compose_section(i, 1)
        tw0, th0 = spr.size
        s = target_h / max(1, th0)
        tw, th = max(8, int(tw0 * s)), max(8, int(th0 * s))
        spr = spr.resize((tw, th), Image.LANCZOS)
        cy = 72.0 + sh * (0.5 + i)
        x = 1008 - tw // 2 + int(stagger[i] if i < len(stagger) else 0)
        y = int(cy - th / 2)
        play.alpha_composite(spr, (x, y))
    return play


def emit_kit_sprites(kit: dict) -> Path:
    set_kit(kit)
    out = ROOT / str(kit.get("sprite_dir", "assets/sprites/barricade"))
    out.mkdir(parents=True, exist_ok=True)
    if str(kit.get("visual_mode", "")) == "illustrated":
        from extract_illustrated_barricade import bake_kit

        bake_kit(kit)
        return out
    n_seg = max(1, int(kit.get("segment_count", len(kit.get("segments", [])) or 6)))
    for i in range(n_seg):
        for stage in (1, 2, 3):
            save(compose_section(i, stage), out / f"section_{i}_stage_{stage}.png")
        save(compose_section(i, 0), out / f"section_{i}_rubble.png")
    save(contact_sheet(), out / "preview.png")
    return out


def _paste_wall_slices(play: Image.Image, kit: dict, stages: list[int]) -> Image.Image:
    """Composite six full-canvas bay slices at BARRICADE_X using per-bay stages."""
    sprite_dir = ROOT / str(kit.get("sprite_dir", "assets/sprites/barricade"))
    segs = kit.get("segments") or [{}] * 6
    n = max(1, int(kit.get("segment_count", len(segs) or 6)))
    sample = sprite_dir / "section_0_stage_1.png"
    if not sample.exists():
        return layout_preview(play, kit)
    spr0 = Image.open(sample).convert("RGBA")
    span = 656.0 - 72.0
    s = span / max(1, spr0.height)
    tw, th = max(8, int(spr0.width * s)), max(8, int(spr0.height * s))
    fu = float(kit.get("front_u", 0.20))
    front_x = 1008.0 - 52.0 * 0.5
    x = int(front_x - fu * tw)
    y = 72
    for i in range(n):
        stage = stages[i] if i < len(stages) else 1
        name = f"section_{i}_rubble.png" if stage <= 0 else f"section_{i}_stage_{stage}.png"
        path = sprite_dir / name
        if not path.exists():
            continue
        sl = Image.open(path).convert("RGBA").resize((tw, th), Image.LANCZOS)
        play.alpha_composite(sl, (x, y))
    return play


def _stamp_actor(play: Image.Image, sheet_path: Path, cell: tuple[int, int], col: int, row: int, dest: tuple[int, int], scale: float) -> None:
    if not sheet_path.exists():
        return
    sheet = Image.open(sheet_path).convert("RGBA")
    cw, ch = cell
    box = (col * cw, row * ch, col * cw + cw, row * ch + ch)
    if box[2] > sheet.width or box[3] > sheet.height:
        return
    fr = sheet.crop(box)
    # trim mostly-empty padding so the figure sits on dest as a foot point
    tw = max(8, int(cw * scale))
    th = max(8, int(ch * scale))
    fr = fr.resize((tw, th), Image.LANCZOS)
    x, y = dest
    play.alpha_composite(fr, (int(x - tw * 0.5), int(y - th * 0.88)))


def farm_two_panel_preview(kit: dict) -> Image.Image:
    """Left: intact 6-bay wall. Right: mixed 100 / 60 / 30 / 0 rubble stages."""
    scene = load_farm_scene().convert("RGBA")
    left = _paste_wall_slices(scene.copy(), kit, [1, 1, 1, 1, 1, 1])
    right = _paste_wall_slices(scene.copy(), kit, [1, 2, 3, 0, 2, 1])
    zsheet = ROOT / "assets" / "sprites" / "zombies" / "skinny_zombie_sheet.png"
    ssheet = ROOT / "assets" / "sprites" / "survivors" / "survivor_base_sheet.png"
    # Varied Y-depth: smaller north, larger south. Sheet cells ~160.
    spots = [
        (110, 90, 0.42),
        (210, 140, 0.50),
        (340, 210, 0.62),
        (520, 300, 0.78),
        (160, 620, 1.05),
        (300, 600, 1.02),
        (460, 630, 1.08),
    ]
    for panel in (left, right):
        for i, (x, y, sc) in enumerate(spots):
            _stamp_actor(panel, zsheet, (146, 128), i % 6, 0, (x, y), sc)
        _stamp_actor(panel, ssheet, (160, 160), 0, 0, (1108, 220), 0.72)
        _stamp_actor(panel, ssheet, (160, 160), 1, 0, (1124, 520), 1.05)
    d = ImageDraw.Draw(left)
    d.text((24, 16), "INTACT  —  100% drawn wall, six organic bays", fill=(242, 220, 140, 255))
    d = ImageDraw.Draw(right)
    d.text((24, 16), "DRAWN STAGES  —  100% / 60% / 30% / 0% rubble", fill=(242, 220, 140, 255))
    combo = Image.new("RGBA", (scene.width * 2, scene.height), (0, 0, 0, 255))
    combo.paste(left, (0, 0))
    combo.paste(right, (scene.width, 0))
    bar = Image.new("RGBA", (2, scene.height), (235, 209, 140, 255))
    combo.paste(bar, (scene.width - 1, 0))
    return combo


def main() -> None:
    WORLD_DIR.mkdir(parents=True, exist_ok=True)
    kits = load_kit_files()
    if not kits:
        raise SystemExit("no barricade kits in data/barricade_kits")
    for kit in kits:
        emit_kit_sprites(kit)
    by_id = {str(k.get("id")): k for k in kits}
    try:
        from gen_casino_art import emit_casino_world

        emit_casino_world()
    except Exception as e:
        print("casino world art skipped:", e)
    set_kit(by_id.get("residential") or kits[0])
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
    if REF_FARM.exists():
        farm_scene = load_farm_scene()
        save(_extend_edges(farm_scene, PAD_X, PAD_Y), WORLD_DIR / "farm_scene.png")
        save(layout_preview(farm_scene, by_id.get("farm")), WORLD_DIR / "farm_layout_preview.png")
        if "farm" in by_id:
            preview = farm_two_panel_preview(by_id["farm"])
            save(preview, WORLD_DIR / "farm_map_preview.png")
            artifacts = Path("/opt/cursor/artifacts")
            try:
                artifacts.mkdir(parents=True, exist_ok=True)
                save(preview, artifacts / "farm_map_preview.png")
            except OSError as e:
                print("farm preview artifact skipped", e)


if __name__ == "__main__":
    main()
