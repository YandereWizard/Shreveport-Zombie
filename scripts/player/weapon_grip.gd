class_name WeaponGrip
extends RefCounted

## Hand-attach poses for overlay weapons. The grip *pixel* of the weapon
## texture sits on the palm; muzzle rotation follows the pose (aim / fire /
## reload / lowered). Shared by Caleb, NPC survivors, and headless tests.

const POSE_AIM := "aim"
const POSE_FIRE := "fire"
const POSE_RELOAD := "reload"
const POSE_LOWERED := "lowered"
const POSES := [POSE_AIM, POSE_FIRE, POSE_RELOAD, POSE_LOWERED]

const GRIP_TOLERANCE_PX := 8.0
## Palm of the 96×56 left-pointing arm texture (paint_arm hand rect center)
## relative to ARM_PIVOT_PX (72, 24). Distance ≈ 61 px.
const ARM_PALM_PX := Vector2(14.0, 24.0)
## Distance from shoulder pivot to palm along the rotating aim-arm, in sheet
## pixels (before world scale). Matches the overlay arm texture.
const ARM_HAND_REACH_PX := 58.0
## Reload / lowered sit a short reach down-forward from the shoulder so the
## barrel stays at chest-to-waist height — never at the feet.
const RELOAD_FROM_SHOULDER := Vector2(16.0, 18.0)
const LOWERED_FROM_SHOULDER := Vector2(14.0, 24.0)
const RELOAD_HAND := Vector2(12.0, -78.0)
const LOWERED_HAND := Vector2(10.0, -68.0)
const FALLBACK_HAND := Vector2(10.0, -36.0)
## ~30° muzzle dip during reload; walking-lowered is a bit more.
const RELOAD_DIP := 0.52
const LOWERED_DIP := 0.70
## Four-frame reload (aim → drop → hip pouch → recover) in sheet pixels from
## the shoulder. Matches SurvivorAnimationLibrary reload rows.
const RELOAD_FRAME_FROM_SHOULDER := [
	Vector2(28.0, 4.0),
	Vector2(18.0, 16.0),
	Vector2(14.0, 24.0),
	Vector2(22.0, 10.0),
]
const RELOAD_FRAME_DIP := [0.18, 0.48, 0.70, 0.32]
const WALK_BOB_PX := 2.4


static func all_weapon_ids() -> PackedStringArray:
	return PackedStringArray([
		"pistol", "hunting_rifle", "assault_rifle", "revolver", "shotgun", "mp5", "baseball_bat", "chainsaw",
	])


static func firearm_ids() -> PackedStringArray:
	return PackedStringArray([
		"pistol", "hunting_rifle", "assault_rifle", "revolver", "shotgun", "mp5",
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
	var keys: Array = RELOAD_FRAME_FROM_SHOULDER
	var idx := frame_index
	if idx < 0:
		idx = clampi(int(floor(clampf(progress, 0.0, 0.999) * float(keys.size()))), 0, keys.size() - 1)
	else:
		idx = clampi(idx, 0, keys.size() - 1)
	var off: Vector2 = keys[idx] * scale
	off.x = -absf(off.x) if facing_left else absf(off.x)
	if shoulder != Vector2.ZERO:
		return shoulder + off
	var h := RELOAD_HAND * scale
	if facing_left:
		return Vector2(-absf(h.x), h.y)
	return Vector2(absf(h.x), h.y)


static func reload_dip_at(progress: float, frame_index: int = -1) -> float:
	var keys: Array = RELOAD_FRAME_DIP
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


static func weapon_angle(pose: String, aim_angle: float, facing_left: bool, progress: float = 0.45, frame_index: int = -1) -> float:
	match pose:
		POSE_LOWERED:
			return (PI - LOWERED_DIP) if facing_left else LOWERED_DIP
		POSE_RELOAD:
			var dip := reload_dip_at(progress, frame_index)
			return (PI - dip) if facing_left else dip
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
	walk_phase: float = 0.0
) -> Vector2:
	match pose:
		POSE_RELOAD:
			return reload_hand_at(progress, facing_left, scale, shoulder, frame_index)
		POSE_LOWERED:
			return lowered_hand(facing_left, scale, shoulder)
		_:
			var bob := locomotion_bob(walk_phase, scale) if pose != POSE_FIRE else Vector2.ZERO
			if shoulder != Vector2.ZERO:
				return shoulder + palm_local(aim_angle, scale) + bob
			return fallback_hand(facing_left, scale) + bob


static func aligned(hand: Vector2, grip: Vector2, tolerance: float = GRIP_TOLERANCE_PX) -> bool:
	return hand.distance_to(grip) <= tolerance


static func seat_overlay(
	weapon_sprite: Sprite2D,
	weapon_id: String,
	facing_left: bool,
	melee_spin: float = 0.0
) -> void:
	if weapon_sprite == null:
		return
	var spec := SpriteFactory.weapon_spec(weapon_id)
	var grip: Vector2 = spec["grip"]
	var sz: Vector2i = spec["size"]
	var vis := SpriteFactory.weapon_display_scale(weapon_id)
	weapon_sprite.centered = true
	## Grip pixel sits on the muzzle origin (the palm). Never translate the
	## sprite for recoil — that detaches the handle from the hand.
	weapon_sprite.offset = Vector2(float(sz.x) * 0.5, float(sz.y) * 0.5) - grip
	weapon_sprite.position = Vector2.ZERO
	weapon_sprite.scale = Vector2(vis, -vis if facing_left else vis)
	weapon_sprite.flip_h = false
	weapon_sprite.flip_v = false
	weapon_sprite.rotation = melee_spin
	weapon_sprite.visible = true
	weapon_sprite.modulate.a = 1.0
