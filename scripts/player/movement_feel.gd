class_name MovementFeel
extends RefCounted

## Grounded, snappy 2D side-scroller locomotion. High accel/decel so starts,
## stops, and reverses feel immediate without ice-physics drift.

const WALK_SPEED := 215.0
const SPRINT_SPEED := 292.0
const GROUND_ACCEL := 5200.0
const GROUND_DECEL := 7800.0
const TURN_ACCEL := 14000.0
const AIR_ACCEL := 2200.0
const AIR_DECEL := 1400.0
const AIR_TURN := 3200.0
const GRAVITY := 2400.0
const FALL_GRAVITY := 3200.0
const MAX_FALL_SPEED := 980.0
const FLOOR_SNAP := 12.0
const STAMINA_MAX := 1.0
const STAMINA_DRAIN := 0.42
const STAMINA_REGEN := 0.34
const STAMINA_EMPTY := 0.04
const STAMINA_RECOVER := 0.22
const WALK_ANIM_RATE := 11.0
## Two-step cycle travel (px) so walk/run playback matches ground speed.
const WALK_STRIDE_PX := 78.0
const RUN_STRIDE_PX := 96.0
const WALK_CYCLE_FRAMES := 6
const WALK_CLIP_FPS := 10.0
const RUN_CLIP_FPS := 14.0


static func max_speed(sprinting: bool) -> float:
	return SPRINT_SPEED if sprinting else WALK_SPEED


static func apply_planar(v: Vector2, wish: Vector2, sprinting: bool, delta: float) -> Vector2:
	var dir := wish
	if dir.length_squared() > 1.0:
		dir = dir.normalized()
	var target := dir * max_speed(sprinting)
	var accel := GROUND_ACCEL
	if wish == Vector2.ZERO:
		accel = GROUND_DECEL
	elif v.length_squared() > 0.01 and v.dot(dir) < 0.0:
		accel = TURN_ACCEL
	return v.move_toward(target, accel * delta)


static func apply_horizontal(vx: float, wish: float, on_floor: bool, sprinting: bool, delta: float) -> float:
	var target := wish * max_speed(sprinting)
	var accel := GROUND_ACCEL
	if not on_floor:
		if wish == 0.0:
			accel = AIR_DECEL
		elif vx != 0.0 and signf(vx) != signf(wish):
			accel = AIR_TURN
		else:
			accel = AIR_ACCEL
	elif wish == 0.0:
		accel = GROUND_DECEL
	elif vx != 0.0 and signf(vx) != signf(wish):
		accel = TURN_ACCEL
	return move_toward(vx, target, accel * delta)


static func apply_gravity(vy: float, on_floor: bool, delta: float) -> float:
	if on_floor and vy >= 0.0:
		return 0.0
	var g := FALL_GRAVITY if vy > 0.0 else GRAVITY
	return minf(vy + g * delta, MAX_FALL_SPEED)


static func tick_stamina(stamina: float, want_sprint: bool, moving: bool, exhausted: bool, delta: float) -> Dictionary:
	var stam := clampf(stamina, 0.0, STAMINA_MAX)
	var ex := exhausted
	var sprinting := false
	if want_sprint and moving and not ex:
		if stam > STAMINA_EMPTY:
			stam = maxf(0.0, stam - STAMINA_DRAIN * delta)
			sprinting = stam > STAMINA_EMPTY
			if stam <= STAMINA_EMPTY:
				ex = true
				sprinting = false
		else:
			ex = true
			sprinting = false
	else:
		stam = minf(STAMINA_MAX, stam + STAMINA_REGEN * delta)
		if stam >= STAMINA_RECOVER:
			ex = false
	return {"stamina": stam, "exhausted": ex, "sprinting": sprinting}


static func walk_frame_delta(vx: float, delta: float) -> float:
	var ratio := clampf(absf(vx) / WALK_SPEED, 0.0, 1.6)
	if ratio < 0.08:
		return 0.0
	return delta * WALK_ANIM_RATE * ratio


static func time_to_speed(from_speed: float, to_speed: float, accel: float) -> float:
	if accel <= 0.0:
		return 0.0
	return absf(to_speed - from_speed) / accel


static func locomotion_anim_scale(speed: float, running: bool) -> float:
	var stride := RUN_STRIDE_PX if running else WALK_STRIDE_PX
	var fps := RUN_CLIP_FPS if running else WALK_CLIP_FPS
	if stride <= 0.01 or fps <= 0.01:
		return 1.0
	var natural := (maxf(speed, 0.0) * float(WALK_CYCLE_FRAMES)) / (stride * fps)
	return clampf(natural, 0.55, 1.85)
