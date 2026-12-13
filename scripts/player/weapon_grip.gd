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
## Pistol wrap sits behind the gun so the support fist cups the grip.
const SUPPORT_ARM_Z := -1
## Long-gun hands draw on top of the weapon so the trigger fist and
## support palm are visible wrapping the grip / forend.
const FIRING_ARM_Z := 2
## Trigger hand in front of the support forearm so both fists stay visible:
## support palm on the forend, firing fist on the pistol grip.
const FIRING_ARM_FOREND_Z := 6
const SUPPORT_FOREND_Z := 5
const WEAPON_OVERLAY_Z := 4
const WEAPON_FOREND_Z := 0
## One-handed holds — support sleeve stays hidden (pocket pistols, spray SMG, nade).
const SUPPORT_NONE_IDS := ["grenade", "luger_p08", "revolver", "uzi"]
## Rest pose (actor_scale 1): x along the barrel from the firing palm, y toward
## the barrel. `_forend_offset` lands the palm on that gun's handguard/pump.
const SUPPORT_FOREND := Vector2(18.0, 0.0)
const SUPPORT_WRAP := Vector2(1.6, 4.6)
## Bat: second hand further along the grip.
const SUPPORT_MELEE := Vector2(7.0, 2.2)
const SUPPORT_STRETCH_MIN := 0.58
const SUPPORT_STRETCH_MAX := 1.42
const SUPPORT_FOREND_X_MIN := 12.0
const SUPPORT_FOREND_X_MAX := 36.0
## Cut from caleb_arm_large.png (96×56, left-pointing). Shoulder (90,27),
## elbow (58,27), wrist (16,28), palm (8,28). Long guns use these bones;
## the pistol keeps the straight overlay.
const SEG_UPPER_PX := 32.0
const SEG_FOREARM_PX := 42.0
const SEG_HAND_PX := 8.0
const SEG_LOWER_PX := 50.0
## Compact trigger fold so the elbow sits under the gun instead of a
## full-length overlay arm punching out the back of the torso.
const SEG_FIRE_UPPER_PX := 20.0
const SEG_FIRE_LOWER_PX := 32.0
const SEG_UPPER_PIVOT := Vector2(36, 27)
const SEG_FOREARM_PIVOT := Vector2(44, 27)
const SEG_HAND_PALM := Vector2(8, 16)
const SEG_UPPER_Z := 1
const SEG_FOREARM_Z := 2
## Butt nudged into the front of the shoulder, bore lifted toward the jaw.
const RIFLE_POCKET_IN := 0.0
## Bore sits at the mouth. A bigger lift puts the gun through the face.
const RIFLE_CHEEK_LIFT := 7.0
## Upper arm: about 40° down and forward, elbow under the grip at the chest.
const RIFLE_WING_RAD := 0.70
const LONG_GUN_SUPPORT_FRAC := 0.60
const ARM_UPPER_PATH := "res://assets/sprites/survivors/caleb_arm_upper.png"
const ARM_FOREARM_PATH := "res://assets/sprites/survivors/caleb_arm_forearm.png"
const ARM_HAND_PATH := "res://assets/sprites/survivors/caleb_arm_hand.png"
const HAND_TRIGGER_PATH := "res://assets/sprites/survivors/caleb_hand_trigger.png"
const HAND_SUPPORT_PATH := "res://assets/sprites/survivors/caleb_hand_support.png"
const HAND_TRIGGER_PIVOT := Vector2(10, 11)
const HAND_SUPPORT_PIVOT := Vector2(10, 6)
## Pistol reload: mag-release, mag-out, mag-in, slide-rack (y below; negative = slide).
const PISTOL_RELOAD_SUPPORT := [
	Vector2(1.2, 8.5),
	Vector2(0.4, 14.0),
	Vector2(1.4, 9.2),
	Vector2(16.5, -5.2),
]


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


static func uses_segmented_arms(weapon_id: String) -> bool:
	## Chainsaw stays a forend overlay. A cheek-welded rifle stance on a saw
	## puts the bar through the face.
	var id := weapon_id.to_lower()
	if id == "chainsaw" or id == "chainsaw_buzz":
		return false
	return support_style(id) == "forend"


