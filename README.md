# Shreveport Zombie Survival

Gritty 2D side-scrolling zombie survival horror set on a fictional Highland / Line Avenue stretch of **Shreveport, Louisiana**. Two survivors hold a porch through the night, scavenge at dawn, and try not to become the yard.

Built in **Godot 4.4–4.7.x** (developed against **Godot 4.7.2**). Two-player online co-op uses **ENet direct IP** (`ENetMultiplayerPeer`). Designed so more players can be added later; solo/host-only from the lobby is supported for quick tests.

## Play

1. Install [Godot 4.7.2](https://godotengine.org/download) (or any 4.4–4.7.x).
2. Import this folder as a project.
3. **Host Game** on one machine (note the port, default `24567`).
4. **Join Game** on the second machine with the host’s LAN/public IP and port.
   - Direct IP: you must be able to reach that UDP port (same LAN, or port-forward / VPN).
5. Pick **The Convict** or **Big Mike**, ready up. Host starts the night.

Solo: Host Game, Ready, Start Night without a second player.

### Controls

| Action | Binding |
| --- | --- |
| Move | A/D or arrows |
| Sprint | Shift |
| Aim | Mouse |
| Fire | Left click or J |
| Reload | Automatic (empty mag, or a short pause with a partial mag) |
| Weapons | 1–0 / - / = / [ / G cycle via Q/E: pistol, hunting rifle, revolver, shotgun, MP5, Uzi, bat, chainsaw, crossbow, Luger, Mosin, M14, double-barrel, grenade |
| Radio | T |
| Pause (local UI only) | Esc |

Pause **never** sets `get_tree().paused` — the shared session keeps running.

### Co-op rule

If at least one player is still standing when the night ends, **both** advance. The downed survivor is restored in prep. The run ends only if **both** are downed.

Each barricade line is **four independent box sections**. The first section whose HP hits zero breaks open a gap; zombies path through that hole. Remaining boxes keep their own health. A destroyed line is **not** an instant game over — they come into the yard. You keep shooting.

Barricades are a **shared, data-driven illustrated wall**: maps plug in a chroma-keyed sprite set (`data/barricade_kits/`) instead of forking the wall. See [docs/barricade_system.md](docs/barricade_system.md).

## Loop

1. **Night** — hold the barricade(s). Standard, armored (helmet), armed, **Heavy** (Night 2+: 250 HP tank), **Fat**, **Zombie Dog** (fastest roster threat — 82 speed / 48 HP, bark + bite, Night 1+), and **Armored Riot Police** (Night 3+: vest blocks torso, first headshot knocks the helmet off).
2. **Prep** — repair with materials, heal, equip scavenged guns, assign survivor NPCs.
3. **Daylight map** — shared search budget, pick a building (grocery, houses, garage, tax office). Loot and occasional recruits sync for both players.
4. After **Night 3**, pick the next hole: **Residential House** (one lane), **Rural Farm** (hay-and-tire wall, 6.0 body-width porch), **Riverfront Casino** (slot-machine wall, 6.2 body-width terrace), or **Small Commercial Property** (front + alley).

Starter loadout is the **Pistol**, **Hunting Rifle** (bolt-action, 1-tap headshots), **Revolver**, **Shotgun**, **MP5**, **One-Handed Uzi** (crazy recoil, very fast, snappy reload), **Baseball Bat**, **Chainsaw**, and **Crossbow** (piercing bolt, slow crank reload). The assault rifle still comes off the neighborhood. Hold fire on the chainsaw for a continuous buzz-saw; the bat remains a single swing.

The Uzi spends career XP on a Bloons-style two-path tree: **Recoil Control** (compensator → folding stock) vs **Spray** (extended drum → overclocked bolt). The Crossbow spends XP on broadhead pierce, quick-crank / incendiary, and explosive branches. One path may hit the capstone; the other then caps lower.

Survival time is tracked per night/location (**10 XP per minute**). Main Menu → **Unlocks** is a placeholder; weapon branches are bought from the HUD while the gun is equipped.

## Project layout

```
scenes/     UI, night defense, entities
scripts/    Autoloads, combat, world, UI (one system per script)
data/       Configurable .tres for weapons, zombies, buildings, locations; barricade kits in data/barricade_kits/
art/        Original generated environment / character sheets
audio/sfx/  Recorded CC0/PD weapon WAV (docs/AUDIO_CREDITS.md); other SFX via tools/gen_audio.py
tools/      Asset generators + headless test runner
tests/      Unit + two-process ENet session
docs/       Design notes (barricade_system.md)
```

## Tests (Linux headless)

```bash
export GODOT=/path/to/Godot_v4.7.2-stable_linux.x86_64
python3 tools/gen_audio.py
python3 tools/gen_art.py
python3 tools/run_all_tests.py
```

Covers menu/settings/pause integrity, all starter and new weapons (including shotgun buckshot, MP5 auto, one-handed Uzi spray, revolver cylinder, chainsaw buzz-saw, and the piercing crossbow), headshot vs body, helmet break, barricade 100/75/50/25/0 + breach, scavenging + survivor assignment, 3-night progression + commercial map, and a **real two-process localhost Host+Join** ENet session.

## Known limits

- Direct IP only (no Steam/EOS relay). Two PCs need UDP reachability to the host port.
- Placeholder silhouettes (Convict, Big Mike, zombies) by design — distinct, not cartoon.
- Headless CI has no GPU: automated screenshots use the GL compatibility renderer under Xvfb when available; atmospheric key art is also generated for the PR.
