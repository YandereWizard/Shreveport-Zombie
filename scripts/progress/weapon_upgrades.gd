class_name WeaponUpgrades
extends RefCounted

## Bloons-style two-path weapon trees. Crosspath T1 of both paths;
## T2 capstones are mutually exclusive so each gun picks an identity.

const PATH_ARTILLERY := "artillery"
const PATH_SNAIL := "snail"
const PATHS := [PATH_ARTILLERY, PATH_SNAIL]
const MAX_TIER := 2


static func empty_ranks() -> Dictionary:
	return {PATH_ARTILLERY: 0, PATH_SNAIL: 0}


static func normalize_ranks(raw) -> Dictionary:
	var out := empty_ranks()
	if raw is Dictionary:
		out[PATH_ARTILLERY] = clampi(int(raw.get(PATH_ARTILLERY, raw.get("a", 0))), 0, MAX_TIER)
		out[PATH_SNAIL] = clampi(int(raw.get(PATH_SNAIL, raw.get("b", 0))), 0, MAX_TIER)
	return out


static func trees() -> Dictionary:
	return {
		"luger_p08": {
			"weapon_id": "luger_p08",
			"display_name": "Luger P08",
			"flavor": "WWII German toggle-lock. Two specialist paths — pick a capstone.",
			"paths": {
				PATH_ARTILLERY: {
					"id": PATH_ARTILLERY,
					"name": "Artillery",
					"blurb": "Long barrel, toggle-lock precision.",
					"tiers": [
						{
							"id": "artillery_barrel",
							"name": "Artillery Barrel",
							"cost": 15,
							"blurb": "Longer 9mm barrel. Tight cone, holds damage farther than the starter pistol.",
						},
						{
							"id": "precision_toggle",
							"name": "Precision Toggle",
							"cost": 40,
							"blurb": "Headshot multiplier. Clean cranial hits drop walkers the way the hunting rifle does.",
						},
					],
				},
				PATH_SNAIL: {
					"id": PATH_SNAIL,
					"name": "Snail Drum",
					"blurb": "Trommelmagazin volume, then a rapid toggle.",
					"tiers": [
						{
							"id": "snail_drum",
							"name": "Snail-Drum Mag",
							"cost": 15,
							"blurb": "32-round snail drum. Slow toggle reload, porch-clearing magazine.",
						},
						{
							"id": "rapid_toggle",
							"name": "Rapid Toggle Fire",
							"cost": 40,
							"blurb": "The lock cycles as fast as you can mash. Semi becomes a snappy auto burst.",
						},
					],
				},
			},
		},
	}


static func tree_for(weapon_id: String) -> Dictionary:
	return trees().get(weapon_id, {})


static func has_tree(weapon_id: String) -> bool:
	return not tree_for(weapon_id).is_empty()


static func path_ids(weapon_id: String) -> Array:
	var tree: Dictionary = tree_for(weapon_id)
	if tree.is_empty():
		return []
	var paths: Dictionary = tree.get("paths", {})
	var out: Array = []
	for k in PATHS:
		if paths.has(k):
			out.append(k)
	return out


static func tier_info(weapon_id: String, path: String, tier: int) -> Dictionary:
	var tree: Dictionary = tree_for(weapon_id)
	var paths: Dictionary = tree.get("paths", {})
	var p: Dictionary = paths.get(path, {})
	var tiers: Array = p.get("tiers", [])
	if tier < 1 or tier > tiers.size():
		return {}
	return tiers[tier - 1]


static func upgrade_cost(weapon_id: String, path: String, tier: int) -> int:
	var info := tier_info(weapon_id, path, tier)
	return int(info.get("cost", 0))


static func other_path(path: String) -> String:
	if path == PATH_ARTILLERY:
		return PATH_SNAIL
	return PATH_ARTILLERY


static func can_purchase(weapon_id: String, path: String, ranks: Dictionary, xp: int, owned: bool) -> Dictionary:
	if not owned:
		return {"ok": false, "reason": "locked_weapon"}
	if not has_tree(weapon_id):
		return {"ok": false, "reason": "no_tree"}
	if path not in PATHS:
		return {"ok": false, "reason": "bad_path"}
	var cur := normalize_ranks(ranks)
	var next_tier: int = int(cur.get(path, 0)) + 1
	if next_tier > MAX_TIER:
		return {"ok": false, "reason": "maxed"}
	if next_tier == 2 and int(cur.get(other_path(path), 0)) >= 2:
		return {"ok": false, "reason": "capstone_exclusive"}
	var cost := upgrade_cost(weapon_id, path, next_tier)
	if xp < cost:
		return {"ok": false, "reason": "xp", "cost": cost, "xp": xp}
	var info := tier_info(weapon_id, path, next_tier)
	return {
		"ok": true,
		"reason": "ready",
		"path": path,
		"tier": next_tier,
		"cost": cost,
		"id": str(info.get("id", "")),
		"name": str(info.get("name", "")),
	}


static func apply_purchase(ranks: Dictionary, path: String) -> Dictionary:
	var cur := normalize_ranks(ranks)
	var next_tier: int = int(cur.get(path, 0)) + 1
	if next_tier <= MAX_TIER:
		cur[path] = next_tier
	return cur


static func apply(base: WeaponData, ranks: Dictionary) -> WeaponData:
	if base == null:
		return null
	var cur := normalize_ranks(ranks)
	var a: int = int(cur.get(PATH_ARTILLERY, 0))
	var b: int = int(cur.get(PATH_SNAIL, 0))
	if a <= 0 and b <= 0:
		return base
	var w: WeaponData = base.duplicate()
	if w.id == "luger_p08":
		_apply_luger(w, a, b)
	return w


static func _apply_luger(w: WeaponData, artillery: int, snail: int) -> void:
	if artillery >= 1:
		w.spread_degrees = 0.35
		w.max_range = 1400.0
		w.projectile_speed = 1750.0
		w.falloff_start = 820.0
		w.min_damage_factor = 0.88
		w.recoil_degrees = 1.15
		w.muzzle_size = 1.15
	if artillery >= 2:
		w.headshot_multiplier = 3.8
		w.instant_headshot = true
	if snail >= 1:
		w.mag_size = 32
		w.reload_seconds = 2.05
	if snail >= 2:
		w.rounds_per_minute = 480.0
		w.automatic = true
		w.recoil_degrees = 1.35
	if artillery >= 2:
		w.display_name = "Luger P08 Artillery"
		w.description = "Precision toggle. A clean headshot drops them the way a deer rifle does."
	elif snail >= 2:
		w.display_name = "Luger P08 Snail"
		w.description = "Rapid toggle fire. The lock cycles as fast as you mash the trigger."
	elif artillery >= 1 and snail >= 1:
		w.description = "Artillery barrel plus snail drum. Long shots, long mag — pick a capstone."
	elif artillery >= 1:
		w.description = "Artillery barrel. The 9mm holds a tight cone past the yard."
	elif snail >= 1:
		w.description = "Snail-drum mag. Thirty-two in the trommel, then a slow toggle reload."
