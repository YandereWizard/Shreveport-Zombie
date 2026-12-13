class_name WeaponUpgrades
extends RefCounted

## Rank trees (Uzi, Luger, later rifles) plus listed Crossbow upgrades.

const PATH_CONTROL := "control"
const PATH_SPRAY := "spray"
const PATH_ARTILLERY := "artillery"
const PATH_SNAIL := "snail"
const PATHS := [PATH_CONTROL, PATH_SPRAY, PATH_ARTILLERY, PATH_SNAIL]
const MAX_TIER := 2
const CROSSPATH_CAP := 1

const MAX_PATHS := 2
const MAX_SPECIALIZED_PATHS := 1

const PATH_BROADHEAD := "broadhead"
const PATH_CRANK := "quick_crank"
const PATH_DEMO := "demolition"

const TREES := {
	"uzi": {
		"display_name": "One-Handed Uzi",
		"flavor": "Open-bolt 9mm. Recoil Control vs Spray.",
		"paths": {
			PATH_CONTROL: {
				"id": PATH_CONTROL,
				"name": "Recoil Control",
				"short": "CTRL",
				"blurb": "Tame the climb.",
				"tiers": [
					{"id": "compensator", "name": "Compensator", "cost": 10, "blurb": "Muzzle brake tames the climb. One-handed still kicks, but the first burst stays on a torso."},
					{"id": "folding_stock", "name": "Folding Stock", "cost": 20, "blurb": "Stock unfolds against the shoulder. Recoil almost civilized; cadence pays a tax."},
				],
			},
			PATH_SPRAY: {
				"id": PATH_SPRAY,
				"name": "Spray",
				"short": "SPRAY",
				"blurb": "Empty the stick.",
				"tiers": [
					{"id": "extended_drum", "name": "Extended Drum", "cost": 10, "blurb": "Stick mag swapped for a 40-round drum. Heavier, hungrier, still one hand."},
					{"id": "overclock", "name": "Overclocked Bolt", "cost": 20, "blurb": "Open bolt running hot. The mag empties before you blink, and the muzzle walks the ceiling."},
				],
			},
		},
	},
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
					{"id": "artillery_barrel", "name": "Artillery Barrel", "cost": 15, "blurb": "Longer 9mm barrel. Tight cone, holds damage farther than the starter pistol."},
					{"id": "precision_toggle", "name": "Precision Toggle", "cost": 40, "blurb": "Headshot multiplier. Clean cranial hits drop walkers the way the hunting rifle does."},
				],
			},
			PATH_SNAIL: {
				"id": PATH_SNAIL,
				"name": "Snail Drum",
				"blurb": "Trommelmagazin volume, then a rapid toggle.",
				"tiers": [
					{"id": "snail_drum", "name": "Snail-Drum Mag", "cost": 15, "blurb": "32-round snail drum. Slow toggle reload, porch-clearing magazine."},
					{"id": "rapid_toggle", "name": "Rapid Toggle Fire", "cost": 40, "blurb": "The lock cycles as fast as you can mash. Semi becomes a snappy auto burst."},
				],
			},
		},
	},
}


static func trees() -> Dictionary:
	return TREES


static func has_tree(weapon_id: String) -> bool:
	return TREES.has(weapon_id)


static func has_listed_tree(weapon_id: String) -> bool:
	return not upgrades_for_weapon(weapon_id).is_empty()


static func tree_for(weapon_id: String) -> Dictionary:
	if TREES.has(weapon_id):
		return TREES[weapon_id]
	return listed_tree_for(weapon_id)


static func listed_tree_for(weapon_id: String) -> Dictionary:
	if weapon_id == "crossbow":
		return {
			"weapon_id": "crossbow",
			"display_name": "Crossbow",
			"blurb": "Line them up. Crank. Loose. Pick a branch — you cannot master every path.",
			"paths": [
				{"id": PATH_BROADHEAD, "name": "Broadhead", "tag": "Pierce", "upgrades": [_u("crossbow_broadhead_1"), _u("crossbow_broadhead_2")]},
				{"id": PATH_CRANK, "name": "Quick-Crank", "tag": "Tempo / Fire", "upgrades": [_u("crossbow_crank_1"), _u("crossbow_crank_2")]},
				{"id": PATH_DEMO, "name": "Demolition", "tag": "Explosive", "upgrades": [_u("crossbow_demo_1"), _u("crossbow_demo_2")]},
			],
		}
	return {}


