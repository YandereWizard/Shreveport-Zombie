class_name GrenadeProjectile
extends Node2D

## Cooked pineapple. Ground XY is the street plane; `height` is the throw arc
## so the body bounces/skids on pavement instead of tunneling through it.

const GROUP := BlastSystem.GROUP_GRENADES
const GRAVITY := 1180.0
const SKID_FRICTION := 520.0
const BOUNCE_SOUND_MIN := 70.0

var grenade_id: int = 0
var owner_peer: int = 1
var damaging: bool = true
var fuse_left: float = 1.35
var fuse_max: float = 1.35
var height: float = 22.0
var height_vel: float = 0.0
var vel: Vector2 = Vector2.ZERO
var bounce_restitution: float = 0.46
var min_air_left: float = 0.16
var bounced: int = 0
var exploded: bool = false
var weapon_id: String = "grenade"
var stats: Dictionary = {}
var sprite: Sprite2D
var spark: Sprite2D
var shadow: Sprite2D
var spin: float = 8.0
var age: float = 0.0
var _tick_sfx: float = 0.0

static var _next_id: int = 1


static func spawn(
	host: Node,
	origin: Vector2,
	target: Vector2,
	weapon: WeaponData,
	p_owner: int = 1,
	p_damaging: bool = true,
	p_id: int = 0
) -> GrenadeProjectile:
	if host == null or not is_instance_valid(host):
		return null
	var g := GrenadeProjectile.new()
	g.name = "Grenade_%d" % (p_id if p_id > 0 else _next_id)
	if p_id > 0:
		g.grenade_id = p_id
		_next_id = maxi(_next_id, p_id + 1)
	else:
		g.grenade_id = _next_id
		_next_id += 1
	g.owner_peer = p_owner
	g.damaging = p_damaging
	g.weapon_id = weapon.id if weapon else "grenade"
	g.stats = BlastSystem.grenade_stats(weapon)
	host.add_child(g)
	g.setup(origin, target)
	return g


static func throw_velocity(origin: Vector2, target: Vector2, speed: float, fuse: float) -> Dictionary:
	var delta := target - origin
	var dist := delta.length()
	speed = maxf(speed, 80.0)
	var travel := clampf(dist / speed, 0.22, minf(fuse * 0.92, 1.15))
	var ground := delta / maxf(travel, 0.08)
	## Land near the aim point: h0 + v t - 0.5 g t^2 ≈ 0.
	var h0 := 22.0
	var v_h := (0.5 * GRAVITY * travel) - (h0 / maxf(travel, 0.08))
	return {"vel": ground, "height_vel": v_h, "height": h0, "travel": travel}


func setup(origin: Vector2, target: Vector2) -> void:
	add_to_group(GROUP)
	global_position = origin
	fuse_max = float(stats.get("fuse", 1.35))
	fuse_left = fuse_max
	min_air_left = float(stats.get("min_air", 0.16))
	bounce_restitution = float(stats.get("bounce", 0.46))
	var pack := throw_velocity(origin, target, float(stats.get("throw_speed", 440.0)), fuse_max)
	vel = pack["vel"]
	height_vel = float(pack["height_vel"])
	height = float(pack["height"])
	spin = 9.5 if vel.x >= 0.0 else -9.5
	z_index = 48
	_build_visual()
	set_process(true)


func _build_visual() -> void:
	shadow = Sprite2D.new()
	shadow.name = "Shadow"
	shadow.texture = SpriteFactory.contact_shadow_texture()
	shadow.centered = true
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	shadow.modulate = Color(0.06, 0.05, 0.04, 0.45)
	shadow.z_index = -1
	add_child(shadow)
	sprite = Sprite2D.new()
	sprite.name = "Body"
	sprite.texture = SpriteFactory.weapon_texture("grenade")
	sprite.centered = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var vis := SpriteFactory.weapon_display_scale("grenade") * 1.15 * PerspectiveScale.weapon_mul("grenade") * PerspectiveScale.fx_mul()
	sprite.scale = Vector2(vis, vis)
	add_child(sprite)
	spark = Sprite2D.new()
	spark.name = "FuseSpark"
	spark.texture = SpriteFactory.grenade_spark_texture()
	spark.centered = true
	spark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spark.position = Vector2(0.0, -18.0)
	add_child(spark)


