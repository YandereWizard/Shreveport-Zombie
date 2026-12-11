extends Control


func _ready() -> void:
	ThemeUtil.paint_root(self)
	var title := "BOTH DOWN" if GameState.game_over_reason == "all_downed" else "RUN OVER"
	ThemeUtil.label(self, title, Vector2(80, 180), 36, ThemeUtil.DANGER)
	ThemeUtil.label(self, "The porch is quiet. Shreveport isn't.", Vector2(80, 240), 16, ThemeUtil.DIM)
	var again := ThemeUtil.button(self, "Return to Main Menu", Vector2(80, 320), Vector2(280, 48))
	again.pressed.connect(func():
		Net.leave()
		GameState.reset_to_menu()
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
	)
