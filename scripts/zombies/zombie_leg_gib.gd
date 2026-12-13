class_name ZombieLegGib
extends Node2D

## Flying leg gib cropped from the source zombie's own sheet/palette.

const GROUP := "zombie_gibs"
const LEG_GROUP := "zombie_leg_gibs"
const GRAVITY := 980.0
const SLIDE_FRICTION := 240.0
const BLOOD_COUNT := 7
## Thigh-to-foot vs the standing sprite. Packed jeans are ~45/96 sheet px;
## draw them at this fraction of displayed standing height so the prop is a
## leg, not a second torso.
const STANDING_LEG_FRAC := 0.42

var velocity: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0
var grounded: bool = false
var ground_y: float = 0.0
var age: float = 0.0
var type_id: String = "standard"
var sprite_set_id: String = ZombieAnimationLibrary.DEFAULT_SET
var variant_tint: Color = Color.WHITE
var _blood_vel: Array = []
var _blood_root: Node2D


static func spawn(
	host: Node,
	origin: Vector2,
	impulse: Vector2,
	spin: float,
	p_ground_y: float = -1.0,
	p_type_id: String = "standard"
) -> ZombieLegGib:
	if host == null or not is_instance_valid(host):
		return null
	var parent: Node = host.get_parent()
	if parent == null:
		parent = host
	var gib := ZombieLegGib.new()
	gib.name = "ZombieLegGib"
	gib.type_id = p_type_id
	parent.add_child(gib)
	var gy := p_ground_y
	if gy < 0.0 and host is Node2D:
		gy = (host as Node2D).global_position.y
	gib.setup(origin, impulse, spin, gy)
	return gib


func setup(origin: Vector2, impulse: Vector2, spin: float, p_ground_y: float) -> void:
	add_to_group(GROUP)
	add_to_group(LEG_GROUP)
	global_position = origin
	velocity = impulse
	angular_velocity = spin
	ground_y = p_ground_y
	grounded = false
	age = 0.0
	z_index = 55
	sprite_set_id = ZombieAnimationLibrary.set_for_type(type_id)
	var vis: Dictionary = ZombieAnimationLibrary.visual_for_type(type_id)
	variant_tint = vis.get("tint", Color.WHITE)
	_build_visual()
	_spawn_blood(impulse)
	set_process(true)


func _build_visual() -> void:
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = SpriteFactory.zombie_leg_texture(type_id)
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.modulate = variant_tint
	spr.scale = Vector2.ONE * _leg_draw_scale()
	add_child(spr)


func _leg_draw_scale() -> float:
	var tex: Texture2D = SpriteFactory.zombie_leg_texture(type_id)
	var long_ax := 1.0
	if tex:
		long_ax = maxf(float(tex.get_width()), float(tex.get_height()))
	var stand := ZombieAnimationLibrary.standing_height_px(type_id)
	var world := PerspectiveScale.combined(ZombieAnimationLibrary.world_scale_for(type_id), ground_y)
	var want := stand * STANDING_LEG_FRAC * world
	return want / maxf(long_ax, 1.0)


func displayed_long_px() -> float:
	var spr: Sprite2D = get_node_or_null("Sprite")
	if spr == null or spr.texture == null:
		return 0.0
	return maxf(
		float(spr.texture.get_width()) * absf(spr.scale.x),
		float(spr.texture.get_height()) * absf(spr.scale.y)
	)


func _spawn_blood(impulse: Vector2) -> void:
	_blood_root = Node2D.new()
	_blood_root.name = "BloodBurst"
	add_child(_blood_root)
	var dir := impulse.normalized() if impulse.length_squared() > 0.01 else Vector2(-1.0, -0.4)
	var drop := SpriteFactory.blood_droplet_texture()
	_blood_vel.clear()
	for i in range(BLOOD_COUNT):
		var s := Sprite2D.new()
		s.name = "B%d" % i
		s.texture = drop
		s.centered = true
		s.position = Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
		s.scale = Vector2(randf_range(1.0, 1.6), randf_range(1.0, 1.6))
		_blood_root.add_child(s)
		var spread := deg_to_rad(randf_range(-48.0, 48.0))
		var speed := randf_range(80.0, 210.0)
		_blood_vel.append(dir.rotated(spread) * speed + Vector2(0.0, randf_range(-70.0, -8.0)))


func _rest_on_ground() -> void:
	## Origin is the sprite center while flying. Once it hits the lane,
	## flatten the jeans and sit the bottom edge on ground_y so the prop
	## does not hover at hip height.
	var just_landed := not grounded
	grounded = true
	velocity.y = 0.0
	angular_velocity = 0.0
	rotation = 0.0
	global_position.y = ground_y
	if just_landed:
		_spawn_land_puff()
	var spr: Sprite2D = get_node_or_null("Sprite")
	if spr == null or spr.texture == null:
		return
	var th := float(spr.texture.get_height()) * absf(spr.scale.y)
	spr.position.y = -th * 0.5


func _process(delta: float) -> void:
	age += delta
	if not grounded:
		velocity.y += GRAVITY * delta
		global_position += velocity * delta
		rotation += angular_velocity * 0.35 * delta
		if global_position.y >= ground_y:
			_rest_on_ground()
	else:
		velocity.x = move_toward(velocity.x, 0.0, SLIDE_FRICTION * delta)
		global_position.x += velocity.x * delta
		global_position.y = ground_y
	if _blood_root:
		var kids := _blood_root.get_children()
		for i in range(mini(kids.size(), _blood_vel.size())):
			var d: Node2D = kids[i]
			var vel: Vector2 = _blood_vel[i]
			vel.y += 620.0 * delta
			vel *= 0.98
			_blood_vel[i] = vel
			d.position += vel * delta
			d.rotation = vel.angle()
			var fade: float = clampf(1.0 - age / 0.55, 0.0, 1.0)
			d.modulate.a = fade
		if age >= 0.55:
			_blood_root.visible = false


func _spawn_land_puff() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var dust := Sprite2D.new()
	dust.name = "LegLandPuff"
	dust.texture = SpriteFactory.blast_dust_texture()
	dust.centered = true
	dust.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	dust.global_position = global_position
	dust.z_index = z_index + 1
	dust.scale = Vector2(0.42, 0.28)
	dust.modulate = Color(0.55, 0.42, 0.32, 0.75)
	parent.add_child(dust)
	var tw := dust.create_tween()
	tw.tween_property(dust, "modulate:a", 0.0, 0.28)
	tw.parallel().tween_property(dust, "scale", Vector2(0.9, 0.45), 0.28)
	tw.finished.connect(dust.queue_free)
	var drop := SpriteFactory.blood_droplet_texture()
	for i in range(4):
		var b := Sprite2D.new()
		b.texture = drop
		b.centered = true
		b.scale = Vector2(0.8, 0.8)
		b.z_index = z_index + 1
		parent.add_child(b)
		b.global_position = global_position + Vector2(randf_range(-8.0, 8.0), randf_range(-10.0, -2.0))
		var tb := b.create_tween()
		tb.tween_property(b, "position", b.position + Vector2(randf_range(-14.0, 14.0), randf_range(6.0, 16.0)), 0.22)
		tb.parallel().tween_property(b, "modulate:a", 0.0, 0.22)
		tb.finished.connect(b.queue_free)
