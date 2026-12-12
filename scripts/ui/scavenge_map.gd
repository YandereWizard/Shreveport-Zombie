extends Control

## Daytime paper map (Highland / Line Ave). Not a night combat plate —
## Last Stand depth stacking lives on night_defense maps. HUD here is
## Control chrome, never world sprites.

const ZOOM_MIN := 0.85
const ZOOM_MAX := 2.2
const ZOOM_DEFAULT := 1.0
const ZOOM_STEP := 0.15
const DRAG_THRESHOLD := 6.0
const MAP_SIZE := Vector2(960, 620)
const PAPER := Color("F2F1EC")
const PAPER_SHADE := Color("EAE8E1")
const INK := Color("1C1C1C")
const INK_SOFT := Color("3A3A38")

var daylight_label: Label
var day_label: Label
var barricade_label: Label
var supplies_label: Label
var supplies_fill: ColorRect
var repair_btn: Button
var repair_minus_btn: Button
var repair_plus_btn: Button
var repair_hours_label: Label
var repair_proj_label: Label
var plan_summary_label: Label
var plan_hud_label: Label
var plan_remaining_label: Label
var recap_dimmer: ColorRect
var confirm_btn: Button
var start_night_btn: Button
var move_btn: Button
var results_panel: Panel
var results_label: Label
var recap_buildings_label: Label
var recap_supplies_label: Label
var recap_survivors_label: Label
var recap_weapons_label: Label
var recap_traps_label: Label
var recap_repairs_label: Label
var continue_btn: Button
var recap_move_btn: Button
var relocation_label: Label
var building_buttons: Dictionary = {}
var plan_circles: Dictionary = {}
var selected_id: String = ""
var selection_name: Label
var selection_meta: Label
var selection_hint: Label
var search_btn: Button
var deselect_btn: Button
var plan_reject_label: Label
var map_clip: Control
var map_world: Control
var zoom_label: Label
var selection_circle: Control
var map_zoom: float = ZOOM_DEFAULT
var _panning: bool = false
var _drag_from: Vector2 = Vector2.ZERO
var _pan_origin: Vector2 = Vector2.ZERO
var _dragged: bool = false
var _middle_panning: bool = false


func _ready() -> void:
	GameState.begin_scavenge()
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "DAYLIGHT — HIGHLAND / LINE AVE", Vector2(16, 8), 22, ThemeUtil.AMBER)
	ThemeUtil.label(self, "Twelve hours until dark. Loot the block or spend hours on the wall.", Vector2(16, 36), 13, ThemeUtil.DIM)
	day_label = ThemeUtil.label(self, "", Vector2(16, 56), 14, ThemeUtil.TEXT)
	day_label.name = "DayNumberLabel"
	daylight_label = ThemeUtil.label(self, "", Vector2(120, 56), 14, ThemeUtil.AMBER)
	daylight_label.name = "DaylightLabel"
	plan_hud_label = ThemeUtil.label(self, "", Vector2(400, 56), 14, ThemeUtil.AMBER)
	plan_hud_label.name = "PlanHudLabel"
	barricade_label = ThemeUtil.label(self, "", Vector2(620, 56), 14, ThemeUtil.TEXT)
	barricade_label.name = "BarricadeStatusLabel"
	_draw_map_viewport()
	_draw_neighborhood()
	_draw_buildings()
	_draw_zoom_hud()
	_draw_side_panel()
	_draw_results_panel()
	if not GameState.loot_awarded.is_connected(_on_loot):
		GameState.loot_awarded.connect(_on_loot)
	if not GameState.search_result_ready.is_connected(_on_loot):
		GameState.search_result_ready.connect(_on_loot)
	if not GameState.inventory_changed.is_connected(_refresh):
		GameState.inventory_changed.connect(_refresh)
	if not GameState.daylight_changed.is_connected(_on_daylight):
		GameState.daylight_changed.connect(_on_daylight)
	if not GameState.barricade_changed.is_connected(_on_barricade):
		GameState.barricade_changed.connect(_on_barricade)
	if not GameState.relocation_unlocked.is_connected(_on_relocated):
		GameState.relocation_unlocked.connect(_on_relocated)
	if not GameState.day_plan_changed.is_connected(_on_plan_changed):
		GameState.day_plan_changed.connect(_on_plan_changed)
	if not GameState.day_recap_ready.is_connected(_on_day_recap):
		GameState.day_recap_ready.connect(_on_day_recap)
	if not GameState.snapshot_applied.is_connected(_on_snapshot):
		GameState.snapshot_applied.connect(_on_snapshot)
	if not GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.connect(_on_phase)
	reset_zoom()
	_refresh()
	if GameState.recap_pending and not GameState.last_day_recap.is_empty():
		_show_recap(GameState.last_day_recap)
	elif not GameState.last_search_result.is_empty() and bool(GameState.last_search_result.get("ok", false)) and GameState.last_search_result.has("buildings_searched"):
		_show_recap(GameState.last_search_result)


func get_map_zoom() -> float:
	return map_zoom


func get_selected_building_id() -> String:
	if selected_id != "" and GameState.is_building_planned(selected_id):
		return selected_id
	var ids: Array = GameState.get_planned_building_ids()
	if ids.size() > 0:
		return str(ids[ids.size() - 1])
	return ""


func get_planned_building_ids() -> Array:
	return GameState.get_planned_building_ids()


func get_planned_repair_hours() -> int:
	return GameState.planned_repair_hours


func zoom_in() -> float:
	return set_map_zoom(map_zoom + ZOOM_STEP)


func zoom_out() -> float:
	return set_map_zoom(map_zoom - ZOOM_STEP)


func reset_zoom() -> float:
	map_world.position = Vector2.ZERO
	return set_map_zoom(ZOOM_DEFAULT)


