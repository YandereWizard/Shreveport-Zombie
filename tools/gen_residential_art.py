#!/usr/bin/env python3
"""Split Phillip's Airline Dr. Last Stand plate into far / ground / structure.

Far-background landmarks (Airline Dr. sign, bridge, purple downtown, oak,
water tower, neighboring houses, chain-link fence, sedan, trash bin) stay
strictly behind the grassy combat lane. The right-side porch is the
foreground structure. No extra props are painted into the walkable yard.
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
REF = ROOT / "tools" / "refs" / "airline_dr_plate.png"
WORLD = ROOT / "assets" / "sprites" / "world"
SCENE_W, SCENE_H = 1280, 720
## Bottom of the chain-link / sedan / trash-bin band. Grass below this is
## the walkable combat plane.
FAR_H = 368
## Left edge of the porch posts. Left of this is open yard.
STRUCT_X = 1064
FADE = 40


def save(img: Image.Image, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    img.save(dest)
    print("wrote", dest.relative_to(ROOT), img.size, img.mode)


def load_plate() -> Image.Image:
    src = Image.open(REF).convert("RGBA")
    if src.size != (SCENE_W, SCENE_H):
        src = src.resize((SCENE_W, SCENE_H), Image.LANCZOS)
    return src


def split_layers(plate: Image.Image) -> dict[str, Image.Image]:
    w, h = plate.size
    px = np.array(plate)

    far = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    far.paste(plate.crop((0, 0, w, FAR_H)), (0, 0))
    far_px = np.array(far)
    ## Soften the bottom of the landmark band so the grass can sit in front
    ## without a hard horizon cut through the fence.
    fade_h = min(FADE, FAR_H)
    ramp = np.clip(np.linspace(255, 0, fade_h), 0, 255).astype(np.uint8)
    far_px[FAR_H - fade_h : FAR_H, :, 3] = np.minimum(
        far_px[FAR_H - fade_h : FAR_H, :, 3], ramp[:, None]
    )
    far = Image.fromarray(far_px, "RGBA")

    ground = plate.copy()
    gp = np.array(ground)
    punch = max(12, FAR_H - 36)
    gp[:punch, :, 3] = 0
    fade_g = FAR_H - punch
    if fade_g > 0:
        ramp_g = np.clip(np.linspace(0, 255, fade_g), 0, 255).astype(np.uint8)
        gp[punch:FAR_H, :, 3] = np.minimum(gp[punch:FAR_H, :, 3], ramp_g[:, None])
    ground = Image.fromarray(gp, "RGBA")

    struct = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    crop = plate.crop((STRUCT_X, 0, w, h))
    cp = np.array(crop)
    fade = np.clip(np.linspace(0, 255, min(FADE, crop.size[0])), 0, 255).astype(np.uint8)
    cp[:, : fade.size, 3] = np.minimum(cp[:, : fade.size, 3], fade[None, :])
    struct.paste(Image.fromarray(cp, "RGBA"), (STRUCT_X, 0), Image.fromarray(cp, "RGBA"))
    return {"far": far, "ground": ground, "structure": struct}


def emit() -> dict:
    WORLD.mkdir(parents=True, exist_ok=True)
    plate = load_plate()
    save(plate, WORLD / "residential_scene.png")
    save(plate, WORLD / "residential_native.png")
    layers = split_layers(plate)
    save(layers["far"], WORLD / "residential_far.png")
    save(layers["ground"], WORLD / "residential_ground.png")
    save(layers["structure"], WORLD / "residential_structure.png")
    info = {
        "scene": [SCENE_W, SCENE_H],
        "source": "tools/refs/airline_dr_plate.png",
        "layers": ["residential_far", "residential_ground", "residential_structure"],
        "far_h": FAR_H,
        "struct_x": STRUCT_X,
        "depth": "last_stand_eye_level",
        "notes": "Actor-free Airline Dr. plate. Landmarks behind gameplay; open grass yard.",
    }
    (WORLD / "residential_art.json").write_text(json.dumps(info, indent=2) + "\n")
    print("residential world", json.dumps(info))
    return info


if __name__ == "__main__":
    emit()
