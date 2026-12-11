extends Node2D

@export var survivor_id: String = "dee"
@export var post_id: String = "front"
@export var facing: float = 1.0

var fire_cd: float = 0.6
var data: SurvivorData

@onready var sprite: Sprite2D = $Sprite
@onready var hp_bar: ColorRect = $HpBar


func _ready() -> void:
	add_to_group("survivor_npcs")
	data = Catalog.survivors.get(survivor_id)
	if sprite:
		sprite.texture = SpriteFactory.survivor_texture(survivor_id)
		sprite.flip_h = facing < 0.0
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta: float) -> void:
	var rec := _record()
	if rec.is_empty() or not rec.get("alive", true):
		queue_free()
		return
	if hp_bar:
		hp_bar.size.x = 28.0 * float(rec.hp) / max(float(rec.max_hp), 1.0)
	if not multiplayer.is_server() and multiplayer.has_multiplayer_peer():
		return
	if GameState.phase != GameState.Phase.NIGHT:
		return
	fire_cd -= delta
	if fire_cd > 0.0:
		return
	var target := _zombie_in_lane()
	if target == null:
		return
	fire_cd = data.fire_interval if data else 0.85
	AudioDirector.play("gun_pistol")
	var w: WeaponData = Catalog.get_weapon("pistol")
	if target.has_method("take_hit"):
		target.take_hit(w, "body", 0)


func _record() -> Dictionary:
	for s in GameState.survivors:
		if str(s.get("id")) == survivor_id:
			return s
	return {}


func _zombie_in_lane() -> Node:
	var best: Node = null
	var best_d := 640.0
	for z in get_tree().get_nodes_in_group("zombies"):
		if not (z is Node2D):
			continue
		var dx: float = (z as Node2D).global_position.x - global_position.x
		if facing > 0.0 and dx < 20.0:
			continue
		if facing < 0.0 and dx > -20.0:
			continue
		var d: float = absf(dx)
		if d < best_d:
			best_d = d
			best = z
	return best