func set_map_zoom(z: float) -> float:
	var old: float = map_zoom
	map_zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	var focus: Vector2 = map_clip.size * 0.5 if map_clip else MAP_SIZE * 0.5
	var world_pt: Vector2 = (focus - map_world.position) / maxf(old, 0.001)
	map_world.scale = Vector2(map_zoom, map_zoom)
	map_world.position = focus - world_pt * map_zoom
	_clamp_pan()
	_update_zoom_label()
	return map_zoom


func select_building(id: String) -> bool:
	if id == "":
		return deselect_building() or true
	var b: BuildingData = Catalog.get_building(id)
	if b == null:
		return false
	if GameState.is_building_planned(id):
		selected_id = id
		_refresh()
		return true
	if not GameState.can_plan_building(id):
		plan_reject_label_text(GameState.plan_reject_reason(id))
		_refresh()
		return false
	GameState.request_plan_building(id)
	selected_id = id
	_refresh()
	return GameState.is_building_planned(id) or Net.has_peer(self)


func deselect_building() -> bool:
	var had: bool = GameState.get_planned_building_ids().size() > 0 or selected_id != ""
	selected_id = ""
	GameState.request_clear_day_plan()
	_refresh()
	return had


func plan_reject_label_text(msg: String) -> void:
	if plan_reject_label:
		plan_reject_label.text = msg


func _draw_map_viewport() -> void:
	map_clip = Control.new()
	map_clip.name = "MapClip"
	map_clip.position = Vector2(12, 78)
	map_clip.size = Vector2(984, 630)
	map_clip.clip_contents = true
	map_clip.mouse_filter = Control.MOUSE_FILTER_STOP
	map_clip.gui_input.connect(_on_map_gui_input)
	add_child(map_clip)
	var pad := ColorRect.new()
	pad.name = "MapPad"
	pad.color = PAPER
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_clip.add_child(pad)
	map_world = Control.new()
	map_world.name = "MapWorld"
	map_world.position = Vector2.ZERO
	map_world.size = MAP_SIZE
	map_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_clip.add_child(map_world)


func _draw_neighborhood() -> void:
	var ground := ColorRect.new()
	ground.name = "MapGround"
	ground.position = Vector2.ZERO
	ground.size = MAP_SIZE
	ground.color = PAPER
	ground.mouse_filter = Control.MOUSE_FILTER_STOP
	ground.gui_input.connect(_on_ground_gui_input)
	map_world.add_child(ground)
	var paper := Control.new()
	paper.name = "MapPaper"
	paper.set_script(load("res://scripts/ui/map_paper.gd"))
	paper.position = Vector2.ZERO
	paper.size = MAP_SIZE
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_world.add_child(paper)
	_named_street("Street_KingsHwy", Rect2(0, 84, 960, 30))
	_named_street("Street_HighlandAve", Rect2(0, 268, 960, 26))
	_named_street("Street_CaddoSt", Rect2(0, 452, 960, 20))
	_named_street("Street_LineAve", Rect2(556, 0, 36, 568))
	_named_street("Street_Creswell", Rect2(180, 84, 16, 388))
	_named_street("Street_Egan", Rect2(376, 84, 16, 388))
	_named_street("Street_Gilbert", Rect2(792, 268, 14, 204))
	_road_label("KINGS HWY", Vector2(360, 90), 11, false)
	_road_label("HIGHLAND AVE", Vector2(40, 272), 11, false)
	_road_label("CADDO ST", Vector2(40, 454), 10, false)
	_road_label("LINE AVE", Vector2(564, 148), 11, true)
	_road_label("CRESWELL", Vector2(184, 158), 9, true)
	var park_lab := _paper_chip(map_world, "HIGHLAND PARK", Vector2(248, 30), 11)
	park_lab.name = "ParkLabel"
	var bayou_lab := _paper_chip(map_world, "BAYOU DRAIN  /  CADDO DITCH", Vector2(28, 578), 10)
	bayou_lab.name = "BayouLabel"
	_draw_safe_house()
	selection_circle = Control.new()
	selection_circle.name = "SelectionCircle"
	selection_circle.visible = false
	selection_circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	selection_circle.z_index = 24
	map_world.add_child(selection_circle)


func _named_street(name: String, rect: Rect2) -> void:
	var r := Control.new()
	r.name = name
	r.position = rect.position
	r.size = rect.size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_world.add_child(r)


func _road_label(text: String, pos: Vector2, px: int, vertical: bool) -> void:
	var lab := _paper_chip(map_world, text, pos, px)
	if vertical:
		lab.rotation = -PI / 2.0


func _paper_chip(parent: Node, text: String, pos: Vector2, px: int) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.position = pos
	lab.add_theme_font_size_override("font_size", px)
	lab.add_theme_color_override("font_color", INK)
	lab.add_theme_color_override("font_shadow_color", PAPER)
	lab.add_theme_constant_override("shadow_offset_x", 1)
	lab.add_theme_constant_override("shadow_offset_y", 0)
	lab.add_theme_constant_override("shadow_outline_size", 4)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lab)
	return lab


func _draw_safe_house() -> void:
	var wrap := Control.new()
	wrap.name = "SafeHouseMarker"
	wrap.position = Vector2(24, 16)
	wrap.size = Vector2(156, 60)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_world.add_child(wrap)
	var roof := ColorRect.new()
	roof.position = Vector2.ZERO
	roof.size = wrap.size
	roof.color = Color("D8D6D0")
	roof.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(roof)
	var frame := ReferenceRect.new()
	frame.position = Vector2.ZERO
	frame.size = wrap.size
	frame.border_color = INK
	frame.editor_only = false
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(frame)
	var lab := _paper_chip(wrap, "SAFE HOUSE", Vector2(10, 10), 12)
	lab.add_theme_color_override("font_color", INK)
	var sub := _paper_chip(wrap, "Porch  •  Base", Vector2(10, 32), 10)
	sub.add_theme_color_override("font_color", INK_SOFT)