static func long_gun_stock_along(weapon_id: String) -> float:
	## Actor-scale 1: butt-to-pistol-grip along the drawn gun. The stock
	## butt sits on the shoulder, so the trigger hand is this far out.
	var spec := SpriteFactory.weapon_spec(weapon_id)
	var grip: Vector2 = spec.get("grip", Vector2(22, 22))
	var sz: Vector2i = spec.get("size", Vector2i(96, 30))
	var on_screen := float(spec.get("on_screen_length", 38.0))
	return (grip.x / maxf(float(sz.x), 1.0)) * on_screen


static func long_gun_support_frac(weapon_id: String) -> float:
	match weapon_id.to_lower():
		"double_barrel", "double_barrel_reload":
			return 0.55
		"shotgun", "mp5", "crossbow":
			return 0.58
		_:
			return LONG_GUN_SUPPORT_FRAC


static func firing_arm_reach_frac(weapon_id: String) -> float:
	if uses_segmented_arms(weapon_id):
		return clampf(long_gun_stock_along(weapon_id) / ARM_HAND_REACH_PX, 0.12, 0.50)
	return 1.0


static func firing_arm_overlay_scale(_weapon_id: String) -> Vector2:
	var overlay := SurvivorAnimationLibrary.ARM_OVERLAY_SCALE
	return Vector2(overlay, overlay)


static func firing_arm_pivot_nudge(aim_angle: float, scale: float, weapon_id: String) -> Vector2:
	## NPCs still use the straight overlay: slide the pivot so that fist
	## sits on the tucked long-gun grip. The Convict hides this overlay
	## and draws segmented bones instead.
	if firing_arm_reach_frac(weapon_id) >= 0.99:
		return Vector2.ZERO
	return palm_local(aim_angle, scale, weapon_id) - palm_local(aim_angle, scale, "")


static func segment_upper_len(palm_scale: float) -> float:
	return SEG_UPPER_PX * maxf(palm_scale, 0.001)


static func segment_lower_len(palm_scale: float) -> float:
	return SEG_LOWER_PX * maxf(palm_scale, 0.001)


static func segment_fire_upper_len(palm_scale: float) -> float:
	return SEG_FIRE_UPPER_PX * maxf(palm_scale, 0.001)


static func segment_fire_lower_len(palm_scale: float) -> float:
	return SEG_FIRE_LOWER_PX * maxf(palm_scale, 0.001)


static func ik_elbow(
	shoulder: Vector2,
	hand: Vector2,
	upper_len: float,
	lower_len: float,
	prefer_down: bool = true
) -> Vector2:
	var delta := hand - shoulder
	var dist := delta.length()
	if dist < 0.001:
		delta = Vector2(-1.0, 0.0)
		dist = 0.001
	var min_d := absf(upper_len - lower_len) + 0.5
	var max_d := upper_len + lower_len - 0.5
	var clamped := clampf(dist, min_d, max_d)
	var dir := delta / dist
	var a := (upper_len * upper_len - lower_len * lower_len + clamped * clamped) / (2.0 * clamped)
	var h := sqrt(maxf(upper_len * upper_len - a * a, 0.0))
	var perp := Vector2(-dir.y, dir.x)
	if prefer_down and perp.y < 0.0:
		perp = -perp
	return shoulder + dir * a + perp * h


static func firing_arm_z(weapon_id: String) -> int:
	if support_style(weapon_id) == "forend":
		return FIRING_ARM_FOREND_Z
	return FIRING_ARM_Z


static func support_arm_z(weapon_id: String) -> int:
	if support_style(weapon_id) == "forend":
		return SUPPORT_FOREND_Z
	return SUPPORT_ARM_Z


static func weapon_overlay_z(weapon_id: String) -> int:
	if support_style(weapon_id) == "forend":
		return WEAPON_FOREND_Z
	return WEAPON_OVERLAY_Z


