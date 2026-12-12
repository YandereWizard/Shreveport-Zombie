class_name ShootingFeel
extends RefCounted

## Immediate trigger / aim helpers: fire buffering, recoil kick, cadence.

const FIRE_BUFFER := 0.14
const AIM_TRACK := 48.0
const RECOIL_RECOVER := 22.0
const MUZZLE_FLASH := 0.055
const TRACER_LIFE := 0.05
const KICK_RECOVER := 28.0
const AUTO_RPM := 400.0


static func is_automatic(weapon: WeaponData) -> bool:
	if weapon == null:
		return false
	if weapon.is_melee:
		return weapon.is_continuous_melee()
	if "automatic" in weapon and bool(weapon.automatic):
		return true
	return weapon.rounds_per_minute >= AUTO_RPM


static func recoil_degrees(weapon: WeaponData) -> float:
	if weapon == null:
		return 0.0
	if "recoil_degrees" in weapon:
		var explicit := float(weapon.recoil_degrees)
		## Tests zero this field so a center-mass ray is deterministic.
		## Production still uses baked fallbacks when a tres left it at 0.
		if GameState.test_mode or explicit > 0.0:
			return explicit
	if weapon.is_melee:
		return 0.0
	if weapon.pellet_count >= 5:
		return 7.2
	if weapon.rounds_per_minute >= AUTO_RPM:
		return 1.55
	if weapon.rounds_per_minute <= 55.0:
		return 4.2
	if weapon.damage >= 40.0:
		return 5.4
	return 2.7


static func kick_pixels(weapon: WeaponData) -> float:
	return recoil_degrees(weapon) * 2.2


static func aiming_left(angle: float) -> bool:
	return absf(angle_difference(angle, 0.0)) > PI * 0.5


static func aim_facing(angle: float) -> float:
	return -1.0 if aiming_left(angle) else 1.0


static func tick_buffer(buffer: float, just_pressed: bool, holding: bool, automatic: bool, delta: float) -> float:
	if just_pressed:
		return FIRE_BUFFER
	if automatic and holding:
		return maxf(buffer, 0.016)
	return maxf(0.0, buffer - delta)


static func wants_shot(buffer: float, cooldown: float, reloading: bool, downed: bool) -> bool:
	return buffer > 0.0 and cooldown <= 0.0 and not reloading and not downed


static func apply_recoil(aim: float, degrees: float, facing: float) -> float:
	# Kick the muzzle upward relative to facing so follow-up shots climb a hair.
	var dir := 1.0 if facing >= 0.0 else -1.0
	return aim - deg_to_rad(degrees) * dir


static func track_aim(current: float, desired: float, delta: float) -> float:
	var t := 1.0 - exp(-AIM_TRACK * delta)
	return lerp_angle(current, desired, t)


static func recover_aim(current: float, desired: float, delta: float) -> float:
	var t := 1.0 - exp(-RECOIL_RECOVER * delta)
	return lerp_angle(current, desired, t)


static func recover_kick(kick: float, delta: float) -> float:
	return move_toward(kick, 0.0, KICK_RECOVER * delta * 8.0)


static func fire_interval(weapon: WeaponData) -> float:
	if weapon == null:
		return 0.2
	return weapon.fire_interval()


static func mouse_aim(from: Vector2, mouse: Vector2) -> float:
	if mouse.is_equal_approx(from):
		return 0.0
	return (mouse - from).angle()
