class_name ZombieLegGib
extends Node2D

## Flying leg gib cropped from the source zombie's own sheet/palette.

const GROUP := "zombie_gibs"
const LEG_GROUP := "zombie_leg_gibs"
const GRAVITY := 980.0
const SLIDE_FRICTION := 240.0
const BLOOD_COUNT := 7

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
	var sc := PerspectiveScale.combined(ZombieAnimationLibrary.world_scale_for(type_id), ground_y)
	spr.scale = Vector2(sc * 1.05, sc * 1.05)
	add_child(spr)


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
	grounded = true
	velocity.y = 0.0
	angular_velocity = 0.0
	rotation = 0.0
	global_position.y = ground_y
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
