extends Control

## Weapon progression (Bloons-style branching trees). Career XP buys path nodes.


func _ready() -> void:
	ThemeUtil.paint_root(self)
	var title := ThemeUtil.label(self, "UNLOCKS", Vector2(80, 28), 42, ThemeUtil.AMBER)
	title.name = "TitleLabel"
	var xp := ThemeUtil.label(self, "", Vector2(80, 78), 18, ThemeUtil.TEXT)
	xp.name = "XpLabel"
	var back := ThemeUtil.button(self, "Back", Vector2(80, 640), Vector2(200, 44))
	back.name = "BackButton"
	back.pressed.connect(_on_back)
	_build_tree()
	_refresh()
	if not GameState.progression_changed.is_connected(_refresh):
		GameState.progression_changed.connect(_refresh)
	if not GameState.weapon_upgrades_changed.is_connected(_refresh):
		GameState.weapon_upgrades_changed.connect(_refresh)


func _build_tree() -> void:
	var root := Control.new()
	root.name = "WeaponTreePanel"
	root.position = Vector2(80, 110)
	root.size = Vector2(1120, 510)
	add_child(root)
	var tree: Dictionary = WeaponProgression.tree_for("double_barrel")
	var header := ThemeUtil.label(
		root,
		"%s  —  %s" % [str(tree.get("display_name", "Double-Barrel")), str(tree.get("flavor", ""))],
		Vector2(0, 0),
		20,
		ThemeUtil.AMBER
	)
	header.name = "TreeHeader"
	var paths: Array = tree.get("paths", [])
	var col_w := 360
	for i in range(paths.size()):
		var path: Dictionary = paths[i]
		var panel := ThemeUtil.panel(root, "Path_%s" % str(path.get("id", i)), Vector2(i * col_w, 40), Vector2(340, 450))
		ThemeUtil.label(panel, str(path.get("name", "Path")), Vector2(14, 10), 18, ThemeUtil.AMBER)
		var blurb := ThemeUtil.label(panel, str(path.get("blurb", "")), Vector2(14, 36), 13, ThemeUtil.DIM)
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blurb.size = Vector2(310, 40)
		var nodes: Array = path.get("nodes", [])
		for j in range(nodes.size()):
			var node: Dictionary = nodes[j]
			var nid := str(node.get("id", ""))
			var y := 86 + j * 112
			var box := ThemeUtil.panel(panel, "Node_%s" % nid, Vector2(12, y), Vector2(316, 104))
			ThemeUtil.label(box, "T%d  %s" % [int(node.get("tier", 1)), str(node.get("name", nid))], Vector2(10, 6), 15, ThemeUtil.TEXT)
			var desc := ThemeUtil.label(box, str(node.get("desc", "")), Vector2(10, 28), 12, ThemeUtil.DIM)
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.size = Vector2(296, 40)
			var buy := ThemeUtil.button(box, "BUY  %d XP" % int(node.get("cost", 0)), Vector2(10, 70), Vector2(160, 26))
			buy.name = "UpgradeBuy_%s" % nid
			buy.add_theme_font_size_override("font_size", 12)
			buy.pressed.connect(_on_buy.bind("double_barrel", nid))


func _on_buy(weapon_id: String, node_id: String) -> void:
	GameState.purchase_upgrade(weapon_id, node_id)
	_refresh()


func _refresh() -> void:
	var xp: Label = get_node_or_null("XpLabel")
	if xp:
		xp.text = "Career XP  %d" % GameState.xp_total
	var tree: Dictionary = WeaponProgression.tree_for("double_barrel")
	for path in tree.get("paths", []):
		for node in path.get("nodes", []):
			var nid := str(node.get("id", ""))
			var btn: Button = find_child("UpgradeBuy_%s" % nid, true, false)
			if btn == null:
				continue
			var check := WeaponProgression.can_buy("double_barrel", nid, GameState.purchased_upgrades, GameState.xp_total)
			var owned := GameState.has_upgrade("double_barrel", nid)
			if owned:
				btn.text = "OWNED"
				btn.disabled = true
			elif bool(check.get("ok", false)):
				btn.text = "BUY  %d XP" % int(node.get("cost", 0))
				btn.disabled = false
			else:
				var reason := str(check.get("reason", ""))
				if reason == "xp":
					btn.text = "NEED  %d XP" % int(node.get("cost", 0))
				elif reason == "exclusive":
					btn.text = "LOCKED  (other ammo)"
				elif reason == "prereq":
					btn.text = "LOCKED  (path)"
				elif reason in ["t3_cap", "crosspath"]:
					btn.text = "LOCKED  (crosspath)"
				else:
					btn.text = "LOCKED"
				btn.disabled = true


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
