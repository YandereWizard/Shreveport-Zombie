extends Node2D

## 5×4 trap overlay in the street-approach lane, plus placement HUD.

signal cell_clicked(cell: int)

var cells: Array = []
var trap_nodes: Dictionary = {}
var placing: bool = false
var hover_cell: int = -1
var hud_layer: CanvasLayer
var bear_btn: Button
var wire_btn: Button
var mine_btn: Button
var hint_label: Label


func _ready() -> void:
	name = "TrapGrid"
	add_to_group("trap_grid")
	z_index = 3
	_build_cells()
	_build_hud()
	if not GameState.traps_changed.is_connected(_on_traps_changed):
		GameState.traps_changed.connect(_on_traps_changed)
	if not GameState.trap_inventory_changed.is_connected(_refresh_hud):
		GameState.trap_inventory_changed.connect(_refresh_hud)
	if not GameState.trap_selection_changed.is_connected(_on_selection):
		GameState.trap_selection_changed.connect(_on_selection)
	if not GameState.inventory_changed.is_connected(_refresh_hud):
		GameState.inventory_changed.connect(_refresh_hud)
	if not GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.connect(_on_phase)
	_on_traps_changed()
	_on_selection()
	queue_redraw()


func _exit_tree() -> void:
	if GameState.traps_changed.is_connected(_on_traps_changed):
		GameState.traps_changed.disconnect(_on_traps_changed)
	if GameState.trap_inventory_changed.is_connected(_refresh_hud):
		GameState.trap_inventory_changed.disconnect(_refresh_hud)
	if GameState.trap_selection_changed.is_connected(_on_selection):
		GameState.trap_selection_changed.disconnect(_on_selection)
	if GameState.inventory_changed.is_connected(_refresh_hud):
		GameState.inventory_changed.disconnect(_refresh_hud)
	if GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.disconnect(_on_phase)


func cell_nodes() -> Array:
	return cells


func valid_cell_count() -> int:
	return cells.size()


func _build_cells() -> void:
	for c in cells:
		if is_instance_valid(c):
			c.queue_free()
	cells.clear()
	for i in range(TrapSystem.CELL_COUNT):
		var rec := TrapSystem.cell_rect(i)
		var n := Node2D.new()
		n.name = "TrapCell_%02d" % i
		n.position = rec.position
		n.add_to_group("trap_cells")
		n.set_meta("cell_index", i)
		n.set_meta("row", TrapSystem.row_of(i))
		n.set_meta("col", TrapSystem.col_of(i))
		n.set_meta("in_spawn_area", TrapSystem.cell_in_spawn_area(i))
		var fill := ColorRect.new()
		fill.name = "Highlight"
		fill.size = Vector2(TrapSystem.CELL_WIDTH - 6.0, TrapSystem.CELL_HEIGHT - 6.0)
		fill.position = Vector2(3, 3)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.color = Color(0.2, 0.55, 0.35, 0.0)
		n.add_child(fill)
		add_child(n)
		cells.append(n)


func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "TrapHud"
	hud_layer.layer = 8
	add_child(hud_layer)
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root)
	## Sit below night/dialogue HUD and typical map signage. Casino's
	## eye-level plate puts the river on y≈250–320, so the panel drops
	## onto the dark oak/moss instead of the water band.
	var hud_x := 16.0
	var hud_y := 268.0
	var loc: LocationData = Catalog.get_location(str(GameState.location_id)) if Catalog and GameState else null
	if loc and loc.trap_hud_y > 0.0:
		hud_y = loc.trap_hud_y
	elif GameState and str(GameState.location_id) == "casino":
		hud_y = 72.0
	var title := ThemeUtil.label(root, "TRAPS  (street grid)", Vector2(hud_x, hud_y), 13, ThemeUtil.AMBER)
	title.name = "TrapHudTitle"
	bear_btn = ThemeUtil.button(root, _btn_text(TrapSystem.BEAR_TRAP), Vector2(hud_x, hud_y + 22.0), Vector2(150, 34))
	bear_btn.name = "SelectBearTrapButton"
	bear_btn.focus_mode = Control.FOCUS_NONE
	bear_btn.pressed.connect(func(): GameState.select_trap(TrapSystem.BEAR_TRAP))
	wire_btn = ThemeUtil.button(root, _btn_text(TrapSystem.BARBED_WIRE), Vector2(hud_x + 156.0, hud_y + 22.0), Vector2(168, 34))
	wire_btn.name = "SelectBarbedWireButton"
	wire_btn.focus_mode = Control.FOCUS_NONE
	wire_btn.pressed.connect(func(): GameState.select_trap(TrapSystem.BARBED_WIRE))
	mine_btn = ThemeUtil.button(root, _btn_text(TrapSystem.LANDMINE), Vector2(hud_x + 330.0, hud_y + 22.0), Vector2(150, 34))
	mine_btn.name = "SelectLandmineButton"
	mine_btn.focus_mode = Control.FOCUS_NONE
	mine_btn.pressed.connect(func(): GameState.select_trap(TrapSystem.LANDMINE))
	hint_label = ThemeUtil.label(root, "B / V / M select  •  click a street cell to place", Vector2(hud_x, hud_y + 58.0), 12, ThemeUtil.DIM)
	hint_label.name = "TrapHintLabel"
	_refresh_hud()


