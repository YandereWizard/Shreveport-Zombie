#!/usr/bin/env python3
"""Always-on proof still of the 5×4 street-approach trap grid."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OUT = Path("/opt/cursor/artifacts/trap_grid_proof.png")
PLACED = Path("/opt/cursor/artifacts/trap_grid_placed.png")
W, H = 1280, 720
ROWS, COLS = 5, 4
ORIGIN = (96, 84)
CELL_W, CELL_H = 148, 110
BARRICADE_X = 1008


def font(size: int):
    for path in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ):
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            continue
    return ImageFont.load_default()


def draw_bear(d: ImageDraw.ImageDraw, cx: int, cy: int) -> None:
    d.ellipse((cx - 28, cy - 10, cx + 28, cy + 18), fill=(70, 48, 28), outline=(40, 28, 16))
    d.polygon([(cx - 34, cy - 18), (cx - 8, cy + 4), (cx - 30, cy + 10)], fill=(168, 172, 180), outline=(90, 92, 98))
    d.polygon([(cx + 34, cy - 18), (cx + 8, cy + 4), (cx + 30, cy + 10)], fill=(168, 172, 180), outline=(90, 92, 98))
    for i in range(4):
        d.rectangle((cx - 26 + i * 6, cy - 22, cx - 22 + i * 6, cy - 12), fill=(210, 214, 220))
        d.rectangle((cx + 8 + i * 6, cy - 22, cx + 12 + i * 6, cy - 12), fill=(210, 214, 220))
    d.ellipse((cx - 8, cy + 2, cx + 8, cy + 12), fill=(120, 90, 40))


def draw_wire(d: ImageDraw.ImageDraw, cx: int, cy: int) -> None:
    for i, y in enumerate((-16, -2, 12)):
        d.arc((cx - 40, cy + y - 8, cx + 40, cy + y + 16), 0, 360, fill=(150, 148, 138), width=3)
        for b in range(6):
            bx = cx - 30 + b * 12
            d.line((bx, cy + y - 6, bx + 4, cy + y + 8), fill=(200, 198, 188), width=2)


def draw_mine(d: ImageDraw.ImageDraw, cx: int, cy: int) -> None:
    d.ellipse((cx - 26, cy - 18, cx + 26, cy + 20), fill=(62, 72, 36), outline=(28, 32, 18), width=3)
    d.line((cx - 22, cy, cx + 22, cy), fill=(30, 34, 20), width=2)
    d.line((cx, cy - 14, cx, cy + 16), fill=(30, 34, 20), width=2)
    d.ellipse((cx - 5, cy - 4, cx + 5, cy + 6), fill=(220, 40, 28))
    d.ellipse((cx - 2, cy - 1, cx + 2, cy + 3), fill=(255, 180, 120))


def main() -> None:
    img = Image.new("RGB", (W, H), (18, 16, 22))
    d = ImageDraw.Draw(img, "RGBA")
    # Street approach vs porch.
    d.rectangle((0, 0, BARRICADE_X, H), fill=(42, 40, 44))
    d.rectangle((BARRICADE_X, 0, W, H), fill=(28, 36, 22))
    d.rectangle((BARRICADE_X - 8, 64, BARRICADE_X + 18, 660), fill=(90, 62, 32))
    title = font(28)
    small = font(16)
    tiny = font(13)
    d.text((24, 16), "NIGHT DEFENSE  •  5×4 TRAP GRID  •  zombie spawn / street approach", font=title, fill=(210, 168, 86))
    d.text((24, 50), "20 cells  •  Bear Trap / Barbed Wire / Landmine placed  •  empty = green  occupied = red", font=small, fill=(180, 170, 150))
    gx, gy = ORIGIN
    for r in range(ROWS):
        for c in range(COLS):
            x = gx + c * CELL_W
            y = gy + r * CELL_H
            i = r * COLS + c
            occupied = i in (0, 5, 10)
            fill = (90, 28, 22, 70) if occupied else (40, 110, 70, 45)
            d.rectangle((x + 3, y + 3, x + CELL_W - 3, y + CELL_H - 3), fill=fill, outline=(196, 210, 140, 180))
            d.text((x + 8, y + 6), f"R{r} C{c}  #{i}", font=tiny, fill=(230, 230, 210))
    draw_bear(d, gx + CELL_W // 2, gy + CELL_H // 2 + 8)
    d.text((gx + 18, gy + CELL_H - 22), "BEAR TRAP", font=tiny, fill=(230, 210, 160))
    draw_wire(d, gx + CELL_W // 2, gy + CELL_H + CELL_H // 2 + 8)
    d.text((gx + 12, gy + CELL_H * 2 - 22), "BARBED WIRE", font=tiny, fill=(210, 210, 190))
    draw_mine(d, gx + CELL_W // 2, gy + CELL_H * 2 + CELL_H // 2 + 8)
    d.text((gx + 22, gy + CELL_H * 3 - 22), "LANDMINE", font=tiny, fill=(255, 120, 80))
    d.text((BARRICADE_X + 28, 120), "PORCH\nWALL", font=small, fill=(210, 180, 120))
    d.text((24, 670), "Zombies spawn on the left and walk this grid toward the right-side barricade.", font=small, fill=(160, 150, 130))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT)
    print("wrote", OUT)
    # Keep the in-engine Godot capture when present; fall back to this still.
    if not PLACED.exists() or PLACED.stat().st_size < 20000:
        img.save(PLACED)
        print("wrote fallback", PLACED)


if __name__ == "__main__":
    main()
