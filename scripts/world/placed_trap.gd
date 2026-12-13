extends Node2D

## World visual for one trap on the 5×4 grid.

var trap_uid: int = 0
var trap_type: String = TrapSystem.BEAR_TRAP
var cell_index: int = 0
var trap_state: String = TrapSystem.STATE_ARMED
var blink_on: bool = true
var _blink_t: float = 0.0
var sprite: Sprite2D
var burst: Node2D


func _ready() -> void:
	add_to_group("placed_traps")
	z_index = 5
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Model"
		sprite.centered = true
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(sprite)
	_refresh_visual()


func configure(rec: Dictionary) -> void:
	trap_uid = int(rec.get("uid", 0))
	trap_type = str(rec.get("type", TrapSystem.BEAR_TRAP))
	cell_index = int(rec.get("cell", 0))
	trap_state = str(rec.get("state", TrapSystem.STATE_ARMED))
	position = TrapSystem.cell_center(cell_index)
	name = "PlacedTrap_%d" % trap_uid
	_refresh_visual()


func set_trap_state(state: String) -> void:
	trap_state = state
	_refresh_visual()
	if trap_type == TrapSystem.LANDMINE and state != TrapSystem.STATE_ARMED:
		spawn_burst()


func _process(delta: float) -> void:
	if trap_type != TrapSystem.LANDMINE or trap_state != TrapSystem.STATE_ARMED:
		return
	_blink_t += delta
	if _blink_t >= 0.38:
		_blink_t = 0.0
		blink_on = not blink_on
		_refresh_visual()
	if burst:
		burst.modulate.a = maxf(0.0, burst.modulate.a - delta * 2.4)
		burst.scale += Vector2(delta * 3.2, delta * 3.2)


func spawn_burst() -> void:
	if burst and is_instance_valid(burst):
		burst.queue_free()
	burst = Node2D.new()
	burst.name = "MineBurst"
	burst.z_index = 12
	add_child(burst)
	for i in range(3):
		var ring := ColorRect.new()
		var size := 18.0 + float(i) * 16.0
		ring.size = Vector2(size, size)
		ring.position = Vector2(-size * 0.5, -size * 0.5)
		ring.color = Color(1.0, 0.55 - float(i) * 0.12, 0.12, 0.55 - float(i) * 0.12)
		burst.add_child(ring)
	var core := ColorRect.new()
	core.size = Vector2(22, 22)
	core.position = Vector2(-11, -11)
	core.color = Color(1.0, 0.92, 0.45, 0.9)
	burst.add_child(core)


func _refresh_visual() -> void:
	if sprite == null:
		return
	var ps := PerspectiveScale.at_y(global_position.y)
	var ds := TrapSystem.display_scale_for(trap_type)
	sprite.scale = Vector2(ds * ps, ds * ps)
	sprite.texture = TrapSystem.trap_texture(trap_type, trap_state, blink_on)
	if trap_state == TrapSystem.STATE_SPENT and trap_type != TrapSystem.BEAR_TRAP:
		modulate = Color(0.55, 0.55, 0.55, 0.7)
	else:
		modulate = Color.WHITE
