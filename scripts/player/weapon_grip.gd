class_name WeaponGrip
extends RefCounted

## Hand-attach poses for overlay weapons. The grip *pixel* of the weapon
## texture sits on the palm; muzzle rotation follows the pose (aim / fire /
## reload / lowered). Shared by Caleb, NPC survivors, and headless tests.

const POSE_AIM := "aim"
const POSE_FIRE := "fire"
const POSE_BOLT := "bolt"
const POSE_RELOAD := "reload"
const POSE_LOWERED := "lowered"
const POSES := [POSE_AIM, POSE_FIRE, POSE_BOLT, POSE_RELOAD, POSE_LOWERED]

const GRIP_TOLERANCE_PX := 8.0
## Center of the painted fist on the 96×56 left-pointing illustrated arm
## (pivot 90, 27 / sleeve on the right). Fingers wrap the grip at the fist.
const ARM_PALM_PX := Vector2(8.0, 28.0)
## Distance from shoulder pivot to palm along the rotating aim-arm, in sheet
## pixels (before world scale). Matches the overlay arm texture.
const ARM_HAND_REACH_PX := 82.0
const RELOAD_FROM_SHOULDER := Vector2(16.0, 18.0)
const LOWERED_FROM_SHOULDER := Vector2(14.0, 24.0)
const RELOAD_HAND := Vector2(12.0, -78.0)
const LOWERED_HAND := Vector2(10.0, -68.0)
const FALLBACK_HAND := Vector2(10.0, -36.0)
## Reload dips the *whole overlay arm* (and the gun glued to its palm).
const RELOAD_DIP := 0.52
const LOWERED_DIP := 0.70
const RELOAD_FRAME_DIP := [0.22, 0.48, 0.72, 0.36]
## Pistol mag-swap: tilt back (release), dip (mag out), slap in, rack to aim.
const PISTOL_RELOAD_FRAME_DIP := [0.40, 0.58, 0.46, 0.16]
const WALK_BOB_PX := 7.0


static func all_weapon_ids() -> PackedStringArray:
	return PackedStringArray([
		"pistol", "hunting_rifle", "assault_rifle", "revolver", "shotgun", "mp5", "uzi", "baseball_bat", "chainsaw", "crossbow", "luger_p08", "mosin_nagant", "m14", "double_barrel", "grenade",
	])


static func firearm_ids() -> PackedStringArray:
	return PackedStringArray([
		"pistol", "hunting_rifle", "assault_rifle", "revolver", "shotgun", "mp5", "uzi", "crossbow", "luger_p08", "mosin_nagant", "m14", "double_barrel",
	])


static func animation_states() -> PackedStringArray:
	return PackedStringArray([
		"idle", "walk", "run", "aim", "fire", "reload", "hurt", "death",
	])


static func hand_reach_px() -> float:
	return ARM_HAND_REACH_PX


static func palm_local(aim_angle: float, scale: float) -> Vector2:
	var local: Vector2 = (ARM_PALM_PX - SurvivorAnimationLibrary.ARM_PIVOT_PX) * scale
	return local.rotated(SurvivorAnimationLibrary.arm_rotation_for_aim(aim_angle))


static func reload_hand(facing_left: bool, scale: float, shoulder: Vector2 = Vector2.ZERO) -> Vector2:
	return reload_hand_at(0.5, facing_left, scale, shoulder, 1)


static func reload_hand_at(
	progress: float,
	facing_left: bool,
	scale: float,
	shoulder: Vector2 = Vector2.ZERO,
	frame_index: int = -1
) -> Vector2:
	## Reload keeps the grip on the overlay palm. The arm rotates down by
	## `reload_dip_at`; the gun follows that palm — never a separate chest slot.
	var ang := weapon_angle(POSE_RELOAD, PI if facing_left else 0.0, facing_left, progress, frame_index, "")
	if shoulder != Vector2.ZERO:
		return shoulder + palm_local(ang, scale)
	return fallback_hand(facing_left, scale)


static func reload_dip_at(progress: float, frame_index: int = -1, weapon_id: String = "") -> float:
	var keys: Array = PISTOL_RELOAD_FRAME_DIP if weapon_id == "pistol" else RELOAD_FRAME_DIP
	var idx := frame_index
	if idx < 0:
		idx = clampi(int(floor(clampf(progress, 0.0, 0.999) * float(keys.size()))), 0, keys.size() - 1)
	else:
		idx = clampi(idx, 0, keys.size() - 1)
	return float(keys[idx])


