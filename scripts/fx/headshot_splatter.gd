class_name HeadshotSplatter
extends Node2D

## Juicy multi-frame headshot kill FX: directional spray, expanding mist,
## flying droplets, and a lingering ground decal.

const NODE_NAME := "HeadshotSplatter"
const DECAL_NAME := "HeadshotGroundDecal"
const DROPLET_COUNT := 7
const SPRAY_LIFE := 0.36
const MIST_LIFE := 0.52
const DROP_LIFE := 0.58
const DECAL_LIFE := 3.2
const SPRAY_OFFSET := 8.0
const SPRAY_SCALE := Vector2(1.08, 0.88)
const SPRAY_SCALE_GROW := Vector2(0.22, 0.14)
const MIST_SCALE_START := 0.28
const MIST_SCALE_GROW := 0.38
const DROPLET_SCALE := 0.7
const DROPLET_SPEED_MIN := 55.0
const DROPLET_SPEED_MAX := 140.0
const DROPLET_SPREAD_DEG := 22.0
const DECAL_SCALE := Vector2(0.82, 0.62)
const DECAL_SCALE_GROW := Vector2(0.16, 0.1)
const MAX_SPRAY_SCALE_X := 1.45
const MAX_MIST_SCALE := 0.85
const MAX_DECAL_SCALE_X := 1.15
const MAX_DROPLET_SPEED := 150.0
const MAX_DROPLET_DISTANCE := 72.0
const MAX_SPRAY_RADIUS := 52.0
const MAX_MIST_EXTENT := 20.0
const MAX_DECAL_EXTENT := 28.0
const SPRAY_TEX_MAX := Vector2i(48, 24)
const MIST_TEX_MAX := Vector2i(36, 36)
const DROPLET_TEX_MAX := Vector2i(6, 8)
const DECAL_TEX_MAX := Vector2i(40, 16)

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
	spray.position = shot_dir * SPRAY_OFFSET
	spray.scale = _clamped_spray_scale(SPRAY_SCALE) * PerspectiveScale.fx_mul()
	spray.visible = true
	spray.modulate = Color(1, 1, 1, 1)

	if mist == null:
		mist = Sprite2D.new()
		mist.name = "Mist"
		mist.texture = SpriteFactory.blood_mist_texture()
		mist.centered = true
		add_child(mist)
	mist.scale = _clamped_mist_scale(MIST_SCALE_START) * PerspectiveScale.fx_mul()
	mist.modulate = Color(0.78, 0.08, 0.06, 0.85)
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
		d.position = Vector2(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
		d.scale = Vector2(DROPLET_SCALE, DROPLET_SCALE) * PerspectiveScale.fx_mul()
		droplets_root.add_child(d)
		var spread := deg_to_rad(randf_range(-DROPLET_SPREAD_DEG, DROPLET_SPREAD_DEG))
		var speed := randf_range(DROPLET_SPEED_MIN, DROPLET_SPEED_MAX)
		var vel := shot_dir.rotated(spread) * speed + Vector2(0.0, randf_range(-18.0, 8.0))
		if vel.length() > MAX_DROPLET_SPEED:
			vel = vel.limit_length(MAX_DROPLET_SPEED)
		_drop_vel.append(vel)

	if ground_decal == null:
		ground_decal = Sprite2D.new()
		ground_decal.name = "GroundDecal"
		ground_decal.texture = SpriteFactory.blood_ground_decal_texture()
		ground_decal.centered = true
		ground_decal.z_index = -1
		add_child(ground_decal)
	## Splatter is parented at the head; offset down to the feet.
	ground_decal.position = Vector2(shot_dir.x * 6.0, -position.y + 3.0)
	ground_decal.scale = _clamped_decal_scale(DECAL_SCALE) * PerspectiveScale.fx_mul()
	ground_decal.modulate = Color(0.38, 0.04, 0.03, 0.82)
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
	_world_decal.modulate = Color(0.38, 0.04, 0.04, 0.72)
	_world_decal.scale = _clamped_decal_scale(DECAL_SCALE) * PerspectiveScale.fx_mul()
	dest.add_child(_world_decal)
	_world_decal.global_position = (host as Node2D).global_position + Vector2(shot_dir.x * 5.0, 2.0)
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
		spray.scale = _clamped_spray_scale(SPRAY_SCALE + SPRAY_SCALE_GROW * t) * PerspectiveScale.fx_mul()
		spray.modulate.a = 1.0 - t * 0.18
		if age >= SPRAY_LIFE:
			spray.visible = false
	if mist:
		var mt: float = clampf(age / MIST_LIFE, 0.0, 1.0)
		var s: float = MIST_SCALE_START + mt * MIST_SCALE_GROW
		mist.scale = _clamped_mist_scale(s) * PerspectiveScale.fx_mul()
		mist.modulate = Color(0.72, 0.07, 0.05, 0.8 * (1.0 - mt))
		if age >= MIST_LIFE:
			mist.visible = false
	if droplets_root:
		var kids := droplets_root.get_children()
		for i in range(mini(kids.size(), _drop_vel.size())):
			var d: Node2D = kids[i]
			var vel: Vector2 = _drop_vel[i]
			vel.y += 280.0 * delta
			vel *= 0.97
			if vel.length() > MAX_DROPLET_SPEED:
				vel = vel.limit_length(MAX_DROPLET_SPEED)
			_drop_vel[i] = vel
			d.position += vel * delta
			if d.position.length() > MAX_DROPLET_DISTANCE:
				d.position = d.position.limit_length(MAX_DROPLET_DISTANCE)
			d.rotation = vel.angle()
			var fade: float = clampf(1.0 - age / DROP_LIFE, 0.0, 1.0)
			d.modulate.a = fade
			d.scale = Vector2(DROPLET_SCALE, DROPLET_SCALE) * (0.7 + fade * 0.35) * PerspectiveScale.fx_mul()
		if age >= DROP_LIFE:
			droplets_root.visible = false
	if ground_decal:
		var gt: float = clampf(age / 0.18, 0.0, 1.0)
		ground_decal.scale = _clamped_decal_scale(DECAL_SCALE + DECAL_SCALE_GROW * gt) * PerspectiveScale.fx_mul()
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


func max_droplet_speed() -> float:
	var best := 0.0
	for vel in _drop_vel:
		best = maxf(best, (vel as Vector2).length())
	return best


func max_droplet_distance() -> float:
	var best := 0.0
	if droplets_root == null:
		return 0.0
	for c in droplets_root.get_children():
		if c is Node2D:
			best = maxf(best, (c as Node2D).position.length())
	return best


func spray_radius() -> float:
	if spray == null:
		return 0.0
	var tw := float(SPRAY_TEX_MAX.x)
	if spray.sprite_frames != null:
		var tex := spray.sprite_frames.get_frame_texture("spray", 0)
		if tex:
			tw = float(tex.get_width())
	return tw * 0.5 * spray.scale.x + SPRAY_OFFSET


func mist_extent() -> float:
	if mist == null:
		return 0.0
	var tw := float(MIST_TEX_MAX.x)
	if mist.texture:
		tw = float(mist.texture.get_width())
	return tw * 0.5 * mist.scale.x


func decal_extent() -> float:
	if ground_decal == null:
		return 0.0
	var tw := float(DECAL_TEX_MAX.x)
	if ground_decal.texture:
		tw = float(ground_decal.texture.get_width())
	return tw * 0.5 * ground_decal.scale.x


func _clamped_spray_scale(s: Vector2) -> Vector2:
	return Vector2(minf(s.x, MAX_SPRAY_SCALE_X), minf(s.y, MAX_SPRAY_SCALE_X * 0.82))


func _clamped_mist_scale(s: float) -> Vector2:
	var v := minf(s, MAX_MIST_SCALE)
	return Vector2(v, v * 0.84)


func _clamped_decal_scale(s: Vector2) -> Vector2:
	return Vector2(minf(s.x, MAX_DECAL_SCALE_X), minf(s.y, MAX_DECAL_SCALE_X * 0.78))


func _exit_tree() -> void:
	set_process(false)
	## World decal is already parented off the zombie so it lingers.
