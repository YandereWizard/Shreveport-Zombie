#!/usr/bin/env python3
"""The Last Stand–inspired chunky low-res placeholder art.

Reproducible pixel generator (seeded). Draws at native pixel size, 1px charcoal
outlines, then nearest-neighbor upscale so Godot never needs to filter.

Outputs:
  assets/sprites/     characters, zombies, survivors, weapons, fx, props, ui, world
  assets/tilesets/    16x16 urban tileset
  art/                legacy paths kept in the same style for older references
"""
from __future__ import annotations

import os
import random
from typing import Iterable

from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(__file__), "..")
ASSETS = os.path.join(ROOT, "assets")
ART = os.path.join(ROOT, "art")
rng = random.Random(13)

# --- Last Stand palette: storm sky, concrete, charcoal, blood red ----------
P = {
    "void": (10, 11, 14, 255),
    "sky0": (18, 22, 28, 255),
    "sky1": (28, 34, 42, 255),
    "sky2": (44, 52, 62, 255),
    "sky3": (62, 70, 80, 255),
    "cloud": (78, 86, 96, 255),
    "asphalt": (32, 34, 38, 255),
    "asphalt2": (26, 28, 32, 255),
    "asphalt3": (38, 40, 44, 255),
    "line": (92, 86, 58, 255),
    "curb": (58, 60, 64, 255),
    "curb_sh": (42, 44, 48, 255),
    "sidewalk": (70, 72, 76, 255),
    "concrete": (64, 66, 70, 255),
    "grass": (42, 48, 40, 255),
    "grass2": (34, 40, 34, 255),
    "dirt": (48, 42, 36, 255),
    "wood": (74, 54, 38, 255),
    "wood2": (56, 40, 28, 255),
    "wood3": (92, 68, 46, 255),
    "metal": (48, 50, 54, 255),
    "metal2": (28, 30, 34, 255),
    "brick": (62, 48, 44, 255),
    "brick2": (48, 36, 34, 255),
    "siding": (52, 50, 48, 255),
    "roof": (28, 26, 28, 255),
    "window": (14, 16, 18, 255),
    "outline": (14, 14, 16, 255),
    "blood": (140, 24, 24, 255),
    "blood2": (196, 32, 32, 255),
    "blood3": (92, 16, 16, 255),
    "muzzle": (244, 220, 120, 255),
    "muzzle2": (232, 160, 48, 255),
    "alert": (220, 48, 40, 255),
    "skin_c": (196, 164, 132, 255),
    "skin_c2": (168, 132, 104, 255),
    "skin_m": (132, 96, 72, 255),
    "skin_m2": (104, 74, 54, 255),
    "orange": (168, 88, 44, 255),
    "orange2": (128, 64, 32, 255),
    "pager": (52, 58, 46, 255),
    "mike_jkt": (40, 42, 48, 255),
    "mike_red": (132, 32, 30, 255),
    "cap": (30, 32, 36, 255),
    "hair": (28, 24, 22, 255),
    "z_skin": (108, 116, 96, 255),
    "z_skin2": (86, 94, 78, 255),
    "z_cloth": (50, 52, 48, 255),
    "z_cloth2": (38, 40, 38, 255),
    "z_helm": (32, 34, 38, 255),
    "z_helm2": (20, 22, 24, 255),
    "z_eye": (196, 28, 24, 255),
    "dee": (46, 58, 62, 255),
    "roland": (70, 58, 48, 255),
    "kay": (58, 42, 40, 255),
    "white": (210, 206, 198, 255),
    "dim": (150, 148, 142, 255),
}


def _c(name: str) -> tuple:
    return P[name]


_IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{rel}"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def _write_import(rel_from_root: str) -> None:
    """Pixel-crisp import: uncompressed, no mipmaps, no alpha-border smear."""
    rel = rel_from_root.replace("\\", "/")
    path = os.path.join(ROOT, rel + ".import")
    body = _IMPORT.format(rel=rel)
    if os.path.isfile(path):
        with open(path, encoding="utf-8") as f:
            existing = f.read()
        if "[params]" in existing:
            head = existing.split("[params]")[0]
            params = _IMPORT.split("[params]")[1]
            with open(path, "w", encoding="utf-8") as f:
                f.write(head.rstrip() + "\n\n[params]" + params)
            return
    with open(path, "w", encoding="utf-8") as f:
        f.write(body)


def save(img: Image.Image, rel: str, also_art: str | None = None) -> None:
    path = os.path.join(ASSETS, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print("wrote", path)
    _write_import(os.path.join("assets", rel).replace("\\", "/"))
    if also_art:
        ap = os.path.join(ART, also_art)
        os.makedirs(os.path.dirname(ap), exist_ok=True)
        img.save(ap)
        print("wrote", ap)
        _write_import(os.path.join("art", also_art).replace("\\", "/"))


def new_img(w: int, h: int, fill=(0, 0, 0, 0)) -> Image.Image:
    return Image.new("RGBA", (w, h), fill)


def scale2(img: Image.Image, n: int = 2) -> Image.Image:
    return img.resize((img.size[0] * n, img.size[1] * n), Image.Resampling.NEAREST)


def setp(px, w: int, h: int, x: int, y: int, c: tuple) -> None:
    if 0 <= x < w and 0 <= y < h:
        px[x, y] = c


def rect(px, w: int, h: int, x: int, y: int, rw: int, rh: int, c: tuple) -> None:
    for iy in range(rh):
        for ix in range(rw):
            setp(px, w, h, x + ix, y + iy, c)


def outline(img: Image.Image, color: tuple | None = None) -> Image.Image:
    """1px charcoal silhouette around opaque pixels (4-connected)."""
    color = color or P["outline"]
    src = img.load()
    w, h = img.size
    out = img.copy()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] != 0:
                continue
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] > 0:
                    dst[x, y] = color
                    break
    return out


def dither(img: Image.Image, amount: int = 40) -> None:
    px = img.load()
    w, h = img.size
    for _ in range(amount):
        x, y = rng.randrange(w), rng.randrange(h)
        r, g, b, a = px[x, y]
        if a == 0:
            continue
        d = rng.randint(-10, 8)
        px[x, y] = (max(0, min(255, r + d)), max(0, min(255, g + d)), max(0, min(255, b + d)), a)


