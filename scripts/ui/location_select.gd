extends Control


func _ready() -> void:
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "THREE NIGHTS. NOW PICK WHERE YOU RUN.", Vector2(48, 36), 26, ThemeUtil.AMBER)
	ThemeUtil.label(self, "The Highland porch held. Barely. Choose the next hole in the map.", Vector2(48, 80), 15, ThemeUtil.DIM)
	_card("residential", Vector2(80, 160), "RESIDENTIAL HOUSE", "Six breakable barricade segments from the left.\nHold the right-side porch behind the illustrated wall.\nYou can see them coming.")
	_card("commercial", Vector2(660, 160), "SMALL COMMERCIAL PROPERTY", "Line Avenue storefront.\nFront lot (upper) and alley (lower) — two 6-segment walls.\nHarder night.")


func _card(id: String, pos: Vector2, title: String, body: String) -> void:
	var p := ThemeUtil.panel(self, "Card_%s" % id, pos, Vector2(520, 380))
	ThemeUtil.label(p, title, Vector2(24, 24), 20, ThemeUtil.AMBER)
	var lab := ThemeUtil.label(p, body, Vector2(24, 80), 15, ThemeUtil.TEXT)
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size = Vector2(460, 140)
	lab.size = Vector2(460, 140)
	lab.clip_text = true
	var loc: LocationData = Catalog.get_location(id)
	ThemeUtil.label(p, "Barricades: %s" % ", ".join(loc.barricade_ids), Vector2(24, 250), 14, ThemeUtil.DIM)
	var btn := ThemeUtil.button(p, "Go there", Vector2(24, 300), Vector2(220, 44))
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
