extends Control

## Pre-night assignment: each rescued survivor gets a map slot and a weapon
## from the unlocked roster. Defaults are pre-filled so Start Night is valid
## immediately.

var list_box: VBoxContainer
var map_box: Control
var start_btn: Button
var hint_label: Label
var slot_markers: Dictionary = {}


func _ready() -> void:
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "PRE-NIGHT — WEAPON & SURVIVOR MANAGEMENT", Vector2(48, 22), 24, ThemeUtil.AMBER)
	ThemeUtil.label(
		self,
		"Change Caleb's equipped weapon. Reposition and rearm living rescued survivors. Start Night when ready — this screen always follows Day Recap.",
		Vector2(48, 58),
		14,
		ThemeUtil.DIM
	)
	hint_label = ThemeUtil.label(self, "", Vector2(48, 86), 14, ThemeUtil.TEXT)
	hint_label.name = "HintLabel"
	GameState.apply_survivor_setup_defaults()
	if GameState.phase != GameState.Phase.SURVIVOR_SETUP:
		GameState.set_phase(GameState.Phase.SURVIVOR_SETUP, "survivor_setup")
	_draw_map()
	list_box = VBoxContainer.new()
	list_box.name = "SurvivorList"
	list_box.position = Vector2(48, 118)
	list_box.custom_minimum_size = Vector2(620, 480)
	list_box.add_theme_constant_override("separation", 10)
	add_child(list_box)
	start_btn = ThemeUtil.button(self, "Start Night", Vector2(900, 620), Vector2(280, 52))
	start_btn.name = "StartNightButton"
	start_btn.pressed.connect(_start_night)
	if not GameState.snapshot_applied.is_connected(_refresh):
		GameState.snapshot_applied.connect(_refresh)
	if not GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.connect(_on_phase)
	_refresh()


func _draw_map() -> void:
	map_box = ThemeUtil.panel(self, "YardMap", Vector2(720, 118), Vector2(500, 470))
	var title := ThemeUtil.label(map_box, "Yard / barricade slots", Vector2(16, 10), 16, ThemeUtil.AMBER)
	title.name = "MapTitle"
	var wall := ColorRect.new()
	wall.name = "WallMark"
	wall.position = Vector2(70, 48)
	wall.size = Vector2(16, 390)
	wall.color = Color(0.42, 0.28, 0.14, 1)
	map_box.add_child(wall)
	var house := ColorRect.new()
	house.position = Vector2(360, 80)
	house.size = Vector2(110, 300)
	house.color = Color(0.16, 0.12, 0.10, 1)
	map_box.add_child(house)
	ThemeUtil.label(map_box, "Zombies", Vector2(16, 220), 12, ThemeUtil.DANGER)
	ThemeUtil.label(map_box, "House", Vector2(388, 210), 12, ThemeUtil.DIM)
	var slots: Array = SurvivorPosts.slots_for()
	var shown := 0
	for s in slots:
		if str(s.get("id")) == "front":
			continue
		var y := 56.0 + float(shown) * 86.0
		var mark := ColorRect.new()
		mark.name = "Slot_%s" % s.id
		mark.position = Vector2(210, y)
		mark.size = Vector2(110, 54)
		mark.color = Color(0.22, 0.18, 0.12, 1)
		map_box.add_child(mark)
		var lab := Label.new()
		lab.name = "SlotLabel_%s" % s.id
		lab.position = Vector2(216, y + 8)
		lab.size = Vector2(100, 40)
		lab.add_theme_font_size_override("font_size", 12)
		lab.add_theme_color_override("font_color", ThemeUtil.TEXT)
		lab.text = str(s.get("label", s.id))
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		map_box.add_child(lab)
		slot_markers[str(s.id)] = lab
		shown += 1
		if shown >= 5:
			break


