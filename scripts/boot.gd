extends Node

## Routes into the game or into automated tests based on user args.


func _ready() -> void:
	_ensure_default_inputs()
	var args := OS.get_cmdline_user_args()
	if "--run-tests" in args:
		var script: Script = load("res://tests/unit_tests.gd")
		if script == null:
			push_error("unit_tests.gd failed to load")
			get_tree().quit(1)
			return
		var t: Node = script.new()
		t.name = "UnitTests"
		add_child(t)
		await t.run(args)
		return
	if "--mp-test" in args:
		var t = load("res://tests/mp_session.gd").new()
		t.name = "MpSession"
		add_child(t)
		await t.run(args)
		return
	if "--capture-screenshots" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.run(args)
		return
	if "--capture-casino-shot" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_casino_gameplay(args)
		return
	if "--capture-integrated-maps" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_integrated_pr_maps(args)
		return
	if "--capture-depth-shots" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_depth_shots(args)
		return
	if "--capture-hoodie" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_hoodie_shots(args)
		return
	if "--capture-scale-sheet" in args:
		var t = load("res://tests/capture_scale_sheet.gd").new()
		t.name = "ScaleSheet"
		add_child(t)
		await t.run(args)
		return
	if "--capture-convict-holes" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_convict_holes(args)
		return
	if "--capture-character-fix" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_character_fix(args)
		return
	if "--capture-test-lanes" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_test_lanes(args)
		return
	if "--capture-pistol-reload" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_pistol_reload(args)
		return
	if "--capture-two-arms" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_two_arms(args)
		return
	if "--capture-grass-field" in args:
		var t = load("res://tests/capture_screenshots.gd").new()
		t.name = "ShotCapture"
		add_child(t)
		await t.capture_grass_field_shots(args)
		return
	var map_i := args.find("--map")
	if map_i >= 0 and map_i + 1 < args.size():
		_debug_jump_to_map(str(args[map_i + 1]))
		return
	var loc_id := _user_arg(args, "--location")
	if loc_id != "":
		_launch_location(loc_id)
		return
	get_tree().change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _debug_jump_to_map(location_id: String) -> void:
	## Dev shortcut: `--map test_lanes` (or any catalog id) skips menus.
	GameState.reset_run_economy()
	if Catalog.locations.has(location_id):
		GameState.location_id = location_id
	GameState._init_barricades_for_location()
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.set_phase(GameState.Phase.NIGHT, "night")
	get_tree().change_scene_to_file.call_deferred("res://scenes/world/night_defense.tscn")


func _user_arg(args: PackedStringArray, key: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return str(args[i + 1])
	return ""


func _launch_location(id: String) -> void:
	if Catalog == null or not Catalog.locations.has(id):
		push_error("Unknown --location %s" % id)
		get_tree().change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")
		return
	GameState.launch_sandbox(id)
	get_tree().change_scene_to_file.call_deferred("res://scenes/world/night_defense.tscn")


func _ensure_default_inputs() -> void:
	_act("move_left", [KEY_A, KEY_LEFT])
	_act("move_right", [KEY_D, KEY_RIGHT])
	_act("move_up", [KEY_W, KEY_UP])
	_act("move_down", [KEY_S, KEY_DOWN])
	if not InputMap.has_action("sprint"):
		InputMap.add_action("sprint")
	if InputMap.action_get_events("sprint").is_empty():
		var sh := InputEventKey.new()
		sh.keycode = KEY_SHIFT
		sh.physical_keycode = KEY_SHIFT
		InputMap.action_add_event("sprint", sh)
	_erase_action("reload")
	_act("weapon_next", [KEY_E])
	_act("weapon_prev", [KEY_Q])
	_act("pause", [KEY_ESCAPE])
	_act("radio_toggle", [KEY_T])
	if not InputMap.has_action("fire"):
		InputMap.add_action("fire")
		var k := InputEventKey.new()
		k.physical_keycode = KEY_J
		InputMap.action_add_event("fire", k)
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("fire", m)
	var weapon_keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, KEY_BRACKETLEFT, KEY_G]
	for i in range(weapon_keys.size()):
		_act("weapon_%d" % (i + 1), [weapon_keys[i]])
	_act("trap_bear", [KEY_B])
	_act("trap_wire", [KEY_V])
	_act("trap_mine", [KEY_M])
	_act("trap_cancel", [KEY_X])


func _erase_action(name: String) -> void:
	if InputMap.has_action(name):
		InputMap.erase_action(name)


func _act(name: String, keys: Array) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name)
	if InputMap.action_get_events(name).size() > 0:
		return
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(name, ev)
