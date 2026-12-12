class_name HeadshotSplatter
extends Node2D

## Juicy multi-frame headshot kill FX: directional spray, expanding mist,
## flying droplets, and a lingering ground decal.

const NODE_NAME := "HeadshotSplatter"
const DECAL_NAME := "HeadshotGroundDecal"
const DROPLET_COUNT := 12
const SPRAY_LIFE := 0.42
const MIST_LIFE := 0.7
const DROP_LIFE := 0.78
const DECAL_LIFE := 4.2

var shot_dir: Vector2 = Vector2(-1.0, 0.0)
var age: float = 0.0
var spray: AnimatedSprite2D
var mist: Sprite2D
var droplets_root: Node2D
var ground_decal: Sprite2D
var _drop_vel: Array = []
var _world_decal: Sprite2D
var _finished: bool = false


static func spawn_on(zombie: Node2D, head_local: Vector2, dir: Vector2) -> HeadshotSplatter:
	if zombie == null or not is_instance_valid(zombie):
		return null
	var existing := zombie.get_node_or_null(NODE_NAME)
	if existing is HeadshotSplatter:
		(existing as HeadshotSplatter).setup(head_local, dir)
		return existing as HeadshotSplatter
	var fx := HeadshotSplatter.new()
	fx.name = NODE_NAME
	zombie.add_child(fx)
	fx.setup(head_local, dir)
	return fx


func setup(head_local: Vector2, dir: Vector2) -> void:
	z_index = 58
	position = head_local
	restart(dir)
	_build_nodes()
	_spawn_world_decal()


func restart(dir: Vector2) -> void:
	age = 0.0
	_finished = false
	shot_dir = dir
	if shot_dir.length_squared() < 0.0001:
		shot_dir = Vector2(-1.0, 0.0)
	shot_dir = shot_dir.normalized()
	visible = true
	set_process(true)


func _build_nodes() -> void:
	if spray == null:
		spray = AnimatedSprite2D.new()
		spray.name = "Spray"
		spray.sprite_frames = SpriteFactory.blood_spray_frames()
		spray.centered = true
		spray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(spray)
	spray.play("spray")
	spray.rotation = shot_dir.angle()
	spray.position = shot_dir * 22.0
	spray.scale = Vector2(2.8, 2.15)
	spray.visible = true
	spray.modulate = Color(1, 1, 1, 1)

	if mist == null:
		mist = Sprite2D.new()
		mist.name = "Mist"
		mist.texture = SpriteFactory.blood_mist_texture()
		mist.centered = true
		add_child(mist)
	mist.scale = Vector2(0.7, 0.65)
	mist.modulate = Color(0.78, 0.08, 0.06, 0.95)
	mist.visible = true

	if droplets_root == null:
		droplets_root = Node2D.new()
		droplets_root.name = "Droplets"
		add_child(droplets_root)
	droplets_root.visible = true
	for c in droplets_root.get_children():
		c.queue_free()
	_drop_vel.clear()
	var drop_tex := SpriteFactory.blood_droplet_texture()
	for i in range(DROPLET_COUNT):
		var d := Sprite2D.new()
		d.name = "D%d" % i
		d.texture = drop_tex
		d.centered = true
		d.position = Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
		d.scale = Vector2(1.8, 1.8)
		droplets_root.add_child(d)
		var spread := deg_to_rad(randf_range(-34.0, 34.0))
		var speed := randf_range(180.0, 420.0)
		_drop_vel.append(shot_dir.rotated(spread) * speed + Vector2(0.0, randf_range(-70.0, 30.0)))

	if ground_decal == null:
		ground_decal = Sprite2D.new()
		ground_decal.name = "GroundDecal"
		ground_decal.texture = SpriteFactory.blood_ground_decal_texture()
		ground_decal.centered = true
		ground_decal.z_index = -1
		add_child(ground_decal)
	## Splatter is parented at the head; offset down to the feet.
	ground_decal.position = Vector2(shot_dir.x * 10.0, -position.y + 4.0)
	ground_decal.scale = Vector2(2.1, 1.7)
	ground_decal.modulate = Color(0.38, 0.04, 0.03, 0.95)
	ground_decal.rotation = randf_range(-0.2, 0.2)
	ground_decal.visible = true


func _spawn_world_decal() -> void:
	if GameState.test_mode:
		return
	var host := get_parent()
	if host == null or not (host is Node2D):
		return
	var dest: Node = host.get_parent()
	if dest == null:
		dest = host
	if _world_decal != null and is_instance_valid(_world_decal):
		_world_decal.queue_free()
	_world_decal = Sprite2D.new()
	_world_decal.name = DECAL_NAME
	_world_decal.texture = SpriteFactory.blood_ground_decal_texture()
	_world_decal.centered = true
	_world_decal.z_index = 2
	_world_decal.modulate = Color(0.38, 0.04, 0.04, 0.88)
	dest.add_child(_world_decal)
	_world_decal.global_position = (host as Node2D).global_position + Vector2(shot_dir.x * 8.0, 3.0)
	_world_decal.rotation = randf_range(-0.25, 0.25)
	if is_inside_tree() and get_tree():
		var t := get_tree().create_timer(DECAL_LIFE)
		t.timeout.connect(_free_world_decal)


func _free_world_decal() -> void:
	if _world_decal != null and is_instance_valid(_world_decal):
		_world_decal.queue_free()
	_world_decal = null


func _process(delta: float) -> void:
	if _finished:
		return
	age += delta
	var ang := shot_dir.angle()
	if spray:
		spray.rotation = ang
		var t: float = clampf(age / SPRAY_LIFE, 0.0, 1.0)
		spray.scale = Vector2(2.6 + t * 1.6, 2.0 + t * 0.55)
		spray.modulate.a = 1.0 - t * 0.12
		if age >= SPRAY_LIFE:
			spray.visible = false
	if mist:
		var mt: float = clampf(age / MIST_LIFE, 0.0, 1.0)
		var s: float = 0.85 + mt * 3.4
		mist.scale = Vector2(s, s * 0.82)
		mist.modulate = Color(0.72, 0.07, 0.05, 0.95 * (1.0 - mt))
		if age >= MIST_LIFE:
			mist.visible = false
	if droplets_root:
		var kids := droplets_root.get_children()
		for i in range(mini(kids.size(), _drop_vel.size())):
			var d: Node2D = kids[i]
			var vel: Vector2 = _drop_vel[i]
			vel.y += 520.0 * delta
			vel *= 0.985
			_drop_vel[i] = vel
			d.position += vel * delta
			d.rotation = vel.angle()
			var fade: float = clampf(1.0 - age / DROP_LIFE, 0.0, 1.0)
			d.modulate.a = fade
			d.scale = Vector2(1.6, 1.6) * (0.75 + fade * 0.55)
		if age >= DROP_LIFE:
			droplets_root.visible = false
	if ground_decal:
		var gt: float = clampf(age / 0.18, 0.0, 1.0)
		ground_decal.scale = Vector2(1.4 + gt * 1.1, 1.15 + gt * 0.7)
	if _world_decal != null and is_instance_valid(_world_decal):
		var life: float = clampf(age / DECAL_LIFE, 0.0, 1.0)
		_world_decal.modulate.a = 0.88 * (1.0 - life * 0.55)
	if age >= maxf(MIST_LIFE, DROP_LIFE) + 0.05:
		_finished = true
		if spray:
			spray.visible = false
		if mist:
			mist.visible = false
		if droplets_root:
			droplets_root.visible = false


func _exit_tree() -> void:
	set_process(false)
	## World decal is already parented off the zombie so it lingers.
