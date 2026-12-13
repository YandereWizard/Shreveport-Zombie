extends Node2D

var map_info: Dictionary = {}
var local_pause: bool = false
var sunrise_playing: bool = false
var sunrise_t: float = 0.0
const SUNRISE_DURATION := 2.6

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
	_retarget_spawners()
	if pause_menu and pause_menu.has_method("set_local_only"):
		pause_menu.set_local_only(true)
	if Net.is_server(self) or not Net.has_peer(self):
		_spawn_players()
		_spawn_survivors()
		if waves:
			waves.map_info = map_info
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
	if not GameState.night_survived_started.is_connected(_on_night_survived):
		GameState.night_survived_started.connect(_on_night_survived)
	_ensure_key("ui_accept", [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE])
	if GameState.night_survived_pending:
		_on_night_survived(GameState.night_index)


func _setup_camera() -> void:
	var cam: Camera2D = get_node_or_null("Camera2D")
	if cam == null:
		cam = ThreatCamera.new()
		cam.name = "Camera2D"
		add_child(cam)
	var loc: LocationData = Catalog.get_location(GameState.location_id) if Catalog else null
	var center := loc.resolved_camera_center() if loc else BarricadeSystem.CAMERA_CENTER
	if cam is ThreatCamera:
		(cam as ThreatCamera).apply_location_settings(str(GameState.location_id))
	else:
		cam.position = center
		var z := loc.resolved_camera_zoom() if loc else ThreatCamera.BASE_ZOOM
		cam.zoom = Vector2(z, z)
	cam.enabled = true
	cam.make_current()


func _setup_inputs() -> void:
	_ensure_key("move_left", [KEY_A, KEY_LEFT])
	_ensure_key("move_right", [KEY_D, KEY_RIGHT])
	_ensure_key("move_up", [KEY_W, KEY_UP])
	_ensure_key("move_down", [KEY_S, KEY_DOWN])
	_ensure_key("sprint", [KEY_SHIFT])
	_ensure_key("fire", [KEY_J, MOUSE_BUTTON_LEFT], true)
	_erase_action("reload")
	_ensure_key("weapon_next", [KEY_E, KEY_PERIOD])
	_ensure_key("weapon_prev", [KEY_Q, KEY_COMMA])
	_ensure_key("pause", [KEY_ESCAPE])
	_ensure_key("radio_toggle", [KEY_T])
	var weapon_keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, KEY_BRACKETLEFT, KEY_G]
	for i in range(weapon_keys.size()):
		_ensure_key("weapon_%d" % (i + 1), [weapon_keys[i]])
	_ensure_key("trap_bear", [KEY_B])
	_ensure_key("trap_wire", [KEY_V])
	_ensure_key("trap_mine", [KEY_M])
	_ensure_key("trap_cancel", [KEY_X])


func _retarget_spawners() -> void:
	## Join peers instantiate this scene independently of the host. Re-bind
	## MultiplayerSpawner paths so riot_police (same zombie.tscn, custom type_id)
	## replicates into Entities/Zombies instead of a stale default path.
	_bind_spawner("PlayerSpawner", NodePath("../Entities/Players"), "res://scenes/entities/player.tscn")
	_bind_spawner("ZombieSpawner", NodePath("../Entities/Zombies"), "res://scenes/entities/zombie.tscn")
	_bind_spawner("SurvivorSpawner", NodePath("../Entities/Survivors"), "res://scenes/entities/survivor_npc.tscn")


func _bind_spawner(node_name: String, path: NodePath, scene_path: String) -> void:
	var sp: MultiplayerSpawner = get_node_or_null(node_name) as MultiplayerSpawner
	if sp == null:
		return
	sp.spawn_path = path
	var found := false
	if sp.has_method("get_spawnable_scene_count") and sp.has_method("get_spawnable_scene"):
		for i in range(int(sp.get_spawnable_scene_count())):
			if str(sp.get_spawnable_scene(i)) == scene_path:
				found = true
				break
	else:
		found = true
	if not found and sp.has_method("add_spawnable_scene"):
		sp.add_spawnable_scene(scene_path)


func _setup_trap_grid() -> void:
	if get_node_or_null("TrapGrid") != null:
		return
	var grid: Node2D = load("res://scripts/world/trap_grid.gd").new()
	grid.name = "TrapGrid"
	add_child(grid)