func _building_layout() -> Dictionary:
	return {
		"diner": Rect2(20, 124, 150, 58),
		"pharmacy": Rect2(20, 192, 150, 64),
		"hardware": Rect2(204, 124, 160, 64),
		"garage": Rect2(204, 198, 160, 58),
		"pawn": Rect2(400, 124, 148, 64),
		"convenience": Rect2(400, 198, 148, 58),
		"apartments": Rect2(604, 118, 176, 72),
		"school": Rect2(604, 198, 176, 58),
		"church": Rect2(792, 118, 148, 138),
		"laundromat": Rect2(20, 306, 150, 56),
		"gas": Rect2(20, 372, 150, 68),
		"firehouse": Rect2(204, 306, 160, 56),
		"houses": Rect2(204, 372, 160, 68),
		"motel": Rect2(400, 306, 148, 56),
		"liquor": Rect2(400, 372, 148, 68),
		"clinic": Rect2(604, 306, 176, 56),
		"sporting": Rect2(604, 372, 176, 68),
		"business": Rect2(816, 306, 128, 134),
		"storage": Rect2(20, 484, 170, 70),
		"warehouse": Rect2(204, 484, 332, 70),
	}


func _roof_color(kind: String) -> Color:
	match kind:
		"Grocery", "Diner", "Liquor":
			return Color("D4D2CC")
		"Hardware", "Garage", "Warehouse", "Storage":
			return Color("C8C6C0")
		"Residences", "Lodging":
			return Color("DDDBD5")
		"Medical", "Pharmacy":
			return Color("D2D1CC")
		"Civic", "School":
			return Color("D0CEC8")
		"Pawn", "Sporting":
			return Color("CECCC6")
		"Fuel":
			return Color("D6D4CE")
		"Office":
			return Color("C9C8C3")
		"Laundry":
			return Color("D5D4CF")
		_:
			return Color("D2D0CA")


func _draw_buildings() -> void:
	var layout: Dictionary = _building_layout()
	for item in Catalog.lootable_buildings():
		var b: BuildingData = item
		var rect: Rect2 = layout.get(b.id, Rect2(b.map_position, Vector2(140, 56)))
		var btn := Button.new()
		btn.name = "Building_%s" % b.id
		btn.position = rect.position
		btn.size = rect.size
		btn.text = b.display_name
		btn.clip_text = true
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", INK)
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		var id: String = b.id
		btn.pressed.connect(func(): _on_building_clicked(id))
		map_world.add_child(btn)
		var badge := Label.new()
		badge.name = "HourBadge"
		badge.text = "%dh" % b.hour_cost
		badge.position = Vector2(rect.size.x - 30, 3)
		badge.size = Vector2(28, 16)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.add_theme_font_size_override("font_size", 10)
		badge.add_theme_color_override("font_color", INK)
		badge.add_theme_color_override("font_shadow_color", PAPER)
		badge.add_theme_constant_override("shadow_outline_size", 3)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(badge)
		var mark := Control.new()
		mark.name = "DepletedMark"
		mark.set_script(load("res://scripts/ui/hand_drawn_x.gd"))
		mark.position = Vector2.ZERO
		mark.size = rect.size
		mark.visible = false
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(mark)
		building_buttons[b.id] = btn
		_style_building_button(btn, b, false, false)


func _style_building_button(btn: Button, b: BuildingData, depleted: bool, selected: bool, unaffordable: bool = false) -> void:
	var n := StyleBoxFlat.new()
	n.set_border_width_all(1)
	n.set_corner_radius_all(0)
	n.content_margin_left = 8
	n.content_margin_right = 8
	n.content_margin_top = 16
	n.content_margin_bottom = 6
	var roof: Color = _roof_color(b.building_type)
	if depleted:
		roof = Color("EDECE7")
		n.border_color = Color("6A6A66")
		btn.add_theme_color_override("font_color", Color("4A4A48"))
	elif unaffordable:
		roof = Color("C8C6C0")
		n.border_color = Color("8A4A48")
		btn.add_theme_color_override("font_color", Color("6A3A38"))
	else:
		n.border_color = INK
		btn.add_theme_color_override("font_color", INK)
	if selected:
		n.set_border_width_all(2)
	n.bg_color = roof
	var h := n.duplicate()
	h.bg_color = roof.lightened(0.06)
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	btn.add_theme_stylebox_override("disabled", n)
	var mark: Control = btn.get_node_or_null("DepletedMark")
	if mark:
		mark.visible = depleted
		mark.queue_redraw()
	var badge: Label = btn.get_node_or_null("HourBadge")
	if badge:
		badge.text = "%dh" % b.hour_cost
		badge.add_theme_color_override("font_color", INK if not depleted else Color("5A5A58"))


func _draw_zoom_hud() -> void:
	var hud := Control.new()
	hud.name = "ZoomHud"
	hud.position = map_clip.position + Vector2(map_clip.size.x - 248, 8)
	hud.size = Vector2(240, 34)
	hud.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(hud)
	var bg := ColorRect.new()
	bg.position = Vector2.ZERO
	bg.size = hud.size
	bg.color = Color(PAPER, 0.94)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bg)
	var minus := _ink_button(hud, "−", Vector2(4, 2), Vector2(34, 30))
	minus.name = "ZoomOutButton"
	minus.pressed.connect(func(): zoom_out())
	var plus := _ink_button(hud, "+", Vector2(42, 2), Vector2(34, 30))
	plus.name = "ZoomInButton"
	plus.pressed.connect(func(): zoom_in())
	var reset := _ink_button(hud, "Reset", Vector2(80, 2), Vector2(72, 30))
	reset.name = "ZoomResetButton"
	reset.pressed.connect(func(): reset_zoom())
	zoom_label = Label.new()
	zoom_label.name = "ZoomLabel"
	zoom_label.text = "1.00x"
	zoom_label.position = Vector2(158, 8)
	zoom_label.add_theme_font_size_override("font_size", 13)
	zoom_label.add_theme_color_override("font_color", INK)
	hud.add_child(zoom_label)


