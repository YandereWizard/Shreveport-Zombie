class_name ShootingFeel
extends RefCounted

## Immediate trigger / aim helpers: fire buffering, recoil kick, cadence.

const FIRE_BUFFER := 0.14
const AIM_TRACK := 48.0
const RECOIL_RECOVER := 22.0
const MUZZLE_FLASH := 0.055
const TRACER_LIFE := 0.10
const TRACER_LIFE_TEST := 0.45
const TRACER_GROUP := "weapon_tracers"
const TRACER_Z := 40
const TRACER_WIDTH_HIT := 2.8
const TRACER_WIDTH_MISS := 2.5
const TRACER_MIN_LENGTH := 14.0
const TRACER_MIN_ALPHA := 0.94
const KICK_RECOVER := 28.0
const AUTO_RPM := 400.0
const BURST_HEAT_DECAY := 7.5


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


static func kick_pixels_to_degrees(kick: float) -> float:
	return kick / 2.2


## Extra muzzle/arm rotation from the decaying visual kick. Shared by the
## player and rescued survivors so the overlay sleeve and the gun climb
## together; never translate the weapon sprite for recoil.
static func visual_aim(aim: float, kick_pixels: float, facing: float) -> float:
	if kick_pixels <= 0.001:
		return aim
	return apply_recoil(aim, kick_pixels_to_degrees(kick_pixels), facing)


static func recoil_climb(weapon: WeaponData) -> float:
	if weapon == null:
		return 0.0
	if "recoil_climb" in weapon:
		return maxf(0.0, float(weapon.recoil_climb))
	return 0.0


static func effective_spread(weapon: WeaponData, burst_heat: float = 0.0) -> float:
	if weapon == null:
		return 0.0
	return float(weapon.spread_degrees) + recoil_climb(weapon) * maxf(0.0, burst_heat)


static func effective_recoil(weapon: WeaponData, burst_heat: float = 0.0) -> float:
	var heat := maxf(0.0, burst_heat)
	return recoil_degrees(weapon) + recoil_climb(weapon) * 0.55 * heat


static func decay_burst_heat(heat: float, delta: float) -> float:
	return maxf(0.0, heat - BURST_HEAT_DECAY * delta)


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


static func tracer_travel(weapon: WeaponData) -> float:
	if weapon == null:
		return 900.0
	return maxf(float(weapon.max_range), 1.0)


static func visible_tracer_color(color: Color) -> Color:
	var c := color
	if c.r + c.g + c.b < 0.45:
		c = Color(1.0, 0.82, 0.35, 1.0)
	c.a = maxf(c.a, TRACER_MIN_ALPHA)
	return c


## Tracers never encode damage falloff — same brightness at every range.
static func tracer_color_for_shot(weapon: WeaponData, _distance: float = 0.0) -> Color:
	var raw := Color(1.0, 0.82, 0.35, 1.0)
	if weapon:
		raw = weapon.tracer_color
	return visible_tracer_color(raw)


static func is_bolt_weapon(weapon: WeaponData) -> bool:
	return CombatResolver.is_bolt_weapon(weapon)


static func tracer_endpoints(from: Vector2, to: Vector2) -> PackedVector2Array:
	var delta := to - from
	if delta.length() < TRACER_MIN_LENGTH:
		var dir := delta.normalized() if delta.length_squared() > 0.0001 else Vector2.RIGHT
		to = from + dir * TRACER_MIN_LENGTH
	return PackedVector2Array([from, to])


static func pellet_shot_angles(weapon: WeaponData, angle: float, burst_heat: float = 0.0) -> PackedFloat32Array:
	var n := 1 if weapon == null else maxi(int(weapon.pellet_count), 1)
	var spread := 0.0 if weapon == null else deg_to_rad(effective_spread(weapon, burst_heat))
	var out := PackedFloat32Array()
	for i in n:
		var off := 0.0
		if n > 1 and spread > 0.0:
			off = spread * (randf() * 2.0 - 1.0)
		elif spread > 0.0:
			off = spread * (randf() * 2.0 - 1.0)
		out.append(angle + off)
	return out