func _erase_action(name: String) -> void:
	if InputMap.has_action(name):
		InputMap.erase_action(name)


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
	_spread_defender_crowd()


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
		var slot := SurvivorPosts.slot_by_id(post)
		if not slot.is_empty():
			n.set("follow_index", 0)
			n.position = slot.pos
			n.set("facing", float(slot.get("facing", -1.0)))
			n.set("home_pos", slot.pos)
		else:
			n.set("follow_index", follow_i)
			var face := -1.0
			n.position = SurvivorPosts.follow_target(leader_pos, follow_i, face)
			n.set("facing", face)
			follow_i += 1
		survivors_root.add_child(n, true)
		if Net.has_peer(n):
			n.set_multiplayer_authority(1)
	_spread_defender_crowd()


func _spread_defender_crowd() -> void:
	var nodes: Array = []
	if players_root:
		for p in players_root.get_children():
			if p is Node2D:
				nodes.append(p)
	if survivors_root:
		for child in survivors_root.get_children():
			if child is Node2D:
				nodes.append(child)
	if nodes.size() < 2:
		return
	var pts: Array = []
	for n in nodes:
		pts.append((n as Node2D).global_position)
	var spread: Array = SurvivorPosts.separate_crowd(pts, str(GameState.location_id))
	for i in range(mini(nodes.size(), spread.size())):
		var n: Node2D = nodes[i]
		n.global_position = spread[i]
		if str(n.get("post_id")) != "":
			n.set("home_pos", spread[i])


func _unhandled_input(event: InputEvent) -> void:
	if _night_survived_visible() and event.is_action_pressed("ui_accept"):
		confirm_night_survived_ui()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if pause_menu:
			pause_menu.visible = not pause_menu.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("radio_toggle"):
		RadioDirector.toggle()


func _process(delta: float) -> void:
	if sunrise_playing:
		_tick_sunrise(delta)


func spawn_test_zombie(type_id: String = "standard", lane: int = 0, force_sprinter: bool = false) -> Node:
	return waves.spawn_one(type_id, lane, force_sprinter)


func _exit_tree() -> void:
	if GameState.phase_changed.is_connected(_on_phase):
		GameState.phase_changed.disconnect(_on_phase)
	if GameState.night_survived_started.is_connected(_on_night_survived):
		GameState.night_survived_started.disconnect(_on_night_survived)


func _on_phase(name: String) -> void:
	if name != "night" and _night_survived_visible():
		var overlay := get_node_or_null("NightSurvivedOverlay") as CanvasLayer
		if overlay:
			overlay.visible = false
		sunrise_playing = false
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


func _on_night_survived(n: int) -> void:
	play_night_survived(n)


func play_night_survived(n: int = -1) -> void:
	var night_n := n if n >= 0 else GameState.night_index
	_ensure_sunrise_nodes()
	_ensure_survived_overlay(night_n)
	sunrise_playing = true
	sunrise_t = 0.0
	_tick_sunrise(0.0)
	var overlay := get_node_or_null("NightSurvivedOverlay") as CanvasLayer
	if overlay:
		overlay.visible = true


func confirm_night_survived_ui() -> void:
	if not _night_survived_visible():
		return
	sunrise_playing = false
	var overlay := get_node_or_null("NightSurvivedOverlay") as CanvasLayer
	if overlay:
		overlay.visible = false
	GameState.confirm_night_survived()


func _night_survived_visible() -> bool:
	var overlay := get_node_or_null("NightSurvivedOverlay") as CanvasLayer
	return overlay != null and overlay.visible


func is_night_survived_visible() -> bool:
	return _night_survived_visible()


func is_sunrise_playing() -> bool:
	return sunrise_playing or _night_survived_visible()


func get_continue_button() -> Button:
	return get_node_or_null("NightSurvivedOverlay/Root/ContinueButton") as Button


func _ensure_sunrise_nodes() -> void:
	if world == null:
		return
	if world.get_node_or_null("Sun") == null:
		var sun := Sprite2D.new()
		sun.name = "Sun"
		sun.centered = true
		sun.texture = _sun_texture()
		sun.z_index = MapDepth.FAR_HORIZON
		sun.position = Vector2(BarricadeSystem.BARRICADE_X - 80.0, BarricadeSystem.PLAYABLE_TOP + 140.0)
		sun.modulate = Color(1.0, 0.72, 0.28, 1.0)
		world.add_child(sun)
	if world.get_node_or_null("DawnGlow") == null:
		var glow := ColorRect.new()
		glow.name = "DawnGlow"
		glow.size = Vector2(BarricadeSystem.PLAYFIELD_WIDTH + 480.0, 220.0)
		glow.position = Vector2(-240.0, BarricadeSystem.PLAYABLE_TOP - 40.0)
		glow.color = Color(0.95, 0.45, 0.22, 0.0)
		glow.z_index = MapDepth.FAR_HORIZON
		world.add_child(glow)