func _ink_button(parent: Node, text: String, pos: Vector2, size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = size
	var n := StyleBoxFlat.new()
	n.bg_color = PAPER
	n.border_color = INK
	n.set_border_width_all(1)
	n.set_corner_radius_all(0)
	var h := n.duplicate()
	h.bg_color = PAPER_SHADE
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_font_size_override("font_size", 14)
	parent.add_child(b)
	return b


func _draw_side_panel() -> void:
	var panel := ThemeUtil.panel(self, "DaylightPanel", Vector2(1004, 78), Vector2(264, 630))
	ThemeUtil.label(panel, "DAY PLAN", Vector2(12, 10), 12, ThemeUtil.AMBER)
	plan_summary_label = ThemeUtil.label(panel, "Planned: 0h / 12h", Vector2(12, 28), 15, ThemeUtil.AMBER)
	plan_summary_label.name = "PlanSummaryLabel"
	plan_remaining_label = ThemeUtil.label(panel, "Remaining: 12h", Vector2(12, 48), 13, ThemeUtil.TEXT)
	plan_remaining_label.name = "PlanRemainingLabel"
	selection_name = ThemeUtil.label(panel, "Click buildings to plan the day.", Vector2(12, 70), 13, ThemeUtil.TEXT)
	selection_name.name = "SelectionNameLabel"
	selection_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selection_name.size = Vector2(240, 78)
	selection_meta = ThemeUtil.label(panel, "", Vector2(12, 148), 12, ThemeUtil.AMBER)
	selection_meta.name = "SelectionMetaLabel"
	selection_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selection_meta.size = Vector2(240, 32)
	selection_hint = ThemeUtil.label(panel, "Circles mark every building in the plan.", Vector2(12, 178), 11, ThemeUtil.DIM)
	selection_hint.name = "SelectionHintLabel"
	selection_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selection_hint.size = Vector2(240, 36)
	plan_reject_label = ThemeUtil.label(panel, "", Vector2(12, 212), 11, ThemeUtil.DANGER)
	plan_reject_label.name = "PlanRejectLabel"
	plan_reject_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plan_reject_label.size = Vector2(240, 28)
	deselect_btn = ThemeUtil.button(panel, "Clear Plan / Deselect All", Vector2(12, 240), Vector2(240, 28))
	deselect_btn.name = "DeselectButton"
	deselect_btn.pressed.connect(func(): deselect_building())
	confirm_btn = ThemeUtil.button(panel, "Confirm Day Plan", Vector2(12, 272), Vector2(240, 40))
	confirm_btn.name = "ConfirmDayPlanButton"
	confirm_btn.pressed.connect(_confirm_plan)
	search_btn = confirm_btn
	var search_alias := Control.new()
	search_alias.name = "SearchBuildingButton"
	search_alias.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_btn.add_child(search_alias)
	ThemeUtil.label(panel, "BARRICADE REPAIR", Vector2(12, 318), 12, ThemeUtil.AMBER)
	repair_minus_btn = ThemeUtil.button(panel, "−", Vector2(12, 338), Vector2(44, 36))
	repair_minus_btn.name = "RepairMinusButton"
	repair_minus_btn.pressed.connect(func(): GameState.request_set_planned_repair_hours(GameState.planned_repair_hours - 1); _refresh())
	repair_hours_label = ThemeUtil.label(panel, "0h", Vector2(64, 344), 16, ThemeUtil.TEXT)
	repair_hours_label.name = "RepairHoursLabel"
	repair_plus_btn = ThemeUtil.button(panel, "+", Vector2(120, 338), Vector2(44, 36))
	repair_plus_btn.name = "RepairPlusButton"
	repair_plus_btn.pressed.connect(func(): GameState.request_set_planned_repair_hours(GameState.planned_repair_hours + 1); _refresh())
	repair_btn = ThemeUtil.button(panel, "+1h", Vector2(172, 338), Vector2(80, 36))
	repair_btn.name = "RepairWallButton"
	repair_btn.pressed.connect(func(): GameState.request_set_planned_repair_hours(GameState.planned_repair_hours + 1); _refresh())
	repair_proj_label = ThemeUtil.label(panel, "Projected HP restored: 0", Vector2(12, 378), 11, ThemeUtil.DIM)
	repair_proj_label.name = "RepairProjectedLabel"
	repair_proj_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	repair_proj_label.size = Vector2(240, 28)
	ThemeUtil.label(panel, "DAYLIGHT HUD", Vector2(12, 408), 12, ThemeUtil.AMBER)
	supplies_label = ThemeUtil.label(panel, "", Vector2(12, 426), 13, ThemeUtil.TEXT)
	supplies_label.name = "SuppliesLabel"
	var track := ColorRect.new()
	track.name = "SuppliesTrack"
	track.position = Vector2(12, 450)
	track.size = Vector2(240, 12)
	track.color = Color(0.08, 0.07, 0.06, 1)
	panel.add_child(track)
	supplies_fill = ColorRect.new()
	supplies_fill.name = "SuppliesBar"
	supplies_fill.position = Vector2(12, 450)
	supplies_fill.size = Vector2(0, 12)
	supplies_fill.color = Color(0.72, 0.52, 0.22, 1)
	panel.add_child(supplies_fill)
	start_night_btn = ThemeUtil.button(panel, "Start Night", Vector2(12, 470), Vector2(240, 36))
	start_night_btn.name = "StartNightButton"
	start_night_btn.pressed.connect(_start_night)
	move_btn = ThemeUtil.button(panel, "Move to Next Location", Vector2(12, 510), Vector2(240, 36))
	move_btn.name = "MoveLocationButton"
	move_btn.pressed.connect(_move_location)
	var prep := ThemeUtil.button(panel, "Prepare / Equip", Vector2(12, 550), Vector2(240, 32))
	prep.name = "PrepButton"
	prep.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/ui/prep.tscn"))
	relocation_label = ThemeUtil.label(panel, "", Vector2(12, 586), 11, Color(0.75, 0.85, 0.55))
	relocation_label.name = "RelocationLabel"
	relocation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	relocation_label.size = Vector2(240, 40)


func _draw_results_panel() -> void:
	recap_dimmer = ColorRect.new()
	recap_dimmer.name = "RecapDimmer"
	recap_dimmer.position = Vector2.ZERO
	recap_dimmer.size = Vector2(1280, 720)
	recap_dimmer.color = Color(0.02, 0.015, 0.012, 0.62)
	recap_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	recap_dimmer.visible = false
	recap_dimmer.z_index = 19
	add_child(recap_dimmer)
	results_panel = ThemeUtil.panel(self, "SearchResultsPanel", Vector2(250, 72), Vector2(720, 580))
	results_panel.visible = false
	results_panel.z_index = 20
	var recap_style := StyleBoxFlat.new()
	recap_style.bg_color = Color(0.08, 0.06, 0.05, 0.98)
	recap_style.border_color = Color(0.45, 0.32, 0.16, 0.95)
	recap_style.set_border_width_all(1)
	recap_style.set_corner_radius_all(2)
	recap_style.content_margin_left = 28
	recap_style.content_margin_right = 28
	recap_style.content_margin_top = 18
	recap_style.content_margin_bottom = 18
	results_panel.add_theme_stylebox_override("panel", recap_style)
	var recap_alias := Control.new()
	recap_alias.name = "DayRecapPanel"
	recap_alias.mouse_filter = Control.MOUSE_FILTER_IGNORE
	results_panel.add_child(recap_alias)
	var vbox := VBoxContainer.new()
	vbox.name = "RecapVBox"
	vbox.position = Vector2(28, 16)
	vbox.size = Vector2(664, 400)
	vbox.add_theme_constant_override("separation", 12)
	results_panel.add_child(vbox)
	var title := ThemeUtil.label(vbox, "DAY RECAP", Vector2.ZERO, 22, ThemeUtil.AMBER)
	title.name = "RecapTitleLabel"
	recap_buildings_label = ThemeUtil.label(vbox, "", Vector2.ZERO, 15, ThemeUtil.TEXT)
	recap_buildings_label.name = "RecapBuildingsLabel"
	recap_buildings_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_buildings_label.custom_minimum_size = Vector2(664, 0)
	recap_supplies_label = ThemeUtil.label(vbox, "", Vector2.ZERO, 15, ThemeUtil.AMBER)
	recap_supplies_label.name = "RecapSuppliesLabel"
	recap_supplies_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_supplies_label.custom_minimum_size = Vector2(664, 0)
	recap_survivors_label = ThemeUtil.label(vbox, "", Vector2.ZERO, 15, ThemeUtil.TEXT)
	recap_survivors_label.name = "RecapSurvivorsLabel"
	recap_survivors_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_survivors_label.custom_minimum_size = Vector2(664, 0)
	recap_weapons_label = ThemeUtil.label(vbox, "", Vector2.ZERO, 15, ThemeUtil.TEXT)
	recap_weapons_label.name = "RecapWeaponsLabel"
	recap_weapons_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_weapons_label.custom_minimum_size = Vector2(664, 0)
	recap_traps_label = ThemeUtil.label(vbox, "", Vector2.ZERO, 15, ThemeUtil.TEXT)
	recap_traps_label.name = "RecapTrapsLabel"
	recap_traps_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_traps_label.custom_minimum_size = Vector2(664, 0)
	recap_repairs_label = ThemeUtil.label(vbox, "", Vector2.ZERO, 15, ThemeUtil.TEXT)
	recap_repairs_label.name = "RecapRepairsLabel"
	recap_repairs_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recap_repairs_label.custom_minimum_size = Vector2(664, 0)
	results_label = ThemeUtil.label(vbox, "", Vector2.ZERO, 13, ThemeUtil.DIM)
	results_label.name = "SearchResultsLabel"
	results_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	results_label.custom_minimum_size = Vector2(664, 0)
	continue_btn = ThemeUtil.button(results_panel, "Continue to Night", Vector2(28, 500), Vector2(320, 52))
	continue_btn.name = "ContinueButton"
	continue_btn.pressed.connect(_continue_to_night)
	var night_alias := Control.new()
	night_alias.name = "ContinueNightButton"
	night_alias.mouse_filter = Control.MOUSE_FILTER_IGNORE
	continue_btn.add_child(night_alias)
	recap_move_btn = ThemeUtil.button(results_panel, "Move to Next Location", Vector2(364, 500), Vector2(328, 52))
	recap_move_btn.name = "RecapMoveButton"
	recap_move_btn.pressed.connect(_move_location)


func _on_building_clicked(id: String) -> void:
	if results_panel != null and results_panel.visible:
		return
	if GameState.is_building_planned(id):
		selected_id = ""
		GameState.request_unplan_building(id)
		_refresh()
		return
	if not GameState.can_plan_building(id):
		plan_reject_label_text(GameState.plan_reject_reason(id))
		_refresh()
		return
	plan_reject_label_text("")
	select_building(id)


func _search_selected() -> void:
	_confirm_plan()


func _search(id: String) -> void:
	if results_panel != null and results_panel.visible:
		return
	select_building(id)
	_confirm_plan()


func _confirm_plan() -> void:
	if results_panel != null and results_panel.visible:
		return
	var recap: Dictionary = GameState.request_confirm_day_plan()
	if bool(recap.get("ok", false)):
		_show_recap(recap)
	_refresh()


func _repair_wall() -> void:
	if results_panel != null and results_panel.visible:
		return
	GameState.request_set_planned_repair_hours(GameState.planned_repair_hours + 1)
	_refresh()


func _move_location() -> void:
	var res: Dictionary = GameState.request_move_to_next_location()
	if bool(res.get("ok", false)):
		_on_relocated()
	_refresh()


func _on_relocated() -> void:
	if relocation_label:
		relocation_label.text = GameState.RELOCATION_READY_MESSAGE
	_refresh()


func _on_loot(loot: Dictionary) -> void:
	if loot.has("buildings_searched") or loot.has("building_count"):
		_show_recap(loot)
	_refresh()


func _on_day_recap(recap: Dictionary) -> void:
	_show_recap(recap)
	_refresh()


func _on_plan_changed() -> void:
	_refresh()


func _on_snapshot() -> void:
	if GameState.recap_pending and not GameState.last_day_recap.is_empty():
		_show_recap(GameState.last_day_recap)
	_refresh()


func _on_phase(name: String) -> void:
	if name == "day_recap" and not GameState.last_day_recap.is_empty():
		_show_recap(GameState.last_day_recap)
	elif name == "survivor_setup":
		if GameState.test_mode:
			_hide_results()
			return
		if is_inside_tree():
			get_tree().change_scene_to_file("res://scenes/ui/survivor_setup.tscn")
		return
	elif name == "night" and GameState.test_mode:
		_hide_results()
		return
	_refresh()


func _show_results(loot: Dictionary) -> void:
	_show_recap(loot)


func _show_recap(recap: Dictionary) -> void:
	if results_panel == null:
		return
	if recap.is_empty():
		return
	var names: Array = recap.get("buildings_searched", [])
	if names.is_empty() and recap.has("building_name"):
		names = [str(recap.get("building_name", ""))]
	var building_lines: Array = []
	if names.is_empty():
		building_lines.append("None searched")
	else:
		for n in names:
			building_lines.append("• %s" % n)
	if recap_buildings_label:
		recap_buildings_label.text = "Buildings Searched (%d)\n%s" % [int(recap.get("building_count", names.size())), "\n".join(building_lines)]
	var gained: int = int(recap.get("supplies_gained", recap.get("supplies", recap.get("supplies_found", 0))))
	var total_s: int = int(recap.get("supplies_total", GameState.supplies))
	var need: int = int(recap.get("supplies_required", GameState.supplies_required_to_move))
	if recap_supplies_label:
		recap_supplies_label.text = "Total Supplies Gained: +%d\n%d / %d toward Move to Next Location" % [gained, total_s, need]
	var survivor_bits: Array = []
	for row in recap.get("survivors", []):
		if typeof(row) == TYPE_DICTIONARY:
			survivor_bits.append(str(row.get("name", row.get("id", ""))))
		else:
			survivor_bits.append(str(row))
	if survivor_bits.is_empty() and str(recap.get("survivor", "")) != "":
		survivor_bits.append(str(recap.get("survivor_name", recap.get("survivor", ""))))
	if recap_survivors_label:
		if survivor_bits.is_empty():
			recap_survivors_label.text = "Survivors Found: None found"
		else:
			recap_survivors_label.text = "Survivors Found (%d): %s" % [survivor_bits.size(), ", ".join(survivor_bits)]
	var gun_bits: Array = []
	for row in recap.get("weapons", []):
		if typeof(row) == TYPE_DICTIONARY:
			gun_bits.append(str(row.get("name", row.get("id", ""))))
		else:
			gun_bits.append(str(row))
	if gun_bits.is_empty() and str(recap.get("gun", "")) != "":
		gun_bits.append(str(recap.get("gun_name", recap.get("gun", ""))))
	if recap_weapons_label:
		if gun_bits.is_empty():
			recap_weapons_label.text = "Weapons Found: None found"
		else:
			recap_weapons_label.text = "Weapons Found (%d): %s" % [gun_bits.size(), ", ".join(gun_bits)]
	var trap_bits: Array = []
	for row in recap.get("traps", []):
		if row is Dictionary:
			trap_bits.append("%s ×%d" % [str(row.get("name", row.get("id", ""))), int(row.get("count", 1))])
		else:
			trap_bits.append(str(row))
	if trap_bits.is_empty() and str(recap.get("trap_found", recap.get("trap_name", ""))) != "":
		trap_bits.append(str(recap.get("trap_name", recap.get("trap_found", ""))))
	if recap_traps_label:
		if trap_bits.is_empty():
			recap_traps_label.text = "Traps Found: None found"
		else:
			recap_traps_label.text = "Traps Found (%d): %s" % [int(recap.get("trap_count", trap_bits.size())), ", ".join(trap_bits)]
	var rh: int = int(recap.get("repair_hours", 0))
	var hp: float = float(recap.get("hp_restored", 0.0))
	if recap_repairs_label:
		if rh <= 0:
			recap_repairs_label.text = "Barricade Repairs Completed: none\nWall status: %s" % str(recap.get("barricade_status", "unchanged"))
		else:
			recap_repairs_label.text = "Barricade Repairs Completed: %dh  •  HP restored +%d\nUpdated wall: %s" % [
				rh, int(hp), str(recap.get("barricade_status", "")),
			]
	if results_label:
		results_label.text = ""
	if recap_move_btn:
		recap_move_btn.visible = GameState.can_move_to_next_location()
		recap_move_btn.disabled = not GameState.can_move_to_next_location()
	if recap_dimmer:
		recap_dimmer.visible = true
	results_panel.visible = true


func _hide_results() -> void:
	if recap_dimmer:
		recap_dimmer.visible = false
	if results_panel:
		results_panel.visible = false
	_refresh()


func _continue_to_night() -> void:
	GameState.request_continue_from_recap()
	if GameState.test_mode:
		_hide_results()
		return
	if GameState.phase == GameState.Phase.SURVIVOR_SETUP or GameState.has_alive_survivors():
		if Net.has_peer(self):
			rpc("_rpc_go_setup")
		else:
			_rpc_go_setup()
		return
	_start_night()


func _on_daylight(_h: int) -> void:
	_refresh()


func _on_barricade(_id: String, _hp: float, _pct: float, _vis: String) -> void:
	_refresh()


func _update_zoom_label() -> void:
	if zoom_label:
		zoom_label.text = "%.2fx" % map_zoom


func _clamp_pan() -> void:
	if map_clip == null or map_world == null:
		return
	var scaled: Vector2 = MAP_SIZE * map_zoom
	var view: Vector2 = map_clip.size
	var pos: Vector2 = map_world.position
	if scaled.x <= view.x:
		pos.x = (view.x - scaled.x) * 0.5
	else:
		pos.x = clampf(pos.x, view.x - scaled.x, 0.0)
	if scaled.y <= view.y:
		pos.y = (view.y - scaled.y) * 0.5
	else:
		pos.y = clampf(pos.y, view.y - scaled.y, 0.0)
	map_world.position = pos


func _on_map_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_middle_panning = mb.pressed
			_drag_from = mb.position
			_pan_origin = map_world.position
			accept_event()
	elif event is InputEventMouseMotion and _middle_panning:
		var mm: InputEventMouseMotion = event
		map_world.position = _pan_origin + (mm.position - _drag_from)
		_clamp_pan()
		accept_event()


func _on_ground_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_panning = true
				_dragged = false
				_drag_from = mb.position
				_pan_origin = map_world.position
			else:
				_panning = false
				if not _dragged:
					deselect_building()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_middle_panning = mb.pressed
			_drag_from = mb.position
			_pan_origin = map_world.position
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if (_panning or _middle_panning) and (mm.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE)) != 0:
			if mm.position.distance_to(_drag_from) >= DRAG_THRESHOLD:
				_dragged = true
			if _dragged or _middle_panning:
				map_world.position = _pan_origin + (mm.position - _drag_from) * map_zoom
				_clamp_pan()


