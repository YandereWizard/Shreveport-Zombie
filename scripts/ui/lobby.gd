extends Control

var list_box: VBoxContainer
var start_btn: Button
var ready_btn: Button
var convict_btn: Button
var mike_btn: Button
var status: Label


func _ready() -> void:
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "SAFEHOUSE LOBBY", Vector2(70, 40), 28, ThemeUtil.AMBER)
	ThemeUtil.label(self, "Pick a survivor. Ready up. Host starts the night.", Vector2(70, 80), 15, ThemeUtil.DIM)
	var panel := ThemeUtil.panel(self, "PlayersPanel", Vector2(70, 130), Vector2(520, 280))
	list_box = VBoxContainer.new()
	list_box.name = "PlayerList"
	list_box.position = Vector2(16, 16)
	panel.add_child(list_box)
	convict_btn = ThemeUtil.button(self, "The Convict", Vector2(70, 430), Vector2(240, 44))
	convict_btn.name = "ConvictButton"
	convict_btn.pressed.connect(func(): Net.set_local_character("convict"))
	mike_btn = ThemeUtil.button(self, "Big Mike", Vector2(330, 430), Vector2(240, 44))
	mike_btn.name = "BigMikeButton"
	mike_btn.pressed.connect(func(): Net.set_local_character("big_mike"))
	ready_btn = ThemeUtil.button(self, "Ready", Vector2(70, 490), Vector2(240, 44))
	ready_btn.name = "ReadyButton"
	ready_btn.pressed.connect(func(): Net.set_local_ready(not Net.local_ready); _refresh())
	start_btn = ThemeUtil.button(self, "Start Night (Host)", Vector2(330, 490), Vector2(240, 44))
	start_btn.name = "StartButton"
	start_btn.pressed.connect(_on_start)
	var back := ThemeUtil.button(self, "Leave", Vector2(70, 550), Vector2(160, 36))
	back.pressed.connect(_leave)
	status = ThemeUtil.label(self, "", Vector2(70, 600), 14, ThemeUtil.DIM)
	status.name = "LobbyStatus"
	var bio := ThemeUtil.panel(self, "Bio", Vector2(640, 130), Vector2(560, 380))
	ThemeUtil.label(bio, "THE CONVICT", Vector2(20, 16), 18, ThemeUtil.AMBER)
	ThemeUtil.label(bio, Catalog.get_character("convict").bio, Vector2(20, 48), 14, ThemeUtil.TEXT)
	ThemeUtil.label(bio, "BIG MIKE", Vector2(20, 140), 18, Color(0.72, 0.3, 0.2))
	ThemeUtil.label(bio, Catalog.get_character("big_mike").bio, Vector2(20, 172), 14, ThemeUtil.TEXT)
	ThemeUtil.label(bio, "Pager beeps are Convict-only. Mike talks at the porch.", Vector2(20, 280), 13, ThemeUtil.DIM)
	Net.player_list_changed.connect(_refresh)
	if not Net.is_host():
		Net.connected_to_host.connect(_refresh)
	_refresh()


func _refresh() -> void:
	for c in list_box.get_children():
		c.queue_free()
	for id in Net.connected_peer_ids():
		var p: Dictionary = Net.players[id]
		var row := Label.new()
		var ready_s := "READY" if p.get("ready", false) else "…"
		row.text = "%s   [%s]   %s" % [p.get("name", id), p.get("character", "?"), ready_s]
		row.add_theme_font_size_override("font_size", 16)
		row.add_theme_color_override("font_color", ThemeUtil.TEXT)
		list_box.add_child(row)
	ready_btn.text = "Unready" if Net.local_ready else "Ready"
	start_btn.visible = Net.is_host() or not Net.in_session
	status.text = "Host: %s:%d    You: %s" % ["0.0.0.0" if Net.is_host() else Net.intended_ip, Net.intended_port, Net.local_character]


func _on_start() -> void:
	if Net.in_session and not Net.is_host():
		return
	rpc_start()


func rpc_start() -> void:
	if Net.has_peer(self):
		rpc("_rpc_begin_game")
	else:
		_rpc_begin_game()


@rpc("authority", "call_local", "reliable")
func _rpc_begin_game() -> void:
	GameState.reset_run_economy()
	for id in Net.players.keys():
		GameState.ensure_player(int(id), str(Net.players[id].get("character", "convict")))
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/world/night_defense.tscn")


func _leave() -> void:
	Net.leave()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