static func palm_local(aim_angle: float, scale: float, weapon_id: String = "") -> Vector2:
	if uses_segmented_arms(weapon_id):
		var actor := scale / maxf(SurvivorAnimationLibrary.ARM_OVERLAY_SCALE, 0.001)
		## Stock butt sits in the shoulder pocket; the pistol grip is a
		## hand's width forward and the bore is lifted toward the cheek.
		var along := (long_gun_stock_along(weapon_id) + RIFLE_POCKET_IN) * actor
		## Full cheek lift only while the bore is level. A reload dip drops
		## the stock off the cheek so the gun comes down to the chest.
		var level := 1.0 - clampf(absf(sin(aim_angle)) * 3.0, 0.0, 1.0)
		var lift := RIFLE_CHEEK_LIFT * actor * level
		var along_v := Vector2(-along, 0.0).rotated(SurvivorAnimationLibrary.arm_rotation_for_aim(aim_angle))
		return along_v + Vector2(0.0, -lift)
	var rest := (ARM_PALM_PX - SurvivorAnimationLibrary.ARM_PIVOT_PX) * scale
	return rest.rotated(SurvivorAnimationLibrary.arm_rotation_for_aim(aim_angle))


static func rifle_firing_elbow(shoulder: Vector2, aim_angle: float, palm_scale: float) -> Vector2:
	## Toward the muzzle and down, so the elbow sits under the grip at the
	## chest instead of a tattooed arm hanging out behind the shirt.
	var forward := Vector2.from_angle(aim_angle)
	var wing := forward.rotated(-RIFLE_WING_RAD)
	if wing.y < 0.0:
		wing = forward.rotated(RIFLE_WING_RAD)
	return shoulder + wing * SEG_UPPER_PX * maxf(palm_scale, 0.001) * 0.78


static func rifle_support_elbow(shoulder: Vector2, hand: Vector2, aim_angle: float, drop: float, tucked: bool = true) -> Vector2:
	var down := Vector2.from_angle(aim_angle).rotated(PI * 0.5)
	if down.y < 0.0:
		down = -down
	if not tucked:
		## Reload: forearm reaches the hand on the mag well.
		return shoulder.lerp(hand, 0.42) + down * maxf(drop, 0.0)
	## Aim: forearm climbs ~42° from under the chest to the handguard.
	## `drop` is 8× actor scale (the reload sag), so reach stays on the body.
	var back := Vector2.from_angle(aim_angle + PI)
	var reach := 2.0 * maxf(drop, 1.0)
	var climb := 0.73
	return hand + back * cos(climb) * reach + down * sin(climb) * reach


static func reload_hand(facing_left: bool, scale: float, shoulder: Vector2 = Vector2.ZERO, weapon_id: String = "") -> Vector2:
	return reload_hand_at(0.5, facing_left, scale, shoulder, 1, weapon_id)


static func reload_hand_at(
	progress: float,
	facing_left: bool,
	scale: float,
	shoulder: Vector2 = Vector2.ZERO,
	frame_index: int = -1,
	weapon_id: String = ""
) -> Vector2:
	## Reload keeps the grip on the overlay palm. The arm rotates down by
	## `reload_dip_at`; the gun follows that palm — never a separate chest slot.
	var ang := weapon_angle(POSE_RELOAD, PI if facing_left else 0.0, facing_left, progress, frame_index, weapon_id)
	if shoulder != Vector2.ZERO:
		return shoulder + palm_local(ang, scale, weapon_id)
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
		var hand := shoulder + palm_local(ang, scale, weapon_id) + bob
		## Reload brings the stock down to the chest so it does not cross the face.
		var actor := scale / maxf(SurvivorAnimationLibrary.ARM_OVERLAY_SCALE, 0.001)
		if pose == POSE_RELOAD and uses_segmented_arms(weapon_id):
			hand += Vector2(0.0, 16.0 * actor)
		elif pose == POSE_AIM and walk_phase > 0.0 and uses_segmented_arms(weapon_id):
			## Walk frames drop the head onto the bore. Keep it under the eyes.
			hand += Vector2(0.0, 10.0 * actor)
		return hand
	return fallback_hand(facing_left, scale) + bob


static func uses_support_arm(weapon_id: String) -> bool:
	var id := weapon_id.to_lower()
	if id == "" or id in SUPPORT_NONE_IDS:
		return false
	return true


static func support_style(weapon_id: String) -> String:
	var id := weapon_id.to_lower()
	if not uses_support_arm(id):
		return "none"
	if id == "pistol":
		return "wrap"
	if id == "baseball_bat" or (id.contains("bat") and not id.contains("saw")):
		return "melee"
	return "forend"


