class_name WeaponUpgrades
extends RefCounted

## Bloons-inspired branching weapon trees. One path may reach the capstone
## tier; the other is then capped one tier lower (2-1 / 1-2, never 2-2).
## Upgrades change identity (recoil control vs spray), not just +damage.

const PATH_CONTROL := "control"
const PATH_SPRAY := "spray"
const PATHS := [PATH_CONTROL, PATH_SPRAY]
const MAX_TIER := 2
const CROSSPATH_CAP := 1

const TREES := {
	"uzi": {
		"display_name": "One-Handed Uzi",
		"paths": {
			PATH_CONTROL: {
				"name": "Recoil Control",
				"short": "CTRL",
				"tiers": [
					{
						"id": "compensator",
						"name": "Compensator",
						"cost": 10,
						"blurb": "Muzzle brake tames the climb. One-handed still kicks, but the first burst stays on a torso.",
					},
					{
						"id": "folding_stock",
						"name": "Folding Stock",
						"cost": 20,
						"blurb": "Stock unfolds against the shoulder. Recoil almost civilized; cadence pays a tax.",
					},
				],
			},
			PATH_SPRAY: {
				"name": "Spray",
				"short": "SPRAY",
				"tiers": [
					{
						"id": "extended_drum",
						"name": "Extended Drum",
						"cost": 10,
						"blurb": "Stick mag swapped for a 40-round drum. Heavier, hungrier, still one hand.",
					},
					{
						"id": "overclock",
						"name": "Overclocked Bolt",
						"cost": 20,
						"blurb": "Open bolt running hot. The mag empties before you blink, and the muzzle walks the ceiling.",
					},
				],
			},
		},
	},
}


static func has_tree(weapon_id: String) -> bool:
	return TREES.has(weapon_id)


static func tree_for(weapon_id: String) -> Dictionary:
	return TREES.get(weapon_id, {})


static func path_ids(weapon_id: String) -> PackedStringArray:
	var tree: Dictionary = tree_for(weapon_id)
	var paths: Dictionary = tree.get("paths", {})
	var out := PackedStringArray()
	for p in PATHS:
		if paths.has(p):
			out.append(p)
	return out


static func empty_ranks() -> Dictionary:
	return {PATH_CONTROL: 0, PATH_SPRAY: 0}


static func normalize_ranks(ranks: Dictionary) -> Dictionary:
	var out := empty_ranks()
	for p in PATHS:
		out[p] = clampi(int(ranks.get(p, 0)), 0, MAX_TIER)
	return out


static func path_name(weapon_id: String, path: String) -> String:
	var tree: Dictionary = tree_for(weapon_id)
	var spec: Dictionary = tree.get("paths", {}).get(path, {})
	return str(spec.get("name", path))


static func path_short(weapon_id: String, path: String) -> String:
	var tree: Dictionary = tree_for(weapon_id)
	var spec: Dictionary = tree.get("paths", {}).get(path, {})
	return str(spec.get("short", path.to_upper()))


static func tier_spec(weapon_id: String, path: String, tier: int) -> Dictionary:
	var tree: Dictionary = tree_for(weapon_id)
	var tiers: Array = tree.get("paths", {}).get(path, {}).get("tiers", [])
	if tier < 1 or tier > tiers.size():
		return {}
	return tiers[tier - 1]


static func next_tier_spec(weapon_id: String, path: String, ranks: Dictionary) -> Dictionary:
	var cur := int(normalize_ranks(ranks).get(path, 0))
	return tier_spec(weapon_id, path, cur + 1)


static func other_path(path: String) -> String:
	return PATH_SPRAY if path == PATH_CONTROL else PATH_CONTROL


static func can_buy(weapon_id: String, path: String, ranks: Dictionary, xp: int) -> Dictionary:
	if not has_tree(weapon_id):
		return {"ok": false, "reason": "unknown_weapon"}
	if path not in PATHS or not tree_for(weapon_id).get("paths", {}).has(path):
		return {"ok": false, "reason": "unknown_path"}
	var n := normalize_ranks(ranks)
	var cur: int = int(n.get(path, 0))
	if cur >= MAX_TIER:
		return {"ok": false, "reason": "maxed", "rank": cur}
	var other: int = int(n.get(other_path(path), 0))
	if other >= MAX_TIER and cur >= CROSSPATH_CAP:
		return {"ok": false, "reason": "crosspath_cap", "rank": cur, "other": other}
	var spec := tier_spec(weapon_id, path, cur + 1)
	if spec.is_empty():
		return {"ok": false, "reason": "maxed", "rank": cur}
	var cost := int(spec.get("cost", 0))
	if xp < cost:
		return {"ok": false, "reason": "not_enough_xp", "cost": cost, "xp": xp}
	return {"ok": true, "reason": "ready", "cost": cost, "tier": spec, "next_rank": cur + 1}


static func apply_purchase(ranks: Dictionary, path: String) -> Dictionary:
	var n := normalize_ranks(ranks)
	n[path] = int(n.get(path, 0)) + 1
	return n


static func flavor_for(weapon_id: String, ranks: Dictionary, base_desc: String = "") -> String:
	var n := normalize_ranks(ranks)
	var bits: Array = []
	for p in PATHS:
		var r: int = int(n.get(p, 0))
		if r <= 0:
			continue
		var spec := tier_spec(weapon_id, p, r)
		if spec.is_empty():
			continue
		bits.append(str(spec.get("name", p)))
	if bits.is_empty():
		return base_desc
	return "%s  [%s]" % [base_desc, " / ".join(bits)]


static func apply(base: WeaponData, ranks: Dictionary) -> WeaponData:
	if base == null:
		return null
	var w: WeaponData = base.duplicate()
	if not has_tree(base.id):
		return w
	var n := normalize_ranks(ranks)
	var control: int = int(n.get(PATH_CONTROL, 0))
	var spray: int = int(n.get(PATH_SPRAY, 0))
	if control >= 1:
		w.spread_degrees *= 0.55
		w.recoil_degrees *= 0.65
		w.recoil_climb *= 0.62
	if control >= 2:
		w.spread_degrees *= 0.58
		w.recoil_degrees *= 0.52
		w.recoil_climb *= 0.35
		w.rounds_per_minute *= 0.86
	if spray >= 1:
		w.mag_size = maxi(w.mag_size, 40)
		w.reload_seconds *= 1.18
	if spray >= 2:
		w.rounds_per_minute *= 1.18
		w.recoil_climb *= 1.45
		w.spread_degrees *= 1.22
		w.mag_size = maxi(w.mag_size, 40)
		w.muzzle_size = maxf(w.muzzle_size, 0.95)
	w.description = flavor_for(base.id, n, base.description)
	return w
