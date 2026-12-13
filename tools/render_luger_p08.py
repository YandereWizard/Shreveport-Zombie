#!/usr/bin/env python3
"""Luger P08 verification still: silhouette, stats vs other sidearms, upgrade tree."""
from __future__ import annotations

import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.environ.get("SZ_ARTIFACTS", "/opt/cursor/artifacts")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import gen_art  # noqa: E402


def _font(size: int) -> ImageFont.ImageFont:
    for path in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
    ):
        if os.path.isfile(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def _scale_nn(img: Image.Image, factor: int) -> Image.Image:
    return img.resize((img.width * factor, img.height * factor), Image.NEAREST)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    canvas = Image.new("RGB", (1280, 720), (18, 14, 16))
    d = ImageDraw.Draw(canvas)
    title = _font(28)
    body = _font(16)
    small = _font(13)
    d.text((36, 22), "LUGER P08  —  WWII German toggle-lock", font=title, fill=(232, 196, 118))
    d.text(
        (36, 58),
        "Semi-auto  •  8-round mag  •  crisp 1.1° spread  •  240 RPM  •  shared small-weapon aim / reload",
        font=body,
        fill=(180, 168, 140),
    )

    illustrated = os.path.join(ROOT, "assets", "sprites", "weapons", "luger_p08.png")
    if os.path.isfile(illustrated):
        luger = Image.open(illustrated).convert("RGBA")
        luger = luger.resize((380, int(380 * luger.height / max(luger.width, 1))), Image.LANCZOS)
    else:
        luger = _scale_nn(gen_art.draw_luger_icon(), 5)
    pistol = gen_art.draw_pistol_icon()
    revolver = gen_art.draw_revolver_icon()
    panel = Image.new("RGBA", (420, 280), (28, 22, 20, 255))
    pd = ImageDraw.Draw(panel)
    pd.text((16, 10), "Illustrated P08 (chroma-keyed plate)", font=small, fill=(210, 190, 150, 255))
    panel.paste(luger, (20, 36), luger)
    panel.paste(_scale_nn(pistol, 3), (24, 230), _scale_nn(pistol, 3))
    panel.paste(_scale_nn(revolver, 3), (220, 228), _scale_nn(revolver, 3))
    canvas.paste(panel.convert("RGB"), (36, 100))

    stats = [
        ("", "Luger P08", "9mm Pistol", "Revolver"),
        ("Damage", "22", "18", "50"),
        ("Headshot", "x2.6", "x2.4", "x2.15"),
        ("RPM", "240 semi", "180 semi", "80"),
        ("Mag", "8", "12", "6"),
        ("Reload", "1.35s toggle", "1.15s mag", "2.40s cylinder"),
        ("Spread", "1.1°", "3.0°", "1.8°"),
        ("Range", "920", "780", "820"),
    ]
    sx, sy = 480, 100
    d.rectangle((sx, sy, 1244, 430), fill=(28, 22, 20))
    for r, row in enumerate(stats):
        for c, cell in enumerate(row):
            col = (232, 196, 118) if r == 0 or c == 0 else (210, 200, 180)
            d.text((sx + 16 + c * 190, sy + 14 + r * 38), cell, font=body if r == 0 else small, fill=col)

    d.rectangle((36, 450, 1244, 688), fill=(28, 22, 20))
    d.text((52, 464), "Bloons-style branches  (crosspath T1, exclusive capstones)", font=body, fill=(232, 196, 118))
    d.text((52, 502), "ARTILLERY", font=body, fill=(180, 210, 230))
    d.text((52, 528), "T1  Artillery Barrel   —  0.35° spread, 1400 range, 1750 proj, falloff 820 / 0.88", font=small, fill=(200, 190, 170))
    d.text((52, 552), "T2  Precision Toggle  —  x3.8 headshot, instant cranial kill   (15 + 40 XP)", font=small, fill=(200, 190, 170))
    d.text((52, 590), "SNAIL DRUM", font=body, fill=(210, 170, 120))
    d.text((52, 616), "T1  Snail-Drum Mag    —  32-round trommel, 2.05s toggle reload", font=small, fill=(200, 190, 170))
    d.text((52, 640), "T2  Rapid Toggle Fire —  480 RPM automatic lock cycle   (15 + 40 XP)", font=small, fill=(200, 190, 170))
    d.text((52, 666), "Shared: small_weapon idle / fire / reload  •  Weapons bus  •  visible tracers  •  silent distance falloff", font=small, fill=(150, 140, 120))

    dest = os.path.join(OUT, "luger_p08_illustrated_verification.png")
    canvas.save(dest)
    print("wrote", dest)
    # Keep the original filename so the test runner still lands a still in artifacts.
    canvas.save(os.path.join(OUT, "luger_p08_verification.png"))


if __name__ == "__main__":
    main()