func _sun_texture() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(32, 32)
	for y in range(64):
		for x in range(64):
			var d := Vector2(x, y).distance_to(c)
			if d <= 14.0:
				img.set_pixel(x, y, Color(1.0, 0.92, 0.45, 1.0))
			elif d <= 22.0:
				var a := clampf(1.0 - (d - 14.0) / 8.0, 0.0, 1.0) * 0.55
				img.set_pixel(x, y, Color(1.0, 0.62, 0.22, a))
			elif d <= 30.0:
				var a2 := clampf(1.0 - (d - 22.0) / 8.0, 0.0, 1.0) * 0.22
				img.set_pixel(x, y, Color(1.0, 0.45, 0.28, a2))
	return ImageTexture.create_from_image(img)


func _ensure_survived_overlay(night_n: int) -> void:
	var layer := get_node_or_null("NightSurvivedOverlay") as CanvasLayer
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "NightSurvivedOverlay"
		layer.layer = 40
		add_child(layer)
		var root := Control.new()
		root.name = "Root"
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_STOP
		layer.add_child(root)
		var dim := ColorRect.new()
		dim.name = "Dim"
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(0.04, 0.03, 0.04, 0.42)
		dim.mouse_filter = Control.MOUSE_FILTER_STOP
		root.add_child(dim)
		var banner := ThemeUtil.label(root, "NIGHT SURVIVED", Vector2(360, 210), 42, ThemeUtil.AMBER)
		banner.name = "Banner"
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.size = Vector2(560, 56)
		var sub := ThemeUtil.label(root, "Night %d cleared" % night_n, Vector2(360, 270), 20, ThemeUtil.TEXT)
		sub.name = "NightNumber"
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.size = Vector2(560, 32)
		var btn := ThemeUtil.button(root, "CONTINUE", Vector2(500, 360), Vector2(280, 52))
		btn.name = "ContinueButton"
		btn.pressed.connect(confirm_night_survived_ui)
	var num: Label = layer.get_node_or_null("Root/NightNumber") as Label
	if num:
		num.text = "Night %d cleared" % night_n
	layer.visible = true


func _tick_sunrise(delta: float) -> void:
	sunrise_t = minf(sunrise_t + delta, SUNRISE_DURATION)
	var u := clampf(sunrise_t / SUNRISE_DURATION, 0.0, 1.0)
	## Ease out so the sun pops over the horizon then hangs.
	var e := 1.0 - pow(1.0 - u, 2.2)
	var sun: Sprite2D = null
	if world:
		sun = world.get_node_or_null("Sun") as Sprite2D
	if sun:
		var start_y := BarricadeSystem.PLAYABLE_TOP + 150.0
		var end_y := BarricadeSystem.PLAYABLE_TOP - 70.0
		sun.position = Vector2(BarricadeSystem.BARRICADE_X - 90.0, lerpf(start_y, end_y, e))
		sun.modulate = Color(1.0, lerpf(0.55, 0.92, e), lerpf(0.18, 0.42, e), 1.0)
		sun.scale = Vector2(lerpf(0.7, 1.25, e), lerpf(0.7, 1.25, e))
		sun.visible = true
	var glow: ColorRect = null
	if world:
		glow = world.get_node_or_null("DawnGlow") as ColorRect
	if glow:
		glow.color = Color(0.95, 0.42, 0.22, lerpf(0.0, 0.38, e)).lerp(Color(1.0, 0.72, 0.38, 0.32), e)
		glow.visible = true
	var sky: CanvasItem = null
	if world:
		sky = world.get_node_or_null("Sky") as CanvasItem
	if sky:
		sky.modulate = Color(0.78, 0.76, 0.82).lerp(Color(1.0, 0.78, 0.55), e)
	var mod: CanvasModulate = null
	if world:
		mod = world.get_node_or_null("NightModulate") as CanvasModulate
	if mod:
		mod.color = Color(0.50, 0.48, 0.56).lerp(Color(1.0, 0.86, 0.70), e)
	## Sunrise finishes visually but does NOT auto-advance — Continue required.
	if u >= 1.0:
		sunrise_playing = false
