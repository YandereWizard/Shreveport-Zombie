#!/usr/bin/env python3
"""Composite idle body + matching aim-arm for every survivor.

Proves the shared overlay pipeline: same 96×56 sleeve, pivot (72, 24),
palm (34, 25), ARM_OVERLAY_SCALE 0.60, per-character shirt/skin. Writes
a contact sheet under /opt/cursor/artifacts.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SURV = ROOT / "assets" / "sprites" / "survivors"
OUT = Path("/opt/cursor/artifacts")
CW = CH = 160
ARM_W, ARM_H = 96, 56
PIVOT = (72, 24)
# Matches SurvivorAnimationLibrary.ARM_OVERLAY_SCALE — human-arm thickness.
OVERLAY = 0.60
SHOULDER = (86, 54)

CHARACTERS = [
    ("Caleb / Convict", SURV / "survivor_base_sheet.png", SURV / "caleb_arm_small.png"),
    ("Big Mike", SURV / "survivor_mike_sheet.png", SURV / "mike_arm_small.png"),
    ("Dee", SURV / "survivor_dee_sheet.png", SURV / "dee_arm_small.png"),
    ("Roland", SURV / "survivor_roland_sheet.png", SURV / "roland_arm_small.png"),
]


def _font(size: int):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", size)
    except OSError:
        try:
            return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
        except OSError:
            return ImageFont.load_default()


def idle_cell(path: Path) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    return im.crop((0, 0, CW, CH))


def composite(body_path: Path, arm_path: Path) -> Image.Image:
    body = idle_cell(body_path)
    canvas = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
    canvas.alpha_composite(body, (0, 0))
    if arm_path.exists():
        arm = Image.open(arm_path).convert("RGBA")
        sw = max(1, int(round(arm.size[0] * OVERLAY)))
        sh = max(1, int(round(arm.size[1] * OVERLAY)))
        arm = arm.resize((sw, sh), Image.Resampling.NEAREST)
        px = int(round(PIVOT[0] * OVERLAY))
        py = int(round(PIVOT[1] * OVERLAY))
        sx, sy = SHOULDER[0] - px, SHOULDER[1] - py
        canvas.alpha_composite(arm, (sx, sy))
    return canvas


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    scale = 3
    pad, header, label_h = 18, 56, 28
    col_w = CW * scale + pad
    canvas = Image.new(
        "RGBA",
        (pad + 4 * col_w, header + CH * scale + label_h + pad),
        (16, 12, 14, 255),
    )
    draw = ImageDraw.Draw(canvas)
    title = _font(22)
    label = _font(16)
    draw.text(
        (pad, 14),
        "Shared aim-arm pipeline  —  0.60× human sleeve, guns on actor scale",
        fill=(230, 204, 140, 255),
        font=title,
    )
    for i, (name, sheet, arm) in enumerate(CHARACTERS):
        if not sheet.exists():
            continue
        spr = composite(sheet, arm).resize((CW * scale, CH * scale), Image.Resampling.NEAREST)
        x = pad + i * col_w
        y = header
        bg = Image.new("RGBA", (CW * scale, CH * scale), (28, 22, 20, 255))
        canvas.alpha_composite(bg, (x, y))
        canvas.alpha_composite(spr, (x, y))
        draw.text((x, y + CH * scale + 6), name, fill=(220, 210, 190, 255), font=label)
        dest = OUT / f"character_arm_{name.split()[0].lower().replace('/', '_')}.png"
        spr.convert("RGB").save(dest)
        print("wrote", dest)
    out = OUT / "character_arm_pipeline_verify.png"
    canvas.convert("RGB").save(out)
    print("wrote", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
