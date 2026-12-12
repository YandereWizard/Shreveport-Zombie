# Barricade system

Every night-defense map uses the **same** Last Stand barricade runtime: independently breakable **Y-band segments**, one continuous **hand-illustrated** wall, Y-depth scale, and intact / damaged / collapsing / rubble art.

Maps do **not** fork `Barricade` or `BarricadeSystem`. They plug in a **BarricadeKit** (illustrated sprite set + `segments[]` bay fractions + slant/shadow/front-edge config).

Do **not** generate furniture with procedural Python cutouts, and do **not** fake damage by tinting or squashing the intact sprite. New maps ship four chroma-keyed, game-ready illustrations (100% / 60% / 30% / 0% rubble), then slice the three standing plates into N organic-seam segments.

## What a kit is

A kit is `data/barricade_kits/<id>.json`. Residential (`last_stand_illustrated`) is the first kit; Rural Farm (`farm`) is the second; Riverfront Casino (`casino`) is the third. Location resources point at it:

```
LocationData.barricade_kit_id = "residential"   # Highland porch
LocationData.barricade_kit_id = "farm"          # Caddo Parish hay / tire / split-rail wall
LocationData.barricade_kit_id = "casino"        # Riverfront slot-machine wall
```

| Field | Role |
| --- | --- |
| `visual_mode` | `"illustrated"` — one painted wall, not stacked props |
| `intact` / `damaged` / `collapsing` / `rubble` | Full-line PNGs under `assets/barricades/` — four **separately drawn** chroma plates |
| `sprite_dir` | Per-segment full-canvas masks baked from those line PNGs |
| `segment_count` | N independently breakable bays (6 on the residential wall) |
| `segments` | `{id, y0, y1, slot}` fractions of the illustrated plate (north → south) |
| `slant_deg` | Natural 3/4 perspective (~7° for Last Stand) |
| `front_u` | Normalized X of the zombie-facing plank/metal edge |
| `visual_width` | On-screen thickness, 75–95 px (waist-to-chest vs the 76 px survivor) |
| `visual_overlap` | Jagged seam overlap in game px so intact bays composite as one wall |
| `shoot_over_height` | Ridge height survivors aim over |
| `hook` | Optional map-specific behaviour (`spinning_reel` for casino slots) |

`tools/extract_illustrated_barricade.py` (via `tools/gen_night_art.py`) chroma-keys each of the four `#00FF00` plates, despills `G = min(G, max(R, B))` on fringe pixels, bakes dusk + contact shadow, slices stages 1–3 on the **same** six jagged seams, and scales the illustrated rubble pile into each bay's ground footprint. Runtime loads them through `BarricadeSystem.kit_for(location_id)`.

## Per-segment health

Each segment is its own HP box (`BarricadeSystem.SECTION_MAX_HP`), Y-band hitbox, and visual stage:

| Stage | HP ratio | Drawn plate | Sprite |
| --- | --- | --- | --- |
| 1 intact 100% | `hp_ratio > 0.60` | Image 1 — intact planks/metal/sandbags | `section_<i>_stage_1.png` |
| 2 damaged 60% | `0.30 < hp_ratio ≤ 0.60` | Image 2 — cracked planks, punctured metal, torn bags | `section_<i>_stage_2.png` |
| 3 collapsing 30% | `0.0 < hp_ratio ≤ 0.30` | Image 3 — chewed gaps, sagging burst bags | `section_<i>_stage_3.png` |
| 0 breached / rubble | `hp_ratio ≤ 0.0` | Image 4 — flat debris pile in that bay's footprint | `section_<i>_rubble.png` |

Zombies attacking at world Y damage the segment whose `y0..y1` band covers that Y. When that segment hits 0 HP it drops to low-ground rubble and opens a **localized** gap; neighboring segments stay standing and keep blocking. HUD / repair still use the **average** of all segment HP so existing totals, prep repair, and ENet snapshots stay backward compatible (`line.hp`, `line.breached`, `gap_index`).

Segment sprites are **full-canvas masks** of the same illustrated plate. Intact they share one wall transform and composite as a continuous unbroken barricade. Seams are jagged (plank / sandbag edges with overlap), not razor-straight horizontal cuts, so a missing bay shows splintered neighbor edges.

## Adding a map

1. Paint **four** game-ready plates in the same 3/4 Last Stand view on flat `#00FF00`: 100% intact, 60% cracked, 30% collapsing, and a 0% rubble pile.
2. Drop them in `tools/refs/` and copy `data/barricade_kits/residential.json` → `data/barricade_kits/<map>.json`.
3. Point `source` / `source_damaged` / `source_collapsing` / `source_rubble` at the new art. Set `segment_count` and `segments[]` to the natural structural bays of **that** illustration — e.g. six furniture bays on Highland, six hay-bale / tire bays on the Rural Farm, individual slot machines on the riverfront casino, diner booths, luggage carts. Overlap ≥ 12 px, shoot-over at chest-or-below, ~7° slant, front edge aligned to the collision box.
4. Set `LocationData.barricade_kit_id` on the new location `.tres`.
5. Run `python3 tools/gen_night_art.py` then the usual test suite.

Optional `hook` ids are attached by `BarricadeHooks`. The riverfront casino kit uses `"hook": "spinning_reel"`: a zombie hit on a **standing** bay spins that machine's reel window and plays a mechanical click. Coins never burst or spill (`BarricadeHooks.COIN_BURST_ENABLED` is false).

The farm map (`LocationData.id = "farm"`, kit `farm`) is a dusk Caddo Parish pasture: six hay-and-tire bays, 6.0 body-width defender lane.

The casino map (`LocationData.id = "casino"`, kit `casino`) is a bright neon/brass night: six slot-machine bays (no dusk tint), 6.2 body-width defender lane, and an animated Red River overlay.

Future maps (scavenging, fairground, airport, diner) only swap this sprite set and `segments[]`. They keep the same `Barricade` node, HP, melee Y-band, and ENet sync.

## Shared rules (all kits)

- Organic illustrated silhouette, never a hard rectangular crop.
- Continuous line across the playable yard; jagged overlapping seams so HP gaps don't leave a flat cut line.
- Grounded contact shadow; dusk-modulated palette matching the neighborhood plate.
- Damage stages 1/2/3/0 are **four separately drawn illustrations**, never a tint or squash of the intact plate.
- A zero-HP bay shows the illustrated rubble pile in that segment's ground footprint so zombies walk through the localized breach.
- Zombies stop against the **plank/metal front edge** (`front_u` + `BarricadeSystem.front_offset_x`).
- Perspective scale and Y-sort come from `PerspectiveScale` / `DepthSort`. One mid-Y scale for the whole wall so full-canvas slices stay aligned.
- Collision, gap logic, and ENet stay in `BarricadeSystem`.
