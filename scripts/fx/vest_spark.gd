class_name VestSpark
extends Node2D

## Metallic ricochet / kevlar spark on a bulletproof vest hit. No blood.

const NODE_NAME := "VestSpark"
const LIFE := 0.22

var age: float = 0.0
var shot_dir: Vector2 = Vector2(-1.0, 0.0)


static func spawn_on(zombie: Node2D, local_origin: Vector2, dir: Vector2) -> VestSpark:
	if zombie == null or not is_instance_valid(zombie):
		return null
	var fx := VestSpark.new()
	fx.name = NODE_NAME
	zombie.add_child(fx)
	fx.setup(local_origin, dir)
	return fx


func setup(local_origin: Vector2, dir: Vector2) -> void:
	position = local_origin
	shot_dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(-1.0, 0.0)
	rotation = shot_dir.angle()
	z_index = 58
	age = 0.0
	var spr := Sprite2D.new()
	spr.name = "Flash"
	spr.texture = SpriteFactory.vest_spark_texture()
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(spr)
	set_process(true)


func _process(delta: float) -> void:
	age += delta
	var t := clampf(age / LIFE, 0.0, 1.0)
	scale = Vector2(1.0 + t * 0.7, 0.85 + t * 0.25)
	modulate.a = 1.0 - t
	if age >= LIFE:
		queue_free()