func _refresh() -> void:
	if hint_label:
		hint_label.text = "Rescued: %d   Unlocked weapons: %s" % [
			GameState.alive_survivor_count(),
			", ".join(GameState.unlocked_weapons),
		]
	if list_box == null:
		return
	for c in list_box.get_children():
		c.queue_free()
	list_box.add_child(_player_weapon_row())
	var idx := 0
	for s in GameState.survivors:
		if not s.get("alive", true):
			continue
		list_box.add_child(_row_for(s, idx))
		idx += 1
	if idx == 0:
		var empty := Label.new()
		empty.name = "EmptySurvivors"
		empty.text = "No rescued survivors. You can still change your weapon, then Start Night to hold the porch alone."
		list_box.add_child(empty)
	_refresh_slot_labels()


func _player_peer() -> int:
	if Net.has_peer(self):
		return Net.local_id()
	return 1


func _player_weapon_row() -> Control:
	var peer := _player_peer()
	GameState.ensure_player(peer, "convict")
	var rt: Dictionary = GameState.ensure_player(peer)
	var wid := str(rt.get("weapon", "pistol"))
	var panel := Panel.new()
	panel.name = "Row_PlayerWeapon"
	panel.custom_minimum_size = Vector2(620, 84)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.11, 0.08, 1)
	sb.border_color = Color(0.62, 0.42, 0.18, 1)
	sb.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", sb)
	var name_l := Label.new()
	name_l.text = "Caleb — equipped weapon (persists into night)"
	name_l.position = Vector2(12, 8)
	name_l.size = Vector2(596, 22)
	name_l.add_theme_font_size_override("font_size", 14)
	name_l.add_theme_color_override("font_color", ThemeUtil.AMBER)
	panel.add_child(name_l)
	var wep_l := Label.new()
	wep_l.text = "Weapon"
	wep_l.position = Vector2(12, 40)
	wep_l.add_theme_font_size_override("font_size", 12)
	wep_l.add_theme_color_override("font_color", ThemeUtil.DIM)
	panel.add_child(wep_l)
	var wep_btn := Button.new()
	wep_btn.name = "PlayerWeaponButton"
	wep_btn.text = _weapon_label(wid)
	wep_btn.position = Vector2(84, 34)
	wep_btn.size = Vector2(250, 32)
	wep_btn.pressed.connect(_cycle_player_weapon)
	panel.add_child(wep_btn)
	return panel


func _cycle_player_weapon() -> void:
	var pool: Array = GameState.unlocked_weapons.duplicate()
	if pool.is_empty():
		pool = ["pistol"]
	var peer := _player_peer()
	var rt: Dictionary = GameState.ensure_player(peer)
	var cur := str(rt.get("weapon", "pistol"))
	var idx := pool.find(cur)
	var next: String = str(pool[(idx + 1) % pool.size()]) if idx >= 0 else str(pool[0])
	GameState.request_equip_player_weapon(next, peer)
	_refresh()


func _row_for(s: Dictionary, index: int) -> Control:
	var sid := str(s.get("id"))
	var panel := Panel.new()
	panel.name = "Row_%s" % sid
	panel.custom_minimum_size = Vector2(620, 92)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.09, 0.08, 1)
	sb.border_color = Color(0.36, 0.24, 0.14, 1)
	sb.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", sb)
	var name_l := Label.new()
	name_l.text = "%s  —  %s" % [s.get("name", sid), SurvivorRoster.profile_for(SurvivorRoster.variant_for(sid)).get("bio", "")]
	name_l.position = Vector2(12, 8)
	name_l.size = Vector2(596, 22)
	name_l.add_theme_font_size_override("font_size", 14)
	name_l.add_theme_color_override("font_color", ThemeUtil.AMBER)
	panel.add_child(name_l)
	var pos_l := Label.new()
	pos_l.name = "PostLabel"
	pos_l.text = "Position"
	pos_l.position = Vector2(12, 36)
	pos_l.add_theme_font_size_override("font_size", 12)
	pos_l.add_theme_color_override("font_color", ThemeUtil.DIM)
	panel.add_child(pos_l)
	var post_btn := Button.new()
	post_btn.name = "Post_%s" % sid
	post_btn.text = _post_label(str(s.get("post", "")))
	post_btn.position = Vector2(84, 32)
	post_btn.size = Vector2(210, 28)
	post_btn.pressed.connect(func(): _cycle_post(sid))
	panel.add_child(post_btn)
	var wep_l := Label.new()
	wep_l.text = "Weapon"
	wep_l.position = Vector2(310, 36)
	wep_l.add_theme_font_size_override("font_size", 12)
	wep_l.add_theme_color_override("font_color", ThemeUtil.DIM)
	panel.add_child(wep_l)
	var wep_btn := Button.new()
	wep_btn.name = "Weapon_%s" % sid
	wep_btn.text = _weapon_label(str(s.get("weapon", "pistol")))
	wep_btn.position = Vector2(372, 32)
	wep_btn.size = Vector2(230, 28)
	wep_btn.pressed.connect(func(): _cycle_weapon(sid))
	panel.add_child(wep_btn)
	var follow := Label.new()
	follow.text = "Default slot %d · click to cycle" % (index + 1)
	follow.position = Vector2(12, 66)
	follow.add_theme_font_size_override("font_size", 11)
	follow.add_theme_color_override("font_color", ThemeUtil.DIM)
	panel.add_child(follow)
	return panel