func _place_selection_circle() -> void:
	_place_selection_circles()


func _place_selection_circles() -> void:
	if selection_circle == null:
		return
	var planned: Array = GameState.get_planned_building_ids()
	var keep: Dictionary = {}
	for id in planned:
		keep[str(id)] = true
	var drop: Array = []
	for id in plan_circles.keys():
		if not keep.has(str(id)):
			drop.append(id)
	for id in drop:
		var stale: Control = plan_circles[id]
		if is_instance_valid(stale):
			stale.queue_free()
		plan_circles.erase(id)
	for id in planned:
		var bid := str(id)
		if not building_buttons.has(bid):
			continue
		var btn: Control = building_buttons[bid]
		var circle: Control = plan_circles.get(bid)
		if circle == null or not is_instance_valid(circle):
			circle = Control.new()
			circle.set_script(load("res://scripts/ui/hand_drawn_circle.gd"))
			circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
			selection_circle.add_child(circle)
			plan_circles[bid] = circle
		var pad := Vector2(18, 16)
		circle.position = btn.position - pad
		circle.size = btn.size + pad * 2.0
		circle.visible = true
		circle.queue_redraw()
	selection_circle.visible = planned.size() > 0
	selection_circle.position = Vector2.ZERO
	selection_circle.size = MAP_SIZE
	if map_world:
		map_world.move_child(selection_circle, map_world.get_child_count() - 1)


