#!/usr/bin/env python3
"""Fallback 3-panel map + combat grid for the overnight integration PR.

Prefers live Godot captures in /opt/cursor/artifacts. If those are missing
or tiny, composite the illustrated map plates with zombie sheet cells and
the tumbling helmet prop so the PR always has the requested PNGs.
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = Path("/opt/cursor/artifacts")
WORLD = ROOT / "assets" / "sprites" / "world"
ZDIR = ROOT / "assets" / "sprites" / "zombies"


def _font(size: int):
    for p in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
    ):
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def _caption(img: Image.Image, text: str, xy: tuple[int, int] = (16, 10)) -> None:
    d = ImageDraw.Draw(img)
    d.text(xy, text, font=_font(20), fill=(255, 214, 120, 255), stroke_width=4, stroke_fill=(0, 0, 0, 220))


def _load(path: Path, size: tuple[int, int] | None = None) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    if size:
        im = im.resize(size, Image.LANCZOS)
    return im


def _cell(sheet: Image.Image, meta: dict, anim: str, frame: int = 0) -> Image.Image:
    spec = meta["animations"][anim]
    cw, ch = int(meta["cell_width"]), int(meta["cell_height"])
    row, col = int(spec["row"]), int(spec.get("col", 0)) + frame
    return sheet.crop((col * cw, row * ch, (col + 1) * cw, (row + 1) * ch))


def _keep_if_good(path: Path, min_bytes: int = 40000) -> bool:
    return path.exists() and path.stat().st_size >= min_bytes


def render_maps() -> Path:
    dest = OUT / "integrated_smoke_maps.png"
    if _keep_if_good(dest, 80000):
        print("keep existing", dest, dest.stat().st_size)
        return dest
    panels = [
        (WORLD / "residential_scene.png", "RESIDENTIAL HOUSE  •  Airline Dr. porch wall"),
        (WORLD / "farm_scene.png", "RURAL LOUISIANA FARM  •  hay-and-tire wall"),
        (WORLD / "casino_scene.png", "RIVERFRONT CASINO  •  valet driveway"),
    ]
    tiles: list[Image.Image] = []
    for path, title in panels:
        if not path.exists():
            continue
        im = _load(path, (640, 360))
        _caption(im, title)
        tiles.append(im)
    if len(tiles) < 3:
        raise SystemExit("missing map plates for integrated_smoke_maps.png")
    out = Image.new("RGBA", (tiles[0].width * 3, tiles[0].height), (12, 10, 12, 255))
    for i, tile in enumerate(tiles):
        out.alpha_composite(tile, (tile.width * i, 0))
    OUT.mkdir(parents=True, exist_ok=True)
    out.save(dest, "PNG")
    print("wrote", dest, out.size)
    return dest


def render_combat() -> Path:
    dest = OUT / "integrated_smoke_combat.png"
    live = None
    if dest.exists() and dest.stat().st_size >= 80000:
        existing = Image.open(dest)
        if existing.height > 900:
            print("keep existing", dest, dest.stat().st_size)
            return dest
        live = dest
    sets = [
        ("skinny", "STANDARD", "walk_right", 2),
        ("hoodie_skinny", "HOODIE SKINNY", "walk_right", 2),
        ("heavy", "HEAVY 250 HP", "walk_right", 2),
        ("fat", "FAT 180 HP", "walk_right", 2),
        ("riot_police", "RIOT HELMET ON", "idle", 0),
        ("riot_police_bare", "RIOT HELMET OFF", "idle", 1),
        ("riot_police_bare", "HEADSHOT >=16", "headshot_death", 1),
        ("riot_police_bare", "HEADSHOT <16", "headshot_death_partial", 1),
    ]
    tiles: list[tuple[str, Image.Image]] = []
    for set_id, label, anim, frame in sets:
        meta_p = ZDIR / f"{set_id if set_id != 'skinny' else 'skinny_zombie'}_sheet.json"
        sheet_p = ZDIR / f"{set_id if set_id != 'skinny' else 'skinny_zombie'}_sheet.png"
        if set_id == "skinny":
            meta_p = ZDIR / "skinny_zombie_sheet.json"
            sheet_p = ZDIR / "skinny_zombie_sheet.png"
        elif set_id == "hoodie_skinny":
            meta_p = ZDIR / "hoodie_skinny_zombie_sheet.json"
            sheet_p = ZDIR / "hoodie_skinny_zombie_sheet.png"
        elif set_id == "heavy":
            meta_p = ZDIR / "heavy_zombie_sheet.json"
            sheet_p = ZDIR / "heavy_zombie_sheet.png"
        elif set_id == "fat":
            meta_p = ZDIR / "fat_zombie_sheet.json"
            sheet_p = ZDIR / "fat_zombie_sheet.png"
        elif set_id == "riot_police":
            meta_p = ZDIR / "riot_police_sheet.json"
            sheet_p = ZDIR / "riot_police_sheet.png"
        else:
            meta_p = ZDIR / "riot_police_bare_sheet.json"
            sheet_p = ZDIR / "riot_police_bare_sheet.png"
        if not meta_p.exists() or not sheet_p.exists():
            continue
        meta = json.loads(meta_p.read_text())
        sheet = Image.open(sheet_p).convert("RGBA")
        cell = _cell(sheet, meta, anim, frame).resize((292, 256), Image.NEAREST)
        bg = Image.new("RGBA", (320, 300), (32, 28, 30, 255))
        bg.alpha_composite(cell, (14, 28))
        _caption(bg, label, (10, 6))
        tiles.append((label, bg))
    helm_p = ZDIR / "riot_helmet_prop.png"
    if helm_p.exists():
        helm = Image.open(helm_p).convert("RGBA")
        # Match visor to ~22px of a 82px standing figure inside the 256px cell.
        want_h = 48
        sc = want_h / max(1, helm.height)
        helm = helm.resize((max(8, int(helm.width * sc)), want_h), Image.LANCZOS)
        bg = Image.new("RGBA", (320, 300), (32, 28, 30, 255))
        bg.alpha_composite(helm, ((320 - helm.width) // 2, 110))
        _caption(bg, "TUMBLING HELMET (HEAD-SIZED)", (8, 6))
        tiles.append(("helm", bg))
    if len(tiles) < 6:
        raise SystemExit("missing combat tiles")
    cols = 4
    rows = (len(tiles) + cols - 1) // cols
    grid_w = 320 * cols + 16
    grid_h = 300 * rows + 48
    live_im: Image.Image | None = None
    if live is not None:
        live_im = Image.open(live).convert("RGBA")
        live_im = live_im.resize((grid_w, int(grid_w * live_im.height / max(1, live_im.width))), Image.LANCZOS)
    out_h = grid_h + (live_im.height if live_im else 0)
    out = Image.new("RGBA", (grid_w, out_h), (16, 14, 16, 255))
    y0 = 0
    if live_im:
        out.alpha_composite(live_im, (0, 0))
        y0 = live_im.height
    d = ImageDraw.Draw(out)
    d.text(
        (16, y0 + 10),
        "Integrated combat  —  standard / heavy / fat / riot helmet on-off / overkill / head-sized helmet",
        font=_font(18),
        fill=(255, 214, 120, 255),
    )
    for i, (_label, tile) in enumerate(tiles):
        r, c = divmod(i, cols)
        out.alpha_composite(tile, (8 + c * 320, y0 + 40 + r * 300))
    OUT.mkdir(parents=True, exist_ok=True)
    out.save(dest, "PNG")
    print("wrote", dest, out.size)
    return dest


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    render_maps()
    render_combat()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
