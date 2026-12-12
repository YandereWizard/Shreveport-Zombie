extends Control

const MAP_COLS := 5
const MAP_ROWS := 4
const CELL := Vector2(188, 90)
const ORIGIN := Vector2(28, 112)

var daylight_label: Label
var day_label: Label
var barricade_label: Label
var supplies_label: Label
var supplies_fill: ColorRect
var repair_btn: Button
var start_night_btn: Button
var move_btn: Button
var results_panel: Panel
var results_label: Label
var continue_btn: Button
var relocation_label: Label
var building_buttons: Dictionary = {}


func _ready() -> void:
	GameState.begin_scavenge()
	ThemeUtil.paint_root(self)
	_draw_neighborhood()
	ThemeUtil.label(self, "DAYLIGHT — HIGHLAND / LINE AVE", Vector2(28, 16), 24, ThemeUtil.AMBER)
	ThemeUtil.label(self, "Twelve hours until dark. Loot the block or spend hours on the wall.", Vector2(28, 46), 13, ThemeUtil.DIM)
	day_label = ThemeUtil.label(self, "", Vector2(28, 72), 15, ThemeUtil.TEXT)
	day_label.name = "DayNumberLabel"
	daylight_label = ThemeUtil.label(self, "", Vector2(220, 72), 15, ThemeUtil.AMBER)
	daylight_label.name = "DaylightLabel"
	barricade_label = ThemeUtil.label(self, "", Vector2(500, 72), 15, ThemeUtil.TEXT)
	barricade_label.name = "BarricadeStatusLabel"
	_draw_buildings()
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
	_refresh()
	if not GameState.last_search_result.is_empty() and bool(GameState.last_search_result.get("ok", false)):
		_show_results(GameState.last_search_result)


func _draw_neighborhood() -> void:
	var ground := ColorRect.new()
	ground.name = "NeighborhoodGround"
	ground.position = Vector2(16, 100)
	ground.size = Vector2(960, 392)
	ground.color = Color(0.12, 0.10, 0.08, 0.95)
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ground)
	_street(ColorRect.new(), "StreetLineAve", Vector2(16, 286), Vector2(960, 22), Color(0.18, 0.16, 0.13, 1))
	_street(ColorRect.new(), "StreetHighland", Vector2(16, 194), Vector2(960, 14), Color(0.16, 0.14, 0.12, 1))
	_street(ColorRect.new(), "StreetCaddo", Vector2(16, 378), Vector2(960, 14), Color(0.16, 0.14, 0.12, 1))
	_street(ColorRect.new(), "StreetCross", Vector2(488, 100), Vector2(16, 392), Color(0.17, 0.15, 0.12, 1))
	var bayou := ColorRect.new()
	bayou.name = "BayouStrip"
	bayou.position = Vector2(16, 500)
	bayou.size = Vector2(960, 28)
	bayou.color = Color(0.08, 0.12, 0.09, 1)
	bayou.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bayou)
	var ave := ThemeUtil.label(self, "LINE AVENUE", Vector2(40, 288), 11, Color(0.45, 0.4, 0.3, 0.9))
	ave.name = "LineAveLabel"
	var high := ThemeUtil.label(self, "HIGHLAND", Vector2(40, 196), 11, Color(0.45, 0.4, 0.3, 0.85))
	high.name = "HighlandLabel"


func _street(n: ColorRect, name: String, pos: Vector2, size: Vector2, color: Color) -> void:
	n.name = name
	n.position = pos
	n.size = size
	n.color = color
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(n)


func _draw_buildings() -> void:
	var list: Array = Catalog.lootable_buildings()
	for i in range(list.size()):
		var b: BuildingData = list[i]
		var col: int = i % MAP_COLS
		var row: int = int(i / MAP_COLS)
		var pos := ORIGIN + Vector2(col * CELL.x, row * CELL.y)
		var btn := ThemeUtil.button(self, "", pos, Vector2(176, 78))
		btn.name = "Building_%s" % b.id
		btn.add_theme_font_size_override("font_size", 12)
		_style_building_button(btn, false)
		var id: String = b.id
		btn.pressed.connect(func(): _search(id))
		building_buttons[b.id] = btn


