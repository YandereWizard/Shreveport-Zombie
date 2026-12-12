#!/usr/bin/env python3
"""Quantitative audit of every survivor sheet: anchors, chroma, stamps, guns."""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SURV = ROOT / "assets/sprites/survivors"
CW = CH = 160
COLS = 6
ROWS = 12
META = json.loads((SURV / "metadata.json").read_text())
ANIMS = [
    ("idle", 0, 4),
    ("walk", 1, 6),
    ("run", 2, 6),
    ("fire", 3, 4),
    ("reload", 4, 4),
    ("hurt", 5, 3),
    ("death", 6, 5),
    ("small_idle", 7, 4),
    ("small_fire", 8, 4),
    ("small_reload", 9, 4),
    ("melee_idle", 10, 4),
    ("melee_attack", 11, 5),
]


def load(name: str) -> np.ndarray:
    return np.array(Image.open(SURV / name).convert("RGBA"), dtype=np.uint8)


def cell(arr: np.ndarray, row: int, col: int) -> np.ndarray:
    return arr[row * CH : (row + 1) * CH, col * CW : (col + 1) * CW]


def opaque(img: np.ndarray, t: int = 24) -> np.ndarray:
    return img[:, :, 3] > t


def bbox(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.where(mask)
    if len(xs) == 0:
        return None
    return int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())


def is_magenta(px: np.ndarray) -> bool:
    r, g, b, a = (int(px[0]), int(px[1]), int(px[2]), int(px[3]))
    if a < 20:
        return False
    return r > 180 and b > 180 and g < 90


def is_screen_green(px: np.ndarray) -> bool:
    r, g, b, a = (int(px[0]), int(px[1]), int(px[2]), int(px[3]))
    if a < 20:
        return False
    return g > 160 and g > r + 40 and g > b + 40 and r < 90 and b < 90


def is_gun_metal(px: np.ndarray) -> bool:
    r, g, b, a = (int(px[0]), int(px[1]), int(px[2]), int(px[3]))
    if a < 30:
        return False
    mx = max(r, g, b)
    mn = min(r, g, b)
    return mx < 78 and (mx - mn) < 28


def fringe_count(img: np.ndarray) -> int:
    a = img[:, :, 3]
    return int(np.sum((a > 8) & (a < 90)))


def isolated_specks(mask: np.ndarray) -> int:
    """Opaque pixels with no opaque 8-neighbour (stray dots)."""
    pad = np.pad(mask, 1, constant_values=False)
    n = (
        pad[:-2, :-2]
        | pad[:-2, 1:-1]
        | pad[:-2, 2:]
        | pad[1:-1, :-2]
        | pad[1:-1, 2:]
        | pad[2:, :-2]
        | pad[2:, 1:-1]
        | pad[2:, 2:]
    )
    return int(np.sum(mask & ~n))


def centroid_x(mask: np.ndarray) -> float:
    ys, xs = np.where(mask)
    if len(xs) == 0:
        return float("nan")
    return float(xs.mean())


def foot_x(mask: np.ndarray, y0: int = 128) -> float:
    band = mask[y0:, :]
    ys, xs = np.where(band)
    if len(xs) == 0:
        return float("nan")
    return float(xs.mean())


def gun_pixels_forward(img: np.ndarray, torso_x: int) -> int:
    m = opaque(img)
    n = 0
    for y in range(28, 78):
        for x in range(0, max(torso_x - 4, 0)):
            if m[y, x] and is_gun_metal(img[y, x]):
                n += 1
    return n


