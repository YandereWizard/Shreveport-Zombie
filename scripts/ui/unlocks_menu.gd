extends Control

## Career Unlocks: Bloons-style branching trees. Crossbow is the first weapon
## on the board. Spend survival XP; two paths max, one specialization.

var xp_label: Label
var status_label: Label
var _buttons: Dictionary = {}


func _ready() -> void:
	ThemeUtil.paint_root(self)
	var title := ThemeUtil.label(self, "UNLOCKS", Vector2(80, 36), 42, ThemeUtil.AMBER)
	title.name = "TitleLabel"
	var back := ThemeUtil.button(self, "Back", Vector2(80, 640), Vector2(200, 44))
	back.name = "BackButton"
	back.pressed.connect(_on_back)
	xp_label = ThemeUtil.label(self, "", Vector2(320, 56), 18, ThemeUtil.TEXT)
	xp_label.name = "XpLabel"
	status_label = ThemeUtil.label(self, "", Vector2(80, 600), 14, ThemeUtil.DIM)
	status_label.name = "StatusLabel"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.size = Vector2(1100, 36)
	_build_crossbow_tree()
	GameState.progression_changed.connect(_refresh)
	_refresh()


func _build_crossbow_tree() -> void:
	var tree := Control.new()
	tree.name = "CrossbowTree"
	tree.position = Vector2(80, 96)
	tree.size = Vector2(1120, 490)
	add_child(tree)
	var tree_title := ThemeUtil.label(tree, "CROSSBOW", Vector2(0, 0), 22, ThemeUtil.AMBER)
	tree_title.name = "TreeTitle"
	var blurb := ThemeUtil.label(
		tree,
		"Line them up. Crank. Loose. Three branches — pick two, and only one past the first upgrade.",
		Vector2(0, 30),
		14,
		ThemeUtil.DIM
	)
	blurb.name = "TreeBlurb"
	blurb.size = Vector2(1100, 24)
	var data: Dictionary = WeaponUpgrades.tree_for("crossbow")
	var paths: Array = data.get("paths", [])
	var col_w := 360
	for i in range(paths.size()):
		var path: Dictionary = paths[i]
		var col := Control.new()
		var path_id := str(path.get("id", "path"))
		col.name = "Path%s" % _path_node_suffix(path_id)
		col.position = Vector2(float(i) * col_w, 70)
		col.size = Vector2(340, 400)
		tree.add_child(col)
		var header := ThemeUtil.label(
			col,
			"%s  ·  %s" % [str(path.get("name", "")).to_upper(), str(path.get("tag", ""))],
			Vector2(0, 0),
			16,
			ThemeUtil.AMBER
		)
		header.name = "PathHeader"
		var upgrades: Array = path.get("upgrades", [])
		for u_i in range(upgrades.size()):
			var u: Dictionary = upgrades[u_i]
			var y := 36.0 + float(u_i) * 150.0
			var panel := ThemeUtil.panel(col, "Upgrade_%s" % str(u.get("id", u_i)), Vector2(0, y), Vector2(330, 136))
			ThemeUtil.label(panel, str(u.get("name", "")), Vector2(12, 8), 16, ThemeUtil.TEXT)
			var desc := ThemeUtil.label(panel, str(u.get("description", "")), Vector2(12, 32), 12, ThemeUtil.DIM)
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.size = Vector2(306, 52)
			var uid := str(u.get("id", ""))
			var btn := ThemeUtil.button(panel, "%d XP" % int(u.get("cost", 0)), Vector2(12, 90), Vector2(180, 32))
			btn.name = "Buy_%s" % uid
			btn.add_theme_font_size_override("font_size", 13)
			btn.pressed.connect(_on_buy.bind("crossbow", uid))
			_buttons[uid] = btn


func _path_node_suffix(path_id: String) -> String:
	match path_id:
		WeaponUpgrades.PATH_BROADHEAD:
			return "Broadhead"
		WeaponUpgrades.PATH_CRANK:
			return "QuickCrank"
		WeaponUpgrades.PATH_DEMO:
			return "Demolition"
		_:
			return path_id.capitalize()


func _on_buy(weapon_id: String, upgrade_id: String) -> void:
	var res := GameState.buy_weapon_upgrade(weapon_id, upgrade_id)
	if bool(res.get("ok", false)):
		status_label.text = "Bought %s." % WeaponUpgrades.get_upgrade(upgrade_id).get("name", upgrade_id)
	else:
		status_label.text = "Can't buy that: %s." % str(res.get("reason", "blocked"))
	_refresh()


func _refresh() -> void:
	if xp_label:
		xp_label.text = "Career XP  %d" % GameState.xp_total
	var owned: Array = GameState.purchased_upgrades_for("crossbow")
	for u in WeaponUpgrades.upgrades_for_weapon("crossbow"):
		var uid := str(u.get("id", ""))
		var btn: Button = _buttons.get(uid)
		if btn == null:
			continue
		if uid in owned:
			btn.text = "OWNED"
			btn.disabled = true
			continue
		var gate := WeaponUpgrades.can_purchase("crossbow", uid, owned, GameState.xp_total)
		btn.disabled = not bool(gate.get("ok", false))
		btn.text = "%d XP" % int(u.get("cost", 0))
		match str(gate.get("reason", "")):
			"xp":
				btn.text = "NEED %d XP" % int(u.get("cost", 0))
			"locked":
				btn.text = "LOCKED"
			"path_limit":
				btn.text = "PATH LOCKED"
			"specialization":
				btn.text = "BRANCH FULL"


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
