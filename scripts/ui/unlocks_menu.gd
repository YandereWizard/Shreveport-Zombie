extends Control

## Placeholder unlocks screen. No items or rewards yet.


func _ready() -> void:
	ThemeUtil.paint_root(self)
	var title := ThemeUtil.label(self, "UNLOCKS", Vector2(80, 70), 42, ThemeUtil.AMBER)
	title.name = "TitleLabel"
	var back := ThemeUtil.button(self, "Back", Vector2(80, 160), Vector2(200, 44))
	back.name = "BackButton"
	back.pressed.connect(_on_back)


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