static func path_ids(weapon_id: String) -> PackedStringArray:
	var tree: Dictionary = TREES.get(weapon_id, {})
	var paths: Dictionary = tree.get("paths", {})
	var out := PackedStringArray()
	for p in PATHS:
		if paths.has(p):
			out.append(p)
	return out


static func empty_ranks(weapon_id: String = "") -> Dictionary:
	if weapon_id != "" and TREES.has(weapon_id):
		var out := {}
		for p in TREES[weapon_id].get("paths", {}).keys():
			out[p] = 0
		return out
	return {PATH_CONTROL: 0, PATH_SPRAY: 0, PATH_ARTILLERY: 0, PATH_SNAIL: 0}


static func normalize_ranks(ranks = null, weapon_id: String = "") -> Dictionary:
	var out := empty_ranks(weapon_id)
	if ranks is Dictionary:
		for k in out.keys():
			out[k] = clampi(int(ranks.get(k, 0)), 0, MAX_TIER)
	return out


static func path_name(weapon_id: String, path: String) -> String:
	var spec: Dictionary = TREES.get(weapon_id, {}).get("paths", {}).get(path, {})
	return str(spec.get("name", path))


static func path_short(weapon_id: String, path: String) -> String:
	var spec: Dictionary = TREES.get(weapon_id, {}).get("paths", {}).get(path, {})
	return str(spec.get("short", path.to_upper()))


static func tier_spec(weapon_id: String, path: String, tier: int) -> Dictionary:
	var tiers: Array = TREES.get(weapon_id, {}).get("paths", {}).get(path, {}).get("tiers", [])
	if tier < 1 or tier > tiers.size():
		return {}
	return tiers[tier - 1]


static func tier_info(weapon_id: String, path: String, tier: int) -> Dictionary:
	return tier_spec(weapon_id, path, tier)


static func next_tier_spec(weapon_id: String, path: String, ranks: Dictionary) -> Dictionary:
	var cur := int(normalize_ranks(ranks, weapon_id).get(path, 0))
	return tier_spec(weapon_id, path, cur + 1)


static func other_path(path: String) -> String:
	if path == PATH_CONTROL:
		return PATH_SPRAY
	if path == PATH_SPRAY:
		return PATH_CONTROL
	if path == PATH_ARTILLERY:
		return PATH_SNAIL
	if path == PATH_SNAIL:
		return PATH_ARTILLERY
	return PATH_SPRAY


static func can_buy(weapon_id: String, path: String, ranks: Dictionary, xp: int) -> Dictionary:
	if not has_tree(weapon_id):
		return {"ok": false, "reason": "unknown_weapon"}
	if path not in PATHS or not TREES.get(weapon_id, {}).get("paths", {}).has(path):
		return {"ok": false, "reason": "unknown_path"}
	var n := normalize_ranks(ranks, weapon_id)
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
	if n.has(path):
		n[path] = mini(MAX_TIER, int(n.get(path, 0)) + 1)
	else:
		n[path] = 1
	return n


static func flavor_for(weapon_id: String, ranks: Dictionary, base_desc: String = "") -> String:
	var n := normalize_ranks(ranks, weapon_id)
	var bits: Array = []
	for p in path_ids(weapon_id):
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


static func apply(base: WeaponData, owned = null) -> WeaponData:
	if base == null:
		return null
	if owned is Dictionary:
		return _apply_ranks(base, owned)
	var ids: Array = []
	if owned is Array or owned is PackedStringArray:
		for s in owned:
			ids.append(str(s))
	return _apply_listed(base, ids)


static func _apply_ranks(base: WeaponData, ranks: Dictionary) -> WeaponData:
	var w: WeaponData = base.duplicate()
	if not has_tree(base.id):
		return w
	var n := normalize_ranks(ranks, base.id)
	if base.id == "uzi":
		_apply_uzi(w, int(n.get(PATH_CONTROL, 0)), int(n.get(PATH_SPRAY, 0)))
		w.description = flavor_for(base.id, n, base.description)
	elif base.id == "luger_p08":
		_apply_luger(w, int(n.get(PATH_ARTILLERY, 0)), int(n.get(PATH_SNAIL, 0)))
	return w


static func _apply_uzi(w: WeaponData, control: int, spray: int) -> void:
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


