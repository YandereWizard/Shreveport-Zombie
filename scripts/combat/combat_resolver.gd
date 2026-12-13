class_name CombatResolver
extends RefCounted

const HEAD_ZONE := "head"
const BODY_ZONE := "body"
const LEG_ZONE := "leg"

const POSTURE_STANDING := "standing"
const POSTURE_FALLING := "falling"
const POSTURE_CRAWLING := "crawling"

## project.godot 2D physics layers (bit values).
const PHYSICS_LAYER_WORLD := 1
const PHYSICS_LAYER_PLAYER := 2
const PHYSICS_LAYER_ZOMBIE := 4
const PHYSICS_LAYER_BARRICADE := 8
const PHYSICS_LAYER_HEAD := 16
const PHYSICS_LAYER_BODY := 32
const PHYSICS_LAYER_SURVIVOR := 64
const PHYSICS_LAYER_LEG := 128

## Player firearms (hitscan, pellets, tracers) hit zombie bodies/heads/legs.
## Barricade layer 8 stays for movement so intact sections still block walking.
const FIREARM_RAY_MASK := PHYSICS_LAYER_ZOMBIE + PHYSICS_LAYER_HEAD + PHYSICS_LAYER_BODY + PHYSICS_LAYER_LEG
## Zone Area2Ds only — used first so the fat movement capsule cannot steal a
## thigh/head hit before the dedicated Head/Body/Leg areas.
const FIREARM_ZONE_MASK := PHYSICS_LAYER_HEAD + PHYSICS_LAYER_BODY + PHYSICS_LAYER_LEG
## Melee never collides with the barricade — swings at the wall edge still connect.
const MELEE_RAY_MASK := PHYSICS_LAYER_ZOMBIE + PHYSICS_LAYER_HEAD + PHYSICS_LAYER_BODY + PHYSICS_LAYER_LEG
const DEFAULT_MELEE_ARC_DEGREES := 80.0
const DEFAULT_MELEE_KNOCKBACK := 96.0

## Lethal headshot overkill = `damage - remaining_hp_before_hit`.
## Branch the standing death clip on this value, not on remaining HP %.
##
## Tuned to catalog headshot numbers (damage * headshot_multiplier):
##   pistol         18 * 2.4  =  43.2  vs remaining 40 → overkill  3.2  (partial)
##   mp5            12 * 1.9  =  22.8  barely-lethal                    (partial)
##   shotgun pellet 14 * 1.65 =  23.1  barely-lethal                    (partial)
##   revolver       50 * 2.15 = 107.5  vs remaining 90 → overkill 17.5  (full)
##   hunting_rifle  68 * 3.6  = 244.8  vs remaining 90 → overkill 154.8 (full)
## Instant-kill weapons report theoretical headshot damage (not remaining HP)
## so a rifle always exceeds the threshold.
const HEADSHOT_HIGH_OVERKILL_THRESHOLD := 16.0

## Silent damage-over-distance: never drive HUD badges, range rings, or dimmed tracers.
const FALLOFF_VISUAL_CUES := false
const RANGED_WEAPON_IDS := ["pistol", "revolver", "shotgun", "assault_rifle", "hunting_rifle", "mp5", "uzi", "crossbow", "luger_p08", "mosin_nagant", "m14", "double_barrel"]
const MELEE_WEAPON_IDS := ["baseball_bat", "chainsaw"]
const THROWABLE_WEAPON_IDS := ["grenade"]

## Derived falloff when WeaponData leaves start/factor unset (tres defaults).
## Pistol / SMG / buckshot drop sooner; heavy rifles hold damage farther out.
const _FALLOFF_START := {
	"pistol": 280.0,
	"luger_p08": 420.0,
	"mp5": 240.0,
	"uzi": 170.0,
	"shotgun": 220.0,
	"double_barrel": 95.0,
	"revolver": 480.0,
	"assault_rifle": 520.0,
	"hunting_rifle": 1100.0,
	"crossbow": 720.0,
}
const _FALLOFF_MIN := {
	"pistol": 0.48,
	"luger_p08": 0.62,
	"mp5": 0.42,
	"uzi": 0.30,
	"shotgun": 0.32,
	"double_barrel": 0.16,
	"revolver": 0.82,
	"assault_rifle": 0.80,
	"hunting_rifle": 0.92,
	"crossbow": 0.84,
}


