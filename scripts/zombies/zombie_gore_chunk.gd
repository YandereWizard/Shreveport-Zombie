class_name ZombieGoreChunk
extends Node2D

## Small flesh/bone chunk flung from an anatomical hit zone.

const GROUP := "zombie_gore_chunks"
const GRAVITY := 920.0

var velocity: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0
var grounded: bool = false
var ground_y: float = 0.0
var age: float = 0.0
var zone: String = "body"


static func spawn(host: Node, origin: Vector2, impulse: Vector2, spin: float, p_zone: String, p_ground_y: float = -1.0) -> ZombieGoreChunk:
	if host == null or not is_instance_valid(host):
		return null
	var parent: Node = host.get_parent()
	if parent == null:
		parent = host
	var chunk := ZombieGoreChunk.new()
	chunk.name = "GoreChunk"
	chunk.zone = p_zone
	parent.add_child(chunk)
	var gy := p_ground_y
	if gy < 0.0 and host is Node2D:
		gy = (host as Node2D).global_position.y + 2.0
	chunk.setup(origin, impulse, spin, gy)
	return chunk


func setup(origin: Vector2, impulse: Vector2, spin: float, p_ground_y: float) -> void:
	add_to_group(GROUP)
	global_position = origin
	velocity = impulse
	angular_velocity = spin
	ground_y = p_ground_y
	z_index = 54
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = SpriteFactory.gore_chunk_texture(zone)
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var ps := PerspectiveScale.at_y(ground_y)
	spr.scale = Vector2(ps, ps)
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
			velocity = Vector2.ZERO
			angular_velocity *= 0.2
			grounded = true
	if age > 2.4:
		modulate.a = clampf(1.0 - (age - 2.4) / 0.6, 0.0, 1.0)
		if modulate.a <= 0.02:
			queue_free()