static func support_rest_offset(weapon_id: String) -> Vector2:
	match support_style(weapon_id):
		"wrap":
			return SUPPORT_WRAP
		"melee":
			return SUPPORT_MELEE
		"forend":
			return _forend_offset(weapon_id)
		_:
			return Vector2.ZERO


static func _forend_hold_px(weapon_id: String, grip: Vector2, tip: Vector2) -> Vector2:
	## 55–65% of the way along the gun from the butt, palm under the barrel.
	var spec := SpriteFactory.weapon_spec(weapon_id)
	var sz: Vector2i = spec.get("size", Vector2i(96, 30))
	var frac := long_gun_support_frac(weapon_id)
	var x := float(sz.x) * frac
	var y := maxf(grip.y, tip.y) + 4.0
	match weapon_id.to_lower():
		"shotgun", "double_barrel", "double_barrel_reload":
			y = 22.0
		"assault_rifle", "m14", "hunting_rifle", "mosin_nagant":
			y = grip.y + 2.0
		"mp5", "crossbow":
			y = grip.y + 1.0
		_:
			y = grip.lerp(tip, frac).y + 3.0
	return Vector2(x, y)


static func _forend_offset(weapon_id: String) -> Vector2:
	## Along the muzzle from the tucked trigger grip to the support palm.
	## Positive Y sits the palm slightly under the barrel (fingers over).
	var spec := SpriteFactory.weapon_spec(weapon_id)
	var grip: Vector2 = spec.get("grip", Vector2(22, 22))
	var sz: Vector2i = spec.get("size", Vector2i(96, 30))
	var on_screen := float(spec.get("on_screen_length", 38.0))
	var vis := on_screen / maxf(float(sz.x), 1.0)
	var hold := _forend_hold_px(weapon_id, grip, spec.get("barrel_tip", Vector2(92, 11)))
	var along := (hold.x - grip.x) * vis
	## Negative Y lifts the support palm onto the handguard, above the pistol grip.
	## Just under the handguard. A higher value puts the fist on the barrel.
	return Vector2(clampf(along, SUPPORT_FOREND_X_MIN, SUPPORT_FOREND_X_MAX), -2.2)


static func support_muzzle_local(
	weapon_id: String,
	facing_left: bool,
	actor_scale: float,
	pose: String = POSE_AIM,
	progress: float = 0.0,
	frame_index: int = -1
) -> Vector2:
	## Muzzle-local pixels (already * actor_scale). +X is toward the muzzle.
	var rest := support_rest_offset(weapon_id)
	if pose == POSE_RELOAD and support_style(weapon_id) == "forend":
		## Mag well, just forward of the pistol grip and below the receiver.
		rest = Vector2(5.0, 10.0)
	if pose == POSE_RELOAD and weapon_id == "pistol":
		var idx := frame_index
		if idx < 0:
			idx = clampi(int(floor(clampf(progress, 0.0, 0.999) * 4.0)), 0, 3)
		else:
			idx = clampi(idx, 0, 3)
		rest = PISTOL_RELOAD_SUPPORT[idx]
	var s := maxf(actor_scale, 0.01)
	var y := rest.y * s
	if facing_left:
		y = -y
	return Vector2(rest.x * s, y)


static func support_palm_local(
	firing_palm: Vector2,
	weapon_id: String,
	facing_left: bool,
	actor_scale: float,
	pose_angle: float,
	pose: String = POSE_AIM,
	progress: float = 0.0,
	frame_index: int = -1
) -> Vector2:
	var off := support_muzzle_local(weapon_id, facing_left, actor_scale, pose, progress, frame_index)
	return firing_palm + off.rotated(pose_angle)


static func arm_rotation_to_palm(shoulder: Vector2, palm_target: Vector2, palm_scale: float) -> float:
	var rest: Vector2 = (ARM_PALM_PX - SurvivorAnimationLibrary.ARM_PIVOT_PX) * maxf(palm_scale, 0.001)
	var delta: Vector2 = palm_target - shoulder
	if delta.length_squared() < 0.0001:
		return 0.0
	return delta.angle() - rest.angle()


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