# Tiny 5x7 caps for UI titles (chunky, no TTF).
_FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "11110", "10001", "10001", "10001", "11110"],
    "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "11110", "10000", "10000", "10000", "11111"],
    "F": ["11111", "10000", "11110", "10000", "10000", "10000", "10000"],
    "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01110"],
    "H": ["10001", "10001", "11111", "10001", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    "W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
    "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    "/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
    ".": ["00000", "00000", "00000", "00000", "00000", "00100", "00100"],
}


def blit_text(img: Image.Image, text: str, x: int, y: int, color: tuple, scale: int = 1) -> None:
    px = img.load()
    w, h = img.size
    cx = x
    for ch in text.upper():
        glyph = _FONT.get(ch, _FONT[" "])
        for gy, row in enumerate(glyph):
            for gx, bit in enumerate(row):
                if bit != "1":
                    continue
                for sy in range(scale):
                    for sx in range(scale):
                        setp(px, w, h, cx + gx * scale + sx, y + gy * scale + sy, color)
        cx += 6 * scale


# ---------------------------------------------------------------------------
# Tileset 16x16
# ---------------------------------------------------------------------------
TILE = 16
TS_COLS = 16
TS_ROWS = 8


def _noise_tile(base: tuple, variants: Iterable[tuple], seed: int) -> Image.Image:
    im = new_img(TILE, TILE, base)
    px = im.load()
    local = random.Random(seed)
    for y in range(TILE):
        for x in range(TILE):
            n = local.randint(0, 7)
            if n == 0:
                px[x, y] = next(iter(variants)) if n == 0 else base
            elif n == 1:
                alts = list(variants)
                px[x, y] = alts[local.randrange(len(alts))]
            else:
                d = local.randint(-6, 5)
                r, g, b, a = base
                px[x, y] = (max(0, min(255, r + d)), max(0, min(255, g + d)), max(0, min(255, b + d)), a)
    return im


def _asphalt(v: int) -> Image.Image:
    return _noise_tile(P["asphalt"], (P["asphalt2"], P["asphalt3"], P["metal2"]), 100 + v)


def _blood_stain(base: Image.Image, seed: int) -> Image.Image:
    im = base.copy()
    px = im.load()
    local = random.Random(seed)
    cx, cy = local.randint(4, 11), local.randint(4, 11)
    for y in range(TILE):
        for x in range(TILE):
            if (x - cx) ** 2 + (y - cy) ** 2 <= local.randint(4, 10):
                px[x, y] = P["blood3"] if local.random() < 0.5 else P["blood"]
    return im


