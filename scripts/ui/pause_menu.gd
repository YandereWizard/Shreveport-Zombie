extends CanvasLayer

## Local UI only. Never sets get_tree().paused.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	ThemeUtil.label(root, "PAUSED  (local only — the night does not wait)", Vector2(360, 160), 20, ThemeUtil.AMBER)
	var resume := ThemeUtil.button(root, "Resume", Vector2(500, 230), Vector2(280, 44))
	resume.name = "ResumeButton"
	resume.pressed.connect(func(): visible = false)
	var settings := ThemeUtil.button(root, "Settings", Vector2(500, 290), Vector2(280, 44))
	settings.name = "SettingsButton"
	settings.pressed.connect(_open_settings)
	var menu := ThemeUtil.button(root, "Return to Main Menu", Vector2(500, 350), Vector2(280, 44))
	menu.name = "MainMenuButton"
	menu.pressed.connect(_to_menu)


func set_local_only(_v: bool) -> void:
	pass


func is_tree_paused() -> bool:
	return get_tree().paused


func _open_settings() -> void:
	var scn: PackedScene = load("res://scenes/ui/settings.tscn")
	var n = scn.instantiate()
	n.from_pause = true
	add_child(n)


func _to_menu() -> void:
	visible = false
	Net.leave()
	GameState.reset_to_menu()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
