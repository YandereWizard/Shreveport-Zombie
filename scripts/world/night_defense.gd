extends Node2D

var map_info: Dictionary = {}
var local_pause: bool = false

@onready var world: Node2D = $World
@onready var players_root: Node2D = $Entities/Players
@onready var zombies_root: Node2D = $Entities/Zombies
@onready var survivors_root: Node2D = $Entities/Survivors
@onready var waves: Node = $WaveDirector
@onready var hud: CanvasLayer = $HUD
@onready var pause_menu: CanvasLayer = $PauseMenu


func _ready() -> void:
	map_info = MapBuilder.build(world, GameState.location_id)
	_setup_camera()
	_setup_inputs()
	_setup_trap_grid()
	if pause_menu and pause_menu.has_method("set_local_only"):
		pause_menu.set_local_only(true)
	if Net.is_server(self) or not Net.has_peer(self):
		_spawn_players()
		_spawn_survivors()
		if not GameState.test_mode:
			var night: NightData = Catalog.get_night(GameState.night_index)
			if waves and waves.has_method("configure"):
				waves.configure(night, map_info)
		GameState.start_night()
		DialogueDirector.night_start_banter()
	if hud and hud.has_method("bind"):
		hud.bind()
	if not GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.connect(_on_phase)


func _setup_camera() -> void:
	var cam: Camera2D = get_node_or_null("Camera2D")
	if cam == null:
		cam = ThreatCamera.new()
		cam.name = "Camera2D"
		add_child(cam)
	cam.position = BarricadeSystem.CAMERA_CENTER
	cam.enabled = true
	cam.make_current()


func _setup_inputs() -> void:
	_ensure_key("move_left", [KEY_A, KEY_LEFT])
	_ensure_key("move_right", [KEY_D, KEY_RIGHT])
	_ensure_key("move_up", [KEY_W, KEY_UP])
	_ensure_key("move_down", [KEY_S, KEY_DOWN])
	_ensure_key("sprint", [KEY_SHIFT])
	_ensure_key("fire", [KEY_J, MOUSE_BUTTON_LEFT], true)
	_ensure_key("reload", [KEY_R])
	_ensure_key("weapon_next", [KEY_E, KEY_PERIOD])
	_ensure_key("weapon_prev", [KEY_Q, KEY_COMMA])
	_ensure_key("pause", [KEY_ESCAPE])
	_ensure_key("radio_toggle", [KEY_T])
	for i in range(6):
		_ensure_key("weapon_%d" % (i + 1), [KEY_1 + i])
	_ensure_key("trap_bear", [KEY_B])
	_ensure_key("trap_wire", [KEY_V])
	_ensure_key("trap_mine", [KEY_M])
	_ensure_key("trap_cancel", [KEY_X])


func _setup_trap_grid() -> void:
	if get_node_or_null("TrapGrid") != null:
		return
	var grid: Node2D = load("res://scripts/world/trap_grid.gd").new()
	grid.name = "TrapGrid"
	add_child(grid)


func _ensure_key(action: String, codes: Array, mouse: bool = false) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	if InputMap.action_get_events(action).size() > 0:
		return
	for c in codes:
		if mouse and typeof(c) == TYPE_INT and c == MOUSE_BUTTON_LEFT:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			InputMap.action_add_event(action, ev)
		elif typeof(c) == TYPE_INT:
			var ev := InputEventKey.new()
			ev.physical_keycode = c
			InputMap.action_add_event(action, ev)


func _spawn_players() -> void:
	var scene: PackedScene = load("res://scenes/entities/player.tscn")
	var ids: Array = Net.connected_peer_ids()
	if ids.is_empty():
		ids = [1]
	var i := 0
	for pid in ids:
		var p: Node2D = scene.instantiate()
		p.name = str(pid)
		p.set("peer_id", int(pid))
		var spawns: Array = map_info.get("player_spawns", [BarricadeSystem.player_spawn(0), BarricadeSystem.player_spawn(1)])
		p.position = spawns[i % spawns.size()]
		players_root.add_child(p, true)
		if Net.has_peer(p):
			p.set_multiplayer_authority(int(pid))
		i += 1


func spawn_rescued_survivors() -> void:
	_spawn_survivors()


func _spawn_survivors() -> void:
	if survivors_root == null:
		return
	var scene: PackedScene = load("res://scenes/entities/survivor_npc.tscn")
	var existing: Dictionary = {}
	for child in survivors_root.get_children():
		existing[str(child.get("survivor_id"))] = child
	var follow_i := 0
	var leader_pos: Vector2 = BarricadeSystem.player_spawn(0)
	if players_root:
		for p in players_root.get_children():
			if p is Node2D:
				leader_pos = (p as Node2D).global_position
				break
	for s in GameState.survivors:
		if not s.get("alive", true):
			continue
		var sid := str(s.get("id"))
		if existing.has(sid):
			continue
		var post: String = str(s.get("post", ""))
		var n: Node2D = scene.instantiate()
		n.name = "Survivor_%s" % sid
		n.set("survivor_id", sid)
		n.set("post_id", post)
		n.set("follow_index", follow_i)
		var slot := SurvivorPosts.slot_by_id(post)
		if not slot.is_empty():
			n.position = slot.pos
			n.set("facing", float(slot.get("facing", -1.0)))
			n.set("home_pos", slot.pos)
		else:
			var face := -1.0
			n.position = SurvivorPosts.follow_target(leader_pos, follow_i, face)
			n.set("facing", face)
		survivors_root.add_child(n, true)
		if Net.has_peer(n):
			n.set_multiplayer_authority(1)
		follow_i += 1


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if pause_menu:
			pause_menu.visible = not pause_menu.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("radio_toggle"):
		RadioDirector.toggle()


func spawn_test_zombie(type_id: String = "standard", lane: int = 0, force_sprinter: bool = false) -> Node:
	return waves.spawn_one(type_id, lane, force_sprinter)


func _exit_tree() -> void:
	if GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.disconnect(_on_phase)


func _on_phase(name: String) -> void:
	if GameState.test_mode or not is_inside_tree():
		return
	match name:
		"prep":
			get_tree().change_scene_to_file("res://scenes/ui/prep.tscn")
		"scavenge":
			get_tree().change_scene_to_file("res://scenes/ui/scavenge_map.tscn")
		"survivor_setup":
			get_tree().change_scene_to_file("res://scenes/ui/survivor_setup.tscn")
		"location_select":
			get_tree().change_scene_to_file("res://scenes/ui/location_select.tscn")
		"game_over":
			get_tree().change_scene_to_file("res://scenes/ui/game_over.tscn")
