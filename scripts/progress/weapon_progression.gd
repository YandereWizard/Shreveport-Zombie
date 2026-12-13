class_name WeaponProgression
extends RefCounted

## Bloons-style branching weapon trees. One path may reach T3; others cap at T2.
## Exclusive ammo groups (slug vs dragon's breath) cannot mix.

const T3_PATH_CAP := 1
const OTHER_PATH_CAP := 2

const TREES := {
	"double_barrel": {
		"display_name": "Double-Barrel Shotgun",
		"flavor": "Two shells. Then you break it open and start over.",
		"paths": [
			{
				"id": "sawed",
				"name": "Sawed-Off",
				"blurb": "Crowd control. Wider blast, both barrels, knockback.",
				"nodes": [
					{
						"id": "sawn_barrels",
						"name": "Sawed-Off",
						"tier": 1,
						"cost": 20,
						"desc": "Cut the barrels. Wider cone, nastier porch punch, a hair less reach.",
						"mods": {
							"spread_degrees": 16.0,
							"max_range": 220.0,
							"falloff_start": 70.0,
							"min_damage_factor": 0.12,
							"muzzle_size+": 0.35,
							"reload_seconds+": -0.25,
							"recoil_degrees+": 1.6,
						},
					},
					{
						"id": "both_barrels",
						"name": "Both Barrels",
						"tier": 2,
						"cost": 40,
						"desc": "Dump both shells in one trigger pull. Sixteen pellets. Then the break-action.",
						"mods": {
							"shells_per_shot": 2,
							"knockback": 96.0,
							"recoil_degrees+": 3.2,
							"muzzle_size+": 0.45,
						},
					},
					{
						"id": "porch_sweeper",
						"name": "Porch Sweeper",
						"tier": 3,
						"cost": 80,
						"desc": "Coach-gun kick that throws a walker back into the yard.",
						"mods": {
							"pellet_count+": 4,
							"knockback": 188.0,
							"damage+": 3.0,
							"spread_degrees": 18.5,
						},
					},
				],
			},
			{
				"id": "choke",
				"name": "Choke / Slugs",
				"blurb": "Tighten the pattern. Then load slugs.",
				"nodes": [
					{
						"id": "tight_choke",
						"name": "Tight Choke",
						"tier": 1,
						"cost": 20,
						"desc": "Constricted barrels. Pellets stay in a column farther down the yard.",
						"mods": {
							"spread_degrees": 3.4,
							"max_range": 520.0,
							"falloff_start": 200.0,
							"min_damage_factor": 0.58,
							"projectile_speed+": 180.0,
						},
					},
					{
						"id": "slug_loads",
						"name": "Slug Loads",
						"tier": 2,
						"cost": 40,
						"exclusive": "ammo_type",
						"desc": "One fat slug per barrel. Tight, heavy, still a two-shot gun.",
						"mods": {
							"pellet_count": 1,
							"damage": 92.0,
							"spread_degrees": 0.7,
							"headshot_multiplier": 2.45,
							"max_range": 720.0,
							"falloff_start": 360.0,
							"min_damage_factor": 0.78,
							"projectile_speed": 1100.0,
							"tracer_color": Color(0.95, 0.88, 0.55, 0.95),
						},
					},
					{
						"id": "deer_slug",
						"name": "Deer Slug",
						"tier": 3,
						"cost": 80,
						"exclusive": "ammo_type",
						"desc": "Hunting load. A clean headshot drops them like the rifle.",
						"mods": {
							"damage": 128.0,
							"instant_headshot": true,
							"headshot_multiplier": 3.1,
							"projectile_speed": 1600.0,
							"recoil_degrees+": 1.8,
						},
					},
				],
			},
			{
				"id": "dragon",
				"name": "Dragon's Breath",
				"blurb": "Incendiary shells. Burn what the buckshot doesn't finish.",
				"nodes": [
					{
						"id": "dragons_breath",
						"name": "Dragon's Breath",
						"tier": 1,
						"cost": 20,
						"exclusive": "ammo_type",
						"desc": "Magnesium pellets. Close-range fire that keeps cooking.",
						"mods": {
							"incendiary": true,
							"burn_seconds": 2.4,
							"burn_dps": 9.0,
							"pellet_count+": 2,
							"damage+": -4.0,
							"spread_degrees+": 1.5,
							"tracer_color": Color(1.0, 0.38, 0.08, 0.98),
						},
					},
					{
						"id": "afterburn",
						"name": "Afterburn",
						"tier": 2,
						"cost": 40,
						"exclusive": "ammo_type",
						"desc": "Longer cook. Walkers stay lit after they leave the cone.",
						"mods": {
							"burn_seconds": 4.6,
							"burn_dps": 14.0,
							"pellet_count+": 2,
						},
					},
					{
						"id": "hellfire_cloud",
						"name": "Hellfire Cloud",
						"tier": 3,
						"cost": 80,
						"exclusive": "ammo_type",
						"desc": "A sheet of burning shot. The porch becomes a kiln.",
						"mods": {
							"burn_seconds": 6.2,
							"burn_dps": 22.0,
							"pellet_count+": 4,
							"spread_degrees+": 3.0,
							"muzzle_size+": 0.4,
						},
					},
				],
			},
		],
	},
}


static func tree_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in TREES.keys():
		out.append(str(k))
	return out


static func tree_for(weapon_id: String) -> Dictionary:
	return TREES.get(weapon_id, {})


static func has_tree(weapon_id: String) -> bool:
	return TREES.has(weapon_id)


static func all_nodes(weapon_id: String) -> Array:
	var tree: Dictionary = tree_for(weapon_id)
	var out: Array = []
	for path in tree.get("paths", []):
		for node in path.get("nodes", []):
			var n: Dictionary = node.duplicate(true)
			n["path_id"] = str(path.get("id", ""))
			n["weapon_id"] = weapon_id
			out.append(n)
	return out


