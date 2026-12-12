# Barricade system

Every night-defense map uses the **same** Last Stand barricade runtime: independently breakable **Y-band segments**, one continuous **hand-illustrated** wall, Y-depth scale, and intact / damaged / collapsing / rubble art.

Maps do **not** fork `Barricade` or `BarricadeSystem`. They plug in a **BarricadeKit** (illustrated sprite set + `segments[]` bay fractions + slant/shadow/front-edge config).

Do **not** generate furniture with procedural Python cutouts. New maps ship a chroma-keyed, game-ready illustration, then slice it into N organic-seam segments.

## What a kit is

A kit is `data/barricade_kits/<id>.json`. Residential (`last_stand_illustrated`) is the first kit. Location resources point at it:

```
LocationData.barricade_kit_id = "residential"
```

| Field | Role |
| --- | --- |
| `visual_mode` | `"illustrated"` — one painted wall, not stacked props |
| `intact` / `damaged` / `collapsing` / `rubble` | Full-line PNGs under `assets/barricades/` |
| `sprite_dir` | Per-segment full-canvas masks baked from those line PNGs |
| `segment_count` | N independently breakable bays (6 on the residential wall) |
| `segments` | `{id, y0, y1, slot}` fractions of the illustrated plate (north → south) |
| `slant_deg` | Natural 3/4 perspective (~7° for Last Stand) |
| `front_u` | Normalized X of the zombie-facing plank/metal edge |
| `visual_width` | On-screen thickness, 75–95 px (waist-to-chest vs the 76 px survivor) |
| `visual_overlap` | Jagged seam overlap in game px so intact bays composite as one wall |
| `shoot_over_height` | Ridge height survivors aim over |
| `hook` | Optional map-specific behaviour (`spinning_reel` for casino slots) |

`tools/extract_illustrated_barricade.py` (via `tools/gen_night_art.py`) chroma-keys `#00FF00`, despills `G = min(G, max(R, B))` on fringe pixels, bakes dusk + contact shadow, and writes the line + **jagged full-canvas segment** sprites. Runtime loads them through `BarricadeSystem.kit_for(location_id)`.

## Per-segment health

Each segment is its own HP box (`BarricadeSystem.SECTION_MAX_HP`), Y-band hitbox, and visual stage:

| Stage | HP ratio | Sprite |
| --- | --- | --- |
| 1 intact | > 66% | `section_<i>_stage_1.png` |
| 2 damaged | 33–66% | `section_<i>_stage_2.png` |
| 3 collapsing | > 0–33% | `section_<i>_stage_3.png` |
| 0 breached / rubble | 0% | `section_<i>_rubble.png` |

Zombies attacking at world Y damage the segment whose `y0..y1` band covers that Y. When that segment hits 0 HP it drops to low-ground rubble and opens a **localized** gap; neighboring segments stay standing and keep blocking. HUD / repair still use the **average** of all segment HP so existing totals, prep repair, and ENet snapshots stay backward compatible (`line.hp`, `line.breached`, `gap_index`).

Segment sprites are **full-canvas masks** of the same illustrated plate. Intact they share one wall transform and composite as a continuous unbroken barricade. Seams are jagged (plank / sandbag edges with overlap), not razor-straight horizontal cuts, so a missing bay shows splintered neighbor edges.

## Adding a map

1. Paint a game-ready wall in the same 3/4 Last Stand view on flat `#00FF00`.
2. Drop it in `tools/refs/` and copy `data/barricade_kits/residential.json` → `data/barricade_kits/<map>.json`.
3. Point `source` / `intact` paths at the new art. Set `segment_count` and `segments[]` to the natural structural bays of **that** illustration — e.g. six furniture bays on Highland, individual slot machines on the riverfront casino, diner booths, luggage carts, farmhouse hay bales. Overlap ≥ 12 px, shoot-over at chest-or-below, ~7° slant, front edge aligned to the collision box.
4. Set `LocationData.barricade_kit_id` on the new location `.tres`.
5. Run `python3 tools/gen_night_art.py` then the usual test suite.

Optional `hook` ids are attached by `BarricadeHooks` (no-ops until a map implements them). Example: casino slot machines use `"hook": "spinning_reel"`.

Future maps (scavenging, fairground, riverfront casino, airport, farmhouse, diner) only swap this sprite set and `segments[]`. They keep the same `Barricade` node, HP, melee Y-band, and ENet sync.

## Shared rules (all kits)

- Organic illustrated silhouette, never a hard rectangular crop.
- Continuous line across the playable yard; jagged overlapping seams so HP gaps don't leave a flat cut line.
- Grounded contact shadow; dusk-modulated palette matching the neighborhood plate.
- Damage stages 1/2/3/0 (intact → rubble) are derived from the same illustration, per segment.
- Zombies stop against the **plank/metal front edge** (`front_u` + `BarricadeSystem.front_offset_x`).
- Perspective scale and Y-sort come from `PerspectiveScale` / `DepthSort`. One mid-Y scale for the whole wall so full-canvas slices stay aligned.
- Collision, gap logic, and ENet stay in `BarricadeSystem`.
