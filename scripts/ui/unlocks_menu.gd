extends Control

## Career Unlocks: Bloons-style branching weapon trees spent with survival XP.

var xp_label: Label
var tree_root: Control
var status_label: Label
var _buttons: Dictionary = {}


func _ready() -> void:
	ThemeUtil.paint_root(self)
	var title := ThemeUtil.label(self, "UNLOCKS", Vector2(80, 36), 42, ThemeUtil.AMBER)
	title.name = "TitleLabel"
	xp_label = ThemeUtil.label(self, "XP 0", Vector2(80, 88), 18, ThemeUtil.TEXT)
	xp_label.name = "XpLabel"
	var flavor := ThemeUtil.label(
		self,
		"Spend survival XP on specialist paths. Crosspath the first tier of both; capstones are exclusive.",
		Vector2(80, 114),
		14,
		ThemeUtil.DIM
	)
	flavor.name = "FlavorLabel"
	flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flavor.size = Vector2(720, 36)
	var back := ThemeUtil.button(self, "Back", Vector2(80, 640), Vector2(200, 44))
	back.name = "BackButton"
	back.pressed.connect(_on_back)
	status_label = ThemeUtil.label(self, "", Vector2(300, 650), 14, ThemeUtil.AMBER)
	status_label.name = "StatusLabel"
	tree_root = Control.new()
	tree_root.name = "UpgradeTree"
	tree_root.position = Vector2(80, 156)
	tree_root.size = Vector2(1120, 460)
	add_child(tree_root)
	if GameState.has_signal("progression_changed"):
		GameState.progression_changed.connect(_rebuild)
	if GameState.has_signal("weapon_upgraded"):
		GameState.weapon_upgraded.connect(func(_w, _p, _t): _rebuild())
	_rebuild()
	_build_crossbow_tree()
	_refresh_crossbow()


func _rebuild() -> void:
	if xp_label:
		xp_label.text = "XP  %d" % GameState.xp_total
	if tree_root == null:
		return
	for c in tree_root.get_children():
		c.queue_free()
	var x := 0.0
	for weapon_id in WeaponUpgrades.trees().keys():
		_build_weapon_tree(str(weapon_id), Vector2(x, 0.0))
		x += 560.0


func _build_weapon_tree(weapon_id: String, origin: Vector2) -> void:
	var tree: Dictionary = WeaponUpgrades.tree_for(weapon_id)
	if tree.is_empty():
		return
	var panel := ThemeUtil.panel(tree_root, "Tree_%s" % weapon_id, origin, Vector2(520, 430))
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	var title := "%s" % tree.get("display_name", weapon_id)
	if w:
		title = w.display_name
	ThemeUtil.label(panel, title, Vector2(16, 12), 22, ThemeUtil.AMBER)
	var owned := GameState.has_weapon(weapon_id)
	var lock := "IN LOADOUT" if owned else "LOCKED — find it on the map"
	ThemeUtil.label(panel, lock, Vector2(16, 42), 13, ThemeUtil.TEXT if owned else ThemeUtil.DANGER)
	var flavor := ThemeUtil.label(panel, str(tree.get("flavor", "")), Vector2(16, 64), 13, ThemeUtil.DIM)
	flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flavor.size = Vector2(488, 40)
	var ranks := GameState.weapon_upgrade_ranks(weapon_id)
	var paths: Dictionary = tree.get("paths", {})
	var col := 0
	for path_id in WeaponUpgrades.PATHS:
		if not paths.has(path_id):
			continue
		var p: Dictionary = paths[path_id]
		var px := 16.0 + float(col) * 248.0
		ThemeUtil.label(panel, str(p.get("name", path_id)), Vector2(px, 110), 16, ThemeUtil.AMBER)
		ThemeUtil.label(panel, str(p.get("blurb", "")), Vector2(px, 132), 12, ThemeUtil.DIM)
		var tiers: Array = p.get("tiers", [])
		for i in range(tiers.size()):
			var tier: int = i + 1
			var info: Dictionary = tiers[i]
			var have: int = int(ranks.get(path_id, 0))
			var bought := have >= tier
			var check := WeaponUpgrades.can_purchase(weapon_id, path_id, ranks, GameState.xp_total, owned)
			var next_ok := bool(check.get("ok", false)) and int(check.get("tier", -1)) == tier
			var label := "%s  (%d XP)" % [info.get("name", "Tier %d" % tier), int(info.get("cost", 0))]
			if bought:
				label = "OWNED  " + str(info.get("name", ""))
			var btn := ThemeUtil.button(panel, label, Vector2(px, 160.0 + float(i) * 88.0), Vector2(228, 40))
			btn.name = "Buy_%s_%s_%d" % [weapon_id, path_id, tier]
			btn.disabled = bought or not next_ok
			if bought:
				btn.add_theme_color_override("font_color", Color(0.55, 0.82, 0.45, 1))
			var blurb := ThemeUtil.label(
				panel,
				str(info.get("blurb", "")),
				Vector2(px, 202.0 + float(i) * 88.0),
				11,
				ThemeUtil.DIM
			)
			blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			blurb.size = Vector2(228, 44)
			if not bought:
				var wid: String = weapon_id
				var pid: String = str(path_id)
				btn.pressed.connect(func(): _buy(wid, pid))
		col += 1
	if w:
		var stats := ThemeUtil.label(
			panel,
			"Live  dmg %d  hs x%.1f  rpm %d  mag %d  spread %.2f°  reload %.2fs%s" % [
				int(w.damage),
				w.headshot_multiplier,
				int(w.rounds_per_minute),
				w.mag_size,
				w.spread_degrees,
				w.reload_seconds,
				"  AUTO" if w.automatic else "",
			],
			Vector2(16, 348),
			12,
			ThemeUtil.TEXT
		)
		stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stats.size = Vector2(488, 36)
		stats.name = "LiveStats_%s" % weapon_id


func _buy(weapon_id: String, path: String) -> void:
	var res := GameState.purchase_weapon_upgrade(weapon_id, path)
	if status_label:
		if res.get("ok", false):
			status_label.text = "Bought %s" % str(res.get("name", path))
		else:
			status_label.text = "Can't buy: %s" % str(res.get("reason", "blocked"))
	_rebuild()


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
	_rebuild()
	_refresh_crossbow()


func _refresh_crossbow() -> void:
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