static func upgrade_cost(weapon_id: String, path: String, tier: int) -> int:
	return int(tier_spec(weapon_id, path, tier).get("cost", 0))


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


static func all_upgrades() -> Array:
	return [
		{
			"id": "crossbow_broadhead_1",
			"weapon": "crossbow",
			"path": PATH_BROADHEAD,
			"tier": 1,
			"name": "Broadhead Bolts",
			"description": "Heavier cutting heads. More body damage; still punches through two.",
			"cost": 15,
			"effects": {"damage_add": 10.0, "headshot_add": 0.2},
		},
		{
			"id": "crossbow_broadhead_2",
			"weapon": "crossbow",
			"path": PATH_BROADHEAD,
			"tier": 2,
			"name": "Razor Quarrels",
			"description": "Deeper pierce — three zombies in a line, double headshots still on the table.",
			"cost": 30,
			"effects": {"damage_add": 8.0, "pierce_add": 1, "bolt_kind": "broadhead"},
		},
		{
			"id": "crossbow_crank_1",
			"weapon": "crossbow",
			"path": PATH_CRANK,
			"tier": 1,
			"name": "Quick Crank",
			"description": "A shorter windlass. The string comes back faster. Still slower than a pistol mag.",
			"cost": 15,
			"effects": {"reload_mul": 0.58},
		},
		{
			"id": "crossbow_crank_2",
			"weapon": "crossbow",
			"path": PATH_CRANK,
			"tier": 2,
			"name": "Incendiary Bolts",
			"description": "Pitch-soaked shafts. They keep burning after they punch through.",
			"cost": 30,
			"effects": {
				"reload_mul": 0.88,
				"burn_add": 14.0,
				"bolt_kind": "incendiary",
				"tracer": Color(1.0, 0.42, 0.12, 0.98),
			},
		},
		{
			"id": "crossbow_demo_1",
			"weapon": "crossbow",
			"path": PATH_DEMO,
			"tier": 1,
			"name": "Barbed Tips",
			"description": "They tear on the way through. Meaner body shots, same two-zombie line.",
			"cost": 15,
			"effects": {"damage_add": 12.0},
		},
		{
			"id": "crossbow_demo_2",
			"weapon": "crossbow",
			"path": PATH_DEMO,
			"tier": 2,
			"name": "Explosive Bolts",
			"description": "The bolt detonates. Splash instead of a third body — trade pierce for boom.",
			"cost": 35,
			"effects": {
				"damage_add": 6.0,
				"pierce_set": 1,
				"splash_radius": 92.0,
				"splash_factor": 0.62,
				"bolt_kind": "explosive",
				"tracer": Color(1.0, 0.62, 0.18, 0.98),
			},
		},
	]


static func get_upgrade(upgrade_id: String) -> Dictionary:
	for u in all_upgrades():
		if str(u.get("id", "")) == upgrade_id:
			return u
	return {}


static func upgrades_for_weapon(weapon_id: String) -> Array:
	var out: Array = []
	for u in all_upgrades():
		if str(u.get("weapon", "")) == weapon_id:
			out.append(u)
	return out


static func path_tier(owned: Array, weapon_id: String, path_id: String) -> int:
	var tier := 0
	for u in upgrades_for_weapon(weapon_id):
		if str(u.get("path", "")) != path_id:
			continue
		if str(u.get("id", "")) in owned:
			tier = maxi(tier, int(u.get("tier", 0)))
	return tier


static func specialized_path_count(owned: Array, weapon_id: String) -> int:
	var n := 0
	var seen: Dictionary = {}
	for u in upgrades_for_weapon(weapon_id):
		if str(u.get("id", "")) not in owned:
			continue
		if int(u.get("tier", 0)) < 2:
			continue
		var p := str(u.get("path", ""))
		if p != "" and not seen.has(p):
			seen[p] = true
			n += 1
	return n


static func owned_path_count(owned: Array, weapon_id: String) -> int:
	var seen: Dictionary = {}
	for u in upgrades_for_weapon(weapon_id):
		if str(u.get("id", "")) not in owned:
			continue
		var p := str(u.get("path", ""))
		if p != "":
			seen[p] = true
	return seen.size()