static func find_node(weapon_id: String, node_id: String) -> Dictionary:
	for n in all_nodes(weapon_id):
		if str(n.get("id", "")) == node_id:
			return n
	return {}


static func owned_for(weapon_id: String, purchased: Dictionary) -> PackedStringArray:
	var raw = purchased.get(weapon_id, [])
	var out := PackedStringArray()
	if raw is PackedStringArray:
		return raw
	if raw is Array:
		for v in raw:
			out.append(str(v))
	return out


static func path_tier(weapon_id: String, path_id: String, owned: PackedStringArray) -> int:
	var highest := 0
	for n in all_nodes(weapon_id):
		if str(n.get("path_id", "")) != path_id:
			continue
		if str(n.get("id", "")) in owned:
			highest = maxi(highest, int(n.get("tier", 0)))
	return highest


static func path_tiers(weapon_id: String, owned: PackedStringArray) -> Dictionary:
	var out := {}
	var tree: Dictionary = tree_for(weapon_id)
	for path in tree.get("paths", []):
		var pid := str(path.get("id", ""))
		out[pid] = path_tier(weapon_id, pid, owned)
	return out


static func exclusive_conflict(weapon_id: String, node: Dictionary, owned: PackedStringArray) -> bool:
	var group := str(node.get("exclusive", ""))
	if group == "":
		return false
	for other in all_nodes(weapon_id):
		if str(other.get("id", "")) == str(node.get("id", "")):
			continue
		if str(other.get("exclusive", "")) != group:
			continue
		if str(other.get("path_id", "")) == str(node.get("path_id", "")):
			continue
		if str(other.get("id", "")) in owned:
			return true
	return false


static func can_buy(weapon_id: String, node_id: String, purchased: Dictionary, xp: int) -> Dictionary:
	var node := find_node(weapon_id, node_id)
	if node.is_empty():
		return {"ok": false, "reason": "missing"}
	var owned := owned_for(weapon_id, purchased)
	if node_id in owned:
		return {"ok": false, "reason": "owned"}
	var cost := int(node.get("cost", 0))
	if xp < cost:
		return {"ok": false, "reason": "xp", "cost": cost}
	var path_id := str(node.get("path_id", ""))
	var want_tier := int(node.get("tier", 1))
	if path_tier(weapon_id, path_id, owned) < want_tier - 1:
		return {"ok": false, "reason": "prereq"}
	if exclusive_conflict(weapon_id, node, owned):
		return {"ok": false, "reason": "exclusive"}
	var tiers := path_tiers(weapon_id, owned)
	var t3_paths := 0
	for pid in tiers.keys():
		if int(tiers[pid]) >= 3:
			t3_paths += 1
	if want_tier >= 3:
		var others_at_t3 := t3_paths
		if others_at_t3 >= T3_PATH_CAP:
			return {"ok": false, "reason": "t3_cap"}
	else:
		## After a T3 is bought, remaining paths still cap at T2.
		if t3_paths >= T3_PATH_CAP and want_tier > OTHER_PATH_CAP:
			return {"ok": false, "reason": "crosspath"}
	## Two T2s already: remaining path may still buy T3, but a third T2 is blocked.
	var t2_or_more := 0
	for pid in tiers.keys():
		if int(tiers[pid]) >= 2:
			t2_or_more += 1
	if want_tier == 2 and t2_or_more >= 2 and int(tiers.get(path_id, 0)) < 2:
		return {"ok": false, "reason": "crosspath"}
	return {"ok": true, "cost": cost, "node": node}


static func apply(weapon_id: String, purchased: Dictionary) -> WeaponData:
	var base: WeaponData = Catalog.get_weapon(weapon_id) if Catalog else null
	if base == null:
		return null
	var w: WeaponData = base.duplicate(true) as WeaponData
	var owned := owned_for(weapon_id, purchased)
	if owned.is_empty():
		return w
	## Additive mods first (tier order), then absolute sets so ammo swaps
	## like Slug Loads replace pellet_count instead of stacking on buckshot +.
	var nodes: Array = all_nodes(weapon_id)
	nodes.sort_custom(func(a, b): return int(a.get("tier", 0)) < int(b.get("tier", 0)))
	var owned_nodes: Array = []
	for n in nodes:
		if str(n.get("id", "")) in owned:
			owned_nodes.append(n)
	for n in owned_nodes:
		_apply_mods(w, n.get("mods", {}), true)
	for n in owned_nodes:
		_apply_mods(w, n.get("mods", {}), false)
	return w


static func _apply_mods(w: WeaponData, mods: Dictionary, additives: bool) -> void:
	for key in mods.keys():
		var k := str(key)
		var v = mods[key]
		if k.ends_with("+"):
			if not additives:
				continue
			var field := k.substr(0, k.length() - 1)
			if field in w:
				w.set(field, w.get(field) + v)
		elif k.ends_with("*"):
			if not additives:
				continue
			var field := k.substr(0, k.length() - 1)
			if field in w:
				w.set(field, w.get(field) * float(v))
		elif additives:
			continue
		elif k in w:
			w.set(k, v)


static func shells_spent_for(weapon: WeaponData, mag: int) -> int:
	if weapon == null:
		return 0
	var per := 1
	if "shells_per_shot" in weapon:
		per = maxi(int(weapon.shells_per_shot), 1)
	return clampi(per, 1, maxi(mag, 0))


static func pellets_for_shot(weapon: WeaponData, shells_spent: int) -> int:
	if weapon == null:
		return 1
	var n := maxi(int(weapon.pellet_count), 1)
	return n * maxi(shells_spent, 1)
