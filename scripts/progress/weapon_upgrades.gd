class_name WeaponUpgrades
extends RefCounted

## Bloons-style branching weapon trees. Two paths of three tiers: you can
## mix them, but taking the 3rd tier on one path caps the other at 2
## (3/2 or 2/3, never 3/3). Effects are playstyle forks, not raw +damage.

const PATH_HEAVY := "heavy_ball"
const PATH_DRILL := "bayonet_drill"
const TIERS := 3
const CROSS_PATH_CAP := 2

const TREES := {
	"mosin_nagant": {
		"display_name": "Mosin-Nagant",
		"flavor": "Iron-sight 7.62×54R. Work the bolt. Thumb the clip.",
		"paths": {
			PATH_HEAVY: {
				"name": "Heavy Ball",
				"flavor": "Armor-piercing 7.62×54R. Punch through the pile.",
				"tiers": [
					{
						"id": "steel_core",
						"name": "Steel-Core Ball",
						"cost": 20,
						"blurb": "Harder bullet. Helmets ring, vests leak.",
					},
					{
						"id": "ap_762",
						"name": "AP 7.62×54R",
						"cost": 40,
						"blurb": "Ignores body armor. One round wrecks a lid.",
					},
					{
						"id": "overpen",
						"name": "Overpenetration",
						"cost": 70,
						"blurb": "The round keeps going. Two more bodies behind the first.",
					},
				],
			},
			PATH_DRILL: {
				"name": "Infantry Drill",
				"flavor": "Work the bolt. Feed the clip. Stick the close ones.",
				"tiers": [
					{
						"id": "fast_bolt",
						"name": "Slick Bolt",
						"cost": 20,
						"blurb": "Faster bolt cycle. Still a Mosin, just less sluggish.",
					},
					{
						"id": "speedloader",
						"name": "Stripper-Clip Speedloader",
						"cost": 40,
						"blurb": "Thumb the clip home. Mag dump, then another.",
					},
					{
						"id": "spike_bayonet",
						"name": "Spike Bayonet",
						"cost": 70,
						"blurb": "Close-range thrust. No round spent if they're in reach.",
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
	for k in paths.keys():
		out.append(str(k))
	return out


static func empty_ranks() -> Dictionary:
	return {PATH_HEAVY: 0, PATH_DRILL: 0}


static func ranks_for(purchased: Dictionary, weapon_id: String) -> Dictionary:
	var rec: Dictionary = purchased.get(weapon_id, {})
	if typeof(rec) != TYPE_DICTIONARY:
		return empty_ranks()
	return {
		PATH_HEAVY: clampi(int(rec.get(PATH_HEAVY, 0)), 0, TIERS),
		PATH_DRILL: clampi(int(rec.get(PATH_DRILL, 0)), 0, TIERS),
	}


static func path_rank(purchased: Dictionary, weapon_id: String, path: String) -> int:
	return int(ranks_for(purchased, weapon_id).get(path, 0))


static func next_tier(purchased: Dictionary, weapon_id: String, path: String) -> int:
	return path_rank(purchased, weapon_id, path) + 1


static func other_path(path: String) -> String:
	return PATH_DRILL if path == PATH_HEAVY else PATH_HEAVY


static func can_buy(purchased: Dictionary, weapon_id: String, path: String, xp: int) -> Dictionary:
	if not has_tree(weapon_id):
		return {"ok": false, "reason": "no_tree"}
	if path != PATH_HEAVY and path != PATH_DRILL:
		return {"ok": false, "reason": "bad_path"}
	var rank := path_rank(purchased, weapon_id, path)
	if rank >= TIERS:
		return {"ok": false, "reason": "maxed"}
	var other := path_rank(purchased, weapon_id, other_path(path))
	var want := rank + 1
	if want > CROSS_PATH_CAP and other >= TIERS:
		return {"ok": false, "reason": "cross_path"}
	if want >= TIERS and other > CROSS_PATH_CAP:
		return {"ok": false, "reason": "cross_path"}
	var cost := tier_cost(weapon_id, path, want)
	if xp < cost:
		return {"ok": false, "reason": "xp", "cost": cost, "xp": xp}
	return {"ok": true, "reason": "ok", "cost": cost, "tier": want}


static func tier_cost(weapon_id: String, path: String, tier: int) -> int:
	var spec := _tier_spec(weapon_id, path, tier)
	return int(spec.get("cost", 0))


static func _tier_spec(weapon_id: String, path: String, tier: int) -> Dictionary:
	var tree: Dictionary = tree_for(weapon_id)
	var paths: Dictionary = tree.get("paths", {})
	var p: Dictionary = paths.get(path, {})
	var tiers: Array = p.get("tiers", [])
	var idx := tier - 1
	if idx < 0 or idx >= tiers.size():
		return {}
	var spec = tiers[idx]
	return spec if typeof(spec) == TYPE_DICTIONARY else {}


static func buy(purchased: Dictionary, weapon_id: String, path: String, xp: int) -> Dictionary:
	var gate := can_buy(purchased, weapon_id, path, xp)
	if not bool(gate.get("ok", false)):
		return gate
	var rec: Dictionary = purchased.get(weapon_id, empty_ranks()).duplicate(true)
	rec[path] = int(gate.tier)
	purchased[weapon_id] = rec
	return {
		"ok": true,
		"reason": "bought",
		"cost": int(gate.cost),
		"xp_left": xp - int(gate.cost),
		"ranks": ranks_for(purchased, weapon_id),
		"path": path,
		"tier": int(gate.tier),
	}


static func apply(base: WeaponData, purchased: Dictionary) -> WeaponData:
	if base == null:
		return null
	var w: WeaponData = base.duplicate() as WeaponData
	if w == null:
		return base
	if not has_tree(w.id):
		return w
	var ranks := ranks_for(purchased, w.id)
	var heavy: int = int(ranks.get(PATH_HEAVY, 0))
	var drill: int = int(ranks.get(PATH_DRILL, 0))
	if w.id == "mosin_nagant":
		if heavy >= 1:
			w.damage += 14.0
			w.armor_pierce = maxf(w.armor_pierce, 0.35)
		if heavy >= 2:
			w.ignore_body_armor = true
			w.armor_pierce = 1.0
		if heavy >= 3:
			w.pierce_count = maxi(w.pierce_count, 2)
		if drill >= 1:
			w.rounds_per_minute = w.rounds_per_minute * 1.38
			if w.bolt_cycle_seconds > 0.0:
				w.bolt_cycle_seconds *= 0.72
		if drill >= 2:
			w.reload_seconds = w.reload_seconds * 0.58
		if drill >= 3:
			w.bayonet_range = 86.0
			w.bayonet_damage = 46.0
	return w


static func is_branching_choice(weapon_id: String, path_a: String, path_b: String) -> bool:
	return has_tree(weapon_id) and path_a != path_b and (path_a in [PATH_HEAVY, PATH_DRILL]) and (path_b in [PATH_HEAVY, PATH_DRILL])