func world_draw_pos() -> Vector2:
	return global_position + Vector2(0.0, -height)


func _process(delta: float) -> void:
	if exploded:
		return
	age += delta
	fuse_left -= delta
	min_air_left = maxf(0.0, min_air_left - delta)
	height_vel -= GRAVITY * delta
	height += height_vel * delta
	global_position += vel * delta
	_clamp_to_street()
	if height <= 0.0:
		height = 0.0
		if absf(height_vel) > BOUNCE_SOUND_MIN and bounced < 4:
			height_vel = -height_vel * bounce_restitution
			vel *= 0.72
			bounced += 1
			AudioDirector.play("grenade_bounce")
			_spawn_dust()
			if bounced >= 2:
				height_vel *= 0.55
		else:
			height_vel = 0.0
			vel.x = move_toward(vel.x, 0.0, SKID_FRICTION * delta)
			vel.y = move_toward(vel.y, 0.0, SKID_FRICTION * delta)
	if sprite:
		sprite.position = Vector2(0.0, -height)
		sprite.rotation += spin * delta
		spin = move_toward(spin, 0.0, 3.2 * delta) if height <= 0.5 else spin
	if spark:
		spark.position = Vector2(0.0, -height - 16.0)
		var blink := 0.08 + 0.22 * clampf(fuse_left / maxf(fuse_max, 0.2), 0.0, 1.0)
		spark.visible = fmod(age, blink * 2.0) < blink
		spark.modulate = Color(1.0, 0.72, 0.22, 1.0)
	if shadow:
		var s := 0.55 + clampf(height / 90.0, 0.0, 0.7)
		shadow.scale = Vector2(s, s * 0.45)
		shadow.modulate.a = clampf(0.42 - height / 220.0, 0.12, 0.42)
	DepthSort.apply(self)
	_tick_sfx += delta
	if fuse_left <= 0.0 or _direct_zombie_hit():
		detonate()


func _clamp_to_street() -> void:
	var loc: LocationData = Catalog.get_location(GameState.location_id)
	if loc == null:
		return
	global_position.x = clampf(global_position.x, loc.walkable_min_x, loc.walkable_max_x)
	global_position.y = clampf(global_position.y, loc.walkable_min_y, loc.walkable_max_y)


func _direct_zombie_hit() -> bool:
	if min_air_left > 0.0 or height > 14.0:
		return false
	if not is_inside_tree():
		return false
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z) or not (z is Node2D):
			continue
		if "alive" in z and not bool(z.get("alive")):
			continue
		if "dying" in z and bool(z.get("dying")):
			continue
		if global_position.distance_to((z as Node2D).global_position) <= 22.0:
			return true
	return false


func _spawn_dust() -> void:
	if not is_inside_tree():
		return
	var dust := Sprite2D.new()
	dust.texture = SpriteFactory.blast_dust_texture()
	dust.centered = true
	dust.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	dust.global_position = global_position + Vector2(0.0, 2.0)
	dust.z_index = 20
	dust.modulate = Color(0.55, 0.46, 0.32, 0.85)
	var parent := get_parent()
	if parent:
		parent.add_child(dust)
		var tw := dust.create_tween()
		tw.tween_property(dust, "modulate:a", 0.0, 0.28)
		tw.parallel().tween_property(dust, "scale", Vector2(1.8, 1.1), 0.28)
		tw.finished.connect(dust.queue_free)


func detonate() -> void:
	if exploded:
		return
	exploded = true
	var origin := global_position
	var dmg := float(stats.get("damage", BlastSystem.DEFAULT_DAMAGE))
	var rad := float(stats.get("radius", BlastSystem.DEFAULT_RADIUS))
	var knock := float(stats.get("knockback", BlastSystem.DEFAULT_KNOCKBACK))
	if damaging and is_inside_tree() and (Net.is_server(self) or not Net.has_peer(self) or GameState.test_mode):
		BlastSystem.apply_explosion(get_tree(), origin, dmg, rad, knock, true, true)
	elif is_inside_tree():
		BlastSystem.spawn_feedback(get_tree(), origin, rad, true)
	queue_free()
