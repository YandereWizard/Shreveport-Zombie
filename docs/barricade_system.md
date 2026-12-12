# Barricade system

Every night-defense map uses the **same** Last Stand barricade: four HP sections, one continuous **hand-illustrated** wall, Y-depth scale, and intact / damaged / collapsing / rubble art.

Maps do **not** fork `Barricade` or `BarricadeSystem`. They plug in a **BarricadeKit** (illustrated sprite set + slant/shadow/front-edge config).

Do **not** generate furniture with procedural Python cutouts. New maps ship a chroma-keyed, game-ready illustration.

## What a kit is

A kit is `data/barricade_kits/<id>.json`. Residential (`last_stand_illustrated`) is the first kit. Location resources point at it:

```
LocationData.barricade_kit_id = "residential"
```

| Field | Role |
| --- | --- |
| `visual_mode` | `"illustrated"` — one painted wall, not stacked props |
| `intact` / `damaged` / `collapsing` / `rubble` | Full-line PNGs under `assets/barricades/` |
| `sprite_dir` | Four overlapping HP-section slices baked from those line PNGs |
| `slant_deg` | Natural 3/4 perspective (~7° for Last Stand) |
| `front_u` | Normalized X of the zombie-facing plank/metal edge |
| `visual_width` | On-screen thickness, 75–95 px (waist-to-chest vs the 76 px survivor) |
| `visual_overlap` | Section slices jam so there are **no empty vertical gaps** |
| `shoot_over_height` | Ridge height survivors aim over |
| `hook` | Optional map-specific behaviour (`spinning_reel` for casino slots) |

`tools/extract_illustrated_barricade.py` (via `tools/gen_night_art.py`) chroma-keys `#00FF00`, despills `G = min(G, max(R, B))` on fringe pixels, bakes dusk + contact shadow, and writes the line + section sprites. Runtime loads them through `BarricadeSystem.kit_for(location_id)`.

## Adding a map

1. Paint a game-ready wall in the same 3/4 Last Stand view on flat `#00FF00`.
2. Drop it in `tools/refs/` and copy `data/barricade_kits/residential.json` → `data/barricade_kits/<map>.json`.
3. Point `source` / `intact` paths at the new art. Keep four HP sections, overlap ≥ 28 px, shoot-over at chest-or-below, ~7° slant, front edge aligned to the collision box.
4. Set `LocationData.barricade_kit_id` on the new location `.tres`.
5. Run `python3 tools/gen_night_art.py` then the usual test suite.

Optional `hook` ids are attached by `BarricadeHooks` (no-ops until a map implements them). Example: casino slot machines use `"hook": "spinning_reel"`.

Future maps (scavenging, fairground, riverfront casino, airport, farmhouse, diner) only swap this sprite set.

## Shared rules (all kits)

- Organic illustrated silhouette, never a hard rectangular crop.
- Continuous line across the playable yard; slices overlap so HP gaps don't leave empty sky.
- Grounded contact shadow; dusk-modulated palette matching the neighborhood plate.
- Damage stages 1/2/3/0 (intact → rubble) are derived from the same illustration.
- Zombies stop against the **plank/metal front edge** (`front_u` + `BarricadeSystem.front_offset_x`).
- Perspective scale and Y-sort come from `PerspectiveScale` / `DepthSort`.
- Collision, gap logic, and ENet stay in `BarricadeSystem`.
