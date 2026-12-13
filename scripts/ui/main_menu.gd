extends Control

var ip_edit: LineEdit
var port_edit: LineEdit
var status: Label


func _ready() -> void:
	GameState.reset_to_menu()
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "SHREVEPORT", Vector2(80, 70), 42, ThemeUtil.AMBER)
	ThemeUtil.label(self, "ZOMBIE SURVIVAL", Vector2(80, 118), 28, Color(0.72, 0.3, 0.18))
	ThemeUtil.label(self, "Highland blocks. Direct IP. Two survivors. One porch.", Vector2(80, 168), 16, ThemeUtil.DIM)
	ThemeUtil.label(self, "Host a game, then the second player joins by IP. Solo host can start from the lobby.", Vector2(80, 194), 14, ThemeUtil.DIM)
	var host_btn := ThemeUtil.button(self, "Host Game", Vector2(80, 250), Vector2(280, 44))
	host_btn.pressed.connect(_on_host)
	host_btn.name = "HostButton"
	ThemeUtil.label(self, "Join IP", Vector2(80, 316), 14, ThemeUtil.DIM)
	ip_edit = ThemeUtil.line_edit(self, "127.0.0.1", Vector2(80, 338), Vector2(180, 32))
	ip_edit.name = "IpEdit"
	ThemeUtil.label(self, "Port", Vector2(280, 316), 14, ThemeUtil.DIM)
	port_edit = ThemeUtil.line_edit(self, str(Net.DEFAULT_PORT), Vector2(280, 338), Vector2(80, 32))
	port_edit.name = "PortEdit"
	var join_btn := ThemeUtil.button(self, "Join Game", Vector2(80, 384), Vector2(280, 44))
	join_btn.pressed.connect(_on_join)
	join_btn.name = "JoinButton"
	var set_btn := ThemeUtil.button(self, "Settings", Vector2(80, 444), Vector2(280, 40))
	set_btn.pressed.connect(_on_settings)
	set_btn.name = "SettingsButton"
	var unlocks_btn := ThemeUtil.button(self, "Unlocks", Vector2(80, 496), Vector2(280, 40))
	unlocks_btn.pressed.connect(_on_unlocks)
	unlocks_btn.name = "UnlocksButton"
	var quit_btn := ThemeUtil.button(self, "Exit", Vector2(80, 548), Vector2(280, 40))
	quit_btn.pressed.connect(func(): get_tree().quit())
	quit_btn.name = "ExitButton"
	status = ThemeUtil.label(self, "", Vector2(80, 608), 14, ThemeUtil.DANGER)
	status.name = "StatusLabel"
	_sandbox_maps()
	ThemeUtil.label(self, "A/D move  •  Shift sprint  •  mouse aim  •  click/J fire  •  R reload  •  1 pistol / 2 hunting rifle  •  Q/E cycle  •  T radio  •  Esc pause", Vector2(80, 660), 13, ThemeUtil.DIM)
	var flavor := ThemeUtil.panel(self, "Flavor", Vector2(720, 220), Vector2(480, 320))
	ThemeUtil.label(flavor, "Caddo Parish, after the sirens.", Vector2(20, 18), 16, ThemeUtil.AMBER)
	ThemeUtil.label(flavor, "The Convict — just released, pager still\nbeeping for a ride that isn't coming.", Vector2(20, 60), 15, ThemeUtil.TEXT)
	ThemeUtil.label(flavor, "Big Mike — this is his street. He intends\nto keep the porch, or die loud trying.", Vector2(20, 130), 15, ThemeUtil.TEXT)
	ThemeUtil.label(flavor, "If one of you goes down, the other can\nfinish the night. Both down — that's it.", Vector2(20, 210), 15, ThemeUtil.DIM)
	Net.connection_failed.connect(func(): status.text = Net.last_error)
	Net.connected_to_host.connect(func(): _go_lobby())


func _on_host() -> void:
	var port := int(port_edit.text)
	var err := Net.host_game(port)
	if err != OK:
		status.text = Net.last_error
		return
	_go_lobby()


func _on_join() -> void:
	var err := Net.join_game(ip_edit.text.strip_edges(), int(port_edit.text))
	if err != OK:
		status.text = Net.last_error


func _on_settings() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/settings.tscn")


func _on_unlocks() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/unlocks.tscn")


func _sandbox_maps() -> void:
	var ids: PackedStringArray = Catalog.sandbox_location_ids() if Catalog else PackedStringArray()
	if ids.is_empty():
		return
	ThemeUtil.label(self, "SANDBOX MAPS", Vector2(720, 548), 13, ThemeUtil.AMBER)
	var x := 720.0
	for id in ids:
		var loc: LocationData = Catalog.get_location(id)
		var title := loc.display_name if loc else id
		var btn := ThemeUtil.button(self, title, Vector2(x, 572), Vector2(220, 40))
		btn.name = "Sandbox_%s" % id
		var captured := id
		btn.pressed.connect(func(): _start_sandbox(captured))
		x += 236.0


func _start_sandbox(id: String) -> void:
	if not GameState.launch_sandbox(id):
		status.text = "Unknown sandbox map"
		return
	get_tree().change_scene_to_file("res://scenes/world/night_defense.tscn")


func _go_lobby() -> void:
	GameState.begin_lobby()
	get_tree().change_scene_to_file("res://scenes/ui/lobby.tscn")