def urban_tileset() -> Image.Image:
    atlas = new_img(TS_COLS * TILE, TS_ROWS * TILE)

    def put(tx: int, ty: int, tile: Image.Image) -> None:
        atlas.paste(tile, (tx * TILE, ty * TILE))

    for i in range(8):
        put(i, 0, _asphalt(i))
    # dashed center line
    for i, ox in enumerate((0, 4, 8, 12)):
        t = _asphalt(20 + i)
        px = t.load()
        for x in range(3, 13):
            if (x + ox) % 8 < 4:
                px[x, 7] = P["line"]
                px[x, 8] = P["line"]
        put(8 + i, 0, t)
    for i in range(4):
        put(12 + i, 0, _blood_stain(_asphalt(30 + i), 200 + i))

    for i in range(4):
        put(i, 1, _asphalt(40 + i))
        cracked = _asphalt(50 + i)
        px = cracked.load()
        for x in range(2, 14):
            px[x, 3 + (x % 3)] = P["asphalt2"]
        put(4 + i, 1, cracked)
        put(8 + i, 1, _noise_tile(P["dirt"], (P["asphalt2"], P["wood2"]), 60 + i))
        put(12 + i, 1, _blood_stain(_asphalt(70 + i), 80 + i))

    # curb / sidewalk / grass
    curb = new_img(TILE, TILE, P["curb"])
    px = curb.load()
    for x in range(TILE):
        px[x, 0] = P["sidewalk"]
        px[x, 1] = P["white"]
        px[x, 2] = P["curb"]
        for y in range(3, TILE):
            px[x, y] = P["curb_sh"]
    put(0, 2, curb)
    put(1, 2, _noise_tile(P["curb_sh"], (P["curb"], P["asphalt2"]), 1))
    put(2, 2, _noise_tile(P["asphalt2"], (P["metal2"], P["asphalt"]), 2))
    put(3, 2, _noise_tile(P["sidewalk"], (P["concrete"], P["curb"]), 3))
    put(4, 2, _noise_tile(P["sidewalk"], (P["curb_sh"], P["dirt"]), 4))
    manhole = _noise_tile(P["metal"], (P["metal2"], P["curb"]), 5)
    px = manhole.load()
    for i in range(4, 12):
        px[i, 4] = P["outline"]
        px[i, 11] = P["outline"]
        px[4, i] = P["outline"]
        px[11, i] = P["outline"]
    put(5, 2, manhole)
    drain = _noise_tile(P["metal2"], (P["outline"], P["asphalt2"]), 6)
    put(6, 2, drain)
    put(7, 2, _noise_tile(P["concrete"], (P["sidewalk"], P["curb"]), 7))
    for i in range(4):
        put(8 + i, 2, _noise_tile(P["grass"], (P["grass2"], P["dirt"]), 90 + i))
        put(12 + i, 2, _noise_tile(P["dirt"], (P["grass2"], P["wood2"]), 94 + i))

    # walls / wood
    for i in range(4):
        wood = _noise_tile(P["wood"], (P["wood2"], P["wood3"]), 110 + i)
        px = wood.load()
        for x in range(TILE):
            px[x, 4] = P["wood2"]
            px[x, 10] = P["wood2"]
        put(i, 3, wood)
        brick = new_img(TILE, TILE, P["brick"])
        bp = brick.load()
        for y in range(TILE):
            for x in range(TILE):
                if y % 4 == 0:
                    bp[x, y] = P["brick2"]
                elif (x + (4 if (y // 4) % 2 else 0)) % 8 == 0:
                    bp[x, y] = P["brick2"]
                else:
                    d = (x + y + i) % 5 - 2
                    r, g, b, a = P["brick"]
                    bp[x, y] = (r + d, g + d, b + d, a)
        put(4 + i, 3, brick)
        put(8 + i, 3, _noise_tile(P["concrete"], (P["siding"], P["curb"]), 120 + i))
        board = _noise_tile(P["siding"], (P["wood2"], P["wood"]), 130 + i)
        px = board.load()
        for y in range(TILE):
            px[3, y] = P["wood2"]
            px[12, y] = P["wood2"]
        put(12 + i, 3, board)

    # windows / doors / roof / fence
    win = new_img(TILE, TILE, P["siding"])
    px = win.load()
    rect(px, TILE, TILE, 3, 3, 10, 10, P["window"])
    rect(px, TILE, TILE, 7, 3, 1, 10, P["outline"])
    rect(px, TILE, TILE, 3, 7, 10, 1, P["outline"])
    put(0, 4, win)
    boarded = win.copy()
    px = boarded.load()
    rect(px, TILE, TILE, 3, 6, 10, 3, P["wood"])
    put(1, 4, boarded)
    broken = win.copy()
    px = broken.load()
    rect(px, TILE, TILE, 5, 8, 4, 5, P["blood3"])
    put(2, 4, broken)
    door = new_img(TILE, TILE, P["wood2"])
    px = door.load()
    rect(px, TILE, TILE, 4, 2, 8, 14, P["wood"])
    setp(px, TILE, TILE, 10, 10, P["metal"])
    put(3, 4, door)
    door_b = door.copy()
    px = door_b.load()
    rect(px, TILE, TILE, 4, 7, 8, 3, P["wood3"])
    put(4, 4, door_b)
    awning = new_img(TILE, TILE, P["blood"])
    px = awning.load()
    for x in range(TILE):
        px[x, 0] = P["blood3"]
        px[x, 5] = P["outline"]
    put(5, 4, awning)
    for i in range(4):
        roof = _noise_tile(P["roof"], (P["metal2"], P["outline"]), 140 + i)
        put(6 + i, 4, roof)
    chim = new_img(TILE, TILE, P["brick2"])
    put(10, 4, chim)
    put(11, 4, _noise_tile(P["brick"], (P["roof"],), 141))
    fence = new_img(TILE, TILE, (0, 0, 0, 0))
    px = fence.load()
    rect(px, TILE, TILE, 2, 2, 2, 14, P["wood3"])
    rect(px, TILE, TILE, 12, 2, 2, 14, P["wood3"])
    rect(px, TILE, TILE, 0, 6, 16, 2, P["wood"])
    put(12, 4, outline(fence))
    put(13, 4, outline(fence))
    put(14, 4, _noise_tile(P["wood2"], (P["wood"],), 150))
    put(15, 4, _noise_tile(P["metal2"], (P["metal"],), 151))

    # props / blood / warning
    crate = new_img(TILE, TILE, P["wood"])
    px = crate.load()
    rect(px, TILE, TILE, 0, 0, 16, 1, P["outline"])
    rect(px, TILE, TILE, 0, 8, 16, 1, P["wood2"])
    put(0, 5, outline(crate) if False else crate)
    trash = _noise_tile(P["metal2"], (P["siding"], P["blood3"]), 160)
    put(1, 5, trash)
    debris = _noise_tile(P["wood2"], (P["concrete"], P["outline"]), 161)
    put(2, 5, debris)
    cone = new_img(TILE, TILE, (0, 0, 0, 0))
    px = cone.load()
    rect(px, TILE, TILE, 6, 2, 4, 12, P["blood2"])
    rect(px, TILE, TILE, 5, 12, 6, 3, P["white"])
    put(3, 5, outline(cone))
    barrel = new_img(TILE, TILE, P["metal"])
    px = barrel.load()
    rect(px, TILE, TILE, 3, 1, 10, 14, P["metal"])
    rect(px, TILE, TILE, 3, 6, 10, 2, P["metal2"])
    put(4, 5, barrel)
    hydrant = new_img(TILE, TILE, (0, 0, 0, 0))
    px = hydrant.load()
    rect(px, TILE, TILE, 5, 4, 6, 10, P["blood"])
    rect(px, TILE, TILE, 3, 8, 10, 3, P["blood2"])
    put(5, 5, outline(hydrant))
    mailbox = new_img(TILE, TILE, (0, 0, 0, 0))
    px = mailbox.load()
    rect(px, TILE, TILE, 7, 8, 2, 8, P["metal2"])
    rect(px, TILE, TILE, 4, 2, 8, 8, P["metal"])
    put(6, 5, outline(mailbox))
    sand = _noise_tile(P["dirt"], (P["wood"], P["grass2"]), 162)
    put(7, 5, sand)
    pool = new_img(TILE, TILE, (0, 0, 0, 0))
    px = pool.load()
    rect(px, TILE, TILE, 3, 5, 10, 6, P["blood"])
    rect(px, TILE, TILE, 5, 4, 6, 8, P["blood3"])
    put(8, 5, pool)
    drip = new_img(TILE, TILE, (0, 0, 0, 0))
    px = drip.load()
    rect(px, TILE, TILE, 7, 0, 2, 10, P["blood2"])
    setp(px, TILE, TILE, 7, 11, P["blood"])
    put(9, 5, drip)
    casings = new_img(TILE, TILE, (0, 0, 0, 0))
    px = casings.load()
    for x, y in ((3, 10), (8, 12), (12, 9), (6, 13)):
        setp(px, TILE, TILE, x, y, P["line"])
        setp(px, TILE, TILE, x + 1, y, P["muzzle2"])
    put(10, 5, casings)
    glass = _noise_tile(P["sky1"], (P["white"], P["window"]), 163)
    put(11, 5, glass)
    put(12, 5, _noise_tile(P["wood3"], (P["dirt"],), 164))
    tire = new_img(TILE, TILE, (0, 0, 0, 0))
    px = tire.load()
    rect(px, TILE, TILE, 3, 3, 10, 10, P["outline"])
    rect(px, TILE, TILE, 5, 5, 6, 6, P["metal2"])
    put(13, 5, tire)
    stripe = new_img(TILE, TILE, P["line"])
    px = stripe.load()
    for y in range(TILE):
        for x in range(TILE):
            px[x, y] = P["blood2"] if (x + y) % 8 < 4 else P["outline"]
    put(14, 5, stripe)
    put(15, 5, _noise_tile(P["metal"], (P["metal2"], P["curb"]), 165))

    # extra asphalt / porch row
    for i in range(8):
        put(i, 6, _asphalt(200 + i))
        put(8 + i, 6, _noise_tile(P["wood"], (P["wood2"], P["wood3"]), 210 + i))
    for i in range(8):
        put(i, 7, _blood_stain(_asphalt(220 + i), 300 + i))
        put(8 + i, 7, _noise_tile(P["grass2"], (P["dirt"], P["blood3"]), 230 + i))
    return atlas


# ---------------------------------------------------------------------------
# Characters (24x40 native -> 48x80)
# ---------------------------------------------------------------------------
CW, CH = 24, 40


def _legs(px, cx: int, frame: int, pant: tuple, shoe: tuple, wide: int = 3) -> None:
    a = [0, 1, 0, -1][frame % 4]
    b = -a
    rect(px, CW, CH, cx - wide, 26, wide, 10 + a, pant)
    rect(px, CW, CH, cx + 1, 26, wide, 10 + b, pant)
    rect(px, CW, CH, cx - wide, 35 + a, wide, 3, shoe)
    rect(px, CW, CH, cx + 1, 35 + b, wide, 3, shoe)


def _draw_convict(frame: int, state: str) -> Image.Image:
    im = new_img(CW, CH)
    px = im.load()
    if state == "downed":
        rect(px, CW, CH, 4, 22, 16, 6, P["orange"])
        rect(px, CW, CH, 2, 21, 6, 7, P["skin_c"])
        rect(px, CW, CH, 3, 23, 2, 2, P["outline"])
        rect(px, CW, CH, 18, 22, 4, 6, P["orange2"])
        rect(px, CW, CH, 8, 26, 6, 3, P["blood"])
        return outline(im)
    lean = [0, 1, 0, -1][frame % 4]
    if state == "hit":
        lean -= 1
    cx = 12 + lean
    # head
    rect(px, CW, CH, cx - 3, 4, 7, 8, P["skin_c"])
    rect(px, CW, CH, cx - 3, 3, 7, 3, P["hair"])
    setp(px, CW, CH, cx - 1, 7, P["outline"])
    setp(px, CW, CH, cx + 2, 7, P["outline"])
    if state == "hit":
        rect(px, CW, CH, cx + 3, 8, 3, 2, P["blood2"])
    # torso jumpsuit
    rect(px, CW, CH, cx - 4, 12, 9, 14, P["orange"])
    rect(px, CW, CH, cx - 4, 12, 9, 2, P["orange2"])
    # arms
    swing = [0, 1, 0, -1][frame % 4]
    rect(px, CW, CH, cx - 6, 13, 3, 9 + swing, P["orange2"])
    rect(px, CW, CH, cx + 4, 13, 3, 9 - swing, P["orange"])
    rect(px, CW, CH, cx - 6, 21 + swing, 3, 2, P["skin_c2"])
    rect(px, CW, CH, cx + 4, 21 - swing, 3, 2, P["skin_c2"])
    # pager
    rect(px, CW, CH, cx + 3, 20, 3, 3, P["pager"])
    setp(px, CW, CH, cx + 4, 21, P["alert"])
    _legs(px, cx, frame if state == "walk" else 0, P["orange2"], P["outline"])
    if state == "idle":
        rect(px, CW, CH, cx + 5, 18, 5, 2, P["metal2"])  # held gun silhouette
    return outline(im)


def _draw_mike(frame: int, state: str) -> Image.Image:
    im = new_img(CW, CH)
    px = im.load()
    if state == "downed":
        rect(px, CW, CH, 3, 20, 18, 8, P["mike_jkt"])
        rect(px, CW, CH, 1, 20, 6, 8, P["skin_m"])
        rect(px, CW, CH, 2, 18, 7, 3, P["cap"])
        rect(px, CW, CH, 8, 24, 8, 3, P["mike_red"])
        rect(px, CW, CH, 10, 27, 5, 3, P["blood"])
        return outline(im)
    lean = [0, 1, 0, -1][frame % 4]
    if state == "hit":
        lean -= 1
    cx = 12 + lean
    # bigger head + cap
    rect(px, CW, CH, cx - 4, 4, 9, 8, P["skin_m"])
    rect(px, CW, CH, cx - 5, 2, 11, 4, P["cap"])
    rect(px, CW, CH, cx - 5, 4, 3, 2, P["cap"])  # brim
    setp(px, CW, CH, cx - 1, 7, P["outline"])
    setp(px, CW, CH, cx + 2, 7, P["outline"])
    if state == "hit":
        rect(px, CW, CH, cx + 4, 8, 3, 2, P["blood2"])
    # jacket + red shirt
    rect(px, CW, CH, cx - 5, 12, 11, 15, P["mike_jkt"])
    rect(px, CW, CH, cx - 2, 14, 5, 10, P["mike_red"])
    swing = [0, 1, 0, -1][frame % 4]
    rect(px, CW, CH, cx - 7, 13, 3, 10 + swing, P["mike_jkt"])
    rect(px, CW, CH, cx + 5, 13, 3, 10 - swing, P["mike_jkt"])
    rect(px, CW, CH, cx - 7, 22 + swing, 3, 2, P["skin_m2"])
    rect(px, CW, CH, cx + 5, 22 - swing, 3, 2, P["skin_m2"])
    _legs(px, cx, frame if state == "walk" else 0, P["metal2"], P["outline"], wide=4)
    return outline(im)


def char_sheet(kind: str) -> Image.Image:
    states = ("idle", "walk", "hit", "downed")
    sheet = new_img(4 * 48, 4 * 80)
    for r, st in enumerate(states):
        for f in range(4):
            if kind == "big_mike":
                fr = _draw_mike(f, st)
            else:
                fr = _draw_convict(f, st)
            sheet.paste(scale2(fr), (f * 48, r * 80), scale2(fr))
    return sheet


# ---------------------------------------------------------------------------
# Zombies
# ---------------------------------------------------------------------------
def _draw_zombie(kind: str, frame: int, state: str) -> Image.Image:
    im = new_img(CW, CH)
    px = im.load()
    hunched = kind != "armored"
    lean = [0, 1, 0, -1][frame % 4]
    if state == "hit":
        lean -= 1
    if state == "attack":
        lean -= 2
    cx = 12 + lean
    head_y = 6 if not hunched else 8
    if hunched:
        cx -= 1
        head_y += 1
    skin = P["z_skin"] if kind != "armed" else P["z_skin2"]
    cloth = P["z_cloth"] if kind != "armed" else P["roland"]
    # hanging forward arm
    arm_y = 16 if state != "attack" else 14
    rect(px, CW, CH, cx - 8, arm_y, 5, 3, skin)
    rect(px, CW, CH, cx - 10, arm_y + 1, 4, 3, P["z_skin2"])
    if kind == "armed" and state != "hit":
        rect(px, CW, CH, cx + 6, 18, 8, 2, P["metal2"])
        rect(px, CW, CH, cx + 12, 17, 3, 2, P["outline"])
    else:
        rect(px, CW, CH, cx + 4, arm_y + 2, 6, 3, skin)
    # torso
    rect(px, CW, CH, cx - 4, 14, 9, 13, cloth)
    # blood on chest
    rect(px, CW, CH, cx - 2, 18, 4, 3, P["blood3"])
    setp(px, CW, CH, cx + 1, 20, P["blood2"])
    # head
    rect(px, CW, CH, cx - 3, head_y, 7, 8, skin)
    if kind == "armored" and state != "nohelm":
        rect(px, CW, CH, cx - 4, head_y - 2, 9, 6, P["z_helm"])
        rect(px, CW, CH, cx - 3, head_y + 2, 7, 2, P["z_helm2"])
        setp(px, CW, CH, cx - 1, head_y + 3, P["z_eye"])
        setp(px, CW, CH, cx + 2, head_y + 3, P["z_eye"])
    else:
        setp(px, CW, CH, cx - 1, head_y + 3, P["z_eye"])
        setp(px, CW, CH, cx + 2, head_y + 3, P["z_eye"])
        rect(px, CW, CH, cx - 1, head_y + 6, 4, 2, P["blood2"])  # mouth wound
        if kind == "armored":
            rect(px, CW, CH, cx - 3, head_y, 7, 2, P["z_skin2"])  # bald after helm
    if kind == "armored":
        rect(px, CW, CH, cx - 5, 13, 11, 4, P["z_helm"])  # vest
        rect(px, CW, CH, cx - 5, 16, 11, 2, P["metal2"])
    # legs shambling
    a = [1, 2, 1, 0][frame % 4]
    b = [0, 0, 1, 2][frame % 4]
    rect(px, CW, CH, cx - 3, 26, 3, 10 + a, P["z_cloth2"])
    rect(px, CW, CH, cx + 1, 26, 3, 10 + b, cloth)
    rect(px, CW, CH, cx - 3, 35 + a, 3, 3, P["outline"])
    rect(px, CW, CH, cx + 1, 35 + b, 3, 3, P["outline"])
    # blood on leading arm
    setp(px, CW, CH, cx - 9, arm_y + 2, P["blood2"])
    if state == "hit":
        rect(px, CW, CH, cx, 12, 4, 3, P["blood2"])
    return outline(im)


def zombie_sheet(kind: str) -> Image.Image:
    # rows: walk, attack, hit, (armored: nohelm walk / others: extra walk)
    sheet = new_img(4 * 48, 4 * 80)
    rows = ("walk", "attack", "hit", "nohelm" if kind == "armored" else "walk")
    for r, st in enumerate(rows):
        for f in range(4):
            fr = scale2(_draw_zombie(kind, f, st))
            sheet.paste(fr, (f * 48, r * 80), fr)
    return sheet


def _draw_survivor(kind: str, frame: int) -> Image.Image:
    im = new_img(20, 36)
    px = im.load()
    w, h = 20, 36
    lean = [0, 1, 0, -1][frame % 4]
    cx = 10 + lean
    body = {"dee": P["dee"], "roland": P["roland"], "kay": P["kay"]}[kind]
    skin = P["skin_c"] if kind != "roland" else P["skin_m"]
    rect(px, w, h, cx - 3, 4, 6, 7, skin)
    if kind == "roland":
        rect(px, w, h, cx - 3, 3, 6, 2, P["hair"])
    elif kind == "kay":
        rect(px, w, h, cx - 4, 3, 8, 4, P["hair"])
    else:
        rect(px, w, h, cx - 3, 3, 6, 2, P["cap"])
    setp(px, w, h, cx - 1, 7, P["outline"])
    setp(px, w, h, cx + 1, 7, P["outline"])
    rect(px, w, h, cx - 4, 11, 8, 12, body)
    rect(px, w, h, cx + 3, 16, 6, 2, P["metal2"])  # pistol
    a = [0, 1, 0, -1][frame % 4]
    rect(px, w, h, cx - 3, 22, 3, 10 + a, P["metal2"])
    rect(px, w, h, cx + 1, 22, 3, 10 - a, P["outline"])
    return outline(im)


def survivor_sheet(kind: str) -> Image.Image:
    sheet = new_img(4 * 40, 72)
    for f in range(4):
        fr = scale2(_draw_survivor(kind, f))
        sheet.paste(fr, (f * 40, 0), fr)
    return sheet


# ---------------------------------------------------------------------------
# Barricades — stacked porch furniture, 40x50 native -> 80x100
# ---------------------------------------------------------------------------
def _draw_barricade(level: int) -> Image.Image:
    """level 0 intact .. 4 destroyed."""
    im = new_img(40, 50)
    px = im.load()
    w, h = 40, 50
    # ground shadow
    rect(px, w, h, 2, 47, 36, 3, P["outline"])
    stacks = [
        # (x, y, rw, rh, color) from bottom
        (6, 36, 28, 12, P["wood"]),  # table
        (4, 28, 32, 10, P["wood3"]),  # door on side
        (8, 18, 24, 12, P["siding"]),  # mattress
        (10, 10, 20, 10, P["wood2"]),  # dresser
        (12, 4, 16, 8, P["wood"]),  # chair
    ]
    keep = [5, 4, 3, 2, 1][level]
    for i, (x, y, rw, rh, c) in enumerate(stacks):
        if i >= keep:
            continue
        # damage: lower pieces get blood / gaps
        rect(px, w, h, x, y, rw, rh, c)
        rect(px, w, h, x, y, rw, 1, P["wood3"])
        if level >= 1 and i == 0:
            rect(px, w, h, x + 4, y + 4, 6, 3, P["blood3"])
        if level >= 2 and i <= 1:
            rect(px, w, h, x + rw - 8, y + 2, 5, rh - 3, (0, 0, 0, 0))  # hole
        if level >= 3:
            rect(px, w, h, x + 2, y + rh - 3, 4, 3, P["blood"])
    if level >= 3:
        # leaning plank
        for i in range(12):
            setp(px, w, h, 30 + i // 4, 20 + i, P["wood3"])
    if level == 4:
        im = new_img(40, 50)
        px = im.load()
        rect(px, w, h, 4, 40, 32, 8, P["wood2"])
        rect(px, w, h, 8, 36, 10, 6, P["wood"])
        rect(px, w, h, 20, 38, 12, 5, P["siding"])
        rect(px, w, h, 12, 42, 10, 4, P["blood"])
        rect(px, w, h, 6, 44, 6, 3, P["blood3"])
    return outline(im)


def barricade_sheet() -> Image.Image:
    sheet = new_img(5 * 80, 100)
    for i in range(5):
        fr = scale2(_draw_barricade(i))
        sheet.paste(fr, (i * 80, 0), fr)
    return sheet


# ---------------------------------------------------------------------------
# Weapons, fx, pickups
# ---------------------------------------------------------------------------
def _weapon(name: str) -> Image.Image:
    im = new_img(32, 12)
    px = im.load()
    w, h = 32, 12
    if name == "pistol":
        rect(px, w, h, 10, 4, 14, 3, P["metal"])
        rect(px, w, h, 22, 3, 8, 3, P["metal2"])
        rect(px, w, h, 8, 4, 5, 7, P["wood2"])
    elif name == "revolver":
        rect(px, w, h, 10, 4, 12, 3, P["metal"])
        rect(px, w, h, 20, 3, 10, 3, P["metal2"])
        rect(px, w, h, 12, 5, 6, 5, P["metal"])  # cylinder
        rect(px, w, h, 8, 4, 5, 7, P["wood2"])
    elif name == "hunting_rifle":
        rect(px, w, h, 2, 5, 28, 3, P["wood"])
        rect(px, w, h, 14, 4, 16, 2, P["metal2"])
        rect(px, w, h, 2, 6, 8, 5, P["wood2"])
    elif name == "shotgun":
        rect(px, w, h, 2, 4, 28, 4, P["wood"])
        rect(px, w, h, 12, 3, 18, 3, P["metal"])
        rect(px, w, h, 2, 6, 8, 5, P["wood2"])
    elif name == "assault_rifle":
        rect(px, w, h, 2, 4, 26, 3, P["metal"])
        rect(px, w, h, 10, 7, 4, 4, P["metal2"])  # mag
        rect(px, w, h, 2, 5, 7, 5, P["mike_jkt"])
        rect(px, w, h, 22, 3, 8, 2, P["metal2"])
    else:  # baseball_bat
        rect(px, w, h, 4, 5, 24, 3, P["wood3"])
        rect(px, w, h, 22, 4, 8, 5, P["wood"])
        rect(px, w, h, 2, 5, 5, 3, P["wood2"])
    return outline(im)


def muzzle_sheet() -> Image.Image:
    sheet = new_img(4 * 24, 16)
    for f in range(4):
        im = new_img(24, 16)
        px = im.load()
        w, h = 24, 16
        rect(px, w, h, 0, 6, 8 + f, 4, P["muzzle"])
        rect(px, w, h, 6, 4, 8, 8, P["muzzle2"])
        rect(px, w, h, 12, 2, 6 + f, 12, P["muzzle"])
        setp(px, w, h, 20, 8, P["white"])
        if f % 2:
            rect(px, w, h, 4, 0, 2, 16, P["alert"])
        sheet.paste(outline(im), (f * 24, 0), outline(im))
    return sheet


def blood_sheet() -> Image.Image:
    sheet = new_img(4 * 16, 16)
    for f in range(4):
        im = new_img(16, 16)
        px = im.load()
        w, h = 16, 16
        rect(px, w, h, 4, 6, 8, 5, P["blood"])
        rect(px, w, h, 6, 4, 5, 8, P["blood2"])
        for i in range(f + 2):
            setp(px, w, h, 2 + i * 3, 3 + (i % 3), P["blood2"])
            setp(px, w, h, 10 + (i % 4), 12, P["blood3"])
        sheet.paste(im, (f * 16, 0), im)
    return sheet


def tracer() -> Image.Image:
    im = new_img(16, 4)
    px = im.load()
    rect(px, 16, 4, 0, 1, 16, 2, P["muzzle"])
    rect(px, 16, 4, 10, 0, 6, 4, P["white"])
    return im


def pickup(kind: str) -> Image.Image:
    im = new_img(16, 16)
    px = im.load()
    w, h = 16, 16
    if kind == "ammo":
        rect(px, w, h, 3, 6, 10, 8, P["metal2"])
        rect(px, w, h, 4, 4, 8, 4, P["line"])
        rect(px, w, h, 5, 8, 2, 5, P["muzzle2"])
        rect(px, w, h, 9, 8, 2, 5, P["muzzle2"])
    elif kind == "meds":
        rect(px, w, h, 3, 4, 10, 10, P["white"])
        rect(px, w, h, 7, 6, 2, 6, P["blood2"])
        rect(px, w, h, 5, 8, 6, 2, P["blood2"])
    else:
        rect(px, w, h, 2, 6, 12, 8, P["wood"])
        rect(px, w, h, 2, 9, 12, 2, P["wood2"])
    return outline(im)


# ---------------------------------------------------------------------------
# World props
# ---------------------------------------------------------------------------
def _house(w: int, h: int, boarded: bool, porch: bool, store: bool = False) -> Image.Image:
    im = new_img(w, h)
    px = im.load()
    wall = P["brick"] if store else P["siding"]
    rect(px, w, h, 1, 10, w - 2, h - 12, wall)
    # roof
    for i in range(12):
        rect(px, w, h, 1 + i, 10 - i, w - 2 - 2 * i, 1, P["roof"])
    if store:
        rect(px, w, h, 1, h // 2, w - 2, 6, P["blood"])  # awning
        rect(px, w, h, 6, h // 2 + 8, w - 14, h - (h // 2 + 12), P["window"])
        rect(px, w, h, 8, h // 2 + 10, 10, 4, P["wood"])
    else:
        # windows
        for wx in (4, w // 2):
            rect(px, w, h, wx, 18, 8, 10, P["window"])
            if boarded:
                rect(px, w, h, wx, 21, 8, 3, P["wood"])
        rect(px, w, h, w - 14, h - 22, 8, 18, P["wood2"])  # door
        if boarded:
            rect(px, w, h, w - 14, h - 16, 8, 3, P["wood3"])
    if porch:
        rect(px, w, h, 4, h - 4, w - 10, 3, P["wood"])
        rect(px, w, h, 6, h - 16, 2, 12, P["wood3"])
        rect(px, w, h, w - 14, h - 16, 2, 12, P["wood3"])
    dither(im, w)
    return outline(im)


def _car(wrecked: bool) -> Image.Image:
    im = new_img(40, 18)
    px = im.load()
    w, h = 40, 18
    body = P["grass"] if wrecked else P["mike_jkt"]
    rect(px, w, h, 2, 8, 36, 8, body)
    rect(px, w, h, 10, 3, 16, 7, P["window"])
    rect(px, w, h, 10, 3, 16, 2, body)
    rect(px, w, h, 4, 14, 6, 4, P["outline"])
    rect(px, w, h, 28, 14, 6, 4, P["outline"])
    if wrecked:
        rect(px, w, h, 18, 9, 8, 4, P["blood3"])
        rect(px, w, h, 6, 6, 4, 3, P["metal2"])
    return outline(im)


def _streetlight() -> Image.Image:
    im = new_img(12, 80)
    px = im.load()
    rect(px, 12, 80, 5, 8, 2, 72, P["metal2"])
    rect(px, 12, 80, 2, 4, 9, 6, P["metal"])
    rect(px, 12, 80, 3, 5, 7, 3, P["muzzle"])
    return outline(im)


def _dumpster() -> Image.Image:
    im = new_img(28, 18)
    px = im.load()
    rect(px, 28, 18, 1, 4, 26, 14, P["metal"])
    rect(px, 28, 18, 1, 4, 26, 3, P["metal2"])
    rect(px, 28, 18, 4, 10, 6, 4, P["blood3"])
    return outline(im)


def _cover_crate() -> Image.Image:
    im = new_img(16, 14)
    px = im.load()
    rect(px, 16, 14, 1, 2, 14, 12, P["wood"])
    rect(px, 16, 14, 1, 7, 14, 2, P["wood2"])
    return outline(im)


# ---------------------------------------------------------------------------
# Skies / UI (low-res then nearest upscale)
# ---------------------------------------------------------------------------
def _sky_base(w: int, h: int, commercial: bool) -> Image.Image:
    im = new_img(w, h, P["void"])
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / max(h - 1, 1)
        if commercial:
            col = (
                int(P["sky0"][0] + t * 10),
                int(P["sky0"][1] + t * 8),
                int(P["sky0"][2] + t * 6),
                255,
            )
        else:
            col = (
                int(P["sky0"][0] + t * 16),
                int(P["sky0"][1] + t * 14),
                int(P["sky0"][2] + t * 18),
                255,
            )
        d.line([(0, y), (w, y)], fill=col)
    # storm clouds (blocky)
    px = im.load()
    local = random.Random(21 if commercial else 7)
    for _ in range(18):
        cx, cy = local.randint(0, w), local.randint(4, h // 3)
        rw, rh = local.randint(18, 50), local.randint(4, 10)
        rect(px, w, h, cx, cy, rw, rh, P["sky1"])
    # city silhouette
    ground = int(h * 0.72)
    roofs = [40, 70, 55, 90, 48, 80, 36, 64, 88, 50, 72, 44]
    x = 0
    for i, hh in enumerate(roofs):
        ww = w // 12
        col = P["void"] if i % 2 == 0 else P["outline"]
        rect(px, w, h, x, ground - hh // 2, ww - 1, hh // 2 + 8, col)
        # windows
        for wy in range(3):
            for wx in range(2):
                if local.random() < 0.35:
                    setp(px, w, h, x + 3 + wx * 5, ground - hh // 2 + 4 + wy * 6, P["line"])
        x += ww
    # street
    rect(px, w, h, 0, ground, w, h - ground, P["asphalt"])
    rect(px, w, h, 0, ground, w, 2, P["curb"])
    for lx in range(8, w, 16):
        rect(px, w, h, lx, ground + (h - ground) // 2, 6, 1, P["line"])
    # blood on street
    for _ in range(8):
        bx, by = local.randint(0, w - 6), local.randint(ground + 4, h - 3)
        rect(px, w, h, bx, by, local.randint(3, 8), 2, P["blood3"])
    if commercial:
        rect(px, w, h, 6, ground - 40, 50, 40, P["concrete"])
        rect(px, w, h, 6, ground - 18, 50, 4, P["blood"])
    return im


def night_bg(name: str = "res", commercial: bool | None = None) -> Image.Image:
    if commercial is None:
        commercial = name in ("com", "commercial")
    low = _sky_base(400, 180, commercial)
    return scale2(low, 4)  # 1600x720


def main_menu_bg() -> Image.Image:
    img = night_bg("res")
    overlay = new_img(*img.size, (8, 8, 10, 110))
    return Image.alpha_composite(img, overlay)


def scavenge_map() -> Image.Image:
    low = new_img(320, 180, P["void"])
    px = low.load()
    w, h = 320, 180
    rect(px, w, h, 0, 0, w, h, P["sky0"])
    # streets
    rect(px, w, h, 0, 84, w, 16, P["asphalt"])
    rect(px, w, h, 150, 20, 14, 140, P["asphalt"])
    for x in range(8, w, 18):
        rect(px, w, h, x, 91, 8, 1, P["line"])
    blocks = [
        (16, 28, 70, 44, P["siding"]),
        (180, 24, 90, 48, P["brick"]),
        (24, 112, 72, 40, P["wood2"]),
        (196, 110, 90, 44, P["concrete"]),
    ]
    for x, y, rw, rh, c in blocks:
        rect(px, w, h, x, y, rw, rh, c)
        rect(px, w, h, x, y, rw, 2, P["roof"])
        rect(px, w, h, x + 4, y + 8, 10, 8, P["window"])
    rect(px, w, h, 160, 88, 12, 3, P["blood3"])
    return scale2(low, 4)  # 1280x720


def location_art() -> Image.Image:
    low = new_img(320, 180, P["sky0"])
    px = low.load()
    w, h = 320, 180
    # two location thumbnails
    left = _house(70, 70, True, True)
    right = _house(90, 60, True, False, store=True)
    low.paste(left, (30, 70), left)
    low.paste(right, (180, 80), right)
    rect(px, w, h, 0, 140, w, 40, P["asphalt"])
    return scale2(low, 4)


def city_silhouette() -> Image.Image:
    im = new_img(400, 70, (0, 0, 0, 0))
    px = im.load()
    heights = [40, 55, 32, 62, 28, 48, 70, 36, 52, 44, 60, 30]
    x = 0
    for i, hh in enumerate(heights):
        ww = 400 // 12
        rect(px, 400, 70, x, 70 - hh, ww - 1, hh, P["void"])
        if i % 3 == 0:
            setp(px, 400, 70, x + 3, 70 - hh + 8, P["blood3"])
        x += ww
    return scale2(im, 2)


# ---------------------------------------------------------------------------
def main() -> None:
    save(urban_tileset(), "tilesets/urban.png")

    save(char_sheet("convict"), "sprites/characters/convict.png", "characters/convict.png")
    save(char_sheet("big_mike"), "sprites/characters/big_mike.png", "characters/big_mike.png")

    save(zombie_sheet("standard"), "sprites/zombies/standard.png", "zombies/standard.png")
    save(zombie_sheet("armored"), "sprites/zombies/armored.png", "zombies/armored.png")
    save(zombie_sheet("armed"), "sprites/zombies/armed.png", "zombies/armed.png")

    for sid in ("dee", "roland", "kay"):
        save(survivor_sheet(sid), f"sprites/survivors/{sid}.png")

    save(barricade_sheet(), "sprites/world/barricade_states.png", "world/barricade_states.png")

    for name in ("pistol", "revolver", "hunting_rifle", "shotgun", "assault_rifle", "baseball_bat"):
        wimg = scale2(_weapon(name), 2)
        save(wimg, f"sprites/weapons/{name}.png", f"weapons/{name}.png")

    save(muzzle_sheet(), "sprites/fx/muzzle_flash.png")
    save(blood_sheet(), "sprites/fx/blood_splatter.png")
    save(tracer(), "sprites/fx/tracer.png")
    for k in ("ammo", "meds", "materials"):
        save(scale2(pickup(k), 2), f"sprites/pickups/{k}.png")

    save(scale2(_house(75, 88, True, True), 2), "sprites/props/house_porch.png")
    save(scale2(_house(60, 75, True, False), 2), "sprites/props/house_mid.png")
    save(scale2(_house(50, 66, True, False), 2), "sprites/props/house_small.png")
    save(scale2(_house(65, 80, True, False), 2), "sprites/props/house_tall.png")
    save(scale2(_house(140, 75, True, False, store=True), 2), "sprites/props/storefront.png")
    save(scale2(_house(105, 84, True, False, store=True), 2), "sprites/props/shop_wide.png")
    save(scale2(_house(45, 64, True, False), 2), "sprites/props/shop_narrow.png")
    save(scale2(_car(True), 2), "sprites/props/car_wreck.png")
    save(scale2(_car(False), 2), "sprites/props/car.png")
    save(scale2(_streetlight(), 2), "sprites/props/streetlight.png")
    save(scale2(_dumpster(), 2), "sprites/props/dumpster.png")
    save(scale2(_cover_crate(), 2), "sprites/props/crate.png")
    fence = new_img(24, 22)
    px = fence.load()
    for i in range(4):
        rect(px, 24, 22, 2 + i * 6, 2, 2, 18, P["wood3"])
    rect(px, 24, 22, 0, 8, 24, 2, P["wood"])
    save(scale2(outline(fence), 2), "sprites/props/fence.png")

    sky_r = night_bg("res")
    sky_c = night_bg("com", True)
    save(sky_r, "sprites/world/sky_residential.png", "world/neighborhood_night.png")
    save(sky_c, "sprites/world/sky_commercial.png", "world/commercial_night.png")
    save(city_silhouette(), "sprites/world/city_silhouette.png")

    save(main_menu_bg(), "sprites/ui/main_menu_bg.png", "ui/main_menu_bg.png")
    save(scavenge_map(), "sprites/ui/scavenge_map.png", "ui/scavenge_map.png")
    save(location_art(), "sprites/ui/location_select.png", "ui/location_select.png")


if __name__ == "__main__":
    main()