static func is_instant_headshot_weapon(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	if "instant_headshot" in weapon and bool(weapon.instant_headshot):
		return true
	return weapon.id == "hunting_rifle" or weapon.id == "mosin_nagant"


static func headshot_damage_amount(weapon: WeaponData) -> float:
	if weapon == null:
		return 0.0
	return weapon.damage * weapon.headshot_multiplier


static func overkill_amount(damage: float, remaining_hp: float) -> float:
	return maxf(0.0, damage - remaining_hp)


static func is_high_overkill_headshot(damage: float, remaining_hp: float) -> bool:
	return overkill_amount(damage, remaining_hp) >= HEADSHOT_HIGH_OVERKILL_THRESHOLD


static func is_ranged_firearm(weapon: WeaponData) -> bool:
	if weapon == null or weapon.is_melee:
		return false
	if weapon.is_throwable_weapon() or weapon.id in THROWABLE_WEAPON_IDS:
		return false
	return true


static func is_throwable_weapon(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	return weapon.is_throwable_weapon() or weapon.id in THROWABLE_WEAPON_IDS


static func armor_pierce_of(weapon: WeaponData) -> float:
	if weapon == null:
		return 0.0
	if "armor_pierce" in weapon:
		return clampf(float(weapon.armor_pierce), 0.0, 1.0)
	return 0.0


static func ignores_body_armor(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	if "ignore_body_armor" in weapon and bool(weapon.ignore_body_armor):
		return true
	return armor_pierce_of(weapon) >= 0.99


static func pierce_count_of(weapon: WeaponData) -> int:
	if weapon == null or weapon.is_melee:
		return 0
	if "pierce_count" in weapon:
		return maxi(int(weapon.pierce_count), 0)
	return 0


static func is_bolt_action(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	if weapon.has_method("is_bolt_action"):
		return weapon.is_bolt_action()
	if "bolt_action" in weapon:
		return bool(weapon.bolt_action)
	return weapon.id == "mosin_nagant"


static func emits_range_falloff_visuals() -> bool:
	return FALLOFF_VISUAL_CUES


static func falloff_start_of(weapon: WeaponData) -> float:
	if weapon == null or weapon.is_melee:
		return 0.0
	if float(weapon.falloff_start) >= 0.0:
		return float(weapon.falloff_start)
	if _FALLOFF_START.has(weapon.id):
		return float(_FALLOFF_START[weapon.id])
	return maxf(weapon.max_range * 0.4, 160.0)


static func min_damage_factor_of(weapon: WeaponData) -> float:
	if weapon == null or weapon.is_melee:
		return 1.0
	if float(weapon.min_damage_factor) >= 0.0:
		return clampf(float(weapon.min_damage_factor), 0.05, 1.0)
	if _FALLOFF_MIN.has(weapon.id):
		return float(_FALLOFF_MIN[weapon.id])
	return 0.55


static func falloff_end_of(weapon: WeaponData) -> float:
	if weapon == null:
		return 1.0
	return maxf(weapon.max_range, falloff_start_of(weapon) + 1.0)


static func damage_factor_at_distance(weapon: WeaponData, distance: float) -> float:
	if weapon == null:
		return 0.0
	if weapon.is_melee:
		return 1.0
	var start := falloff_start_of(weapon)
	var min_f := min_damage_factor_of(weapon)
	if distance <= start or min_f >= 0.999:
		return 1.0
	var end := falloff_end_of(weapon)
	if distance >= end:
		return min_f
	var t := (distance - start) / maxf(end - start, 0.001)
	return lerpf(1.0, min_f, clampf(t, 0.0, 1.0))


static func damage_at_distance(weapon: WeaponData, distance: float) -> float:
	if weapon == null:
		return 0.0
	return weapon.damage * damage_factor_at_distance(weapon, distance)


static func apply_hit(zombie: Dictionary, weapon: WeaponData, zone: String, distance: float = 0.0) -> Dictionary:
	var remaining_hp: float = float(zombie.get("hp", 0.0))
	var result := {
		"damage": 0.0,
		"zone": zone,
		"helmet_broke": false,
		"vest_blocked": false,
		"has_helmet": bool(zombie.get("has_helmet", false)) or float(zombie.get("helmet_hp", 0.0)) > 0.0,
		"killed": false,
		"headshot": false,
		"instant_kill": false,
		"overkill": 0.0,
		"high_overkill": false,
		"hp": remaining_hp,
		"helmet_hp": float(zombie.get("helmet_hp", 0.0)),
		"distance": distance,
		"damage_factor": 1.0,
		"crit": false,
		"stagger_seconds": 0.0,
	}
	if weapon == null:
		return result
	result["damage_factor"] = damage_factor_at_distance(weapon, distance)
	var base := damage_at_distance(weapon, distance)
	var body_armor := bool(zombie.get("body_armor", false))
	var pierce := armor_pierce_of(weapon)
	if body_armor and zone in [BODY_ZONE, "torso", "stomach", "gut"]:
		if ignores_body_armor(weapon):
			pass
		elif pierce > 0.0:
			base *= pierce
		else:
			result["vest_blocked"] = true
			result["damage"] = 0.0
			zombie["hp"] = remaining_hp
			zombie["helmet_hp"] = result["helmet_hp"]
			zombie["has_helmet"] = result["has_helmet"]
			return result
	if zone == HEAD_ZONE:
		var helmet: float = result["helmet_hp"]
		var wearing := helmet > 0.0 or bool(zombie.get("has_helmet", false))
		if wearing and not (ignores_body_armor(weapon) or pierce >= 0.99):
			if helmet <= 0.0:
				helmet = 1.0
			var absorbed: float = base * float(zombie.get("helmet_absorb", 0.85))
			helmet = max(0.0, helmet - absorbed)
			result["helmet_hp"] = helmet
			var leak := base * pierce
			result["damage"] = leak
			result["has_helmet"] = helmet > 0.0
			if helmet <= 0.0:
				result["helmet_broke"] = true
				result["has_helmet"] = false
			var hp_after_leak: float = max(0.0, remaining_hp - leak)
			result["hp"] = hp_after_leak
			result["killed"] = hp_after_leak <= 0.0
			zombie["helmet_hp"] = helmet
			zombie["has_helmet"] = result["has_helmet"]
			zombie["hp"] = hp_after_leak
			return result
		if wearing:
			result["helmet_broke"] = true
			result["has_helmet"] = false
			result["helmet_hp"] = 0.0
			zombie["helmet_hp"] = 0.0
			zombie["has_helmet"] = false
		result["headshot"] = true
		if is_instant_headshot_weapon(weapon):
			result["instant_kill"] = true
			result["damage"] = headshot_damage_amount(weapon)
			result["overkill"] = overkill_amount(result["damage"], remaining_hp)
			result["high_overkill"] = is_high_overkill_headshot(result["damage"], remaining_hp)
			result["hp"] = 0.0
			result["killed"] = true
			zombie["hp"] = 0.0
			zombie["helmet_hp"] = result["helmet_hp"]
			return result
		base *= weapon.headshot_multiplier
	elif zone == LEG_ZONE:
		## Leg shots deal body damage (no headshot multiplier) and can knockdown.
		pass
	var crit := _roll_crit(weapon)
	if crit:
		var mult := float(weapon.crit_multiplier) if "crit_multiplier" in weapon else 1.75
		base *= maxf(mult, 1.0)
		result["crit"] = true
		var stagger := float(weapon.stagger_seconds) if "stagger_seconds" in weapon else 0.0
		if stagger > 0.0:
			result["stagger_seconds"] = stagger
	result["damage"] = base
	if "burn_damage" in weapon and float(weapon.burn_damage) > 0.0:
		var burn := float(weapon.burn_damage)
		result["burn_damage"] = burn
		result["damage"] = base + burn
	var hp: float = max(0.0, remaining_hp - float(result["damage"]))
	result["hp"] = hp
	result["killed"] = hp <= 0.0
	if bool(result["headshot"]) and bool(result["killed"]):
		result["overkill"] = overkill_amount(float(result["damage"]), remaining_hp)
		result["high_overkill"] = is_high_overkill_headshot(float(result["damage"]), remaining_hp)
	zombie["hp"] = hp
	zombie["helmet_hp"] = result["helmet_hp"]
	zombie["has_helmet"] = bool(result["has_helmet"]) and float(result["helmet_hp"]) > 0.0
	result["has_helmet"] = bool(zombie["has_helmet"])
	return result


static func _roll_crit(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	var chance := float(weapon.crit_chance) if "crit_chance" in weapon else 0.0
	if chance <= 0.0:
		return false
	if chance >= 1.0:
		return true
	if Engine.get_main_loop() != null and GameState != null:
		return GameState.rng.randf() < chance
	return randf() < chance


static func should_leg_knockdown(zone: String, posture: String) -> bool:
	return zone == LEG_ZONE and posture == POSTURE_STANDING


static func visual_barricade_state(pct: float) -> String:
	if pct <= 0.0:
		return "destroyed"
	if pct <= 25.0:
		return "near_collapse"
	if pct <= 50.0:
		return "significant"
	if pct <= 75.0:
		return "minor"
	return "intact"


static func is_continuous_melee(weapon: WeaponData) -> bool:
	if weapon == null or not weapon.is_melee:
		return false
	if weapon.has_method("is_continuous_melee"):
		return weapon.is_continuous_melee()
	if "continuous_melee" in weapon:
		return bool(weapon.continuous_melee)
	return weapon.id == "chainsaw"


static func melee_arc_degrees(weapon: WeaponData) -> float:
	if weapon == null:
		return DEFAULT_MELEE_ARC_DEGREES
	if "melee_arc_degrees" in weapon and float(weapon.melee_arc_degrees) > 0.0:
		return float(weapon.melee_arc_degrees)
	if is_continuous_melee(weapon):
		return 34.0
	return DEFAULT_MELEE_ARC_DEGREES


static func melee_knockback(weapon: WeaponData) -> float:
	if weapon == null or not weapon.is_melee:
		return 0.0
	if "knockback" in weapon and float(weapon.knockback) > 0.0:
		return float(weapon.knockback)
	return DEFAULT_MELEE_KNOCKBACK


static func hit_knockback(weapon: WeaponData) -> float:
	if weapon == null:
		return 0.0
	if weapon.is_melee:
		return melee_knockback(weapon)
	if "knockback" in weapon:
		return maxf(float(weapon.knockback), 0.0)
	return 0.0


static func melee_range_of(weapon: WeaponData) -> float:
	if weapon == null:
		return 0.0
	if weapon.melee_range > 0.0:
		return weapon.melee_range
	return weapon.max_range if weapon.is_melee else 0.0


## True when `target` sits inside the swing cone in front of `origin`.
## Uses facing/aim `dir` — zombies behind or far outside reach are misses.
## Distance-only; no physics ray, so a barricade never occludes the arc.
static func in_melee_arc(
	origin: Vector2,
	dir: Vector2,
	target: Vector2,
	melee_range: float,
	arc_degrees: float = DEFAULT_MELEE_ARC_DEGREES
) -> bool:
	var to := target - origin
	var dist := to.length()
	if dist > melee_range + 0.01:
		return false
	if dist <= 6.0:
		return true
	var facing := dir
	if facing.length_squared() < 0.0001:
		facing = Vector2.LEFT
	else:
		facing = facing.normalized()
	var half := deg_to_rad(maxf(arc_degrees, 1.0) * 0.5)
	return absf(facing.angle_to(to)) <= half


static func zombie_from_collider(collider: Object) -> Node:
	var node: Node = collider as Node
	while node and not node.is_in_group("zombies"):
		node = node.get_parent()
	return node


static func zone_from_hit(collider: Object, hit_position: Vector2) -> String:
	var zombie := zombie_from_collider(collider)
	var zone := BODY_ZONE
	if collider and collider.has_meta("hit_zone"):
		zone = str(collider.get_meta("hit_zone"))
	elif collider:
		var n := str(collider.name).to_lower()
		if n.contains("head"):
			zone = HEAD_ZONE
		elif n.contains("leg"):
			zone = LEG_ZONE
	## Dedicated Head/Leg areas are authoritative. A body-area or capsule hit
	## can still be reclassified by geometry (thighs used to read as torso).
	if zone == HEAD_ZONE or zone == LEG_ZONE:
		return zone
	if zombie and zombie.has_method("hit_zone_at"):
		var classified := str(zombie.hit_zone_at(hit_position))
		if classified == HEAD_ZONE or classified == LEG_ZONE or classified == BODY_ZONE:
			return classified
	return zone


static func pierce_zombies(weapon: WeaponData) -> int:
	if weapon == null or weapon.is_melee:
		return 1
	if "pierce_count" in weapon and int(weapon.pierce_count) > 0:
		return int(weapon.pierce_count)
	if weapon.id == "crossbow":
		return 2
	return 1


static func is_bolt_weapon(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	if weapon.has_method("is_bolt_weapon"):
		return weapon.is_bolt_weapon()
	if weapon.id == "crossbow":
		return true
	if "bolt_kind" in weapon and str(weapon.bolt_kind) != "":
		return true
	return false


static func splash_radius_of(weapon: WeaponData) -> float:
	if weapon == null or not ("splash_radius" in weapon):
		return 0.0
	return maxf(0.0, float(weapon.splash_radius))


static func splash_factor_of(weapon: WeaponData) -> float:
	if weapon == null or not ("splash_factor" in weapon):
		return 0.55
	return clampf(float(weapon.splash_factor), 0.05, 1.0)


static func zombie_collision_excludes(zombie: Node) -> Array:
	var out: Array = []
	if zombie == null:
		return out
	if zombie is CollisionObject2D:
		out.append(zombie)
	for zone_name in ["Head", "Body", "Leg", "Arm"]:
		var n: Node = zombie.get_node_or_null(zone_name)
		if n is CollisionObject2D:
			out.append(n)
	return out


## First contact per zombie, then the bolt ignores remaining limbs/ligaments
## on that body and continues down the line up to `max_zombies`.
static func firearm_pierce_hits(
	space: PhysicsDirectSpaceState2D,
	origin: Vector2,
	dest: Vector2,
	exclude: Array = [],
	max_zombies: int = 2
) -> Array:
	var hits: Array = []
	if space == null or max_zombies <= 0:
		return hits
	var skip: Array = exclude.duplicate()
	var seen: Dictionary = {}
	for _i in range(24):
		var hit := firearm_intersect(space, origin, dest, skip)
		if hit.is_empty():
			break
		var collider = hit.get("collider")
		var zombie := zombie_from_collider(collider)
		if zombie == null:
			if collider != null:
				skip.append(collider)
			continue
		var zid := zombie.get_instance_id()
		if not seen.has(zid):
			seen[zid] = true
			hits.append({
				"zombie": zombie,
				"collider": collider,
				"position": hit.position,
				"zone": zone_from_hit(collider, hit.position),
				"distance": origin.distance_to(hit.position),
			})
			if hits.size() >= max_zombies:
				break
		for e in zombie_collision_excludes(zombie):
			if e not in skip:
				skip.append(e)
	return hits


## Headless helper: keep the nearest hit per zombie, in line order.
static func collapse_pierce_hits(raw: Array, max_zombies: int = 2) -> Array:
	var ordered: Array = raw.duplicate()
	ordered.sort_custom(func(a, b): return float(a.get("distance", 0.0)) < float(b.get("distance", 0.0)))
	var seen: Dictionary = {}
	var out: Array = []
	for h in ordered:
		var id := str(h.get("id", h.get("zombie", "")))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		out.append(h)
		if out.size() >= maxi(max_zombies, 1):
			break
	return out


static func apply_bolt_splash(
	tree: SceneTree,
	epicenter: Vector2,
	weapon: WeaponData,
	from_peer: int,
	dir: Vector2,
	already: Array = []
) -> int:
	var radius := splash_radius_of(weapon)
	if radius <= 0.01 or tree == null or weapon == null:
		return 0
	var splash_w: WeaponData = weapon.duplicate()
	splash_w.damage = weapon.damage * splash_factor_of(weapon)
	splash_w.headshot_multiplier = 1.0
	splash_w.instant_headshot = false
	splash_w.burn_damage = 0.0
	splash_w.pierce_count = 1
	splash_w.splash_radius = 0.0
	var n := 0
	for z in tree.get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z):
			continue
		if z in already:
			continue
		if "alive" in z and not bool(z.alive):
			continue
		if not (z is Node2D):
			continue
		if (z as Node2D).global_position.distance_to(epicenter) > radius:
			continue
		if z.has_method("take_hit"):
			z.take_hit(splash_w, BODY_ZONE, from_peer, dir, 0.0)
			n += 1
	return n


static func firearm_intersect(space: PhysicsDirectSpaceState2D, origin: Vector2, dest: Vector2, exclude: Array = []) -> Dictionary:
	if space == null:
		return {}
	var query := PhysicsRayQueryParameters2D.create(origin, dest)
	var rids: Array[RID] = []
	for e in exclude:
		if e is CollisionObject2D:
			rids.append((e as CollisionObject2D).get_rid())
		elif typeof(e) == TYPE_RID:
			rids.append(e)
	query.exclude = rids
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = FIREARM_ZONE_MASK
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		return hit
	query.collide_with_bodies = true
	query.collision_mask = FIREARM_RAY_MASK
	return space.intersect_ray(query)


static func consume_shot(mag: int, reserve: int, mag_size: int, shells: int = 1) -> Dictionary:
	if mag <= 0:
		return {"ok": false, "mag": mag, "reserve": reserve, "spent": 0, "reason": "empty"}
	var take: int = clampi(maxi(shells, 1), 1, mag)
	return {"ok": true, "mag": mag - take, "reserve": reserve, "spent": take, "reason": "fired"}


static func reload_mag(mag: int, reserve: int, mag_size: int) -> Dictionary:
	if mag >= mag_size:
		return {"ok": false, "mag": mag, "reserve": reserve, "reason": "full"}
	if reserve <= 0:
		return {"ok": false, "mag": mag, "reserve": reserve, "reason": "no_ammo"}
	var need: int = mag_size - mag
	var take: int = mini(need, reserve)
	return {"ok": true, "mag": mag + take, "reserve": reserve - take, "reason": "reloaded"}