static func can_purchase_listed(weapon_id: String, upgrade_id: String, owned: Array, xp: int) -> Dictionary:
	var u := get_upgrade(upgrade_id)
	if u.is_empty() or str(u.get("weapon", "")) != weapon_id:
		return {"ok": false, "reason": "unknown"}
	if upgrade_id in owned:
		return {"ok": false, "reason": "owned"}
	var cost := int(u.get("cost", 0))
	if xp < cost:
		return {"ok": false, "reason": "xp"}
	var path := str(u.get("path", ""))
	var tier := int(u.get("tier", 1))
	if tier > 1:
		var prev := _previous_in_path(weapon_id, path, tier)
		if prev != "" and prev not in owned:
			return {"ok": false, "reason": "locked"}
	var paths_now := owned_path_count(owned, weapon_id)
	var already_on_path := path_tier(owned, weapon_id, path) > 0
	if not already_on_path and paths_now >= MAX_PATHS:
		return {"ok": false, "reason": "path_limit"}
	if tier >= 2:
		var specs := specialized_path_count(owned, weapon_id)
		if specs >= MAX_SPECIALIZED_PATHS and path_tier(owned, weapon_id, path) < 2:
			return {"ok": false, "reason": "specialization"}
	return {"ok": true, "reason": "ok", "cost": cost}


static func _apply_listed(weapon: WeaponData, owned: Array) -> WeaponData:
	var w: WeaponData = weapon.duplicate()
	if owned.is_empty():
		return w
	for u in upgrades_for_weapon(w.id):
		if str(u.get("id", "")) not in owned:
			continue
		_apply_effects(w, u.get("effects", {}))
	return w


static func _previous_in_path(weapon_id: String, path_id: String, tier: int) -> String:
	for u in upgrades_for_weapon(weapon_id):
		if str(u.get("path", "")) == path_id and int(u.get("tier", 0)) == tier - 1:
			return str(u.get("id", ""))
	return ""


static func _u(upgrade_id: String) -> Dictionary:
	return get_upgrade(upgrade_id)


static func _apply_effects(w: WeaponData, effects: Dictionary) -> void:
	if effects.has("damage_add"):
		w.damage += float(effects["damage_add"])
	if effects.has("headshot_add"):
		w.headshot_multiplier += float(effects["headshot_add"])
	if effects.has("pierce_add"):
		w.pierce_count = maxi(1, int(w.pierce_count) + int(effects["pierce_add"]))
	if effects.has("pierce_set"):
		w.pierce_count = maxi(1, int(effects["pierce_set"]))
	if effects.has("reload_mul"):
		w.reload_seconds = maxf(0.35, w.reload_seconds * float(effects["reload_mul"]))
	if effects.has("burn_add"):
		w.burn_damage += float(effects["burn_add"])
	if effects.has("splash_radius"):
		w.splash_radius = float(effects["splash_radius"])
	if effects.has("splash_factor"):
		w.splash_factor = float(effects["splash_factor"])
	if effects.has("bolt_kind"):
		w.bolt_kind = str(effects["bolt_kind"])
	if effects.has("tracer"):
		w.tracer_color = effects["tracer"] as Color


static func can_purchase(weapon_id: String, path_or_id: String, owned_or_ranks, xp: int, has_wpn: bool = true) -> Dictionary:
	if owned_or_ranks is Dictionary:
		if not has_wpn:
			return {"ok": false, "reason": "locked_weapon"}
		var gate := can_buy(weapon_id, path_or_id, owned_or_ranks, xp)
		if not gate.get("ok", false):
			var reason := str(gate.get("reason", ""))
			if reason == "not_enough_xp":
				gate["reason"] = "xp"
			elif reason == "crosspath_cap":
				gate["reason"] = "capstone_exclusive"
			elif reason == "unknown_weapon":
				gate["reason"] = "no_tree"
			elif reason == "unknown_path":
				gate["reason"] = "bad_path"
			return gate
		var spec = gate.get("tier", {})
		if spec is Dictionary:
			gate["id"] = str(spec.get("id", ""))
			gate["name"] = str(spec.get("name", ""))
			gate["tier"] = int(gate.get("next_rank", spec.get("tier", 1)))
		return gate
	var ids: Array = []
	if owned_or_ranks is Array or owned_or_ranks is PackedStringArray:
		for s in owned_or_ranks:
			ids.append(str(s))
	return can_purchase_listed(weapon_id, path_or_id, ids, xp)


