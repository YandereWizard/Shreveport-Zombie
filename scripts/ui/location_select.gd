extends Control


func _ready() -> void:
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "THREE NIGHTS. NOW PICK WHERE YOU RUN.", Vector2(24, 20), 22, ThemeUtil.AMBER)
	ThemeUtil.label(self, "The Highland porch held. Barely. Choose the next hole in the map.", Vector2(24, 50), 13, ThemeUtil.DIM)
	var w := 236.0
	var gap := 12.0
	var x0 := 16.0
	var h := 600.0
	var y := 88.0
	_card("residential", Vector2(x0, y), Vector2(w, h), "RESIDENTIAL HOUSE", "Airline Dr. open yard below the chain-link.\nSix breakable barricade segments.\nHold the generous right-side porch behind the illustrated wall.")
	_card("farm", Vector2(x0 + (w + gap), y), Vector2(w, h), "RURAL FARM", "Caddo Parish pasture at dusk.\nHay bales, tractor tires, split-rail posts.\nSix breakable bays. Shoot over the wall.")
	_card("casino", Vector2(x0 + 2.0 * (w + gap), y), Vector2(w, h), "RIVERFRONT CASINO", "Eye-level valet driveway on the Red River.\nSix breakable barricade bays at the porte-cochère.")
	_card("commercial", Vector2(x0 + 3.0 * (w + gap), y), Vector2(w, h), "SMALL COMMERCIAL", "Line Avenue storefront.\nFront lot (upper) and alley (lower) — two 6-segment walls.")
	_card("test_lanes", Vector2(x0 + 4.0 * (w + gap), y), Vector2(w, h), "TEST LANES", "Debug dual-approach yard.\nZombies walk in from BOTH sides.\nHold the center between two walls.")


func _card(id: String, pos: Vector2, size: Vector2, title: String, body: String) -> void:
	var p := ThemeUtil.panel(self, "Card_%s" % id, pos, size)
	ThemeUtil.label(p, title, Vector2(16, 16), 16, ThemeUtil.AMBER)
	var lab := ThemeUtil.label(p, body, Vector2(16, 64), 13, ThemeUtil.TEXT)
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size = Vector2(size.x - 36.0, 180)
	lab.size = Vector2(size.x - 36.0, 180)
	lab.clip_text = true
	var loc: LocationData = Catalog.get_location(id)
	ThemeUtil.label(p, "Barricades: %s" % ", ".join(loc.barricade_ids), Vector2(16, size.y - 180.0), 12, ThemeUtil.DIM)
	var lane := loc.defense_lane_body_widths if loc else 0.0
	ThemeUtil.label(p, "Lane: %.1f body widths" % lane, Vector2(16, size.y - 152.0), 12, ThemeUtil.DIM)
	var btn := ThemeUtil.button(p, "Go there", Vector2(16, size.y - 88.0), Vector2(size.x - 40.0, 44))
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
