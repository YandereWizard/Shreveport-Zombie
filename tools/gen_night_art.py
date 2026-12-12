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
COUCH_BURG = (112, 48, 44, 255)
COUCH_BURG_DK = (78, 32, 30, 255)
COUCH_OLIVE = (72, 78, 52, 255)
COUCH_OLIVE_DK = (50, 56, 36, 255)
COUCH_BEIGE = (148, 124, 92, 255)
STUFFING = (214, 202, 176, 255)
DRESSER = (92, 62, 40, 255)
DRESSER_LT = (118, 82, 52, 255)
TABLE = (132, 90, 52, 255)
LEG_WOOD = (86, 58, 34, 255)
KNOB = (196, 168, 92, 255)

W, H = 140, 292  # wide enough for couches/dressers; scaled in-game
REF_SCENE = ROOT / "tools" / "refs" / "last_stand_neighborhood.png"
PAD_X, PAD_Y = 240, 120
SCENE_W, SCENE_H = 1280, 720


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


def couch(w: int, h: int, seed: int, smashed: int = 0, color=COUCH_BURG, dark=COUCH_BURG_DK) -> Image.Image:
    """Side-on living-room couch; rotate in compose to overturn it as a wall."""
    img = blank(w, h)
    px = img.load()
    rng = rng_for(seed, 21, smashed)
    grain_rect(px, 3, 8, w - 4, h - 10, color, rng, w, h, "h")
    fill_rect(px, 3, 8, w - 4, 12, dark, w, h)
    # backrest
    grain_rect(px, 3, 2, w - 4, 16, dark, rng, w, h, "h")
    fill_rect(px, 4, 4, w - 5, 7, color, w, h)
    # armrests
    grain_rect(px, 2, 6, 10, h - 14, dark, rng, w, h, "v")
    grain_rect(px, w - 11, 6, w - 3, h - 14, dark, rng, w, h, "v")
    # seat cushions
    cw = max(10, (w - 18) // 2)
    grain_rect(px, 11, 14, 11 + cw - 2, 26, color, rng, w, h, "h")
    grain_rect(px, 12 + cw, 14, w - 12, 26, color, rng, w, h, "h")
    fill_rect(px, 11 + cw, 14, 12 + cw, 26, dark, w, h)
    # skirt
    fill_rect(px, 4, h - 14, w - 5, h - 11, dark, w, h)
    # wooden legs
    for lx in (8, w // 2 - 2, w - 14):
        fill_rect(px, lx, h - 11, lx + 4, h - 3, LEG_WOOD, w, h)
    if smashed >= 1:
        for _ in range(5 + smashed * 4):
            x = rng.randint(6, max(7, w - 8))
            y = rng.randint(6, max(7, h - 12))
            clear_rect(px, x, y, x + rng.randint(2, 6), y + rng.randint(1, 4), w, h)
            if rng.random() < 0.55:
                fill_rect(px, x, y, x + 3, y + 2, STUFFING, w, h)
    if smashed >= 2:
        clear_rect(px, w // 2, 4, w - 4, 18, w, h)
        fill_rect(px, 6, h - 16, 22, h - 6, STUFFING, w, h)
        fill_rect(px, 8, h - 8, 12, h - 2, LEG_WOOD, w, h)
    return outline(img)


def dresser(w: int, h: int, seed: int, smashed: int = 0) -> Image.Image:
    img = blank(w, h)
    px = img.load()
    rng = rng_for(seed, 22, smashed)
    grain_rect(px, 2, 2, w - 3, h - 4, DRESSER, rng, w, h, "v")
    fill_rect(px, 3, 3, 6, h - 5, DRESSER_LT, w, h)
    fill_rect(px, 2, 2, w - 3, 6, WOOD_DK, w, h)
    drawers = max(3, min(5, h // 16))
    gap = (h - 14) // drawers
    for i in range(drawers):
        y0 = 8 + i * gap
        y1 = y0 + gap - 4
        fill_rect(px, 7, y0, w - 8, y1, WOOD_DK, w, h)
        grain_rect(px, 8, y0 + 1, w - 9, y1 - 1, DRESSER_LT, rng, w, h, "h")
        put(px, w // 2, y0 + (y1 - y0) // 2, KNOB, w, h)
        put(px, w // 2 + 1, y0 + (y1 - y0) // 2, METAL_LT, w, h)
        if smashed >= 1 and i == drawers - 1:
            # hanging drawer
            fill_rect(px, w - 6, y0 + 4, w - 1, y1 + 8, DRESSER_LT, w, h)
            grain_rect(px, w - 5, y0 + 5, w - 2, y1 + 6, WOOD_LT, rng, w, h, "h")
    if smashed >= 1:
        for _ in range(4 + smashed * 3):
            x = rng.randint(4, max(5, w - 6))
            y = rng.randint(8, max(9, h - 8))
            clear_rect(px, x, y, x + rng.randint(1, 3), y + rng.randint(1, 4), w, h)
    if smashed >= 2:
        clear_rect(px, 4, 8, w // 2, 8 + gap, w, h)
        fill_rect(px, 6, h - 10, w - 10, h - 4, SPLINT, w, h)
    return outline(img)


def table_side(w: int, h: int, seed: int, smashed: int = 0) -> Image.Image:
    """Dining table turned on its side so the top becomes a vertical panel."""
    img = blank(w, h)
    px = img.load()
    rng = rng_for(seed, 23, smashed)
    top_w = max(14, int(w * 0.55))
    grain_rect(px, 2, 3, 2 + top_w, h - 4, TABLE, rng, w, h, "v")
    fill_rect(px, 2, 3, 5, h - 4, WOOD_LT, w, h)
    fill_rect(px, 2 + top_w - 3, 3, 2 + top_w, h - 4, WOOD_DK, w, h)
    # apron
    fill_rect(px, 2 + top_w, 6, 2 + top_w + 3, h - 8, WOOD_DK, w, h)
    # four legs sticking toward the defender side
    ys = (8, 8 + (h - 20) // 3, 8 + 2 * (h - 20) // 3, h - 14)
    for yi, ly in enumerate(ys):
        x1 = w - 3 if smashed < 2 or yi < 2 else 2 + top_w + 8
        grain_rect(px, 2 + top_w + 2, ly, x1, ly + 4, LEG_WOOD, rng, w, h, "h")
    if smashed >= 1:
        splinters(img, rng, 6, 8, h - 8)
        clear_rect(px, 6, h // 2, 10, h - 10, w, h)
    return outline(img)


def make_prop(kind: str, index: int, x: int, y: int, cw: int, ch: int, smashed: int) -> Image.Image:
    seed = index * 17 + x + y
    if kind == "couch_b":
        return couch(cw, ch, seed, smashed, COUCH_BURG, COUCH_BURG_DK)
    if kind == "couch_o":
        return couch(cw, ch, seed, smashed, COUCH_OLIVE, COUCH_OLIVE_DK)
    if kind == "couch_g":
        return couch(cw, ch, seed, smashed, COUCH_BEIGE, WOOD_DK)
    if kind == "dresser":
        return dresser(cw, ch, seed, smashed)
    if kind == "table":
        return table_side(cw, ch, seed, smashed)
    if kind == "card":
        return cardboard(cw, ch, seed, smashed)
    if kind == "crate":
        return crate(cw, ch, seed, smashed)
    if kind == "wood":
        return wood_chair(seed, smashed)
    return folding_chair(seed, smashed)


def compose_section(index: int, stage: int) -> Image.Image:
    """Household furniture wall. stage 1 intact, 2 damaged, 3 collapsing, 0 rubble/gap."""
    img = blank()
    rng = rng_for(index, stage, 9)
    smashed = 0 if stage <= 1 else (1 if stage == 2 else 2)
    tilt = 0.0 if stage <= 1 else (12.0 if stage == 2 else 24.0)
    # kind, x, y, w, h, angle  — stacked to fill the vertical lane
    layouts = [
        # 0: overturned burgundy couch, dresser, chairs, moving boxes
        [
            ("couch_b", 8, 208, 118, 58, 88),
            ("couch_b", 22, 168, 100, 48, 92),
            ("dresser", 18, 92, 70, 90, -2),
            ("wood", 4, 118, 0, 0, 8),
            ("card", 84, 108, 50, 48, 6),
            ("table", 6, 18, 44, 80, 4),
            ("card", 52, 4, 72, 50, -3),
            ("fold", 100, 36, 0, 0, -12),
        ],
        # 1: olive couch + dining table on its side + boxes
        [
            ("couch_o", 4, 214, 122, 56, -86),
            ("table", 10, 96, 48, 100, 3),
            ("wood", 58, 118, 0, 0, -6),
            ("card", 86, 96, 48, 52, 8),
            ("dresser", 22, 18, 64, 84, 2),
            ("card", 86, 22, 48, 44, -4),
            ("card", 8, 4, 56, 40, 5),
        ],
        # 2: beige couch, dresser, stacked chairs and boxes
        [
            ("couch_g", 6, 210, 120, 54, 92),
            ("wood", 2, 148, 0, 0, 10),
            ("wood", 40, 140, 0, 0, -8),
            ("dresser", 14, 56, 72, 90, -3),
            ("card", 82, 64, 52, 52, 5),
            ("card", 16, 4, 78, 54, -2),
            ("fold", 100, 8, 0, 0, 14),
            ("table", 96, 150, 40, 64, -8),
        ],
        # 3: two dressers, table, chairs, cardboard cap
        [
            ("dresser", 10, 196, 78, 90, 1),
            ("table", 82, 168, 46, 96, -6),
            ("couch_b", 6, 112, 112, 52, -90),
            ("wood", 2, 64, 0, 0, 12),
            ("card", 44, 56, 58, 52, 4),
            ("card", 14, 4, 72, 52, -3),
            ("fold", 96, 12, 0, 0, -10),
            ("dresser", 88, 64, 46, 60, 6),
        ],
    ]
    items = layouts[index % 4]
    if stage == 0:
        shadow_blob(img, 70, 276, 46, 10)
        for _ in range(10):
            piece = cardboard(rng.randint(12, 24), rng.randint(8, 16), rng.randint(0, 99), 2)
            paste(img, piece, (rng.randint(6, 110), rng.randint(242, 278)), rng.uniform(-40, 40))
        for _ in range(4):
            ch = wood_chair(rng.randint(0, 9), 2)
            ch = ch.resize((max(12, ch.width // 2), max(10, ch.height // 3)), Image.NEAREST)
            paste(img, ch, (rng.randint(8, 100), rng.randint(248, 276)), rng.uniform(-50, 50))
        for _ in range(3):
            bit = couch(rng.randint(22, 36), rng.randint(10, 16), rng.randint(0, 9), 2)
            paste(img, bit, (rng.randint(8, 90), rng.randint(250, 276)), rng.uniform(-30, 30))
        splinters(img, rng, 20, 230, 286)
        px = img.load()
        for y in range(18, 242):
            for x in range(40, 100):
                r, g, b, a = px[x, y]
                if a:
                    px[x, y] = (r, g, b, min(a, 28))
        return outline(img)

    shadow_blob(img, 70, 280, 42, 9)
    drop = 0 if stage == 1 else (12 if stage == 2 else 30)
    for kind, x, y, cw, ch, ang0 in items:
        ang = ang0 + (tilt * (1 if (x + y) % 2 == 0 else -1))
        yy = y + drop
        prop = make_prop(kind, index, x, y, max(8, cw), max(8, ch), smashed)
        paste(img, prop, (x, yy), ang)
    if stage >= 2:
        splinters(img, rng, 12 + stage * 6, 36, 280)
        stuffing = blank()
        d = ImageDraw.Draw(stuffing)
        for _ in range(6):
            sx = rng.randint(16, 110)
            sy = rng.randint(40, 260)
            d.ellipse([sx, sy, sx + rng.randint(4, 10), sy + rng.randint(3, 7)], fill=STUFFING)
        img.alpha_composite(stuffing)
    if stage == 3:
        for _ in range(3):
            piece = dresser(rng.randint(18, 30), rng.randint(12, 20), rng.randint(0, 40), 2)
            paste(img, piece, (rng.randint(10, 90), rng.randint(220, 262)), rng.uniform(-30, 30))
    shade_bottom(img, 22 if stage == 1 else 30)
    return img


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
        tw, th = 96, max(8, int(sh - 2))
        spr = spr.resize((tw, th), Image.NEAREST)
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
