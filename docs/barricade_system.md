# Barricade system

Every night-defense map uses the **same** Last Stand barricade: four HP sections, a continuous interlocking line of transparent cutout props, Y-depth scale, and intact / damaged / collapsing / rubble art.

Maps do **not** fork `Barricade` or `BarricadeSystem`. They plug in a **BarricadeKit**.

## What a kit is

A kit is `data/barricade_kits/<id>.json`. Residential (`household` furniture) is the first kit. Location resources point at it:

```
LocationData.barricade_kit_id = "residential"
```

The kit names themed props, the section layouts, and the visual rules:

| Field | Role |
| --- | --- |
| `props` | Cutout source files (white-studio JPEGs under `prop_dir`) |
| `sections` | Four arrays of placements, north → south |
| `slot` | `anchor_north` / `anchor_south` (taller ends) or `shoot_over` (waist-to-chest middle) |
| `middle_prop_height` / `end_prop_height` | Standing height vs the 76 px survivor (~45–60 middle, taller anchors) |
| `visual_overlap` | Section sprites jam so there are **no empty vertical gaps** |
| `stagger_x` | Jagged silhouette, not a rectangular crop |
| `hook` (optional on a placement) | Map-specific behaviour (`spinning_reel` for casino slots, etc.) |

`tools/gen_night_art.py` reads every kit JSON and writes section sprites into `sprite_dir`. Runtime loads those sprites through `BarricadeSystem.kit_for(location_id)`.

## Adding a map

1. Drop themed cutouts (pure white background, no floor/sky) in `tools/refs/props/<theme>/` or a new folder.
2. Copy `data/barricade_kits/residential.json` → `data/barricade_kits/<map>.json`.
3. Change `id`, `theme`, `prop_dir`, `sprite_dir`, and the `props` / `sections` lists. Keep four sections, overlap ≥ 28 px, middle slots at chest-or-below, taller anchors at the ends.
4. Set `LocationData.barricade_kit_id` on the new location `.tres`.
5. Run `python3 tools/gen_night_art.py` then the usual test suite.

Optional per-prop `hook` ids are attached by `BarricadeHooks` (no-ops until a map implements them). Example: casino slot machines use `"hook": "spinning_reel"`.

## Shared rules (all kits)

- Individual transparent silhouettes, never a hard rectangular crop of a still.
- Props overlap top-to-bottom so the defense line is continuous.
- Grounded contact shadows; dusk-modulated palette.
- Damage stages 1/2/3/0 (intact → rubble) stay on the same layout.
- Perspective scale and Y-sort come from `PerspectiveScale` / `DepthSort`, not from the kit.
- Collision, gap logic, and ENet stay in `BarricadeSystem`.
