#!/usr/bin/env python3
"""Last Stand–style night-defense art: 3-stage box/chair barricades + Shreveport street/lawn/backdrop."""
from __future__ import annotations

import math
import os
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
BAR_DIR = ROOT / "assets" / "sprites" / "barricade"
WORLD_DIR = ROOT / "assets" / "sprites" / "world"

INK = (22, 16, 12, 255)
WOOD = (126, 86, 50, 255)
WOOD_DK = (78, 50, 28, 255)
WOOD_LT = (168, 124, 76, 255)
SLAT = (58, 36, 20, 255)
CARD = (164, 128, 82, 255)
CARD_DK = (112, 84, 52, 255)
TAPE = (196, 168, 92, 255)
METAL = (86, 94, 98, 255)
METAL_LT = (150, 158, 162, 255)
FABRIC = (98, 44, 40, 255)
FABRIC_DK = (64, 28, 26, 255)
CHAIR_WOOD = (138, 92, 54, 255)
SPLINT = (176, 138, 86, 255)
SHADOW = (8, 6, 5, 110)

W, H = 104, 292  # 2× a 52×146 lane section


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


def crate(w: int, h: int, seed: int, smashed: int = 0) -> Image.Image:
    img = blank(w, h)
    px = img.load()
    rng = rng_for(seed, 1, smashed)
    grain_rect(px, 1, 1, w - 2, h - 2, WOOD, rng, w, h, "v")
    # slats
    gap = max(6, h // 5)
    y = 4
    while y < h - 4:
        fill_rect(px, 2, y, w - 3, y + 1, SLAT, w, h)
        y += gap
    fill_rect(px, 3, 2, 5, h - 3, WOOD_LT, w, h)
    fill_rect(px, w - 6, 3, w - 4, h - 3, WOOD_DK, w, h)
    # nails
    for ny in (6, h // 2, h - 8):
        put(px, 4, ny, METAL, w, h)
        put(px, w - 5, ny, METAL, w, h)
    if smashed >= 1 and w > 10 and h > 12:
        for _ in range(8 + smashed * 6):
            x = rng.randint(2, max(3, w - 4))
            y = rng.randint(2, max(3, h - 4))
            clear_rect(px, x, y, x + rng.randint(1, 3), y + rng.randint(1, 5), w, h)
            if rng.random() < 0.5:
                fill_rect(px, x, y, x + 1, min(h - 2, y + rng.randint(3, 8)), SPLINT, w, h)
    if smashed >= 2 and w > 12 and h > 16:
        # blown-out side
        side = 2 if seed % 2 == 0 else max(2, w - 8)
        clear_rect(px, side, 4, side + min(6, w // 3), h - 4, w, h)
    return outline(img)


def cardboard(w: int, h: int, seed: int, smashed: int = 0) -> Image.Image:
    img = blank(w, h)
    px = img.load()
    rng = rng_for(seed, 2, smashed)
    grain_rect(px, 1, 1, w - 2, h - 2, CARD, rng, w, h, "h")
    fill_rect(px, 2, 2, w - 3, 5, CARD_DK, w, h)
    # tape
    fill_rect(px, w // 2 - 1, 2, w // 2 + 1, h - 3, TAPE, w, h)
    fill_rect(px, 4, h // 3, w - 5, h // 3 + 1, TAPE, w, h)
    # flaps
    fill_rect(px, 3, 1, w // 2 - 2, 4, WOOD_LT, w, h)
    fill_rect(px, w // 2 + 2, 1, w - 4, 4, CARD_DK, w, h)
    if smashed >= 1 and w > 10 and h > 12:
        for _ in range(6 + smashed * 5):
            x = rng.randint(2, max(3, w - 4))
            y = rng.randint(2, max(3, h - 4))
            clear_rect(px, x, y, x + rng.randint(1, 4), y + rng.randint(1, 3), w, h)
    if smashed >= 2 and h > 10:
        clear_rect(px, 2, max(3, h // 2), w - 3, h - 2, w, h)
        fill_rect(px, 4, h - 8, w - 8, h - 3, CARD_DK, w, h)
    return outline(img)


def wood_chair(seed: int, smashed: int = 0) -> Image.Image:
    w, h = 36, 70
    img = blank(w, h)
    px = img.load()
    rng = rng_for(seed, 3, smashed)
    # legs
    legs = [(6, 38, 9, 68), (26, 38, 29, 68), (8, 38, 11, 52), (24, 38, 27, 52)]
    if smashed >= 1:
        legs[1] = (28, 42, 31, 64)  # bent
    if smashed >= 2:
        legs[0] = (4, 50, 10, 66)
        legs[3] = (20, 48, 24, 58)
    for x0, y0, x1, y1 in legs:
        grain_rect(px, x0, y0, x1, y1, CHAIR_WOOD, rng, w, h, "v")
    # seat
    grain_rect(px, 5, 32, 30, 40, WOOD_LT, rng, w, h, "h")
    # backrest slats
    if smashed < 2:
        grain_rect(px, 7, 4, 12, 33, CHAIR_WOOD, rng, w, h, "v")
        grain_rect(px, 23, 4, 28, 33, CHAIR_WOOD, rng, w, h, "v")
        for sy in (8, 16, 24):
            fill_rect(px, 8, sy, 27, sy + 3, WOOD, w, h)
    else:
        grain_rect(px, 7, 18, 12, 33, CHAIR_WOOD, rng, w, h, "v")
        fill_rect(px, 18, 40, 30, 48, SPLINT, w, h)
    if smashed >= 1:
        clear_rect(px, 14, 10, 16, 28, w, h)
    return outline(img)


def folding_chair(seed: int, smashed: int = 0) -> Image.Image:
    w, h = 34, 64
    img = blank(w, h)
    px = img.load()
    rng = rng_for(seed, 4, smashed)
    # X frame
    for i in range(28):
        put(px, 6 + i // 2, 18 + i, METAL if smashed < 2 else METAL_LT, w, h)
        put(px, 7 + i // 2, 18 + i, METAL, w, h)
        put(px, 26 - i // 2, 18 + i, METAL, w, h)
        put(px, 25 - i // 2, 18 + i, METAL_LT, w, h)
    # seat fabric
    if smashed < 2:
        grain_rect(px, 6, 22, 27, 34, FABRIC, rng, w, h, "h")
        fill_rect(px, 6, 22, 27, 24, FABRIC_DK, w, h)
    else:
        grain_rect(px, 8, 28, 20, 34, FABRIC_DK, rng, w, h, "h")
        fill_rect(px, 18, 36, 28, 44, FABRIC, w, h)
    # back fabric
    if smashed == 0:
        grain_rect(px, 8, 4, 25, 20, FABRIC, rng, w, h, "h")
        fill_rect(px, 8, 4, 10, 20, METAL, w, h)
        fill_rect(px, 23, 4, 25, 20, METAL, w, h)
    elif smashed == 1:
        grain_rect(px, 8, 8, 22, 20, FABRIC_DK, rng, w, h, "h")
        fill_rect(px, 8, 4, 10, 20, METAL, w, h)
        fill_rect(px, 24, 10, 27, 28, METAL, w, h)  # bent upright
    else:
        fill_rect(px, 10, 30, 16, 50, METAL, w, h)
    return outline(img)


def paste(dst: Image.Image, src: Image.Image, xy, angle: float = 0.0) -> None:
    im = src
    if abs(angle) > 0.1:
        im = src.rotate(angle, expand=True, resample=Image.NEAREST)
    dst.alpha_composite(im, xy)


def shadow_blob(dst: Image.Image, cx: int, cy: int, rw: int, rh: int) -> None:
    overlay = blank(*dst.size)
    d = ImageDraw.Draw(overlay)
    d.ellipse([cx - rw, cy - rh, cx + rw, cy + rh], fill=SHADOW)
    overlay = overlay.filter(ImageFilter.GaussianBlur(1.2))
    dst.alpha_composite(overlay)


def splinters(dst: Image.Image, rng: random.Random, n: int, y0: int, y1: int) -> None:
    px = dst.load()
    w, h = dst.size
    for _ in range(n):
        x = rng.randint(8, w - 10)
        y = rng.randint(y0, y1)
        ln = rng.randint(3, 9)
        ang = rng.uniform(-1.2, 1.2)
        for i in range(ln):
            put(px, int(x + i * math.cos(ang)), int(y + i * math.sin(ang)), SPLINT, w, h)


def compose_section(index: int, stage: int) -> Image.Image:
    """stage 1 intact, 2 damaged, 3 collapsing, 0 rubble/gap."""
    img = blank()
    rng = rng_for(index, stage, 9)
    smashed = 0 if stage <= 1 else (1 if stage == 2 else 2)
    tilt = 0.0 if stage <= 1 else (10.0 if stage == 2 else 22.0)
    # arrangements per lane so the wall reads as mixed furniture
    layouts = [
        # 0: crate stack, folding chair wedged, cardboard cap
        [
            ("crate", 16, 188, 72, 96, -1),
            ("wood", 6, 128, 0, 0, 4),
            ("crate", 40, 112, 56, 70, 2),
            ("fold", 4, 68, 0, 0, 8),
            ("card", 38, 48, 58, 62, -3),
            ("crate", 18, 8, 64, 46, 1),
        ],
        # 1: kitchen chair upright through the pile
        [
            ("crate", 10, 196, 80, 88, 1),
            ("fold", 58, 150, 0, 0, -10),
            ("wood", 8, 108, 0, 0, -2),
            ("card", 46, 96, 50, 54, 3),
            ("crate", 14, 42, 60, 64, -2),
            ("card", 50, 8, 48, 40, 4),
        ],
        # 2: folding chair + mixed boxes
        [
            ("crate", 22, 192, 68, 90, 0),
            ("fold", 8, 140, 0, 0, 5),
            ("card", 48, 128, 50, 58, -4),
            ("crate", 12, 72, 58, 62, 3),
            ("wood", 56, 70, 0, 0, 14),
            ("card", 20, 12, 62, 56, -2),
        ],
        # 3: heavy crates, chair on the side
        [
            ("crate", 8, 186, 84, 98, 0),
            ("wood", 4, 124, 0, 0, 6),
            ("crate", 36, 108, 62, 74, -3),
            ("fold", 60, 96, 0, 0, -12),
            ("card", 10, 52, 54, 52, 2),
            ("crate", 42, 8, 56, 48, 2),
        ],
    ]
    items = layouts[index % 4]
    if stage == 0:
        # flat rubble / open gap — debris along edges so the lane reads hollow
        shadow_blob(img, 52, 270, 40, 10)
        for _ in range(14):
            x = rng.randint(6, 90)
            y = rng.randint(240, 284)
            piece = crate(rng.randint(10, 22), rng.randint(6, 14), rng.randint(0, 99), 2)
            paste(img, piece, (x, y), rng.uniform(-40, 40))
        for _ in range(5):
            ch = wood_chair(rng.randint(0, 9), 2) if rng.random() < 0.5 else folding_chair(rng.randint(0, 9), 2)
            ch = ch.resize((max(12, ch.width // 2), max(10, ch.height // 3)), Image.NEAREST)
            paste(img, ch, (rng.randint(8, 70), rng.randint(248, 276)), rng.uniform(-50, 50))
        splinters(img, rng, 18, 230, 286)
        # keep a clear vertical gap through the middle
        px = img.load()
        for y in range(20, 240):
            for x in range(28, 76):
                r, g, b, a = px[x, y]
                if a:
                    px[x, y] = (r, g, b, min(a, 30))
        return outline(img)

    shadow_blob(img, 52, 278, 36, 9)
    drop = 0 if stage == 1 else (10 if stage == 2 else 28)
    for kind, x, y, cw, ch, ang0 in items:
        ang = ang0 + (tilt * (1 if (x + y) % 2 == 0 else -1))
        yy = y + drop
        if kind == "crate":
            prop = crate(cw, ch, index * 11 + x, smashed)
        elif kind == "card":
            prop = cardboard(cw, ch, index * 13 + y, smashed)
        elif kind == "wood":
            prop = wood_chair(index * 7 + x, smashed)
        else:
            prop = folding_chair(index * 5 + y, smashed)
        paste(img, prop, (x, yy), ang)
    if stage >= 2:
        splinters(img, rng, 10 + stage * 6, 40, 280)
    if stage == 3:
        # extra collapsed mass near the bottom
        for _ in range(4):
            piece = crate(rng.randint(14, 28), rng.randint(10, 18), rng.randint(0, 40), 2)
            paste(img, piece, (rng.randint(8, 70), rng.randint(220, 265)), rng.uniform(-35, 35))
    shade_bottom(img, 22 if stage == 1 else 30)
    return img


def hash_n(x: int, y: int, seed: int = 0) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1274126177) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return (n & 0xFFFFFF) / 16777215.0


def sky_img(w=1920, h=1080) -> Image.Image:
    img = Image.new("RGBA", (w, h), (18, 16, 22, 255))
    px = img.load()
    for y in range(h):
        t = y / (h - 1)
        # muted overcast dusk — desaturated so gameplay pops
        r = int(22 + t * 28)
        g = int(20 + t * 18)
        b = int(30 + t * 10)
        for x in range(w):
            n = int((hash_n(x, y, 3) - 0.5) * 8)
            px[x, y] = (max(0, r + n), max(0, g + n), max(0, b + n), 255)
    d = ImageDraw.Draw(img)
    # distant tree silhouettes along the horizon of the upper strip
    horizon = 70
    for i, x in enumerate(range(-20, w, 70)):
        rng = rng_for(i, 40)
        hh = rng.randint(28, 70)
        d.ellipse([x, horizon - hh, x + rng.randint(40, 90), horizon + 8], fill=(10, 12, 11, 255))
        d.rectangle([x + 22, horizon - 8, x + 28, horizon + 4], fill=(12, 11, 10, 255))
    return img


def neighborhood_backdrop(w=1920, h=260) -> Image.Image:
    img = blank(w, h)
    d = ImageDraw.Draw(img)
    rng = rng_for(80)
    # sagging power lines
    for y0 in (36, 48):
        pts = [(x, y0 + int(math.sin(x / 180.0) * 7) + 18) for x in range(0, w, 8)]
        d.line(pts, fill=(28, 24, 20, 220), width=2)
    houses = [
        (40, 70, 210, 200, True),
        (270, 90, 160, 180, True),
        (470, 60, 240, 210, False),
        (760, 80, 190, 190, True),
        (990, 70, 220, 200, True),
        (1260, 85, 170, 185, True),
        (1480, 55, 230, 215, True),
        (1740, 90, 150, 170, False),
    ]
    for i, (x, y, ww, hh, boarded) in enumerate(houses):
        siding = (88 - i * 3, 70 - i, 54, 255)
        d.rectangle([x, y, x + ww, h - 8], fill=siding)
        # peeling patches
        for _ in range(6):
            px0 = x + rng.randint(6, max(7, ww - 20))
            py0 = y + rng.randint(10, max(11, hh - 20))
            d.rectangle([px0, py0, px0 + rng.randint(8, 22), py0 + rng.randint(6, 14)], fill=(70, 56, 42, 255))
        # roof
        d.polygon([(x - 10, y), (x + ww // 2, y - 28), (x + ww + 10, y)], fill=(32, 28, 26, 255))
        d.polygon([(x - 6, y + 2), (x + ww // 2, y - 18), (x + ww + 6, y + 2)], fill=(44, 36, 32, 255))
        # windows
        for wi in range(2):
            wx = x + 18 + wi * max(36, ww // 3)
            wy = y + 28
            d.rectangle([wx, wy, wx + 18, wy + 22], fill=(18, 16, 14, 255) if boarded else (48, 38, 22, 255))
            if boarded:
                d.rectangle([wx, wy + 8, wx + 18, wy + 12], fill=(96, 70, 42, 255))
                d.rectangle([wx + 7, wy, wx + 11, wy + 22], fill=(86, 62, 38, 255))
            else:
                d.rectangle([wx + 4, wy + 6, wx + 8, wy + 10], fill=(180, 140, 70, 90))
        # chain-link in front of yards
        fx = x - 4
        d.rectangle([fx, h - 40, x + ww + 4, h - 38], fill=(70, 74, 68, 200))
        for px in range(fx, x + ww + 4, 10):
            d.line([(px, h - 52), (px, h - 12)], fill=(62, 66, 60, 180), width=1)
    # wooden utility poles
    for i, x in enumerate((90, 420, 780, 1120, 1500, 1840)):
        d.rectangle([x, 8, x + 7, h - 6], fill=(48, 38, 28, 255))
        d.rectangle([x - 16, 22, x + 24, 27], fill=(40, 32, 24, 255))
        d.ellipse([x - 2, 14, x + 10, 24], fill=(30, 24, 18, 255))
    # weeds along the strip base
    for x in range(0, w, 9):
        ht = 6 + int(hash_n(x, 2, 9) * 14)
        d.line([(x, h - 6), (x + int((hash_n(x, 3) - 0.5) * 6), h - 6 - ht)], fill=(36, 48, 28, 220), width=1)
    return outline(img)


def street_img(w=1200, h=760) -> Image.Image:
    img = Image.new("RGBA", (w, h), (34, 32, 30, 255))
    px = img.load()
    for y in range(h):
        for x in range(w):
            n = int((hash_n(x, y, 11) - 0.5) * 16)
            crack = 1 if (hash_n(x // 3, y, 12) > 0.97) else 0
            r = 34 + n - crack * 10
            g = 32 + n - crack * 8
            b = 30 + n // 2 - crack * 6
            px[x, y] = (max(12, r), max(12, g), max(12, b), 255)
    d = ImageDraw.Draw(img)
    # faded lane markings — dashed yellow center, worn white edge
    cx = w // 2
    for y in range(20, h - 20, 48):
        d.rectangle([cx - 5, y, cx + 5, y + 26], fill=(148, 126, 48, 180))
        d.rectangle([cx - 3, y + 2, cx + 3, y + 24], fill=(168, 144, 64, 140))
    d.rectangle([18, 12, 24, h - 12], fill=(150, 148, 140, 90))
    d.rectangle([w - 28, 12, w - 22, h - 12], fill=(150, 148, 140, 70))
    # oil stains
    for i, (ox, oy, rw, rh) in enumerate(((180, 120, 70, 28), (640, 340, 90, 36), (400, 560, 60, 22), (900, 200, 80, 30))):
        d.ellipse([ox, oy, ox + rw, oy + rh], fill=(18, 16, 14, 90))
        d.ellipse([ox + 10, oy + 6, ox + rw - 8, oy + rh - 4], fill=(12, 11, 10, 70))
    # storm drain near barricade-side (right edge of street)
    d.rectangle([w - 70, h // 2 - 28, w - 18, h // 2 + 28], fill=(28, 26, 24, 255))
    for gy in range(h // 2 - 22, h // 2 + 24, 7):
        d.rectangle([w - 66, gy, w - 22, gy + 3], fill=(16, 16, 16, 255))
    # litter
    rng = rng_for(21)
    for _ in range(40):
        x, y = rng.randint(30, w - 40), rng.randint(20, h - 20)
        col = rng.choice([(70, 58, 40, 180), (40, 48, 38, 160), (90, 70, 50, 150), (30, 30, 32, 200)])
        d.rectangle([x, y, x + rng.randint(3, 10), y + rng.randint(2, 5)], fill=col)
    # cracks
    for i in range(8):
        x, y = rng.randint(40, w - 80), rng.randint(30, h - 40)
        pts = [(x, y)]
        for _ in range(6):
            x += rng.randint(-8, 18)
            y += rng.randint(8, 28)
            pts.append((x, y))
        d.line(pts, fill=(18, 16, 14, 180), width=1)
    return img


def lawn_img(w=560, h=760) -> Image.Image:
    img = Image.new("RGBA", (w, h), (46, 58, 34, 255))
    px = img.load()
    for y in range(h):
        for x in range(w):
            n = int((hash_n(x, y, 17) - 0.5) * 18)
            dirt = hash_n(x // 8, y // 8, 18)
            if dirt > 0.78:
                col = (74 + n // 2, 56 + n // 3, 36, 255)
            elif dirt < 0.16:
                col = (40 + n // 2, 52 + n // 2, 28, 255)
            else:
                col = (46 + n, 60 + n // 2, 34, 255)
            px[x, y] = col
    d = ImageDraw.Draw(img)
    # Visible defense strip is the left ~half of this texture at standard zoom.
    # Place walkway/porch/mailbox there so they read on the player side.
    walk_x0, walk_x1 = 188, 248
    porch_x0, porch_x1 = 258, 330
    d.rectangle([walk_x0, 28, walk_x1, h - 28], fill=(108, 104, 96, 255))
    for y in range(40, h - 40, 36):
        d.rectangle([walk_x0 + 2, y, walk_x1 - 2, y + 2], fill=(92, 88, 80, 255))
    d.ellipse([walk_x0 - 22, 160, walk_x0 + 10, 210], fill=(80, 62, 40, 200))
    d.ellipse([walk_x0 - 18, 400, walk_x0 + 14, 450], fill=(76, 58, 38, 180))
    rng = rng_for(31)
    for _ in range(80):
        x, y = rng.randint(8, walk_x0 - 8), rng.randint(12, h - 12)
        d.line([(x, y), (x + rng.randint(-3, 3), y - rng.randint(4, 12))], fill=(34, 48, 26, 220), width=1)
    d.rectangle([porch_x0, 8, porch_x1, h - 8], fill=(92, 78, 62, 255))
    d.rectangle([porch_x0 + 4, 12, porch_x1 - 6, h - 12], fill=(110, 92, 70, 255))
    for y in range(20, h - 20, 48):
        d.rectangle([porch_x0 + 6, y, porch_x1 - 8, y + 3], fill=(70, 56, 40, 255))
    d.rectangle([walk_x1 + 4, 86, walk_x1 + 10, 146], fill=(50, 48, 46, 255))
    d.rectangle([walk_x1 - 8, 84, walk_x1 + 16, 104], fill=(70, 72, 78, 255))
    d.rectangle([walk_x1 - 6, 88, walk_x1 + 14, 94], fill=(40, 42, 44, 255))
    d.rectangle([walk_x1 + 16, 90, walk_x1 + 20, 98], fill=(120, 40, 32, 255))
    d.ellipse([120, 280, 158, 328], fill=(32, 46, 28, 230))
    d.ellipse([130, 520, 162, 560], fill=(30, 44, 26, 220))
    return img


def curb_img(w=28, h=760) -> Image.Image:
    img = Image.new("RGBA", (w, h), (118, 112, 102, 255))
    px = img.load()
    for y in range(h):
        for x in range(w):
            n = int((hash_n(x, y, 5) - 0.5) * 12)
            if x < 4:
                px[x, y] = (70 + n, 66 + n, 60, 255)
            elif x > w - 5:
                px[x, y] = (90 + n, 86 + n, 78, 255)
            else:
                px[x, y] = (118 + n, 112 + n, 102, 255)
    d = ImageDraw.Draw(img)
    for y in range(16, h, 64):
        d.line([(2, y), (w - 3, y)], fill=(80, 76, 70, 180), width=1)
    return outline(img)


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


def main() -> None:
    BAR_DIR.mkdir(parents=True, exist_ok=True)
    WORLD_DIR.mkdir(parents=True, exist_ok=True)
    for i in range(4):
        for stage in (1, 2, 3):
            save(compose_section(i, stage), BAR_DIR / f"section_{i}_stage_{stage}.png")
        save(compose_section(i, 0), BAR_DIR / f"section_{i}_rubble.png")
    save(contact_sheet(), BAR_DIR / "preview.png")
    save(sky_img(), WORLD_DIR / "sky_dusk.png")
    save(neighborhood_backdrop(), WORLD_DIR / "neighborhood_backdrop.png")
    save(street_img(), WORLD_DIR / "street.png")
    save(lawn_img(), WORLD_DIR / "front_lawn.png")
    save(curb_img(), WORLD_DIR / "curb.png")


if __name__ == "__main__":
    main()