func _btn_text(type_id: String) -> String:
	var key := str(TrapSystem.HOTKEYS.get(type_id, "?"))
	return "%s  %s  ×%d" % [key, TrapSystem.display_name(type_id), GameState.trap_count(type_id)]


func placement_enabled() -> bool:
	return GameState.can_place_traps_now()


func _on_phase(_name: String = "") -> void:
	if not GameState.can_place_traps_now() and GameState.selected_trap != "":
		GameState.select_trap("")
	_refresh_hud()
	_update_highlights()
	queue_redraw()


func _trap_hud_should_show() -> bool:
	var loc: LocationData = Catalog.get_location(str(GameState.location_id)) if Catalog and GameState else null
	if loc and loc.hide_trap_hud_at_night and not GameState.can_place_traps_now():
		return false
	return true


func _refresh_hud() -> void:
	if hud_layer:
		hud_layer.visible = _trap_hud_should_show()
	var enabled := GameState.can_place_traps_now()
	if bear_btn:
		bear_btn.text = _btn_text(TrapSystem.BEAR_TRAP)
		bear_btn.disabled = not enabled
		_paint_select(bear_btn, GameState.selected_trap == TrapSystem.BEAR_TRAP, enabled)
	if wire_btn:
		wire_btn.text = _btn_text(TrapSystem.BARBED_WIRE)
		wire_btn.disabled = not enabled
		_paint_select(wire_btn, GameState.selected_trap == TrapSystem.BARBED_WIRE, enabled)
	if mine_btn:
		mine_btn.text = _btn_text(TrapSystem.LANDMINE)
		mine_btn.disabled = not enabled
		_paint_select(mine_btn, GameState.selected_trap == TrapSystem.LANDMINE, enabled)
	if hint_label:
		if not enabled:
			hint_label.text = "Traps locked during night — place in downtime"
			hint_label.modulate = Color(0.55, 0.55, 0.52, 1)
		elif GameState.selected_trap == "":
			hint_label.text = "B bear  •  V barbed wire  •  M mine  •  click a street cell"
			hint_label.modulate = Color(1, 1, 1, 1)
		else:
			hint_label.text = "Placing %s — empty cells glow, occupied stay red" % TrapSystem.display_name(GameState.selected_trap)
			hint_label.modulate = Color(1, 1, 1, 1)


func _paint_select(btn: Button, on: bool, enabled: bool = true) -> void:
	if btn == null:
		return
	var n := StyleBoxFlat.new()
	n.set_border_width_all(2 if on and enabled else 1)
	n.set_corner_radius_all(2)
	if not enabled:
		n.bg_color = Color(0.18, 0.18, 0.18, 1)
		n.border_color = Color(0.38, 0.38, 0.36, 1)
	else:
		n.bg_color = Color(0.28, 0.18, 0.08, 1) if on else Color(0.16, 0.12, 0.09, 1)
		n.border_color = Color(0.92, 0.62, 0.22, 1) if on else Color(0.45, 0.32, 0.16, 1)
	var h := n.duplicate()
	h.bg_color = n.bg_color.lightened(0.08) if enabled else n.bg_color
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	btn.add_theme_stylebox_override("disabled", n)
	btn.modulate = Color(0.62, 0.62, 0.62, 1) if not enabled else Color(1, 1, 1, 1)


func _on_selection() -> void:
	placing = GameState.selected_trap != "" and GameState.can_place_traps_now()
	_refresh_hud()
	_update_highlights()
	queue_redraw()


