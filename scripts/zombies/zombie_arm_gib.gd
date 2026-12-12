class_name ZombieArmGib
extends Node2D

## Severed-arm gib: arc, spin, directional blood burst, then rest on the ground.

const GROUP := "zombie_gibs"
const GRAVITY := 980.0
const BLOOD_COUNT := 8

var velocity: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0
var grounded: bool = false
var ground_y: float = 0.0
var age: float = 0.0
var _blood_vel: Array = []
var _blood_root: Node2D


static func spawn(host: Node, origin: Vector2, impulse: Vector2, spin: float, ground_y: float = -1.0) -> ZombieArmGib:
	if host == null or not is_instance_valid(host):
		return null
	var parent: Node = host.get_parent()
	if parent == null:
		parent = host
	var gib := ZombieArmGib.new()
	gib.name = "ZombieArmGib"
	parent.add_child(gib)
	var gy := ground_y
	if gy < 0.0 and host is Node2D:
		gy = (host as Node2D).global_position.y + 2.0
	gib.setup(origin, impulse, spin, gy)
	return gib


func setup(origin: Vector2, impulse: Vector2, spin: float, p_ground_y: float) -> void:
	add_to_group(GROUP)
	global_position = origin
	velocity = impulse
	angular_velocity = spin
	ground_y = p_ground_y
	grounded = false
	age = 0.0
	z_index = 55
	_build_visual()
	_spawn_blood(impulse)
	set_process(true)


func _build_visual() -> void:
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = SpriteFactory.severed_arm_texture()
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.scale = Vector2(1.15, 1.15)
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
		s.scale = Vector2(randf_range(1.1, 1.8), randf_range(1.1, 1.8))
		_blood_root.add_child(s)
		var spread := deg_to_rad(randf_range(-50.0, 50.0))
		var speed := randf_range(90.0, 240.0)
		_blood_vel.append(dir.rotated(spread) * speed + Vector2(0.0, randf_range(-80.0, -10.0)))


func _process(delta: float) -> void:
	age += delta
	if not grounded:
		velocity.y += GRAVITY * delta
		global_position += velocity * delta
		rotation += angular_velocity * delta
		if global_position.y >= ground_y:
			global_position.y = ground_y
			velocity = Vector2.ZERO
			angular_velocity *= 0.15
			grounded = true
	elif absf(angular_velocity) > 0.05:
		angular_velocity = move_toward(angular_velocity, 0.0, 18.0 * delta)
		rotation += angular_velocity * delta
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
