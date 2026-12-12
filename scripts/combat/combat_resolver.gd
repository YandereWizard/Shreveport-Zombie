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
const PHYSICS_LAYER_LEG := 128

## Player firearms (hitscan, pellets, tracers) hit zombie bodies/heads/legs.
## Barricade layer 8 stays for movement so intact sections still block walking.
const FIREARM_RAY_MASK := PHYSICS_LAYER_ZOMBIE + PHYSICS_LAYER_HEAD + PHYSICS_LAYER_BODY + PHYSICS_LAYER_LEG
const MELEE_RAY_MASK := PHYSICS_LAYER_ZOMBIE + PHYSICS_LAYER_HEAD + PHYSICS_LAYER_BODY + PHYSICS_LAYER_LEG


static func is_instant_headshot_weapon(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	if "instant_headshot" in weapon and bool(weapon.instant_headshot):
		return true
	return weapon.id == "hunting_rifle"


static func apply_hit(zombie: Dictionary, weapon: WeaponData, zone: String) -> Dictionary:
	var result := {
		"damage": 0.0,
		"zone": zone,
		"helmet_broke": false,
		"killed": false,
		"headshot": false,
		"instant_kill": false,
		"hp": float(zombie.get("hp", 0.0)),
		"helmet_hp": float(zombie.get("helmet_hp", 0.0)),
	}
	if weapon == null:
		return result
	var base := weapon.damage
	if zone == HEAD_ZONE:
		var helmet: float = result["helmet_hp"]
		if helmet > 0.0:
			var absorbed: float = base * float(zombie.get("helmet_absorb", 0.85))
			helmet = max(0.0, helmet - absorbed)
			result["helmet_hp"] = helmet
			result["damage"] = absorbed
			if helmet <= 0.0:
				result["helmet_broke"] = true
			zombie["helmet_hp"] = helmet
			zombie["hp"] = result["hp"]
			return result
		result["headshot"] = true
		if is_instant_headshot_weapon(weapon):
			result["instant_kill"] = true
			result["damage"] = result["hp"]
			result["hp"] = 0.0
			result["killed"] = true
			zombie["hp"] = 0.0
			zombie["helmet_hp"] = result["helmet_hp"]
			return result
		base *= weapon.headshot_multiplier
	elif zone == LEG_ZONE:
		## Leg shots deal body damage (no headshot multiplier) and can knockdown.
		pass
	result["damage"] = base
	var hp: float = max(0.0, result["hp"] - base)
	result["hp"] = hp
	result["killed"] = hp <= 0.0
	zombie["hp"] = hp
	zombie["helmet_hp"] = result["helmet_hp"]
	return result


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


static func consume_shot(mag: int, reserve: int, mag_size: int) -> Dictionary:
	if mag <= 0:
		return {"ok": false, "mag": mag, "reserve": reserve, "reason": "empty"}
	return {"ok": true, "mag": mag - 1, "reserve": reserve, "reason": "fired"}


static func reload_mag(mag: int, reserve: int, mag_size: int) -> Dictionary:
	if mag >= mag_size:
		return {"ok": false, "mag": mag, "reserve": reserve, "reason": "full"}
	if reserve <= 0:
		return {"ok": false, "mag": mag, "reserve": reserve, "reason": "no_ammo"}
	var need: int = mag_size - mag
	var take: int = mini(need, reserve)
	return {"ok": true, "mag": mag + take, "reserve": reserve - take, "reason": "reloaded"}
