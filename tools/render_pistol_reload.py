#!/usr/bin/env python3
"""Paint a Last Stand-style compact 9mm plus four unique reload frames.

Bold black ink outlines, grit, limited steel/walnut palette — same language
as the Convict overlay arm. Frames:

  pistol.png            seated mag, slide closed (aim / fire)
  pistol_reload_0.png   mag release — magazine dropping from the well
  pistol_reload_1.png   mag out    — empty well, spent mag falling
  pistol_reload_2.png   mag in     — fresh magazine slapped home
  pistol_reload_3.png   slide rack — slide locked back, port open
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "assets" / "sprites" / "weapons"
ART_DIR = ROOT / "art" / "weapons"
SPEC_PATH = OUT_DIR / "pistol_spec.json"
ON_SCREEN_LENGTH = 30.0

# Extra room aft of the slide (rack) and below the grip (mag drop).
W, H = 700, 640
GRIP = (168.0, 228.0)
BARREL_TIP = (638.0, 92.0)

INK = (6, 4, 3, 255)
STEEL = (78, 82, 88, 255)
STEEL_H = (176, 180, 186, 255)
STEEL_M = (112, 116, 122, 255)
STEEL_D = (36, 38, 42, 255)
SLIDE = (64, 68, 74, 255)
BLUE = (40, 46, 54, 255)
PORT = (14, 12, 12, 255)
GRIP_C = (86, 50, 24, 255)
GRIP_H = (122, 74, 36, 255)
GRIP_D = (52, 28, 14, 255)
POLY = (34, 36, 38, 255)
BRASS = (186, 138, 52, 255)


def _rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def blank(w: int = W, h: int = H) -> Image.Image:
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def draw_poly(im: Image.Image, pts: list[tuple[float, float]], fill) -> None:
    d = ImageDraw.Draw(im)
    d.polygon([(int(round(x)), int(round(y))) for x, y in pts], fill=fill)


def draw_rect(im: Image.Image, x0: float, y0: float, x1: float, y1: float, fill) -> None:
    d = ImageDraw.Draw(im)
    d.rectangle([int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))], fill=fill)


def draw_ellipse(im: Image.Image, box, fill) -> None:
    d = ImageDraw.Draw(im)
    d.ellipse([int(round(v)) for v in box], fill=fill)


def punch_poly(im: Image.Image, pts: list[tuple[float, float]]) -> None:
    """Erase a polygon so the trigger-guard interior is a true hole."""
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).polygon(
        [(int(round(x)), int(round(y))) for x, y in pts], fill=255
    )
    rgba = np.array(im)
    rgba[np.array(mask) > 0] = 0
    im.paste(Image.fromarray(rgba, "RGBA"))


def ink_outline(rgba: np.ndarray, radius: int = 6) -> np.ndarray:
    """Dilate opaque pixels and fill the ring with bold Last Stand ink."""
    a = rgba[:, :, 3] > 16
    dil = a.copy()
    for _ in range(radius):
        dil = (
            dil
            | np.roll(dil, 1, 0)
            | np.roll(dil, -1, 0)
            | np.roll(dil, 1, 1)
            | np.roll(dil, -1, 1)
        )
    # Second pass: slightly round the corners.
    dil2 = dil.copy()
    dil2 = (
        dil2
        | np.roll(dil2, 1, 0)
        | np.roll(dil2, -1, 0)
        | np.roll(dil2, 1, 1)
        | np.roll(dil2, -1, 1)
    )
    ring = dil2 & (~a)
    out = rgba.copy()
    out[ring] = np.array(INK, dtype=np.uint8)
    return out


def grit(rgba: np.ndarray, seed: int = 9) -> np.ndarray:
    rng = _rng(seed)
    a = rgba[:, :, 3] > 16
    n = rng.normal(0.0, 8.5, rgba.shape[:2])
    grain = rng.integers(0, 22, rgba.shape[:2]) - 11
    out = rgba.astype(np.int16)
    for c in range(3):
        out[:, :, c] = np.clip(out[:, :, c] + n + grain, 0, 255)
    out[~a] = 0
    return out.astype(np.uint8)


def clip_to_poly(src: Image.Image, pts: list[tuple[float, float]]) -> Image.Image:
    mask = Image.new("L", src.size, 0)
    ImageDraw.Draw(mask).polygon(
        [(int(round(x)), int(round(y))) for x, y in pts], fill=255
    )
    out = Image.new("RGBA", src.size, (0, 0, 0, 0))
    out.paste(src, (0, 0), mask)
    return out


GRIP_PTS = [
    (128, 140),
    (214, 140),
    (236, 178),
    (228, 292),
    (208, 338),
    (112, 344),
    (88, 312),
    (96, 222),
    (114, 164),
]


def mag_sprite(loaded: bool = True) -> Image.Image:
    """Double-stack 9mm magazine, floorplate at the bottom.

    Oversized vs a real stick so the drop/slap reads at Airline Dr. scale.
    """
    mw, mh = 96, 220
    mag = Image.new("RGBA", (mw, mh), (0, 0, 0, 0))
    body = [
        (16, 2),
        (72, 2),
        (82, 22),
        (82, 176),
        (88, 192),
        (84, 214),
        (12, 214),
        (6, 192),
        (14, 176),
        (14, 22),
    ]
    draw_poly(mag, body, POLY)
    draw_rect(mag, 22, 12, 70, 176, STEEL_D)
    draw_rect(mag, 26, 16, 66, 40, STEEL_M if loaded else PORT)
    for y in (48, 78, 108, 138):
        draw_ellipse(mag, (36, y, 60, y + 20), PORT)
        if loaded and y < 130:
            draw_ellipse(mag, (40, y + 5, 56, y + 16), BRASS)
    draw_rect(mag, 6, 188, 90, 216, STEEL)
    draw_rect(mag, 14, 192, 82, 202, STEEL_H)
    draw_rect(mag, 18, 206, 78, 212, STEEL_D)
    arr = ink_outline(np.array(mag), radius=4)
    arr = grit(arr, seed=21)
    return Image.fromarray(arr, "RGBA")


def draw_pistol_body(im: Image.Image, slide_dx: float = 0.0, mag_seated: bool = True) -> None:
    """Side-view compact 9mm, pointing right. slide_dx < 0 racks the slide aft."""
    sx = slide_dx

    # Frame / dust cover under the slide.
    draw_poly(
        im,
        [
            (138, 124),
            (454, 124),
            (462, 136),
            (454, 150),
            (232, 150),
            (218, 176),
            (150, 176),
            (138, 150),
        ],
        STEEL_D,
    )
    draw_rect(im, 232, 126, 450, 144, STEEL)

    # Trigger guard — open oval, ink then punch.
    draw_poly(
        im,
        [
            (186, 146),
            (286, 146),
            (298, 160),
            (294, 210),
            (266, 226),
            (194, 220),
            (174, 188),
            (174, 158),
        ],
        INK,
    )
    punch_poly(
        im,
        [
            (196, 158),
            (274, 158),
            (282, 168),
            (278, 200),
            (258, 210),
            (204, 206),
            (190, 182),
            (190, 166),
        ],
    )
    # Trigger hanging in the guard.
    draw_poly(im, [(232, 158), (252, 158), (256, 198), (238, 206), (226, 186)], STEEL_D)
    draw_rect(im, 234, 162, 248, 192, STEEL)

    # Polymer / walnut grip.
    draw_poly(im, GRIP_PTS, GRIP_C)
    inner = [
        (138, 150),
        (202, 150),
        (218, 184),
        (210, 278),
        (194, 326),
        (124, 330),
        (106, 300),
        (114, 210),
    ]
    draw_poly(im, inner, GRIP_H)
    hatch = blank()
    hd = ImageDraw.Draw(hatch)
    for i in range(-50, 120, 8):
        hd.line([(100 + i, 148), (100 + i + 40, 340)], fill=(40, 22, 10, 200), width=2)
    for i in range(0, 90, 12):
        hd.line([(110, 160 + i), (220, 168 + i)], fill=(140, 86, 44, 80), width=1)
    im.alpha_composite(clip_to_poly(hatch, GRIP_PTS))
    draw_poly(
        im,
        [(102, 268), (128, 266), (136, 328), (110, 334), (94, 308)],
        GRIP_D,
    )
    d = ImageDraw.Draw(im)
    for i in range(6):
        y = 178 + i * 24
        d.line([(98, y), (118, y + 10)], fill=(22, 12, 8, 230), width=4)

    if not mag_seated:
        # Hollow mag well.
        draw_poly(
            im,
            [
                (138, 188),
                (196, 188),
                (206, 312),
                (146, 318),
                (128, 268),
            ],
            PORT,
        )
        draw_rect(im, 146, 198, 188, 300, (8, 6, 6, 255))
    else:
        # Floorplate peeking from the heel — mag is inside the grip.
        draw_rect(im, 128, 328, 198, 344, STEEL_D)
        draw_rect(im, 134, 332, 192, 340, STEEL)

    # Mag release nub on the grip.
    draw_ellipse(im, (206, 178, 230, 200), STEEL)
    draw_ellipse(im, (210, 182, 226, 196), STEEL_H)

    # Slide.
    slide = [
        (112 + sx, 48),
        (500 + sx, 48),
        (522 + sx, 62),
        (526 + sx, 84),
        (516 + sx, 118),
        (140 + sx, 124),
        (116 + sx, 108),
        (104 + sx, 76),
    ]
    draw_poly(im, slide, SLIDE)
    draw_poly(
        im,
        [
            (120 + sx, 52),
            (492 + sx, 52),
            (510 + sx, 64),
            (128 + sx, 66),
        ],
        STEEL_H,
    )
    draw_poly(
        im,
        [
            (128 + sx, 104),
            (510 + sx, 102),
            (512 + sx, 116),
            (140 + sx, 120),
        ],
        STEEL_D,
    )
    for i in range(10):
        x = 128 + sx + i * 10
        draw_rect(im, x, 62, x + 5, 110, STEEL_D)
        draw_rect(im, x + 1, 64, x + 2, 106, STEEL_H)
    # Ejection port — bigger and empty when racked.
    draw_rect(im, 292 + sx, 64, 380 + sx, 102, PORT)
    if slide_dx > -10:
        draw_rect(im, 296 + sx, 68, 376 + sx, 82, STEEL_D)
        draw_rect(im, 300 + sx, 84, 332 + sx, 98, BRASS)
    else:
        draw_rect(im, 296 + sx, 68, 376 + sx, 98, (8, 8, 10, 255))
    # Rear sight.
    draw_poly(im, [(126 + sx, 36), (164 + sx, 36), (170 + sx, 56), (120 + sx, 56)], STEEL_D)
    draw_rect(im, 132 + sx, 38, 158 + sx, 52, STEEL_H)
    # Front sight.
    draw_poly(im, [(476 + sx, 34), (498 + sx, 34), (502 + sx, 56), (472 + sx, 56)], STEEL)
    draw_rect(im, 480 + sx, 36, 494 + sx, 52, STEEL_H)

    # Barrel stays put.
    draw_poly(
        im,
        [
            (500, 72),
            (638, 74),
            (646, 84),
            (640, 104),
            (500, 108),
        ],
        STEEL_M,
    )
    draw_rect(im, 504, 76, 632, 88, STEEL_H)
    draw_rect(im, 504, 92, 632, 104, STEEL_D)
    draw_ellipse(im, (622, 76, 646, 106), STEEL)
    draw_ellipse(im, (628, 82, 640, 100), PORT)
    draw_rect(im, 616, 78, 628, 102, STEEL_H)

    if slide_dx < -16:
        # Recoil spring + chamber revealed under a racked slide.
        draw_rect(im, 372, 80, 500, 106, STEEL_M)
        for i in range(11):
            x = 380 + i * 10
            draw_rect(im, x, 82, x + 5, 104, STEEL_H if i % 2 == 0 else STEEL_D)
        draw_rect(im, 356, 74, 380, 112, BLUE)
        draw_rect(im, 360, 78, 376, 108, STEEL_D)


def compose_frame(
    slide_dx: float,
    mag_offset: tuple[float, float] | None,
    mag_angle: float,
    mag_seated: bool,
    loaded_mag: bool,
    extra_tilt: float = 0.0,
) -> np.ndarray:
    body = blank()
    draw_pistol_body(body, slide_dx=slide_dx, mag_seated=mag_seated)
    arr = ink_outline(np.array(body), radius=6)
    arr = grit(arr, seed=11)
    canvas = Image.fromarray(arr, "RGBA")

    if mag_offset is not None:
        mag = mag_sprite(loaded=loaded_mag)
        if abs(mag_angle) > 0.01:
            mag = mag.rotate(mag_angle, resample=Image.Resampling.BICUBIC, expand=True)
        # Mag origin sits at the heel of the grip.
        mx = 130 + mag_offset[0]
        my = 220 + mag_offset[1]
        canvas.alpha_composite(mag, (int(round(mx)), int(round(my))))

    if extra_tilt != 0.0:
        canvas = canvas.rotate(
            extra_tilt,
            resample=Image.Resampling.BICUBIC,
            center=GRIP,
            fillcolor=(0, 0, 0, 0),
        )
    return np.array(canvas)


def crop_shared(frames: list[np.ndarray], pad: int = 8) -> tuple[list[np.ndarray], tuple[int, int, int, int]]:
    acc = np.zeros((H, W), dtype=bool)
    for fr in frames:
        acc |= fr[:, :, 3] > 16
    ys, xs = np.nonzero(acc)
    x0 = max(0, int(xs.min()) - pad)
    y0 = max(0, int(ys.min()) - pad)
    x1 = min(W, int(xs.max()) + 1 + pad)
    y1 = min(H, int(ys.max()) + 1 + pad)
    cropped = [fr[y0:y1, x0:x1].copy() for fr in frames]
    return cropped, (x0, y0, x1, y1)


def green_fringe_count(rgba: np.ndarray) -> int:
    r = rgba[:, :, 0].astype(np.int16)
    g = rgba[:, :, 1].astype(np.int16)
    b = rgba[:, :, 2].astype(np.int16)
    a = rgba[:, :, 3]
    chroma = (a > 12) & (g > 160) & (g > r + 20) & (g > b + 20) & (r < 90) & (b < 90)
    return int(chroma.sum())


def write_png(path: Path, rgba: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(path)
    print("wrote", path, rgba.shape[1], "x", rgba.shape[0], "fringe", green_fringe_count(rgba))


def main() -> int:
    # Seated mag lives inside the grip — no overlay mag sprite.
    idle = compose_frame(0.0, None, 0.0, True, True, 0.0)
    # Mag release: gun tilts back, empty stick clearing the well.
    f0 = compose_frame(0.0, (6.0, 52.0), 16.0, False, False, 8.0)
    # Mag out: spent stick falling clear of the grip.
    f1 = compose_frame(4.0, (38.0, 168.0), 28.0, False, False, 5.0)
    # Mag in: fresh stick shoved up, brass windows still readable.
    f2 = compose_frame(0.0, (2.0, 46.0), -8.0, False, True, 3.5)
    # Slide rack: mag seated, slide yanked aft, port open.
    f3 = compose_frame(-72.0, None, 0.0, True, True, -3.0)

    frames = [idle, f0, f1, f2, f3]
    cropped, box = crop_shared(frames, pad=10)
    x0, y0, _x1, _y1 = box
    grip = (GRIP[0] - x0, GRIP[1] - y0)
    tip = (BARREL_TIP[0] - x0, BARREL_TIP[1] - y0)

    names = [
        "pistol.png",
        "pistol_reload_0.png",
        "pistol_reload_1.png",
        "pistol_reload_2.png",
        "pistol_reload_3.png",
    ]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    ART_DIR.mkdir(parents=True, exist_ok=True)
    for name, fr in zip(names, cropped):
        if green_fringe_count(fr):
            raise SystemExit(f"green fringe in {name}")
        write_png(OUT_DIR / name, fr)
    write_png(ART_DIR / "pistol.png", cropped[0])

    spec = {
        "size": [int(cropped[0].shape[1]), int(cropped[0].shape[0])],
        "grip": [round(float(grip[0]), 2), round(float(grip[1]), 2)],
        "barrel_tip": [round(float(tip[0]), 2), round(float(tip[1]), 2)],
        "on_screen_length": ON_SCREEN_LENGTH,
        "reload_frames": 4,
        "illustrated": True,
        "filter": "linear",
    }
    SPEC_PATH.write_text(json.dumps(spec, indent=2) + "\n")
    print("spec", spec)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
