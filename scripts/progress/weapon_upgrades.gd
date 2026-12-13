class_name WeaponUpgrades
extends RefCounted

## Rank trees (Uzi, Luger, later rifles) plus listed Crossbow upgrades.

const PATH_CONTROL := "control"
const PATH_SPRAY := "spray"
const PATH_ARTILLERY := "artillery"
const PATH_SNAIL := "snail"
const PATH_HEAVY := "heavy_ball"
const PATH_DRILL := "bayonet_drill"
const PATH_MARKSMAN := "marksman"
const PATH_BATTLE := "battle"
const PATHS := [PATH_CONTROL, PATH_SPRAY, PATH_ARTILLERY, PATH_SNAIL, PATH_HEAVY, PATH_DRILL, PATH_MARKSMAN, PATH_BATTLE]
const MAX_TIER := 2
const MAX_RANK := 3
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
	"mosin_nagant": {
		"display_name": "Mosin-Nagant",
		"flavor": "Iron-sight 7.62x54R. Work the bolt. Thumb the clip.",
		"paths": {
			PATH_HEAVY: {
				"id": PATH_HEAVY,
				"name": "Heavy Ball",
				"short": "AP",
				"blurb": "Armor-piercing 7.62x54R.",
				"tiers": [
					{"id": "steel_core", "name": "Steel-Core Ball", "cost": 20, "blurb": "Harder bullet. Helmets ring, vests leak."},
					{"id": "ap_762", "name": "AP 7.62x54R", "cost": 40, "blurb": "Ignores body armor. One round wrecks a lid."},
					{"id": "overpen", "name": "Overpenetration", "cost": 70, "blurb": "The round keeps going. Two more bodies behind the first."},
				],
			},
			PATH_DRILL: {
				"id": PATH_DRILL,
				"name": "Infantry Drill",
				"short": "DRILL",
				"blurb": "Work the bolt. Feed the clip.",
				"tiers": [
					{"id": "fast_bolt", "name": "Slick Bolt", "cost": 20, "blurb": "Faster bolt cycle."},
					{"id": "speedloader", "name": "Stripper-Clip Speedloader", "cost": 40, "blurb": "Thumb the clip home."},
					{"id": "spike_bayonet", "name": "Spike Bayonet", "cost": 70, "blurb": "Close-range thrust."},
				],
			},
		},
	},
	"m14": {
		"display_name": "M14 Battle Rifle",
		"flavor": "Wood-and-steel 7.62. Semi until you click the selector.",
		"paths": {
			PATH_MARKSMAN: {
				"id": PATH_MARKSMAN,
				"name": "Marksman",
				"short": "MRK",
				"blurb": "Tighter groups.",
				"tiers": [
					{"id": "match_grade_barrel", "name": "Match-Grade Barrel", "cost": 20, "blurb": "Tighter groups."},
					{"id": "glass_bedded", "name": "Glass-Bedded Action", "cost": 40, "blurb": "Clean shots find bone."},
					{"id": "kinetic_stagger", "name": "Kinetic Stagger", "cost": 70, "blurb": "A crit stops them cold."},
				],
			},
			PATH_BATTLE: {
				"id": PATH_BATTLE,
				"name": "Battle",
				"short": "BTL",
				"blurb": "Volume of 7.62.",
				"tiers": [
					{"id": "recoil_dampener", "name": "Recoil Dampener", "cost": 20, "blurb": "The wood stock still talks, just quieter."},
					{"id": "extended_box_mag", "name": "30-Round Box Mag", "cost": 40, "blurb": "A fat steel box."},
					{"id": "selector_switch", "name": "Selector Switch", "cost": 70, "blurb": "Full-auto 7.62."},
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
	var cap := max_tier_for(weapon_id) if weapon_id != "" else MAX_RANK
	if ranks is Dictionary:
		for k in out.keys():
			out[k] = clampi(int(ranks.get(k, 0)), 0, cap)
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


static func tier_data(weapon_id: String, path: String, rank: int) -> Dictionary:
	return tier_spec(weapon_id, path, rank)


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
	if path == PATH_HEAVY:
		return PATH_DRILL
	if path == PATH_DRILL:
		return PATH_HEAVY
	if path == PATH_MARKSMAN:
		return PATH_BATTLE
	if path == PATH_BATTLE:
		return PATH_MARKSMAN
	return PATH_SPRAY


static func max_tier_for(weapon_id: String) -> int:
	var m := 0
	for p in TREES.get(weapon_id, {}).get("paths", {}).values():
		m = maxi(m, int((p.get("tiers", []) as Array).size()))
	return m if m > 0 else MAX_TIER


static func max_allowed_rank(weapon_id: String, ranks: Dictionary, path: String) -> int:
	var other := int(normalize_ranks(ranks, weapon_id).get(other_path(path), 0))
	var max_t := max_tier_for(weapon_id)
	if weapon_id == "mosin_nagant":
		if other >= max_t:
			return 2
		return max_t
	if other >= 2:
		return CROSSPATH_CAP
	return max_t


static func can_buy(a = "", b = null, c = null, d = 0) -> Dictionary:
	var weapon_id := ""
	var path := ""
	var ranks := {}
	var xp := 0
	if a is Dictionary:
		ranks = a
		weapon_id = str(b)
		path = str(c)
		xp = int(d)
	elif b is Dictionary:
		weapon_id = str(a)
		ranks = b
		path = str(c)
		xp = int(d)
	else:
		weapon_id = str(a)
		path = str(b)
		ranks = c if c is Dictionary else {}
		xp = int(d)
	if not has_tree(weapon_id):
		return {"ok": false, "reason": "unknown_weapon"}
	if path not in PATHS or not TREES.get(weapon_id, {}).get("paths", {}).has(path):
		return {"ok": false, "reason": "unknown_path"}
	var n := normalize_ranks(ranks, weapon_id)
	var cur: int = int(n.get(path, 0))
	var cap := max_allowed_rank(weapon_id, n, path)
	if cur >= cap:
		var reason := "crosspath_cap"
		if weapon_id == "m14":
			reason = "cross_path_lock"
		elif weapon_id == "mosin_nagant":
			reason = "cross_path"
		elif weapon_id == "luger_p08":
			reason = "capstone_exclusive"
		if cur >= max_tier_for(weapon_id):
			reason = "maxed"
		return {"ok": false, "reason": reason, "rank": cur, "other": int(n.get(other_path(path), 0))}
	var spec := tier_spec(weapon_id, path, cur + 1)
	if spec.is_empty():
		return {"ok": false, "reason": "maxed", "rank": cur}
	var cost := int(spec.get("cost", 0))
	if xp < cost:
		return {"ok": false, "reason": "not_enough_xp", "cost": cost, "xp": xp}
	return {"ok": true, "reason": "ready", "cost": cost, "tier": spec, "next_rank": cur + 1}


static func apply_purchase(ranks: Dictionary, path: String, weapon_id: String = "") -> Dictionary:
	var n := normalize_ranks(ranks, weapon_id)
	var cap := max_allowed_rank(weapon_id, n, path) if weapon_id != "" else MAX_TIER
	n[path] = mini(cap, int(n.get(path, 0)) + 1)
	return n


static func is_branching_choice(a = null, b = null, c = null) -> bool:
	if a is Dictionary:
		var wid := ""
		if a.has(PATH_MARKSMAN) or a.has(PATH_BATTLE):
			wid = "m14"
		elif a.has(PATH_HEAVY) or a.has(PATH_DRILL):
			wid = "mosin_nagant"
		elif a.has(PATH_ARTILLERY) or a.has(PATH_SNAIL):
			wid = "luger_p08"
		elif a.has(PATH_CONTROL) or a.has(PATH_SPRAY):
			wid = "uzi"
		var n := normalize_ranks(a, wid)
		var vals: Array = []
		for k in n.keys():
			vals.append(int(n[k]))
		vals.sort()
		if vals.size() < 2:
			return false
		return int(vals[-1]) >= 2 and int(vals[-2]) <= CROSSPATH_CAP
	return has_tree(str(a)) and str(b) != str(c) and str(b) != "" and str(c) != ""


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
	elif base.id == "mosin_nagant":
		_apply_mosin(w, int(n.get(PATH_HEAVY, 0)), int(n.get(PATH_DRILL, 0)))
	elif base.id == "m14":
		_apply_m14(w, int(n.get(PATH_MARKSMAN, 0)), int(n.get(PATH_BATTLE, 0)))
	return w



static func _apply_mosin(w: WeaponData, heavy: int, drill: int) -> void:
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
		w.reload_seconds = w.reload_seconds * 0.55
	if drill >= 3:
		w.bayonet_range = 86.0
		w.bayonet_damage = 46.0


static func _apply_m14(w: WeaponData, marksman: int, battle: int) -> void:
	if marksman >= 1:
		w.spread_degrees = minf(w.spread_degrees, 0.22)
		w.falloff_start = maxf(w.falloff_start, 860.0)
		w.min_damage_factor = maxf(w.min_damage_factor, 0.88)
		w.projectile_speed = maxf(w.projectile_speed, 1900.0)
	if marksman >= 2:
		w.crit_chance = maxf(w.crit_chance, 0.28)
		w.crit_multiplier = maxf(w.crit_multiplier, 1.85)
		w.headshot_multiplier = maxf(w.headshot_multiplier, 2.55)
	if marksman >= 3:
		w.stagger_seconds = maxf(w.stagger_seconds, 0.55)
		w.crit_chance = maxf(w.crit_chance, 0.28)
	if battle >= 1:
		w.recoil_degrees = minf(w.recoil_degrees, 1.65)
	if battle >= 2:
		w.mag_size = maxi(w.mag_size, 30)
		w.reload_seconds = minf(w.reload_seconds, 2.25)
	if battle >= 3:
		w.automatic = true
		w.rounds_per_minute = maxf(w.rounds_per_minute, 520.0)
		w.spread_degrees = maxf(w.spread_degrees, 1.35)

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