static func make_tracer_line(from: Vector2, to: Vector2, color: Color, hit: bool) -> Line2D:
	var pts := tracer_endpoints(from, to)
	var line := Line2D.new()
	line.name = "WeaponTracer"
	line.width = TRACER_WIDTH_HIT if hit else TRACER_WIDTH_MISS
	line.default_color = visible_tracer_color(color)
	line.z_index = TRACER_Z
	line.antialiased = true
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.top_level = true
	line.global_position = Vector2.ZERO
	line.add_point(pts[0])
	line.add_point(pts[1])
	line.add_to_group(TRACER_GROUP)
	var glow := Line2D.new()
	glow.name = "TracerGlow"
	glow.width = line.width * 2.3
	glow.default_color = Color(line.default_color.r, line.default_color.g, line.default_color.b, 0.32)
	glow.z_index = -1
	glow.antialiased = true
	glow.begin_cap_mode = Line2D.LINE_CAP_ROUND
	glow.end_cap_mode = Line2D.LINE_CAP_ROUND
	glow.add_point(pts[0])
	glow.add_point(pts[1])
	line.add_child(glow)
	return line


static func spawn_tracer(host: Node, from: Vector2, to: Vector2, color: Color, hit: bool) -> Line2D:
	var line := make_tracer_line(from, to, color, hit)
	return _attach_tracer(host, line)


static func make_bolt_tracer(from: Vector2, to: Vector2, color: Color, hit: bool) -> Line2D:
	var line := make_tracer_line(from, to, color, hit)
	line.name = "BoltTracer"
	line.width = 3.6 if hit else 3.2
	line.begin_cap_mode = Line2D.LINE_CAP_BOX
	line.end_cap_mode = Line2D.LINE_CAP_BOX
	var bolt := Sprite2D.new()
	bolt.name = "BoltSprite"
	bolt.texture = SpriteFactory.bolt_projectile_texture()
	bolt.centered = true
	bolt.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if bolt.texture and bolt.texture.get_width() > 40:
		var s := 28.0 / float(bolt.texture.get_width())
		bolt.scale = Vector2(s, s)
	var pts := tracer_endpoints(from, to)
	var delta: Vector2 = pts[1] - pts[0]
	bolt.rotation = delta.angle()
	bolt.position = pts[1]
	bolt.z_index = 1
	line.add_child(bolt)
	return line


static func spawn_bolt_tracer(host: Node, from: Vector2, to: Vector2, color: Color, hit: bool) -> Line2D:
	var line := make_bolt_tracer(from, to, color, hit)
	return _attach_tracer(host, line)


static func spawn_shot_tracer(host: Node, from: Vector2, to: Vector2, color: Color, hit: bool, weapon: WeaponData = null) -> Line2D:
	if is_bolt_weapon(weapon):
		return spawn_bolt_tracer(host, from, to, color, hit)
	return spawn_tracer(host, from, to, color, hit)


static func _attach_tracer(host: Node, line: Line2D) -> Line2D:
	var fx := PerspectiveScale.fx_mul()
	if line and fx > 1.001:
		line.width *= fx
		for c in line.get_children():
			if c is Line2D:
				(c as Line2D).width *= fx
			elif c is Sprite2D:
				(c as Sprite2D).scale *= fx
	if host == null or not host.is_inside_tree():
		return line
	var tree := host.get_tree()
	var parent: Node = host
	if tree:
		if tree.current_scene:
			parent = tree.current_scene
		elif tree.root:
			parent = tree.root
	parent.add_child(line)
	var life := TRACER_LIFE_TEST if GameState.test_mode else TRACER_LIFE
	if is_bolt_weapon_line(line):
		life *= 1.35
	if tree:
		var t := tree.create_timer(life)
		t.timeout.connect(line.queue_free)
	return line


static func is_bolt_weapon_line(line: Line2D) -> bool:
	return line != null and (line.name == "BoltTracer" or line.get_node_or_null("BoltSprite") != null)


static func spawn_predicted_tracers(host: Node, origin: Vector2, angle: float, weapon: WeaponData, burst_heat: float = 0.0) -> Array:
	var spawned: Array = []
	if weapon == null or weapon.is_melee:
		return spawned
	var color := tracer_color_for_shot(weapon)
	var travel := tracer_travel(weapon)
	for pellet_angle in pellet_shot_angles(weapon, angle, burst_heat):
		var dir := Vector2.from_angle(pellet_angle)
		var line := spawn_shot_tracer(host, origin, origin + dir * travel, color, false, weapon)
		if line:
			spawned.append(line)
	return spawned
