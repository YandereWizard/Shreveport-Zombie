#!/usr/bin/env python3
"""Contact sheets covering every survivor variant and key animation states."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SURV = ROOT / "assets/sprites/survivors"
OUT = Path("/opt/cursor/artifacts")
CW = CH = 160

VARIANTS = [
    ("Caleb (PC #1 / Convict)", SURV / "survivor_base_sheet.png"),
    ("Big Mike (PC #2)", SURV / "survivor_mike_sheet.png"),
    ("Dee (rescued NPC)", SURV / "survivor_dee_sheet.png"),
    ("Roland (rescued NPC)", SURV / "survivor_roland_sheet.png"),
]
STATES = [
    ("idle", 0, 0),
    ("walk", 1, 1),
    ("run", 2, 0),
    ("fire", 3, 1),
    ("reload", 4, 1),
    ("hurt", 5, 0),
    ("death", 6, 3),
    ("small idle", 7, 0),
    ("small fire", 8, 0),
    ("melee idle", 10, 0),
    ("melee atk", 11, 2),
]


def font(size: int = 16) -> ImageFont.ImageFont:
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def cell(path: Path, row: int, col: int) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    return im.crop((col * CW, row * CH, (col + 1) * CW, (row + 1) * CH))


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    scale = 2
    pad = 8
    label_h = 22
    title_h = 48
    row_h = CH * scale + label_h + pad
    col_w = CW * scale + pad
    width = pad + len(STATES) * col_w + 8
    height = title_h + len(VARIANTS) * row_h + pad
    canvas = Image.new("RGBA", (width, height), (18, 16, 18, 255))
    draw = ImageDraw.Draw(canvas)
    draw.text(
        (pad, 10),
        "Survivor variants  —  idle / walk / run / fire / reload / hurt / death / small / melee",
        fill=(232, 206, 140, 255),
        font=font(20),
    )
    bg = (42, 38, 40, 255)
    y = title_h
    for name, path in VARIANTS:
        draw.text((pad, y), name, fill=(210, 196, 170, 255), font=font(15))
        y += 18
        x = pad
        for label, row, col in STATES:
            if not path.exists():
                x += col_w
                continue
            fr = cell(path, row, col).resize((CW * scale, CH * scale), Image.NEAREST)
            tile = Image.new("RGBA", fr.size, bg)
            tile.alpha_composite(fr)
            canvas.alpha_composite(tile, (x, y))
            draw.text((x + 4, y + fr.height + 1), label, fill=(170, 160, 148, 255), font=font(11))
            x += col_w
        y += CH * scale + pad + 4
    dest = OUT / "survivor_variants_contact_sheet.png"
    canvas.convert("RGB").save(dest, "PNG")
    print("wrote", dest, canvas.size)

    # Gunless locomotion proof: walk + run for all four, plus unused-cell sample.
    proof = Image.new("RGBA", (pad + 8 * col_w, title_h + 2 * row_h + 40), (18, 16, 18, 255))
    d2 = ImageDraw.Draw(proof)
    d2.text((pad, 10), "Gunless shared walk/run  —  overlay owns the forward arm", fill=(232, 206, 140, 255), font=font(18))
    y = title_h
    for name, path in VARIANTS:
        d2.text((pad, y), name, fill=(210, 196, 170, 255), font=font(14))
        x = pad + 220
        for label, row, col in (("walk 0", 1, 0), ("walk 3", 1, 3), ("run 1", 2, 1), ("run 4", 2, 4)):
            fr = cell(path, row, col).resize((CW * scale, CH * scale), Image.NEAREST)
            tile = Image.new("RGBA", fr.size, bg)
            tile.alpha_composite(fr)
            proof.alpha_composite(tile, (x, y))
            d2.text((x + 4, y + fr.height + 1), label, fill=(170, 160, 148, 255), font=font(11))
            x += col_w
        y += CH * scale + pad + 18
    dest2 = OUT / "survivor_gunless_locomotion.png"
    proof.convert("RGB").save(dest2, "PNG")
    print("wrote", dest2, proof.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
