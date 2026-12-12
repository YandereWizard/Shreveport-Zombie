extends Control


func _ready() -> void:
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "THREE NIGHTS. NOW PICK WHERE YOU RUN.", Vector2(32, 28), 24, ThemeUtil.AMBER)
	ThemeUtil.label(self, "The Highland porch held. Barely. Choose the next hole in the map.", Vector2(32, 64), 14, ThemeUtil.DIM)
	_card("residential", Vector2(24, 120), "RESIDENTIAL HOUSE", "Six breakable barricade segments from the left.\nHold the right-side porch behind the illustrated wall.")
	_card("casino", Vector2(444, 120), "RIVERFRONT CASINO", "Bright neon and brass on the Red River.\nSix slot-machine bays. Hits spin the reels — no coin burst.")
	_card("commercial", Vector2(864, 120), "SMALL COMMERCIAL", "Line Avenue storefront.\nFront lot and alley — two 6-segment walls.")


func _card(id: String, pos: Vector2, title: String, body: String) -> void:
	var p := ThemeUtil.panel(self, "Card_%s" % id, pos, Vector2(392, 520))
	ThemeUtil.label(p, title, Vector2(18, 20), 18, ThemeUtil.AMBER)
	var lab := ThemeUtil.label(p, body, Vector2(18, 72), 14, ThemeUtil.TEXT)
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size = Vector2(356, 160)
	lab.size = Vector2(356, 160)
	lab.clip_text = true
	var loc: LocationData = Catalog.get_location(id)
	ThemeUtil.label(p, "Barricades: %s" % ", ".join(loc.barricade_ids), Vector2(18, 280), 13, ThemeUtil.DIM)
	var lane := loc.defense_lane_body_widths if loc else 0.0
	ThemeUtil.label(p, "Lane: %.1f body widths" % lane, Vector2(18, 308), 13, ThemeUtil.DIM)
	var btn := ThemeUtil.button(p, "Go there", Vector2(18, 420), Vector2(200, 44))
	btn.name = "Select_%s" % id
	btn.pressed.connect(func(): _select(id))


func _select(id: String) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_select", id)
	else:
		_rpc_select(id)


@rpc("any_peer", "call_local", "reliable")
func _rpc_select(id: String) -> void:
	GameState.select_location(id)
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/ui/scavenge_map.tscn")
