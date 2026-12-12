class_name WeaponUpgrades
extends RefCounted

## Bloons-style two-path trees. One path can go to rank 3; the other then
## caps at rank 1. Rank 0/1 on both paths can mix (1/1), then you commit.

const PATH_MARKSMAN := "marksman"
const PATH_BATTLE := "battle"
const PATHS := [PATH_MARKSMAN, PATH_BATTLE]
const MAX_RANK := 3
const CROSS_PATH_CAP := 1

const TIER_COSTS := [15, 35, 70]


static func empty_ranks() -> Dictionary:
	return {PATH_MARKSMAN: 0, PATH_BATTLE: 0}


static func normalize_ranks(raw) -> Dictionary:
	var out := empty_ranks()
	if raw is Dictionary:
		out[PATH_MARKSMAN] = clampi(int(raw.get(PATH_MARKSMAN, 0)), 0, MAX_RANK)
		out[PATH_BATTLE] = clampi(int(raw.get(PATH_BATTLE, 0)), 0, MAX_RANK)
	return out


static func tree_for(weapon_id: String) -> Dictionary:
	match weapon_id:
		"m14":
			return {
				"weapon_id": "m14",
				"display_name": "M14 Battle Rifle",
				"paths": {
					PATH_MARKSMAN: [
						{
							"id": "match_grade_barrel",
							"name": "Match-Grade Barrel",
							"desc": "Glass-smooth 7.62 bore. Tighter groups and it still hits at the far end of the yard.",
							"cost": TIER_COSTS[0],
						},
						{
							"id": "glass_bedded",
							"name": "Glass-Bedded Action",
							"desc": "Match bedding. Clean shots find bone — 28% crits that punch well above body damage.",
							"cost": TIER_COSTS[1],
						},
						{
							"id": "kinetic_stagger",
							"name": "Kinetic Stagger",
							"desc": "A crit stops them cold for a beat. Marksman shots buy the porch another second.",
							"cost": TIER_COSTS[2],
						},
					],
					PATH_BATTLE: [
						{
							"id": "recoil_dampener",
							"name": "Recoil Dampener",
							"desc": "Muzzle brake and a heavier buffer. The wood stock still talks, just quieter.",
							"cost": TIER_COSTS[0],
						},
						{
							"id": "extended_box_mag",
							"name": "30-Round Box Mag",
							"desc": "A fat steel box. Twenty was regulation; thirty is the porch.",
							"cost": TIER_COSTS[1],
						},
						{
							"id": "selector_switch",
							"name": "Selector Switch",
							"desc": "The M14's forbidden click. Full-auto 7.62 — mag dumps until the dampener begs.",
							"cost": TIER_COSTS[2],
						},
					],
				},
			}
		_:
			return {}


static func has_tree(weapon_id: String) -> bool:
	return not tree_for(weapon_id).is_empty()


static func path_tiers(weapon_id: String, path: String) -> Array:
	var tree := tree_for(weapon_id)
	var paths: Dictionary = tree.get("paths", {})
	return paths.get(path, [])


static func tier_data(weapon_id: String, path: String, rank: int) -> Dictionary:
	var tiers: Array = path_tiers(weapon_id, path)
	var idx := rank - 1
	if idx < 0 or idx >= tiers.size():
		return {}
	return tiers[idx]


static func other_path(path: String) -> String:
	return PATH_BATTLE if path == PATH_MARKSMAN else PATH_MARKSMAN


static func max_allowed_rank(ranks: Dictionary, path: String) -> int:
	var other := int(normalize_ranks(ranks).get(other_path(path), 0))
	if other >= 2:
		return CROSS_PATH_CAP
	return MAX_RANK


static func can_buy(weapon_id: String, ranks: Dictionary, path: String, xp: int) -> Dictionary:
	if not has_tree(weapon_id):
		return {"ok": false, "reason": "no_tree"}
	if path not in PATHS:
		return {"ok": false, "reason": "bad_path"}
	var n := normalize_ranks(ranks)
	var cur: int = int(n.get(path, 0))
	if cur >= MAX_RANK:
		return {"ok": false, "reason": "maxed"}
	var cap := max_allowed_rank(n, path)
	if cur >= cap:
		return {"ok": false, "reason": "cross_path_lock"}
	var next := cur + 1
	var tier: Dictionary = tier_data(weapon_id, path, next)
	if tier.is_empty():
		return {"ok": false, "reason": "missing_tier"}
	var cost: int = int(tier.get("cost", TIER_COSTS[next - 1]))
	if xp < cost:
		return {"ok": false, "reason": "xp", "cost": cost, "xp": xp}
	return {"ok": true, "reason": "ok", "cost": cost, "next_rank": next, "tier": tier}


static func buy(weapon_id: String, ranks: Dictionary, path: String, xp: int) -> Dictionary:
	var gate := can_buy(weapon_id, ranks, path, xp)
	if not bool(gate.get("ok", false)):
		return gate
	var n := normalize_ranks(ranks)
	n[path] = int(gate.next_rank)
	return {
		"ok": true,
		"reason": "bought",
		"cost": int(gate.cost),
		"xp_left": xp - int(gate.cost),
		"ranks": n,
		"path": path,
		"rank": int(gate.next_rank),
		"tier": gate.tier,
	}


static func apply(weapon: WeaponData, ranks) -> WeaponData:
	if weapon == null:
		return null
	var live: WeaponData = weapon.duplicate() as WeaponData
	if live == null:
		return weapon
	if live.id != "m14":
		return live
	var n := normalize_ranks(ranks)
	var marksman: int = int(n.get(PATH_MARKSMAN, 0))
	var battle: int = int(n.get(PATH_BATTLE, 0))
	if marksman >= 1:
		live.spread_degrees = minf(live.spread_degrees, 0.22)
		live.falloff_start = maxf(live.falloff_start, 860.0)
		live.min_damage_factor = maxf(live.min_damage_factor, 0.88)
		live.projectile_speed = maxf(live.projectile_speed, 1900.0)
	if marksman >= 2:
		live.crit_chance = maxf(live.crit_chance, 0.28)
		live.crit_multiplier = maxf(live.crit_multiplier, 1.85)
		live.headshot_multiplier = maxf(live.headshot_multiplier, 2.55)
	if marksman >= 3:
		live.stagger_seconds = maxf(live.stagger_seconds, 0.55)
		live.crit_chance = maxf(live.crit_chance, 0.28)
	if battle >= 1:
		live.recoil_degrees = minf(live.recoil_degrees, 1.65)
	if battle >= 2:
		live.mag_size = maxi(live.mag_size, 30)
		live.reload_seconds = minf(live.reload_seconds, 2.25)
	if battle >= 3:
		live.automatic = true
		live.rounds_per_minute = maxf(live.rounds_per_minute, 520.0)
		live.spread_degrees = maxf(live.spread_degrees, 1.35)
	return live


static func is_branching_choice(ranks: Dictionary) -> bool:
	var n := normalize_ranks(ranks)
	var a: int = int(n.get(PATH_MARKSMAN, 0))
	var b: int = int(n.get(PATH_BATTLE, 0))
	return (a >= 2 and b <= CROSS_PATH_CAP) or (b >= 2 and a <= CROSS_PATH_CAP)