func _style_building_button(btn: Button, depleted: bool) -> void:
	var n := StyleBoxFlat.new()
	n.set_border_width_all(1)
	n.set_corner_radius_all(2)
	if depleted:
		n.bg_color = Color(0.09, 0.08, 0.07, 1)
		n.border_color = Color(0.28, 0.22, 0.16, 0.7)
		btn.add_theme_color_override("font_color", Color(0.5, 0.46, 0.4))
		btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.38, 0.32))
	else:
		n.bg_color = Color(0.18, 0.13, 0.09, 1)
		n.border_color = Color(0.55, 0.4, 0.2, 1)
		btn.add_theme_color_override("font_color", ThemeUtil.AMBER)
	var h := n.duplicate()
	h.bg_color = Color(0.24, 0.17, 0.1, 1)
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	var d := n.duplicate()
	d.bg_color = Color(0.08, 0.07, 0.06, 1)
	d.border_color = Color(0.22, 0.18, 0.14, 1)
	btn.add_theme_stylebox_override("disabled", d)


func _draw_side_panel() -> void:
	var panel := ThemeUtil.panel(self, "DaylightPanel", Vector2(990, 100), Vector2(270, 428))
	ThemeUtil.label(panel, "DAYLIGHT HUD", Vector2(14, 10), 14, ThemeUtil.AMBER)
	supplies_label = ThemeUtil.label(panel, "", Vector2(14, 36), 13, ThemeUtil.TEXT)
	supplies_label.name = "SuppliesLabel"
	var track := ColorRect.new()
	track.name = "SuppliesTrack"
	track.position = Vector2(14, 78)
	track.size = Vector2(242, 14)
	track.color = Color(0.08, 0.07, 0.06, 1)
	panel.add_child(track)
	supplies_fill = ColorRect.new()
	supplies_fill.name = "SuppliesBar"
	supplies_fill.position = Vector2(14, 78)
	supplies_fill.size = Vector2(0, 14)
	supplies_fill.color = Color(0.72, 0.52, 0.22, 1)
	panel.add_child(supplies_fill)
	repair_btn = ThemeUtil.button(panel, "Repair Wall (1h)", Vector2(14, 110), Vector2(242, 44))
	repair_btn.name = "RepairWallButton"
	repair_btn.pressed.connect(_repair_wall)
	start_night_btn = ThemeUtil.button(panel, "Start Night", Vector2(14, 164), Vector2(242, 48))
	start_night_btn.name = "StartNightButton"
	start_night_btn.pressed.connect(_start_night)
	move_btn = ThemeUtil.button(panel, "Move to Next Location", Vector2(14, 222), Vector2(242, 48))
	move_btn.name = "MoveLocationButton"
	move_btn.pressed.connect(_move_location)
	var prep := ThemeUtil.button(panel, "Prepare / Equip", Vector2(14, 280), Vector2(242, 40))
	prep.name = "PrepButton"
	prep.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/ui/prep.tscn"))
	relocation_label = ThemeUtil.label(panel, "", Vector2(14, 332), 12, Color(0.75, 0.85, 0.55))
	relocation_label.name = "RelocationLabel"
	relocation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	relocation_label.size = Vector2(242, 80)


func _draw_results_panel() -> void:
	results_panel = ThemeUtil.panel(self, "SearchResultsPanel", Vector2(300, 160), Vector2(680, 360))
	results_panel.visible = false
	results_panel.z_index = 20
	ThemeUtil.label(results_panel, "SEARCH RESULTS", Vector2(24, 16), 20, ThemeUtil.AMBER)
	results_label = ThemeUtil.label(results_panel, "", Vector2(24, 56), 16, ThemeUtil.TEXT)
	results_label.name = "SearchResultsLabel"
	results_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	results_label.size = Vector2(632, 220)
	continue_btn = ThemeUtil.button(results_panel, "Continue", Vector2(200, 292), Vector2(280, 46))
	continue_btn.name = "ContinueButton"
	continue_btn.pressed.connect(_hide_results)


