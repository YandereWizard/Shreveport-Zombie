class_name ZombiePartGib
extends Node2D

## Physics gib spawned from a paper-doll detach. Uses the same Sprite2D
## textures (and relative pose) as the limb that just left the rig.

const GROUP := "zombie_gibs"
const PART_GROUP := "zombie_part_gibs"
const LEG_GROUP := "zombie_leg_gibs"
const GRAVITY := 980.0
const SLIDE_FRICTION := 260.0
const BLOOD_COUNT := 7

var velocity: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0
var grounded: bool = false
var ground_y: float = 0.0
var age: float = 0.0
var part_id: String = "leg_near"
var type_id: String = "standard"
var variant_tint: Color = Color.WHITE
var _blood_vel: Array = []
var _blood_root: Node2D
var _rest_rot: float = 1.5708
var _rest_y: float = 0.0


static func spawn(
	host: Node,
	origin: Transform2D,
	sprites: Array,
	impulse: Vector2,
	spin: float,
	p_ground_y: float,
	p_part_id: String,
	p_type_id: String
) -> ZombiePartGib:
	if host == null or not is_instance_valid(host):
		return null
	var parent: Node = host.get_parent()
	if parent == null:
		parent = host
	var gib := ZombiePartGib.new()
	gib.name = "ZombiePartGib_%s" % p_part_id
	gib.part_id = p_part_id
	gib.type_id = p_type_id
	parent.add_child(gib)
	gib.setup(origin, sprites, impulse, spin, p_ground_y)
	return gib


func setup(origin: Transform2D, sprites: Array, impulse: Vector2, spin: float, p_ground_y: float) -> void:
	add_to_group(GROUP)
	add_to_group(PART_GROUP)
	if part_id.begins_with("leg"):
		add_to_group(LEG_GROUP)
	global_transform = origin
	velocity = impulse
	angular_velocity = spin
	ground_y = p_ground_y
	_rest_y = p_ground_y
	grounded = false
	age = 0.0
	z_index = 55
	var vis: Dictionary = ZombieAnimationLibrary.visual_for_type(type_id)
	variant_tint = vis.get("tint", Color.WHITE)
	_copy_sprites(sprites)
	_spawn_blood(impulse)
	set_process(true)


func _copy_sprites(sprites: Array) -> void:
	for item in sprites:
		if not (item is Dictionary):
			continue
		var tex: Texture2D = item.get("texture")
		if tex == null:
			continue
		var spr := Sprite2D.new()
		spr.name = "Sprite" if get_node_or_null("Sprite") == null else "Sprite%d" % get_child_count()
		spr.texture = tex
		spr.centered = bool(item.get("centered", false))
		spr.offset = item.get("offset", Vector2.ZERO)
		spr.flip_h = bool(item.get("flip_h", false))
		spr.flip_v = bool(item.get("flip_v", false))
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.modulate = item.get("modulate", variant_tint)
		spr.z_index = int(item.get("z_index", 0))
		var xf: Transform2D = item.get("local_xform", Transform2D.IDENTITY)
		spr.position = xf.origin
		spr.rotation = xf.get_rotation()
		spr.scale = xf.get_scale()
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
		s.texture = drop
		s.centered = true
		s.position = Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
		s.scale = Vector2(randf_range(1.0, 1.7), randf_range(1.0, 1.7))
		_blood_root.add_child(s)
		var spread := deg_to_rad(randf_range(-50.0, 50.0))
		var speed := randf_range(80.0, 220.0)
		_blood_vel.append(dir.rotated(spread) * speed + Vector2(0.0, randf_range(-80.0, -10.0)))


func _local_aabb() -> Rect2:
	var r := Rect2()
	var first := true
	for c in get_children():
		if c == _blood_root or not (c is Sprite2D):
			continue
		var spr := c as Sprite2D
		if spr.texture == null:
			continue
		var sz := spr.texture.get_size()
		var local := Rect2(spr.offset, sz)
		if spr.centered:
			local.position = -sz * 0.5
		var xf := spr.transform
		var corners := [
			xf * local.position,
			xf * (local.position + Vector2(local.size.x, 0.0)),
			xf * (local.position + Vector2(0.0, local.size.y)),
			xf * (local.position + local.size),
		]
		for p in corners:
			if first:
				r = Rect2(p, Vector2.ZERO)
				first = false
			else:
				r = r.expand(p)
	if first:
		return Rect2(Vector2(-8, -8), Vector2(16, 16))
	return r


func _global_max_y() -> float:
	var mx := global_position.y
	var any := false
	for c in get_children():
		if c == _blood_root or not (c is Sprite2D):
			continue
		var spr := c as Sprite2D
		if spr.texture == null:
			continue
		any = true
		var sz := spr.texture.get_size()
		var local := Rect2(spr.offset, sz)
		if spr.centered:
			local.position = -sz * 0.5
		var xf := spr.global_transform
		for p in [
			local.position,
			local.position + Vector2(sz.x, 0.0),
			local.position + Vector2(0.0, sz.y),
			local.position + sz,
		]:
			mx = maxf(mx, (xf * p).y)
	return mx if any else global_position.y


func _rest_on_ground() -> void:
	grounded = true
	velocity.y = 0.0
	angular_velocity = 0.0
	## Prefer the pre-rotated flat plate so jeans+sneaker stay axis-aligned
	## and NEAREST-sampled. Fall back to a 90° spin of the standing texture.
	var flat: Texture2D = null
	if ResourceLoader.exists("res://assets/sprites/zombies/paper_doll/leg_flat.png"):
		flat = load("res://assets/sprites/zombies/paper_doll/leg_flat.png") as Texture2D
	for c in get_children():
		if c == _blood_root or not (c is Sprite2D):
			continue
		var spr := c as Sprite2D
		spr.rotation = 0.0
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if flat:
			spr.texture = flat
			spr.centered = false
			spr.offset = Vector2(-flat.get_width() * 0.5, -(flat.get_height() - 1))
	rotation = 0.0 if flat else _rest_rot
	## Drop origin to the lane first so a bad AABB cannot leave the limb
	## hovering at hip height, then nudge the lowest pixel onto ground_y.
	global_position.y = ground_y
	var bottom := _global_max_y()
	global_position.y += ground_y - bottom
	_rest_y = global_position.y
	if _blood_root:
		_blood_root.visible = false


func displayed_long_px() -> float:
	var aabb := _local_aabb()
	return maxf(aabb.size.x, aabb.size.y)


func _process(delta: float) -> void:
	age += delta
	if not grounded:
		velocity.y += GRAVITY * delta
		global_position += velocity * delta
		rotation += angular_velocity * 0.35 * delta
		## Rest when the lowest pixel hits the lane, not when the origin
		## (hip pivot) does — otherwise a PI/2 flat limb floats at hip height.
		if _global_max_y() >= ground_y:
			_rest_on_ground()
	else:
		velocity.x = move_toward(velocity.x, 0.0, SLIDE_FRICTION * delta)
		global_position.x += velocity.x * delta
		global_position.y = _rest_y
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
			d.modulate.a = clampf(1.0 - age / 0.55, 0.0, 1.0)
		if age >= 0.55:
			_blood_root.visible = false
