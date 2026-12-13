class_name ExplosionFx
extends Node2D

## Hand-drawn fireball, smoke, scorch, and debris for porch-scale blasts.

const GROUP := BlastSystem.GROUP_BLASTS
const LIFE := 0.72

var radius: float = 168.0
var age: float = 0.0
var _embers: Array = []
var _smoke: Array = []
var _core: Sprite2D
var _ring: Sprite2D
var _flash: Sprite2D
var scorch: Sprite2D


static func spawn(tree: SceneTree, origin: Vector2, radius: float = 168.0) -> ExplosionFx:
	if tree == null:
		return null
	var host: Node = BlastSystem.combat_host(tree)
	if host == null:
		host = tree.current_scene
	if host == null:
		return null
	var fx := ExplosionFx.new()
	fx.name = "ExplosionFx"
	fx.radius = radius
	host.add_child(fx)
	fx.global_position = origin
	fx._build()
	return fx


func _build() -> void:
	add_to_group(GROUP)
	z_index = 70
	scorch = Sprite2D.new()
	scorch.name = "Scorch"
	scorch.texture = SpriteFactory.blast_scorch_texture()
	scorch.centered = true
	scorch.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	scorch.z_index = -2
	var sc := clampf(radius / 90.0, 1.1, 2.6)
	scorch.scale = Vector2(sc, sc * 0.55)
	scorch.modulate = Color(0.12, 0.08, 0.06, 0.82)
	add_child(scorch)
	_flash = Sprite2D.new()
	_flash.texture = SpriteFactory.blast_flash_texture()
	_flash.centered = true
	_flash.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_flash.scale = Vector2(sc * 0.9, sc * 0.9)
	add_child(_flash)
	_core = Sprite2D.new()
	_core.texture = SpriteFactory.blast_core_texture()
	_core.centered = true
	_core.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_core.scale = Vector2(0.55, 0.55)
	add_child(_core)
	_ring = Sprite2D.new()
	_ring.texture = SpriteFactory.blast_ring_texture()
	_ring.centered = true
	_ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ring.scale = Vector2(0.4, 0.4)
	_ring.modulate = Color(1.0, 0.55, 0.18, 0.95)
	add_child(_ring)
	_smoke.clear()
	for i in range(7):
		var s := Sprite2D.new()
		s.texture = SpriteFactory.blast_smoke_texture()
		s.centered = true
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		s.position = Vector2(randf_range(-18.0, 18.0), randf_range(-10.0, 6.0))
		s.scale = Vector2(randf_range(0.55, 1.0), randf_range(0.55, 1.0))
		s.modulate = Color(0.28, 0.24, 0.2, 0.72)
		s.rotation = randf_range(-0.4, 0.4)
		add_child(s)
		_smoke.append({"n": s, "v": Vector2(randf_range(-22.0, 22.0), randf_range(-48.0, -16.0))})
	_embers.clear()
	for i in range(12):
		var e := Sprite2D.new()
		e.texture = SpriteFactory.blast_ember_texture()
		e.centered = true
		e.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		e.position = Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 4.0))
		e.scale = Vector2(randf_range(0.7, 1.4), randf_range(0.7, 1.4))
		add_child(e)
		var ang := randf_range(0.0, TAU)
		var spd := randf_range(90.0, 280.0)
		_embers.append({"n": e, "v": Vector2(cos(ang), sin(ang) * 0.55 - 0.65) * spd})
	set_process(true)


func _process(delta: float) -> void:
	age += delta
	var t := clampf(age / LIFE, 0.0, 1.0)
	if _flash:
		_flash.modulate.a = clampf(1.0 - t * 3.4, 0.0, 1.0)
		_flash.scale += Vector2(delta * 6.0, delta * 6.0)
	if _core:
		_core.scale = Vector2.ONE * lerpf(0.55, 2.1, ease_out(t))
		_core.modulate.a = clampf(1.0 - t * 1.6, 0.0, 1.0)
		_core.rotation += delta * 1.2
	if _ring:
		_ring.scale = Vector2.ONE * lerpf(0.4, 2.8, ease_out(t))
		_ring.modulate.a = clampf(0.95 - t * 1.4, 0.0, 1.0)
	for rec in _smoke:
		var n: Sprite2D = rec["n"]
		var v: Vector2 = rec["v"]
		n.position += v * delta
		n.scale += Vector2(delta * 0.9, delta * 0.9)
		n.modulate.a = clampf(0.72 - t * 0.9, 0.0, 0.72)
		rec["v"] = v + Vector2(0.0, -18.0 * delta)
	for rec in _embers:
		var n: Sprite2D = rec["n"]
		var v: Vector2 = rec["v"]
		v.y += 520.0 * delta
		n.position += v * delta
		n.rotation = v.angle()
		n.modulate.a = clampf(1.0 - t * 1.3, 0.0, 1.0)
		rec["v"] = v
	if scorch:
		scorch.modulate.a = clampf(0.82 - maxf(0.0, age - 0.35) * 0.35, 0.22, 0.82)
	if age >= LIFE:
		if scorch and is_instance_valid(scorch):
			scorch.reparent(get_parent())
			var linger := scorch
			var tw := linger.create_tween()
			tw.tween_interval(2.4)
			tw.tween_property(linger, "modulate:a", 0.0, 0.8)
			tw.finished.connect(linger.queue_free)
			scorch = null
		queue_free()


func ease_out(t: float) -> float:
	return 1.0 - (1.0 - clampf(t, 0.0, 1.0)) * (1.0 - clampf(t, 0.0, 1.0))