func _on_traps_changed() -> void:
	_sync_trap_nodes()
	_update_highlights()
	queue_redraw()


func _sync_trap_nodes() -> void:
	var seen: Dictionary = {}
	for key in GameState.placed_traps.keys():
		var rec: Dictionary = GameState.placed_traps[key]
		var uid := int(rec.get("uid", 0))
		seen[uid] = true
		var node: Node2D = trap_nodes.get(uid)
		if node == null or not is_instance_valid(node):
			node = load("res://scripts/world/placed_trap.gd").new()
			add_child(node)
			trap_nodes[uid] = node
		if node.has_method("configure"):
			node.configure(rec)
		elif "trap_state" in node:
			node.configure(rec)
	var drop: Array = []
	for uid in trap_nodes.keys():
		if not seen.has(uid):
			drop.append(uid)
	for uid in drop:
		var n: Node = trap_nodes[uid]
		trap_nodes.erase(uid)
		if is_instance_valid(n):
			n.queue_free()


func _update_highlights() -> void:
	for n in cells:
		var i: int = int(n.get_meta("cell_index", -1))
		var hl: ColorRect = n.get_node_or_null("Highlight")
		if hl == null:
			continue
		var occupied := GameState.is_trap_cell_occupied(i)
		if not placing:
			hl.color = Color(0.55, 0.16, 0.12, 0.16) if occupied else Color(0.2, 0.55, 0.35, 0.0)
			continue
		if occupied:
			hl.color = Color(0.72, 0.16, 0.12, 0.32)
		elif i == hover_cell:
			hl.color = Color(0.55, 0.85, 0.42, 0.38)
		else:
			hl.color = Color(0.28, 0.62, 0.38, 0.18)


func _draw() -> void:
	if not placing and GameState.placed_traps.is_empty():
		return
	var bounds := TrapSystem.grid_bounds()
	var line := Color(0.75, 0.82, 0.55, 0.22 if placing else 0.08)
	for r in range(TrapSystem.ROWS + 1):
		var y := bounds.position.y + float(r) * TrapSystem.CELL_HEIGHT
		draw_line(Vector2(bounds.position.x, y), Vector2(bounds.position.x + bounds.size.x, y), line, 1.0)
	for c in range(TrapSystem.COLS + 1):
		var x := bounds.position.x + float(c) * TrapSystem.CELL_WIDTH
		draw_line(Vector2(x, bounds.position.y), Vector2(x, bounds.position.y + bounds.size.y), line, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	var can_place := GameState.can_place_traps_now()
	if event.is_action_pressed("trap_bear"):
		if can_place:
			GameState.select_trap(TrapSystem.BEAR_TRAP)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("trap_wire"):
		if can_place:
			GameState.select_trap(TrapSystem.BARBED_WIRE)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("trap_mine"):
		if can_place:
			GameState.select_trap(TrapSystem.LANDMINE)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("trap_cancel"):
		if GameState.selected_trap != "":
			GameState.select_trap("")
			get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion:
		hover_cell = TrapSystem.cell_at(get_global_mouse_position())
		_update_highlights()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not can_place or GameState.selected_trap == "":
			return
		var cell := TrapSystem.cell_at(get_global_mouse_position())
		if cell < 0:
			return
		cell_clicked.emit(cell)
		GameState.request_place_trap(cell, GameState.selected_trap)
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if not is_inside_tree():
		return
	if not Net.has_peer(self) or Net.is_server(self) or GameState.test_mode:
		_scan_triggers()


func _scan_triggers() -> void:
	if GameState.placed_traps.is_empty():
		return
	if not is_inside_tree() or get_tree() == null:
		return
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z):
			continue
		if not bool(z.get("alive")):
			continue
		var cell := TrapSystem.cell_at(z.global_position)
		if cell < 0:
			continue
		if GameState.is_trap_cell_occupied(cell):
			var rec: Dictionary = TrapSystem.record_at(GameState.placed_traps, cell)
			var radius := TrapSystem.trigger_radius(str(rec.get("type", "")))
			if z.global_position.distance_to(TrapSystem.cell_center(cell)) > radius:
				continue
			GameState.trigger_trap_on_zombie(cell, z)


func place_for_test(cell: int, type_id: String) -> Dictionary:
	return GameState.place_trap(cell, type_id)
