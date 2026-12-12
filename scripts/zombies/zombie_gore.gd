class_name ZombieGore
extends RefCounted

## Stomach gore + arm-sever rules. Pure functions so headless tests can pin
## thresholds without instantiating a zombie or rolling RNG.

const PISTOL_HITS_TO_SEVER := 3
const TORSO_ZONES := ["body", "torso", "stomach", "gut", "arm"]
const STOMACH_GRAB_ANIMS := ["injured_torso", "hit_body", "hit_body_left", "hit_body_right"]
const MAX_GORE_LEVEL := 3

## Anatomical anchors in unscaled local space (feet at origin, crown ~-94).
## Callers multiply by the zombie's world_scale so overlays track the sprite.
const GUT_LOCAL := Vector2(1.0, -48.0)
const SHOULDER_LOCAL := Vector2(8.0, -62.0)
const HEAD_LOCAL := Vector2(0.0, -82.0)
const ELBOW_LOCAL := Vector2(10.0, -44.0)
const THIGH_LOCAL := Vector2(2.0, -22.0)
const KNEE_LOCAL := Vector2(1.0, -12.0)
const STOMACH_LOCAL := Vector2(1.0, -48.0)

const ZONE_ALIASES := {
	"head": "head",
	"body": "torso",
	"torso": "torso",
	"stomach": "torso",
	"gut": "torso",
	"arm": "arm",
	"shoulder": "arm",
	"elbow": "arm",
	"leg": "leg",
	"thigh": "leg",
	"knee": "leg",
}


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


static func canonicalize_zone(zone: String) -> String:
	return str(ZONE_ALIASES.get(zone, zone))


static func unscaled_anchor(zone: String, downed: bool = false) -> Vector2:
	if downed:
		match canonicalize_zone(zone):
			"head":
				return Vector2(12.0, -12.0)
			"arm":
				return Vector2(10.0, -10.0)
			"leg":
				return Vector2(-14.0, -6.0)
			_:
				return Vector2(2.0, -10.0)
	match canonicalize_zone(zone):
		"head":
			return HEAD_LOCAL
		"arm":
			return SHOULDER_LOCAL
		"leg":
			return THIGH_LOCAL
		_:
			return GUT_LOCAL


static func anchor_local(zone: String, scale: float = 1.0, downed: bool = false, facing_left: bool = true) -> Vector2:
	var p := unscaled_anchor(zone, downed) * scale
	if not facing_left:
		p.x = -p.x
	return p


static func spray_dir(zone: String, hit_dir: Vector2, facing_left: bool) -> Vector2:
	var away := hit_dir
	if away.length_squared() < 0.04:
		away = Vector2(-1.0, 0.0) if not facing_left else Vector2(1.0, 0.0)
	away = away.normalized()
	match canonicalize_zone(zone):
		"head":
			return (away + Vector2(0.0, -0.15)).normalized()
		"arm":
			return (away + Vector2(0.15 if not facing_left else -0.15, -0.25)).normalized()
		"leg":
			return (away + Vector2(0.0, 0.35)).normalized()
		_:
			return (away + Vector2(0.0, 0.08)).normalized()


static func chunk_impulse(zone: String, hit_dir: Vector2, facing_left: bool, deterministic: bool = false) -> Vector2:
	var dir := spray_dir(zone, hit_dir, facing_left)
	if deterministic:
		return dir * 160.0 + Vector2(0.0, -90.0)
	return dir * randf_range(110.0, 200.0) + Vector2(0.0, randf_range(-140.0, -40.0))


static func chunk_count(zone: String) -> int:
	match canonicalize_zone(zone):
		"head":
			return 2
		"leg", "arm":
			return 3
		_:
			return 4


static func overlay_scale_for(zone: String, scale: float) -> Vector2:
	var s := clampf(scale, 0.55, 1.4)
	match canonicalize_zone(zone):
		"head":
			return Vector2(s * 0.85, s * 0.85)
		"arm":
			return Vector2(s * 0.9, s * 0.9)
		"leg":
			return Vector2(s * 0.95, s * 0.95)
		_:
			return Vector2(s, s)
