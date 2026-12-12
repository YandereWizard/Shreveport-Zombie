extends Control

## Career XP spends into Bloons-style weapon trees. Mosin-Nagant is the first
## branching gun: Heavy Ball (AP / overpen) vs Infantry Drill (bolt / clip / bayonet).


func _ready() -> void:
	ThemeUtil.paint_root(self)
	var title := ThemeUtil.label(self, "UNLOCKS", Vector2(80, 70), 42, ThemeUtil.AMBER)
	title.name = "TitleLabel"
	var xp := ThemeUtil.label(self, _xp_text(), Vector2(80, 122), 18, ThemeUtil.TEXT)
	xp.name = "XpLabel"
	var flavor := ThemeUtil.label(
		self,
		"Spend survival XP on a path. Taking the third tier on one path caps the other at two.",
		Vector2(80, 150),
		14,
		ThemeUtil.DIM
	)
	flavor.name = "FlavorLabel"
	flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flavor.size = Vector2(720, 36)
	_build_mosin_tree()
	var back := ThemeUtil.button(self, "Back", Vector2(80, 640), Vector2(200, 44))
	back.name = "BackButton"
	back.pressed.connect(_on_back)
	GameState.progression_changed.connect(_refresh)


func _xp_text() -> String:
	return "XP  %d" % GameState.xp_total


func _build_mosin_tree() -> void:
	var tree: Dictionary = WeaponUpgrades.tree_for("mosin_nagant")
	var root := Control.new()
	root.name = "UpgradeTree"
	root.position = Vector2(80, 196)
	root.size = Vector2(1120, 420)
	add_child(root)
	var header := ThemeUtil.label(root, "MOSIN-NAGANT  —  iron sights, bolt-action", Vector2(0, 0), 20, ThemeUtil.AMBER)
	header.name = "MosinHeader"
	var sub := ThemeUtil.label(root, str(tree.get("flavor", "")), Vector2(0, 28), 14, ThemeUtil.DIM)
	sub.name = "MosinFlavor"
	var paths: Dictionary = tree.get("paths", {})
	var col := 0
	for path_id in [WeaponUpgrades.PATH_HEAVY, WeaponUpgrades.PATH_DRILL]:
		var spec: Dictionary = paths.get(path_id, {})
		var panel := ThemeUtil.panel(root, "Path_%s" % path_id, Vector2(float(col) * 460.0, 64), Vector2(440, 330))
		ThemeUtil.label(panel, str(spec.get("name", path_id)).to_upper(), Vector2(16, 12), 18, ThemeUtil.AMBER)
		var path_flavor := ThemeUtil.label(panel, str(spec.get("flavor", "")), Vector2(16, 40), 13, ThemeUtil.DIM)
		path_flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		path_flavor.size = Vector2(408, 36)
		var tiers: Array = spec.get("tiers", [])
		for i in range(tiers.size()):
			var t: Dictionary = tiers[i]
			var y := 86 + i * 58
			var row := ThemeUtil.label(
				panel,
				"T%d  %s  —  %d XP" % [i + 1, str(t.get("name", "")), int(t.get("cost", 0))],
				Vector2(16, y),
				14,
				ThemeUtil.TEXT
			)
			row.name = "TierLabel_%s_%d" % [path_id, i + 1]
			var blurb := ThemeUtil.label(panel, str(t.get("blurb", "")), Vector2(16, y + 20), 12, ThemeUtil.DIM)
			blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			blurb.size = Vector2(280, 32)
		var buy := ThemeUtil.button(panel, "Buy next", Vector2(16, 270), Vector2(200, 40))
		buy.name = "Buy_%s_%s" % ["mosin_nagant", path_id]
		var captured := str(path_id)
		buy.pressed.connect(func(): _buy("mosin_nagant", captured))
		col += 1
	_refresh()


func _buy(weapon_id: String, path: String) -> void:
	GameState.buy_weapon_upgrade(weapon_id, path)
	_refresh()


func _refresh() -> void:
	var xp: Label = get_node_or_null("XpLabel")
	if xp:
		xp.text = _xp_text()
	var ranks := GameState.weapon_upgrade_ranks("mosin_nagant")
	for path_id in [WeaponUpgrades.PATH_HEAVY, WeaponUpgrades.PATH_DRILL]:
		var buy: Button = find_child("Buy_mosin_nagant_%s" % path_id, true, false)
		if buy == null:
			continue
		var rank: int = int(ranks.get(path_id, 0))
		var gate := WeaponUpgrades.can_buy(GameState.weapon_upgrades, "mosin_nagant", path_id, GameState.xp_total)
		if rank >= WeaponUpgrades.TIERS:
			buy.text = "MAXED"
			buy.disabled = true
		elif not bool(gate.get("ok", false)):
			buy.text = str(gate.get("reason", "locked")).replace("_", " ").to_upper()
			buy.disabled = true
		else:
			buy.text = "BUY T%d  (%d XP)" % [int(gate.get("tier", rank + 1)), int(gate.get("cost", 0))]
			buy.disabled = false


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