func _search(id: String) -> void:
	if results_panel.visible:
		return
	if not GameState.can_loot_building(id):
		_refresh()
		return
	GameState.request_loot_building(id)
	_refresh()


func _repair_wall() -> void:
	if results_panel.visible:
		return
	GameState.request_repair_wall()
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
	if bool(loot.get("ok", true)) and str(loot.get("reason", "ok")) != "searched" and str(loot.get("reason", "ok")) != "no_daylight":
		_show_results(loot)
	_refresh()


func _show_results(loot: Dictionary) -> void:
	if results_panel == null:
		return
	var name: String = str(loot.get("building_name", loot.get("building", "")))
	var hours: int = int(loot.get("hours_spent", 0))
	var found: int = int(loot.get("supplies", loot.get("supplies_found", 0)))
	var sid: String = str(loot.get("survivor", ""))
	var sname: String = str(loot.get("survivor_name", ""))
	if sname == "" and sid != "":
		var sd: SurvivorData = Catalog.survivors.get(sid)
		sname = sd.display_name if sd else sid
	var gun: String = str(loot.get("gun", ""))
	var gname: String = str(loot.get("gun_name", ""))
	if gname == "" and gun != "":
		var wd: WeaponData = Catalog.get_weapon(gun)
		gname = wd.display_name if wd else gun
	var survivor_line := "Survivor rescued: none"
	if sid != "":
		var flavor := ""
		var sd2: SurvivorData = Catalog.survivors.get(sid)
		if sd2:
			flavor = " — %s" % sd2.flavor
		survivor_line = "Survivor rescued: %s%s" % [sname, flavor]
	var gun_line := "New gun: none"
	if gun != "":
		gun_line = "New gun found: %s" % gname
	results_label.text = "%s\nHours spent: %dh\nSupplies found: +%d\n%s\n%s" % [
		name, hours, found, survivor_line, gun_line,
	]
	results_panel.visible = true


func _hide_results() -> void:
	results_panel.visible = false
	_refresh()


func _on_daylight(_h: int) -> void:
	_refresh()


func _on_barricade(_id: String, _hp: float, _pct: float, _vis: String) -> void:
	_refresh()


func _refresh() -> void:
	if day_label:
		day_label.text = "Day %d" % GameState.night_index
	if daylight_label:
		daylight_label.text = "Daylight Remaining: %dh / %dh" % [GameState.daylight_hours, GameState.daylight_hours_max]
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
		supplies_fill.size = Vector2(242.0 * pct, 14)
	for id in building_buttons.keys():
		var b: BuildingData = Catalog.get_building(str(id))
		var btn: Button = building_buttons[id]
		if b == null or btn == null:
			continue
		var searched := GameState.is_building_searched(b.id)
		var enough := GameState.daylight_hours >= maxi(1, b.hour_cost)
		var status := "Unsearched"
		if searched:
			status = "DEPLETED"
		elif not enough:
			status = "Need %dh" % b.hour_cost
		btn.text = "%s\n%s · %dh\n%s" % [b.display_name, b.building_type, b.hour_cost, status]
		btn.tooltip_text = "%s\n%s\n%s" % [b.flavor, b.loot_hint, status]
		btn.disabled = searched or not enough
		_style_building_button(btn, searched)
	if repair_btn:
		repair_btn.disabled = not GameState.can_repair_wall()
		if GameState.wall_is_full_hp():
			repair_btn.text = "Repair Wall (full HP)"
		elif GameState.daylight_hours <= 0:
			repair_btn.text = "Repair Wall (no daylight)"
		else:
			repair_btn.text = "Repair Wall (1h)"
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


func _start_night() -> void:
	if Net.has_peer(self):
		rpc("_rpc_go_night")
	else:
		_rpc_go_night()


@rpc("any_peer", "call_local", "reliable")
func _rpc_go_night() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/world/night_defense.tscn")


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