static func lowered_hand(facing_left: bool, scale: float, shoulder: Vector2 = Vector2.ZERO) -> Vector2:
	if shoulder != Vector2.ZERO:
		var off := LOWERED_FROM_SHOULDER * scale
		off.x = -absf(off.x) if facing_left else absf(off.x)
		return shoulder + off
	var h := LOWERED_HAND * scale
	if facing_left:
		return Vector2(-absf(h.x), h.y)
	return Vector2(absf(h.x), h.y)


static func fallback_hand(facing_left: bool, scale: float) -> Vector2:
	var h := FALLBACK_HAND * scale
	if facing_left:
		return Vector2(-absf(h.x), h.y)
	return Vector2(absf(h.x), h.y)


static func locomotion_bob(walk_phase: float, scale: float) -> Vector2:
	if walk_phase <= 0.0:
		return Vector2.ZERO
	return Vector2(0.0, sin(walk_phase * TAU) * WALK_BOB_PX * scale)


static func weapon_angle(pose: String, aim_angle: float, facing_left: bool, progress: float = 0.45, frame_index: int = -1, weapon_id: String = "") -> float:
	match pose:
		POSE_LOWERED:
			return (PI - LOWERED_DIP) if facing_left else LOWERED_DIP
		POSE_RELOAD:
			var dip := reload_dip_at(progress, frame_index, weapon_id)
			return (PI - dip) if facing_left else dip
		POSE_BOLT:
			## Working the bolt kicks the rifle a hair off the sight picture.
			var kick := 0.18
			return aim_angle + (-kick if facing_left else kick)
		_:
			return aim_angle


static func is_pose(name: String) -> bool:
	return name in POSES


static func hand_local(
	pose: String,
	facing_left: bool,
	scale: float,
	shoulder: Vector2 = Vector2.ZERO,
	aim_angle: float = PI,
	progress: float = 0.45,
	frame_index: int = -1,
	walk_phase: float = 0.0,
	weapon_id: String = ""
) -> Vector2:
	var ang := weapon_angle(pose, aim_angle, facing_left, progress, frame_index, weapon_id)
	var bob := locomotion_bob(walk_phase, scale) if pose == POSE_AIM else Vector2.ZERO
	if shoulder != Vector2.ZERO:
		return shoulder + palm_local(ang, scale) + bob
	return fallback_hand(facing_left, scale) + bob


static func aligned(hand: Vector2, grip: Vector2, tolerance: float = GRIP_TOLERANCE_PX) -> bool:
	return hand.distance_to(grip) <= tolerance


static func seat_overlay(
	weapon_sprite: Sprite2D,
	weapon_id: String,
	facing_left: bool,
	melee_spin: float = 0.0,
	actor_scale: float = 1.0
) -> void:
	if weapon_sprite == null:
		return
	var spec := SpriteFactory.weapon_spec(weapon_id)
	var grip: Vector2 = spec["grip"]
	var sz: Vector2i = spec["size"]
	var vis := SpriteFactory.weapon_overlay_scale(weapon_id, actor_scale)
	weapon_sprite.centered = true
	weapon_sprite.texture_filter = SpriteFactory.weapon_texture_filter(weapon_id)
	## Grip pixel sits on the muzzle origin (the palm). Never translate the
	## sprite for recoil — that detaches the handle from the hand.
	weapon_sprite.offset = Vector2(float(sz.x) * 0.5, float(sz.y) * 0.5) - grip
	weapon_sprite.position = Vector2.ZERO
	weapon_sprite.scale = Vector2(vis, -vis if facing_left else vis)
	weapon_sprite.texture_filter = SpriteFactory.weapon_texture_filter(weapon_id)
	weapon_sprite.flip_h = false
	weapon_sprite.flip_v = false
	weapon_sprite.rotation = melee_spin
	if weapon_id == "grenade":
		## Pineapple sits in the fist, fuze up — do not inherit the gun muzzle
		## rotation or the body covers Caleb's face when aiming left.
		var parent_rot := 0.0
		if weapon_sprite.get_parent() is Node2D:
			parent_rot = (weapon_sprite.get_parent() as Node2D).rotation
		weapon_sprite.rotation = -parent_rot + (0.18 if facing_left else -0.18)
		weapon_sprite.scale = Vector2(vis * 0.92, vis * 0.92)
	weapon_sprite.visible = true
	weapon_sprite.modulate.a = 1.0
	weapon_sprite.texture_filter = SpriteFactory.weapon_texture_filter(weapon_id)
