class_name WeaponGrip
extends RefCounted

## Hand-attach poses for overlay weapons. Grip pixel of the weapon texture
## sits on the hand; muzzle rotation follows the pose (aim / fire / reload /
## lowered). Shared by Caleb and headless grip tests.

const POSE_AIM := "aim"
const POSE_FIRE := "fire"
const POSE_RELOAD := "reload"
const POSE_LOWERED := "lowered"
const POSES := [POSE_AIM, POSE_FIRE, POSE_RELOAD, POSE_LOWERED]

const GRIP_TOLERANCE_PX := 8.0
## Distance from shoulder to palm along the rotating aim-arm, in sheet pixels
## (before world scale). Shorter than muzzle reach so the grip sits in-hand.
const ARM_HAND_REACH_PX := 32.0
const RELOAD_HAND := Vector2(7.0, -30.0)
const LOWERED_HAND := Vector2(8.0, -20.0)
const FALLBACK_HAND := Vector2(10.0, -36.0)


static func all_weapon_ids() -> PackedStringArray:
	return PackedStringArray([
		"pistol", "hunting_rifle", "revolver", "shotgun", "mp5", "baseball_bat", "chainsaw",
	])


static func hand_reach_px() -> float:
	return ARM_HAND_REACH_PX


static func reload_hand(facing_left: bool, scale: float) -> Vector2:
	var h := RELOAD_HAND * scale
	if facing_left:
		return Vector2(-h.x, h.y)
	return h


static func lowered_hand(facing_left: bool, scale: float) -> Vector2:
	var h := LOWERED_HAND * scale
	if facing_left:
		return Vector2(-h.x, h.y)
	return h


static func fallback_hand(facing_left: bool, scale: float) -> Vector2:
	var h := FALLBACK_HAND * scale
	if facing_left:
		return Vector2(-absf(h.x), h.y)
	return Vector2(absf(h.x), h.y)


static func weapon_angle(pose: String, aim_angle: float, facing_left: bool) -> float:
	match pose:
		POSE_LOWERED:
			return (PI * 0.62) if facing_left else (PI * 0.38)
		POSE_RELOAD:
			return (PI * 0.88) if facing_left else 0.28
		_:
			return aim_angle


static func is_pose(name: String) -> bool:
	return name in POSES


static func hand_local(
	pose: String,
	facing_left: bool,
	scale: float,
	shoulder: Vector2 = Vector2.ZERO,
	aim_angle: float = PI
) -> Vector2:
	match pose:
		POSE_RELOAD:
			return reload_hand(facing_left, scale)
		POSE_LOWERED:
			return lowered_hand(facing_left, scale)
		_:
			if shoulder != Vector2.ZERO:
				return shoulder + Vector2.from_angle(aim_angle) * ARM_HAND_REACH_PX * scale
			return fallback_hand(facing_left, scale)


static func aligned(hand: Vector2, grip: Vector2, tolerance: float = GRIP_TOLERANCE_PX) -> bool:
	return hand.distance_to(grip) <= tolerance
