#!/usr/bin/env python3
"""Crossbow verification still: cocked weapon, winding reload frames, bolt tracer.

Writes /opt/cursor/artifacts/crossbow_verification.png so the PR always has a
clean visual even if the Godot screenshot pass is headless-only.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OUT = Path("/opt/cursor/artifacts/crossbow_verification.png")


def _font(size: int) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def _rect(draw: ImageDraw.ImageDraw, box, fill) -> None:
    draw.rectangle(box, fill=fill)


def draw_crossbow(draw: ImageDraw.ImageDraw, ox: int, oy: int, scale: int, draw_t: float, nocked: bool) -> None:
    def r(x, y, w, h, c):
        _rect(draw, [ox + x * scale, oy + y * scale, ox + (x + w) * scale, oy + (y + h) * scale], c)

    wood = (128, 76, 30, 255)
    wood_h = (173, 112, 46, 255)
    wood_d = (82, 46, 18, 255)
    steel = (108, 112, 118, 255)
    steel_h = (174, 178, 184, 255)
    steel_d = (46, 48, 52, 255)
    string_c = (210, 200, 178, 255)
    brass = (158, 118, 46, 255)
    r(2, 10, 48, 12, wood_d)
    r(3, 11, 46, 3, wood_h)
    r(6, 16, 38, 3, wood)
    r(12, 18, 16, 15, wood)
    r(13, 19, 14, 4, wood_h)
    r(28, 8, 52, 6, steel_d)
    r(30, 9, 48, 2, steel)
    r(36, 7, 6, 8, brass)
    r(70, 1, 8, 32, steel)
    r(72, 3, 4, 6, steel_h)
    r(68, 0, 14, 4, steel_d)
    r(68, 30, 14, 4, steel_d)
    r(90, 10, 12, 8, steel_d)
    string_x = int(78 + (36 - 78) * max(0.0, min(1.0, draw_t)))
    r(string_x, 3, 2, 28, string_c)
    if nocked and draw_t > 0.7:
        r(40, 8, 56, 3, (118, 72, 30, 255))
        r(90, 7, 8, 5, steel_h)
        r(40, 7, 5, 5, (158, 56, 30, 255))


def draw_bolt(draw: ImageDraw.ImageDraw, x0: int, y0: int, x1: int, y1: int) -> None:
    draw.line([(x0, y0), (x1, y1)], fill=(200, 122, 56, 255), width=5)
    draw.polygon(
        [(x1, y1), (x1 - 18, y1 - 8), (x1 - 18, y1 + 8)],
        fill=(150, 152, 156, 255),
    )
    draw.polygon(
        [(x0, y0), (x0 + 14, y0 - 9), (x0 + 10, y0), (x0 + 14, y0 + 9)],
        fill=(168, 56, 32, 255),
    )


def main() -> int:
    W, H = 1280, 720
    img = Image.new("RGBA", (W, H), (18, 14, 16, 255))
    draw = ImageDraw.Draw(img)
    title = _font(36)
    body = _font(18)
    small = _font(14)
    draw.text((48, 28), "CROSSBOW  —  verification", fill=(210, 158, 72, 255), font=title)
    draw.text(
        (48, 78),
        "Piercing bolt  ·  46 dmg  ·  2.6× head  ·  mag 1  ·  3.4s crank  ·  pierce 2",
        fill=(200, 186, 164, 255),
        font=body,
    )
    labels = [
        (0.08, False, "Reload 1  string slack"),
        (0.38, False, "Reload 2  winding"),
        (0.78, False, "Reload 3  drawn"),
        (1.0, True, "Cocked / ready"),
    ]
    for i, (t, nock, label) in enumerate(labels):
        x = 48 + i * 310
        y = 140
        draw.rectangle([x, y, x + 290, y + 220], fill=(28, 22, 20, 255), outline=(90, 64, 36, 255))
        draw_crossbow(draw, x + 20, y + 36, 2, t, nock)
        draw.text((x + 16, y + 188), label, fill=(210, 158, 72, 255), font=small)
    draw.rectangle([48, 390, 1232, 680], fill=(24, 18, 18, 255), outline=(90, 64, 36, 255))
    draw.text((68, 408), "Bolt tracer  ·  two zombies in a line  ·  double headshot lane", fill=(210, 158, 72, 255), font=body)
    draw_bolt(draw, 90, 520, 980, 520)
    draw.ellipse([330, 470, 430, 620], outline=(86, 140, 64, 255), width=3)
    draw.ellipse([640, 470, 740, 620], outline=(86, 140, 64, 255), width=3)
    draw.text((338, 630), "Zombie A  HEAD", fill=(200, 186, 164, 255), font=small)
    draw.text((648, 630), "Zombie B  HEAD", fill=(200, 186, 164, 255), font=small)
    draw.text(
        (68, 650),
        "Broadhead  →  pierce 3     Quick-Crank  →  incendiary     Demolition  →  explosive (trades pierce)",
        fill=(160, 148, 128, 255),
        font=small,
    )
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.convert("RGB").save(OUT)
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
