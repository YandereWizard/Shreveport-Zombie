#!/usr/bin/env python3
"""Pistol verification still: illustrated sprite + unique reload keyframes."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
WEAPONS = ROOT / "assets" / "sprites" / "weapons"
OUT = Path("/opt/cursor/artifacts/pistol_reload_verification.png")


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


def main() -> int:
    W, H = 1280, 720
    canvas = Image.new("RGBA", (W, H), (18, 14, 16, 255))
    draw = ImageDraw.Draw(canvas)
    title = _font(30)
    body = _font(16)
    small = _font(14)
    draw.text((40, 18), "PISTOL  —  unique reload", fill=(210, 158, 72, 255), font=title)
    draw.text(
        (40, 56),
        "Bold-ink 9mm  ·  mag release  ·  mag slap  ·  slide rack  ·  unique reload_pistol.wav",
        fill=(200, 186, 164, 255),
        font=body,
    )
    frames = [
        ("pistol.png", "Aim / seated mag"),
        ("pistol_reload_0.png", "Mag out  (release)"),
        ("pistol_reload_1.png", "Mag falling"),
        ("pistol_reload_2.png", "Mag in  (slap)"),
        ("pistol_reload_3.png", "Slide rack"),
    ]
    for i, (name, label) in enumerate(frames):
        x = 18 + i * 252
        y = 100
        draw.rectangle([x, y, x + 240, y + 520], fill=(28, 22, 20, 255), outline=(90, 64, 36, 255))
        src = _load(name)
        fitted = _fit(src, (240, 460), pad=8)
        px = x + (240 - fitted.width) // 2
        py = y + 8 + (460 - fitted.height) // 2
        canvas.alpha_composite(fitted, (px, py))
        draw.text((x + 12, y + 478), label, fill=(220, 204, 176, 255), font=small)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(OUT)
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