func _input(event: InputEvent) -> void:
	if results_panel != null and results_panel.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
			if selected_id != "" or GameState.get_planned_building_ids().size() > 0 or GameState.planned_repair_hours > 0:
				deselect_building()
				get_viewport().set_input_as_handled()
			return
	if map_clip == null or not map_clip.get_global_rect().has_point(get_global_mouse_position()):
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_in()
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_out()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_middle_panning = mb.pressed
			_drag_from = map_clip.get_global_transform().affine_inverse() * mb.position
			_pan_origin = map_world.position
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _middle_panning:
		var mm: InputEventMouseMotion = event
		var local: Vector2 = map_clip.get_global_transform().affine_inverse() * mm.position
		map_world.position = _pan_origin + (local - _drag_from)
		_clamp_pan()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	if day_label:
		day_label.text = "Day %d" % GameState.night_index
	if daylight_label:
		daylight_label.text = "Daylight Remaining: %dh / %dh" % [
			GameState.remaining_plan_hours(),
			GameState.daylight_hours_max,
		]
	if plan_hud_label:
		plan_hud_label.text = "Planned: %dh / %dh" % [GameState.planned_total_hours(), GameState.daylight_hours_max]
	if barricade_label:
		var parts: Array = []
		for id in GameState.barricades.keys():
			var bid := str(id)
			parts.append("%s %d%% [%s]" % [bid, int(GameState.barricade_pct(bid)), GameState.barricade_visual(bid)])
		if parts.is_empty():
			barricade_label.text = "Barricade —"
		else:
			barricade_label.text = "Barricade  " + "  •  ".join(parts)
	if supplies_label:
		supplies_label.text = "%d / %d Supplies" % [GameState.supplies, GameState.supplies_required_to_move]
	if supplies_fill:
		var pct: float = 0.0
		if GameState.supplies_required_to_move > 0:
			pct = clampf(float(GameState.supplies) / float(GameState.supplies_required_to_move), 0.0, 1.0)
		supplies_fill.size = Vector2(240.0 * pct, 12)
	if plan_summary_label:
		plan_summary_label.text = "Planned: %dh / %dh" % [GameState.planned_total_hours(), GameState.daylight_hours_max]
	if plan_remaining_label:
		plan_remaining_label.text = "Remaining: %dh" % GameState.remaining_plan_hours()
	for id in building_buttons.keys():
		var b: BuildingData = Catalog.get_building(str(id))
		var btn: Button = building_buttons[id]
		if b == null or btn == null:
			continue
		var searched := GameState.is_building_searched(b.id)
		var planned := GameState.is_building_planned(b.id)
		var unaffordable := (not planned) and (not searched) and (not GameState.can_plan_building(b.id))
		var tip := "%s\n%s · %dh\n%s" % [b.display_name, b.building_type, b.hour_cost, b.loot_hint]
		if searched:
			tip += "\nDepleted — already searched."
		elif planned:
			tip += "\nIn today's plan. Click to deselect and refund %dh." % b.hour_cost
		elif unaffordable:
			var why := GameState.plan_reject_reason(b.id)
			tip += "\nCannot add: %s" % why
		btn.tooltip_text = tip
		btn.disabled = false
		_style_building_button(btn, b, searched, planned, unaffordable)
	var planned_ids: Array = GameState.get_planned_building_ids()
	if selected_id != "" and not GameState.is_building_planned(selected_id):
		selected_id = ""
	if selection_name:
		if planned_ids.is_empty():
			selection_name.text = "Click buildings to plan the day."
			if selection_meta:
				selection_meta.text = "No buildings in plan"
			if selection_hint:
				selection_hint.text = "Circles mark every building in the plan."
		else:
			var lines: Array = []
			for pid in planned_ids:
				var sb: BuildingData = Catalog.get_building(str(pid))
				if sb:
					lines.append("%s (%dh)" % [sb.display_name, sb.hour_cost])
			selection_name.text = "\n".join(lines)
			if selection_meta:
				selection_meta.text = "%d building%s  ·  %dh search" % [
					planned_ids.size(),
					"" if planned_ids.size() == 1 else "s",
					GameState.planned_building_hours(),
				]
			if selection_hint:
				selection_hint.text = "Repair %dh  •  Remaining %dh" % [GameState.planned_repair_hours, GameState.remaining_plan_hours()]
		if deselect_btn:
			deselect_btn.disabled = planned_ids.is_empty() and GameState.planned_repair_hours <= 0
	if confirm_btn:
		var can_go := GameState.can_confirm_day_plan()
		confirm_btn.disabled = not can_go
		if GameState.recap_pending:
			confirm_btn.text = "Day Confirmed"
		elif can_go:
			confirm_btn.text = "Confirm Day Plan"
		else:
			confirm_btn.text = "Plan a search or repair"
		confirm_btn.tooltip_text = "" if can_go else "Plan at least one building or repair hour."
	if search_btn and search_btn != confirm_btn:
		search_btn.disabled = confirm_btn.disabled
		search_btn.text = confirm_btn.text
	if repair_hours_label:
		repair_hours_label.text = "%dh" % GameState.planned_repair_hours
	if repair_proj_label:
		var proj: float = GameState.projected_repair_hp()
		var need_h: int = GameState.max_repair_hours_needed()
		if GameState.wall_is_full_hp():
			repair_proj_label.text = "Wall at full HP — no repairs needed."
		else:
			repair_proj_label.text = "Projected HP restored: +%d  (max %dh)" % [int(proj), need_h]
	if repair_minus_btn:
		repair_minus_btn.disabled = GameState.planned_repair_hours <= 0 or GameState.recap_pending
	if repair_plus_btn:
		repair_plus_btn.disabled = not GameState.can_plan_repair_hour() or GameState.recap_pending
	if repair_btn:
		repair_btn.disabled = not GameState.can_plan_repair_hour() or GameState.recap_pending
		if GameState.wall_is_full_hp():
			repair_btn.text = "Full HP"
		elif not GameState.can_plan_repair_hour() and GameState.remaining_plan_hours() <= 0:
			repair_btn.text = "No hours"
		else:
			repair_btn.text = "+1h"
	if start_night_btn:
		if GameState.daylight_hours <= 0:
			start_night_btn.text = "Start Night — Darkness Falls"
		else:
			start_night_btn.text = "Start Night Early"
	if move_btn:
		move_btn.disabled = not GameState.can_move_to_next_location()
		move_btn.text = "Move to Next Location" if GameState.can_move_to_next_location() else "Move to Next Location (locked)"
	if relocation_label and GameState.next_location_ready:
		relocation_label.text = GameState.RELOCATION_READY_MESSAGE
	if recap_move_btn:
		recap_move_btn.visible = GameState.can_move_to_next_location()
		recap_move_btn.disabled = not GameState.can_move_to_next_location()
	_update_zoom_label()
	_place_selection_circle()


