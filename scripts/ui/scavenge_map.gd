extends Control

var budget_label: Label
var result_label: Label
var duration: float = 30.0


func _ready() -> void:
	GameState.begin_scavenge()
	ThemeUtil.paint_root(self, "res://assets/sprites/ui/scavenge_map.png")
	ThemeUtil.label(self, "DAYLIGHT — NEIGHBORHOOD MAP", Vector2(48, 24), 26, ThemeUtil.AMBER)
	ThemeUtil.label(self, "Pick a building. Time is shared. No one has to stay behind.", Vector2(48, 62), 14, ThemeUtil.DIM)
	budget_label = ThemeUtil.label(self, "", Vector2(48, 90), 16, ThemeUtil.TEXT)
	budget_label.name = "BudgetLabel"
	result_label = ThemeUtil.label(self, "", Vector2(48, 560), 15, Color(0.8, 0.75, 0.55))
	result_label.name = "ResultLabel"
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.size = Vector2(700, 80)
	_draw_buildings()
	ThemeUtil.label(self, "Search duration", Vector2(900, 90), 14, ThemeUtil.DIM)
	var d15 := ThemeUtil.button(self, "15s", Vector2(900, 118), Vector2(80, 32))
	d15.pressed.connect(func(): duration = 15)
	var d30 := ThemeUtil.button(self, "30s", Vector2(990, 118), Vector2(80, 32))
	d30.pressed.connect(func(): duration = 30)
	var d45 := ThemeUtil.button(self, "45s", Vector2(1080, 118), Vector2(80, 32))
	d45.pressed.connect(func(): duration = 45)
	var back := ThemeUtil.button(self, "Return to Prep", Vector2(900, 640), Vector2(240, 40))
	back.name = "BackPrepButton"
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/ui/prep.tscn"))
	GameState.loot_awarded.connect(_on_loot)
	GameState.inventory_changed.connect(_refresh)
	_refresh()


func _draw_buildings() -> void:
	for item in Catalog.buildings.values():
		var b: BuildingData = item
		var btn := ThemeUtil.button(self, b.display_name, b.map_position, Vector2(260, 56))
		btn.name = "Building_%s" % b.id
		btn.tooltip_text = "%s\nDanger %d/4" % [b.flavor, b.danger_rating]
		var id: String = b.id
		btn.pressed.connect(func(): _search(id))
		ThemeUtil.label(self, "D%d" % b.danger_rating, b.map_position + Vector2(220, -18), 12, ThemeUtil.DANGER)


func _search(id: String) -> void:
	GameState.request_search(id, duration)
	_refresh()


func _on_loot(loot: Dictionary) -> void:
	var bits: Array = []
	for k in loot.keys():
		if k in ["weapons", "survivor", "building", "duration"]:
			continue
		if int(loot[k]) > 0:
			bits.append("%s +%d" % [k, int(loot[k])])
	for w in loot.get("weapons", []):
		bits.append("weapon: %s" % w)
	if str(loot.get("survivor", "")) != "":
		bits.append("found survivor: %s" % loot.survivor)
	result_label.text = "Search complete — " + ", ".join(bits)
	_refresh()


func _refresh() -> void:
	budget_label.text = "Shared search budget: %ds  •  duration %ds  •  materials %d  •  meds %d" % [
		int(GameState.search_budget), int(duration),
		int(GameState.shared_inventory.get("materials", 0)),
		int(GameState.shared_inventory.get("meds", 0)),
	]
