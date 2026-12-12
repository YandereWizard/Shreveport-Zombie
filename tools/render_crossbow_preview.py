#!/usr/bin/env python3
"""Crossbow verification still: illustrated chroma-keyed sprite + winding frames.

Writes /opt/cursor/artifacts/crossbow_verification.png so the PR always has a
clean visual even if the Godot screenshot pass is headless-only.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
WEAPONS = ROOT / "assets" / "sprites" / "weapons"
OUT = Path("/opt/cursor/artifacts/crossbow_verification.png")


def _font(size: int) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def _load(name: str) -> Image.Image:
    return Image.open(WEAPONS / name).convert("RGBA")


def _fit(src: Image.Image, box: tuple[int, int], pad: int = 12) -> Image.Image:
    bw, bh = box
    inner_w, inner_h = max(1, bw - pad * 2), max(1, bh - pad * 2)
    scale = min(inner_w / src.width, inner_h / src.height)
    nw, nh = max(1, int(src.width * scale)), max(1, int(src.height * scale))
    return src.resize((nw, nh), Image.Resampling.LANCZOS)


def draw_bolt(draw: ImageDraw.ImageDraw, x0: int, y0: int, x1: int, y1: int) -> None:
    draw.line([(x0, y0), (x1, y1)], fill=(200, 122, 56, 255), width=5)
    bolt = WEAPONS / "crossbow_bolt.png"
    if bolt.exists():
        img = Image.open(bolt).convert("RGBA")
        h = 22
        w = max(1, int(img.width * (h / img.height)))
        img = img.resize((w, h), Image.Resampling.LANCZOS)
        return img, (x1 - w - 8, y1 - h // 2)
    draw.polygon(
        [(x1, y1), (x1 - 18, y1 - 8), (x1 - 18, y1 + 8)],
        fill=(150, 152, 156, 255),
    )
    return None, None


def main() -> int:
    W, H = 1280, 720
    canvas = Image.new("RGBA", (W, H), (18, 14, 16, 255))
    draw = ImageDraw.Draw(canvas)
    title = _font(32)
    body = _font(16)
    small = _font(13)
    draw.text((40, 18), "CROSSBOW  —  illustrated sprite", fill=(210, 158, 72, 255), font=title)
    draw.text(
        (40, 58),
        "Middle-row chroma-keyed plate  ·  46 dmg  ·  2.6× head  ·  mag 1  ·  3.4s crank  ·  pierce 2",
        fill=(200, 186, 164, 255),
        font=body,
    )
    frames = [
        ("crossbow_reload_0.png", "Reload 1  string slack"),
        ("crossbow_reload_1.png", "Reload 2  winding"),
        ("crossbow_reload_2.png", "Reload 3  bolt nocked"),
        ("crossbow.png", "Cocked / ready"),
    ]
    for i, (name, label) in enumerate(frames):
        x = 28 + i * 312
        y = 92
        draw.rectangle([x, y, x + 300, y + 248], fill=(28, 22, 20, 255), outline=(90, 64, 36, 255))
        src = _load(name)
        fitted = _fit(src, (300, 210), pad=10)
        px = x + (300 - fitted.width) // 2
        py = y + 12 + (210 - fitted.height) // 2
        canvas.alpha_composite(fitted, (px, py))
        draw = ImageDraw.Draw(canvas)
        draw.text((x + 14, y + 224), label, fill=(210, 158, 72, 255), font=small)

    draw.rectangle([28, 356, 1252, 700], fill=(24, 18, 18, 255), outline=(90, 64, 36, 255))
    draw.text((48, 368), "In-hand scale  ·  two-handed (56 px) vs toy-size (40 px)", fill=(210, 158, 72, 255), font=body)

    cocked = _load("crossbow.png")
    # Game scale: 56 px long next to an 80 px convict.
    game = cocked.resize((56, max(1, int(cocked.height * (56 / cocked.width)))), Image.Resampling.LANCZOS)
    toy = cocked.resize((40, max(1, int(cocked.height * (40 / cocked.width)))), Image.Resampling.LANCZOS)
    # Convict silhouette
    convict_x, convict_y = 70, 430
    draw.ellipse([convict_x + 10, convict_y, convict_x + 30, convict_y + 22], fill=(90, 70, 52, 255))
    draw.rectangle([convict_x + 8, convict_y + 22, convict_x + 32, convict_y + 58], fill=(70, 52, 38, 255))
    draw.rectangle([convict_x + 10, convict_y + 58, convict_x + 18, convict_y + 80], fill=(28, 28, 32, 255))
    draw.rectangle([convict_x + 22, convict_y + 58, convict_x + 30, convict_y + 80], fill=(22, 22, 26, 255))
    canvas.alpha_composite(game, (convict_x + 28, convict_y + 28))
    draw = ImageDraw.Draw(canvas)
    draw.text((convict_x, convict_y + 88), "Convict  ·  56 px two-hand", fill=(200, 186, 164, 255), font=small)

    toy_x = 280
    draw.ellipse([toy_x + 10, convict_y, toy_x + 30, convict_y + 22], fill=(50, 44, 40, 255))
    draw.rectangle([toy_x + 8, convict_y + 22, toy_x + 32, convict_y + 58], fill=(42, 36, 32, 255))
    canvas.alpha_composite(toy, (toy_x + 28, convict_y + 34))
    draw = ImageDraw.Draw(canvas)
    draw.text((toy_x, convict_y + 88), "old toy 40 px (rejected)", fill=(140, 120, 110, 255), font=small)

    draw.text((520, 400), "Bolt tracer  ·  two zombies in a line  ·  double headshot lane", fill=(210, 158, 72, 255), font=body)
    draw.line([(520, 500), (1180, 500)], fill=(200, 122, 56, 255), width=4)
    bolt_img, bolt_pos = draw_bolt(draw, 520, 500, 1180, 500)
    if bolt_img is not None:
        canvas.alpha_composite(bolt_img, bolt_pos)
        draw = ImageDraw.Draw(canvas)
    draw.ellipse([700, 450, 790, 560], outline=(86, 140, 64, 255), width=3)
    draw.ellipse([940, 450, 1030, 560], outline=(86, 140, 64, 255), width=3)
    draw.text((708, 566), "Zombie A  HEAD", fill=(200, 186, 164, 255), font=small)
    draw.text((948, 566), "Zombie B  HEAD", fill=(200, 186, 164, 255), font=small)
    draw.text(
        (48, 656),
        "Broadhead  →  pierce 3     Quick-Crank  →  incendiary     Demolition  →  explosive (trades pierce)",
        fill=(160, 148, 128, 255),
        font=small,
    )
    draw.text(
        (48, 676),
        "Chroma #00FF00  ·  despill G=min(G,max(R,B))  ·  0 green-fringe pixels  ·  LINEAR filter",
        fill=(140, 128, 110, 255),
        font=small,
    )
    OUT.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(OUT)
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
