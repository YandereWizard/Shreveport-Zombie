extends Control

## Career Unlocks: Bloons-style branching weapon trees spent with survival XP.

var xp_label: Label
var tree_root: Control
var status_label: Label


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


func _on_back() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
