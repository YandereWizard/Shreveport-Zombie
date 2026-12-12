class_name RiotHelmetProp
extends Node2D

## Knocked-off riot helmet: pops off the head and tumbles to the ground.

const GROUP := "riot_helmet_props"
const GRAVITY := 980.0
const LIFE := 4.8
const FADE_START := 3.6

var velocity: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0
var grounded: bool = false
var ground_y: float = 0.0
var age: float = 0.0


static func spawn(
	host: Node,
	origin: Vector2,
	impulse: Vector2,
	spin: float,
	p_ground_y: float = -1.0,
	vis_scale: float = 0.5
) -> RiotHelmetProp:
	if host == null or not is_instance_valid(host):
		return null
	var parent: Node = host.get_parent()
	if parent == null:
		parent = host
	var prop := RiotHelmetProp.new()
	prop.name = "RiotHelmetProp"
	parent.add_child(prop)
	var gy := p_ground_y
	if gy < 0.0 and host is Node2D:
		gy = (host as Node2D).global_position.y + 2.0
	prop.setup(origin, impulse, spin, gy, vis_scale)
	return prop


func setup(origin: Vector2, impulse: Vector2, spin: float, p_ground_y: float, vis_scale: float = 0.5) -> void:
	add_to_group(GROUP)
	global_position = origin
	velocity = impulse
	angular_velocity = spin
	ground_y = p_ground_y
	grounded = false
	age = 0.0
	z_index = 56
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = SpriteFactory.riot_helmet_texture()
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var sc := clampf(vis_scale, 0.18, 0.85)
	spr.scale = Vector2(sc, sc)
	add_child(spr)
	set_process(true)


func _process(delta: float) -> void:
	age += delta
	if not grounded:
		velocity.y += GRAVITY * delta
		global_position += velocity * delta
		rotation += angular_velocity * delta
		if global_position.y >= ground_y:
			global_position.y = ground_y
			velocity.y *= -0.28
			velocity.x *= 0.55
			angular_velocity *= 0.45
			if absf(velocity.y) < 28.0:
				velocity = Vector2.ZERO
				angular_velocity *= 0.2
				grounded = true
	elif absf(angular_velocity) > 0.04:
		angular_velocity = move_toward(angular_velocity, 0.0, 14.0 * delta)
		rotation += angular_velocity * delta
	if age > FADE_START:
		modulate.a = clampf(1.0 - (age - FADE_START) / (LIFE - FADE_START), 0.0, 1.0)
		if modulate.a <= 0.02 or age > LIFE:
			queue_free()