func _start_night() -> void:
	if Net.has_peer(self):
		rpc("_rpc_go_night")
	else:
		_rpc_go_night()


@rpc("any_peer", "call_local", "reliable")
func _rpc_go_night() -> void:
	if GameState.test_mode:
		if GameState.phase == GameState.Phase.DAY_RECAP or GameState.recap_pending:
			GameState.continue_from_recap()
		if GameState.phase == GameState.Phase.SURVIVOR_SETUP:
			GameState.start_night_from_setup()
		return
	if GameState.phase == GameState.Phase.SURVIVOR_SETUP or GameState.has_alive_survivors():
		_rpc_go_setup()
		return
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/world/night_defense.tscn")


@rpc("any_peer", "call_local", "reliable")
func _rpc_go_setup() -> void:
	if GameState.test_mode:
		return
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/ui/survivor_setup.tscn")


func _exit_tree() -> void:
	if GameState.loot_awarded.is_connected(_on_loot):
		GameState.loot_awarded.disconnect(_on_loot)
	if GameState.search_result_ready.is_connected(_on_loot):
		GameState.search_result_ready.disconnect(_on_loot)
	if GameState.inventory_changed.is_connected(_refresh):
		GameState.inventory_changed.disconnect(_refresh)
	if GameState.daylight_changed.is_connected(_on_daylight):
		GameState.daylight_changed.disconnect(_on_daylight)
	if GameState.barricade_changed.is_connected(_on_barricade):
		GameState.barricade_changed.disconnect(_on_barricade)
	if GameState.relocation_unlocked.is_connected(_on_relocated):
		GameState.relocation_unlocked.disconnect(_on_relocated)
	if GameState.day_plan_changed.is_connected(_on_plan_changed):
		GameState.day_plan_changed.disconnect(_on_plan_changed)
	if GameState.day_recap_ready.is_connected(_on_day_recap):
		GameState.day_recap_ready.disconnect(_on_day_recap)
	if GameState.snapshot_applied.is_connected(_on_snapshot):
		GameState.snapshot_applied.disconnect(_on_snapshot)
	if GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.disconnect(_on_phase)