func _post_label(post_id: String) -> String:
	var slot := SurvivorPosts.slot_by_id(post_id)
	if slot.is_empty():
		return "Unassigned (follows)"
	return str(slot.get("label", post_id))


func _weapon_label(weapon_id: String) -> String:
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	return w.display_name if w else weapon_id


func _cycle_post(sid: String) -> void:
	var slots: Array = []
	for s in SurvivorPosts.slots_for():
		if str(s.get("id")) == "front":
			continue
		slots.append(str(s.id))
	if slots.is_empty():
		return
	var cur := ""
	for rec in GameState.survivors:
		if str(rec.get("id")) == sid:
			cur = str(rec.get("post", ""))
			break
	var idx := slots.find(cur)
	var next: String = str(slots[(idx + 1) % slots.size()]) if idx >= 0 else str(slots[0])
	GameState.request_assign_survivor(sid, next)
	_refresh()


func _cycle_weapon(sid: String) -> void:
	var pool: Array = GameState.unlocked_weapons.duplicate()
	if pool.is_empty():
		pool = ["pistol"]
	var cur := "pistol"
	for rec in GameState.survivors:
		if str(rec.get("id")) == sid:
			cur = str(rec.get("weapon", "pistol"))
			break
	var idx := pool.find(cur)
	var next: String = str(pool[(idx + 1) % pool.size()]) if idx >= 0 else str(pool[0])
	GameState.request_assign_survivor_weapon(sid, next)
	_refresh()


func _refresh_slot_labels() -> void:
	var taken: Dictionary = {}
	for rec in GameState.survivors:
		if rec.get("alive", true) and str(rec.get("post", "")) != "":
			taken[str(rec.post)] = str(rec.get("name", rec.get("id")))
	for id in slot_markers.keys():
		var lab: Label = slot_markers[id]
		var slot := SurvivorPosts.slot_by_id(str(id))
		var base := str(slot.get("label", id))
		if taken.has(str(id)):
			lab.text = "%s\n%s" % [base, taken[str(id)]]
		else:
			lab.text = base


func _start_night() -> void:
	GameState.request_start_night_from_setup()
	if GameState.test_mode:
		return
	if Net.has_peer(self):
		rpc("_rpc_go_night")
	else:
		_rpc_go_night()


func _on_phase(name: String) -> void:
	if name == "night" and not GameState.test_mode and is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/world/night_defense.tscn")


func _exit_tree() -> void:
	if GameState.snapshot_applied.is_connected(_refresh):
		GameState.snapshot_applied.disconnect(_refresh)
	if GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.disconnect(_on_phase)


@rpc("any_peer", "call_local", "reliable")
func _rpc_go_night() -> void:
	if GameState.test_mode:
		return
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/world/night_defense.tscn")
