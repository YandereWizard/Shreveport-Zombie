extends Control

var inv_label: Label
var bar_box: VBoxContainer
var surv_box: VBoxContainer
var weap_box: HBoxContainer
var upgrade_box: VBoxContainer


func _ready() -> void:
	GameState.begin_prep()
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "BETWEEN NIGHTS — PREPARE", Vector2(48, 24), 26, ThemeUtil.AMBER)
	ThemeUtil.label(self, "Heal, equip, assign. Daylight hours are spent on the neighborhood map.", Vector2(48, 62), 14, ThemeUtil.DIM)
	inv_label = ThemeUtil.label(self, "", Vector2(48, 96), 15, ThemeUtil.TEXT)
	inv_label.name = "InvLabel"
	ThemeUtil.label(self, "Barricades", Vector2(48, 140), 16, ThemeUtil.AMBER)
	bar_box = VBoxContainer.new()
	bar_box.position = Vector2(48, 168)
	bar_box.name = "BarricadeBox"
	add_child(bar_box)
	ThemeUtil.label(self, "Weapons", Vector2(48, 320), 16, ThemeUtil.AMBER)
	weap_box = HBoxContainer.new()
	weap_box.position = Vector2(48, 348)
	weap_box.add_theme_constant_override("separation", 8)
	weap_box.name = "WeaponBox"
	add_child(weap_box)
	ThemeUtil.label(self, "Survivors", Vector2(48, 430), 16, ThemeUtil.AMBER)
	surv_box = VBoxContainer.new()
	surv_box.position = Vector2(48, 458)
	surv_box.name = "SurvivorBox"
	add_child(surv_box)
	var scv := ThemeUtil.button(self, "Daylight Map (Loot / Repair Wall)", Vector2(720, 168), Vector2(420, 48))
	scv.name = "ScavengeButton"
	scv.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/ui/scavenge_map.tscn"))
	var heal := ThemeUtil.button(self, "Use Medical Supplies (self)", Vector2(720, 232), Vector2(420, 44))
	heal.name = "HealButton"
	heal.pressed.connect(func(): GameState.heal_player(Net.local_id()); _refresh())
	var night := ThemeUtil.button(self, "Start Next Night", Vector2(720, 300), Vector2(420, 52))
	night.name = "StartNightButton"
	night.pressed.connect(_start_night)
	var up_title := ThemeUtil.label(self, "Weapon Branches (spend XP)", Vector2(720, 368), 16, ThemeUtil.AMBER)
	up_title.name = "UpgradeTitleLabel"
	upgrade_box = VBoxContainer.new()
	upgrade_box.position = Vector2(720, 396)
	upgrade_box.add_theme_constant_override("separation", 4)
	upgrade_box.name = "UpgradeBox"
	add_child(upgrade_box)
	GameState.inventory_changed.connect(_refresh)
	if GameState.has_signal("weapon_upgrades_changed"):
		GameState.weapon_upgrades_changed.connect(_refresh)
	GameState.progression_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var inv: Dictionary = GameState.shared_inventory
	inv_label.text = "Food %d   Meds %d   Materials %d   Misc %d   |  Ammo P:%d R:%d RF:%d SG:%d AR:%d G:%d   Nade P/F/T %d/%d/%d" % [
		int(inv.get("food", 0)), int(inv.get("meds", 0)), int(inv.get("materials", 0)), int(inv.get("misc", 0)),
		int(inv.get("ammo_pistol", 0)), int(inv.get("ammo_revolver", 0)), int(inv.get("ammo_rifle", 0)),
		int(inv.get("ammo_shotgun", 0)), int(inv.get("ammo_assault", 0)), int(inv.get("ammo_grenade", 0)),
		GameState.grenade_upgrade_level("payload"), GameState.grenade_upgrade_level("fuse"), GameState.grenade_upgrade_level("throw"),
	]
	for c in bar_box.get_children():
		c.queue_free()
	for id in GameState.barricades.keys():
		var bid := str(id)
		var row := HBoxContainer.new()
		var segs: Array = []
		for i in range(BarricadeSystem.SECTION_COUNT):
			segs.append("S%d:%d" % [i + 1, int(GameState.barricade_section_hp(bid, i))])
		var lab := Label.new()
		lab.text = "%s  %d%%  [%s]  %s" % [bid, int(GameState.barricade_pct(bid)), GameState.barricade_visual(bid), " ".join(segs)]
		lab.custom_minimum_size = Vector2(420, 28)
		row.add_child(lab)
		var btn := Button.new()
		btn.text = "Repair (-2 mat)"
		btn.name = "Repair_%s" % id
		btn.pressed.connect(func(): GameState.repair_barricade(bid, 2); _refresh())
		row.add_child(btn)
		bar_box.add_child(row)
	for c in weap_box.get_children():
		c.queue_free()
	for wid in GameState.unlocked_weapons:
		var b := Button.new()
		b.text = Catalog.get_weapon(wid).display_name if Catalog.get_weapon(wid) else wid
		b.name = "Equip_%s" % wid
		var w := str(wid)
		b.pressed.connect(func(): GameState.equip_weapon(Net.local_id(), w))
		weap_box.add_child(b)
	_refresh_upgrades()
	for c in surv_box.get_children():
		c.queue_free()
	if GameState.survivors.is_empty():
		var empty := Label.new()
		empty.text = "No survivors recruited yet. Search the houses."
		surv_box.add_child(empty)
	for s in GameState.survivors:
		var row := HBoxContainer.new()
		var lab := Label.new()
		lab.text = "%s  post:%s" % [s.get("name"), s.get("post", "unassigned")]
		lab.custom_minimum_size = Vector2(280, 28)
		row.add_child(lab)
		var loc: LocationData = Catalog.get_location(GameState.location_id)
		for post in loc.barricade_ids:
			var btn := Button.new()
			btn.text = "Assign %s" % post
			var sid := str(s.id)
			var p := str(post)
			btn.pressed.connect(func(): GameState.assign_survivor(sid, p); _refresh())
			row.add_child(btn)
		surv_box.add_child(row)