def torso_left(img: np.ndarray) -> int:
    a = img[:, :, 3]
    xs = []
    for y in range(72, 100):
        hit = np.where(a[y] > 40)[0]
        if len(hit):
            xs.append(int(hit.min()))
    if not xs:
        return 70
    xs.sort()
    return int(xs[len(xs) // 2])


def audit_sheet(name: str) -> dict:
    arr = load(name)
    report: dict = {"file": name, "size": list(arr.shape), "anims": {}, "empty_stamps": [], "issues": []}
    mag = 0
    green = 0
    for row in range(ROWS):
        for col in range(COLS):
            im = cell(arr, row, col)
            mag += int(sum(is_magenta(im[y, x]) for y in range(CH) for x in range(CW) if im[y, x, 3] > 20 and is_magenta(im[y, x])))
            # cheaper chroma:
    r, g, b, a = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2], arr[:, :, 3]
    mag = int(np.sum((a > 20) & (r > 180) & (b > 180) & (g < 90)))
    green = int(np.sum((a > 20) & (g > 160) & (g > r + 40) & (g > b + 40) & (r < 90) & (b < 90)))
    report["magenta_px"] = mag
    report["screen_green_px"] = green

    used = {(r, c) for name_, r, n in ANIMS for c in range(n)}
    idle0 = cell(arr, 0, 0)
    idle_mask = opaque(idle0)
    idle_bb = bbox(idle_mask)
    idle_h = (idle_bb[3] - idle_bb[1] + 1) if idle_bb else 0
    idle_foot = int(np.where(idle_mask)[0].max()) if idle_mask.any() else 0
    idle_fx = foot_x(idle_mask)

    for anim, row, n in ANIMS:
        frames = []
        heights = []
        foots = []
        fxs = []
        heads = []
        specks = []
        fringes = []
        guns = []
        for col in range(n):
            im = cell(arr, row, col)
            m = opaque(im)
            bb = bbox(m)
            oc = int(m.sum())
            if bb is None:
                frames.append({"col": col, "opaque": 0, "empty": True})
                continue
            x0, y0, x1, y1 = bb
            h = y1 - y0 + 1
            fty = y1
            fx = foot_x(m)
            tl = torso_left(im)
            gpx = gun_pixels_forward(im, tl)
            frames.append(
                {
                    "col": col,
                    "opaque": oc,
                    "bbox": [x0, y0, x1, y1],
                    "h": h,
                    "foot_y": fty,
                    "foot_x": round(fx, 1) if fx == fx else None,
                    "head_y": y0,
                    "centroid_x": round(centroid_x(m), 1),
                    "specks": isolated_specks(m),
                    "fringe": fringe_count(im),
                    "gun_forward": gpx,
                    "torso_left": tl,
                }
            )
            heights.append(h)
            foots.append(fty)
            if fx == fx:
                fxs.append(fx)
            heads.append(y0)
            specks.append(isolated_specks(m))
            fringes.append(fringe_count(im))
            guns.append(gpx)
        rec = {
            "row": row,
            "n": n,
            "h_min": min(heights) if heights else 0,
            "h_max": max(heights) if heights else 0,
            "h_range": (max(heights) - min(heights)) if heights else 0,
            "foot_y_min": min(foots) if foots else 0,
            "foot_y_max": max(foots) if foots else 0,
            "foot_y_range": (max(foots) - min(foots)) if foots else 0,
            "foot_x_range": round(max(fxs) - min(fxs), 1) if fxs else 0,
            "head_y_range": (max(heads) - min(heads)) if heads else 0,
            "specks": sum(specks),
            "fringe": sum(fringes),
            "gun_forward_max": max(guns) if guns else 0,
            "frames": frames,
        }
        report["anims"][anim] = rec
        if rec["foot_y_range"] > 4 and anim != "death":
            report["issues"].append(f"{anim}: foot-y drift {rec['foot_y_range']}px")
        if rec["h_range"] > 10 and anim not in ("death", "hurt", "melee_attack"):
            report["issues"].append(f"{anim}: height range {rec['h_range']}px")
        if rec["foot_x_range"] > 14 and anim not in ("death", "walk", "run", "melee_attack"):
            report["issues"].append(f"{anim}: foot-x drift {rec['foot_x_range']}px")
        if anim in ("walk", "run", "idle", "small_idle", "melee_idle") and rec["gun_forward_max"] > 40:
            report["issues"].append(f"{anim}: baked gun in shared/idle row ({rec['gun_forward_max']} px)")

    # Unused cells that still have paint (stamp leftovers).
    for row in range(ROWS):
        for col in range(COLS):
            if (row, col) in used:
                continue
            im = cell(arr, row, col)
            oc = int(opaque(im).sum())
            if oc > 8:
                bb = bbox(opaque(im))
                report["empty_stamps"].append({"row": row, "col": col, "opaque": oc, "bbox": bb})
    if report["empty_stamps"]:
        report["issues"].append(f"{len(report['empty_stamps'])} unused cells still painted")
    if mag:
        report["issues"].append(f"magenta chroma {mag}px")
    if green:
        report["issues"].append(f"screen-green chroma {green}px")
    report["idle_height"] = idle_h
    report["idle_foot_y"] = idle_foot
    report["idle_foot_x"] = round(idle_fx, 1) if idle_fx == idle_fx else None
    report["meta_ground_y"] = META.get("ground_y_px")
    report["meta_foot_x"] = META.get("foot_anchor_x_px")
    report["meta_height"] = META.get("character_height_px")
    if idle_foot and abs(idle_foot - int(META.get("ground_y_px", 148))) > 4:
        report["issues"].append(f"idle foot_y {idle_foot} vs meta ground_y {META.get('ground_y_px')}")
    if idle_h and abs(idle_h - int(META.get("character_height_px", 136))) > 10:
        report["issues"].append(f"idle height {idle_h} vs meta character_height {META.get('character_height_px')}")
    return report


def main() -> None:
    sheets = [
        "survivor_base_sheet.png",
        "survivor_dee_sheet.png",
        "survivor_roland_sheet.png",
    ]
    all_reports = []
    for name in sheets:
        rep = audit_sheet(name)
        all_reports.append(rep)
        print(f"\n=== {name} ===")
        print(f"idle h={rep['idle_height']} foot_y={rep['idle_foot_y']} foot_x={rep['idle_foot_x']}")
        print(f"magenta={rep['magenta_px']} green={rep['screen_green_px']} empty_stamps={len(rep['empty_stamps'])}")
        for anim, rec in rep["anims"].items():
            print(
                f"  {anim:14s} h={rec['h_min']}-{rec['h_max']}({rec['h_range']}) "
                f"footY={rec['foot_y_min']}-{rec['foot_y_max']}({rec['foot_y_range']}) "
                f"footXspan={rec['foot_x_range']} headYspan={rec['head_y_range']} "
                f"specks={rec['specks']} fringe={rec['fringe']} gun={rec['gun_forward_max']}"
            )
        for iss in rep["issues"]:
            print("  ISSUE:", iss)
        if rep["empty_stamps"][:6]:
            print("  empty stamps sample", rep["empty_stamps"][:6])
    dest = Path("/opt/cursor/artifacts")
    dest.mkdir(parents=True, exist_ok=True)
    (dest / "survivor_sheet_audit.json").write_text(json.dumps(all_reports, indent=2))
    print("\nwrote", dest / "survivor_sheet_audit.json")


if __name__ == "__main__":
    main()
