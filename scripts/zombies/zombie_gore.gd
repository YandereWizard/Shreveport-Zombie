class_name ZombieGore
extends RefCounted

## Stomach gore + arm-sever rules. Pure functions so headless tests can pin
## thresholds without instantiating a zombie or rolling RNG.

const PISTOL_HITS_TO_SEVER := 3
const TORSO_ZONES := ["body", "torso", "stomach", "gut", "arm"]
const STOMACH_GRAB_ANIMS := ["injured_torso", "hit_body", "hit_body_left", "hit_body_right"]
const MAX_GORE_LEVEL := 3

## Gut of skinny_zombie_sheet.png in local space (feet at origin).
const GUT_LOCAL := Vector2(1.0, -48.0)
const SHOULDER_LOCAL := Vector2(8.0, -62.0)


static func is_torso_zone(zone: String) -> bool:
	return zone in TORSO_ZONES


static func is_stomach_grab_anim(anim: String) -> bool:
	var name := anim
	if name.begins_with("hit_body"):
		return true
	return name == "injured_torso"


static func is_one_arm_anim(anim: String) -> bool:
	return anim.begins_with("walk_one_arm") or anim.begins_with("run_one_arm") or anim.begins_with("attack_one_arm") or anim == "idle_one_arm" or anim == "injured_arm"


static func is_firearm(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	return not weapon.is_melee


static func is_shotgun(weapon: WeaponData) -> bool:
	if not is_firearm(weapon):
		return false
	if weapon.id == "shotgun":
		return true
	return weapon.pellet_count >= 5


static func next_torso_hits(weapon: WeaponData, zone: String, current_hits: int) -> int:
	if not is_torso_zone(zone) or not is_firearm(weapon):
		return current_hits
	return current_hits + 1


static func gore_level_for_hits(torso_hits: int) -> int:
	if torso_hits <= 0:
		return 0
	return mini(torso_hits, MAX_GORE_LEVEL)


static func should_sever_arm(weapon: WeaponData, zone: String, torso_hits_after: int, already_severed: bool = false) -> bool:
	if already_severed:
		return false
	if not is_torso_zone(zone) or not is_firearm(weapon):
		return false
	if is_shotgun(weapon):
		return torso_hits_after >= 1
	return torso_hits_after >= PISTOL_HITS_TO_SEVER


## Stomach / arm wounds never multiply move speed. Explicit so combat stays
## pinned at 1.0 even if a future wound type adds a limp.
static func movement_multiplier(_gore_level: int = 0, _arm_severed: bool = false) -> float:
	return 1.0


static func arm_impulse(facing_left: bool, hit_dir: Vector2 = Vector2.ZERO) -> Vector2:
	var away := Vector2(-1.0, 0.0) if not facing_left else Vector2(1.0, 0.0)
	if hit_dir.length_squared() > 0.04:
		away = hit_dir.normalized()
	return Vector2(away.x * randf_range(140.0, 220.0), randf_range(-280.0, -180.0))


static func arm_impulse_deterministic(facing_left: bool, hit_dir: Vector2 = Vector2.ZERO) -> Vector2:
	var away := Vector2(-1.0, 0.0) if not facing_left else Vector2(1.0, 0.0)
	if hit_dir.length_squared() > 0.04:
		away = hit_dir.normalized()
	return Vector2(away.x * 180.0, -230.0)


static func arm_spin(facing_left: bool) -> float:
	return 9.5 if facing_left else -9.5