func _refresh_upgrades() -> void:
	if upgrade_box == null:
		return
	for c in upgrade_box.get_children():
		c.queue_free()
	var xp_lab := Label.new()
	xp_lab.name = "UpgradeXpLabel"
	xp_lab.text = "Career XP: %d" % GameState.xp_total
	upgrade_box.add_child(xp_lab)
	if not GameState.has_weapon("m14"):
		var locked := Label.new()
		locked.name = "UpgradeM14LockedLabel"
		locked.text = "Find an M14 to open its marksman / battle-rifle tree."
		locked.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		locked.custom_minimum_size = Vector2(420, 36)
		upgrade_box.add_child(locked)
		return
	var ranks: Dictionary = GameState.weapon_upgrade_ranks("m14")
	for path in WeaponUpgrades.PATHS:
		var header := Label.new()
		header.text = "M14 %s  (%d/%d)" % [path.capitalize(), int(ranks.get(path, 0)), WeaponUpgrades.MAX_RANK]
		header.name = "UpgradeHeader_%s" % path
		upgrade_box.add_child(header)
		var next_rank: int = int(ranks.get(path, 0)) + 1
		var tier: Dictionary = WeaponUpgrades.tier_data("m14", path, next_rank)
		var btn := Button.new()
		var path_name := "Marksman" if path == WeaponUpgrades.PATH_MARKSMAN else "Battle"
		btn.name = "UpgradeM14%sButton" % path_name
		if tier.is_empty():
			btn.text = "%s maxed" % path_name
			btn.disabled = true
		else:
			btn.text = "%s: %s  (%d XP)" % [path_name, str(tier.get("name", "")), int(tier.get("cost", 0))]
			var gate: Dictionary = WeaponUpgrades.can_buy("m14", ranks, path, GameState.xp_total)
			btn.disabled = not bool(gate.get("ok", false))
			var pth := str(path)
			btn.pressed.connect(func(): GameState.buy_weapon_upgrade("m14", pth); _refresh())
		upgrade_box.add_child(btn)


func _start_night() -> void:
	if GameState.has_alive_survivors():
		GameState.apply_survivor_setup_defaults()
		GameState.set_phase(GameState.Phase.SURVIVOR_SETUP, "survivor_setup")
		if GameState.test_mode:
			return
		get_tree().change_scene_to_file("res://scenes/ui/survivor_setup.tscn")
		return
	if Net.has_peer(self):
		rpc("_rpc_go_night")
	else:
		_rpc_go_night()


@rpc("any_peer", "call_local", "reliable")
func _rpc_go_night() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/world/night_defense.tscn")
