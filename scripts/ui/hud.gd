extends CanvasLayer

const AUTO_FIRE_OFF_TEXT := "AUTO-FIRE: OFF"
const AUTO_FIRE_ON_TEXT := "AUTO-FIRE: ON"

var hp_label: Label
var ammo_label: Label
var bar_label: Label
var night_label: Label
var radio_panel: Panel
var radio_body: Label
var dialogue_label: Label
var weapon_label: Label
var auto_fire_button: Button
var mag_bar_bg: ColorRect
var mag_bar: ColorRect
var pistol_button: Button
var rifle_button: Button
var bat_button: Button
var revolver_button: Button
var shotgun_button: Button
var mp5_button: Button
var uzi_button: Button
var chainsaw_button: Button
var uzi_ctrl_button: Button
var uzi_spray_button: Button
var crossbow_button: Button
var luger_button: Button
var grenade_button: Button
var double_barrel_button: Button
var m14_button: Button
var mosin_button: Button
var auto_fire_fallback: bool = false
var _auto_fire_button_lit: int = -1


func _ready() -> void:
	bind()


func bind() -> void:
	if get_node_or_null("Root") != null:
		return
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	## One-hit-kill humans: no HP readout. Ammo is flush left (PR #47) and
	## AUTO-FIRE sits on the right with no RELOAD button (PR #46).
	hp_label = null
	ammo_label = ThemeUtil.label(root, "Pistol  12 | 36", Vector2(24, 628), 18, ThemeUtil.AMBER)
	ammo_label.name = "AmmoLabel"
	## Flavor sits well above the ammo readout so it never collides with
	## "Pistol 12 | ∞" on any map.
	weapon_label = ThemeUtil.label(root, "", Vector2(24, 500), 13, ThemeUtil.DIM)
	weapon_label.name = "WeaponFlavorLabel"
	weapon_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	weapon_label.custom_minimum_size = Vector2(320, 72)
	weapon_label.size = Vector2(320, 72)
	weapon_label.clip_contents = true
	weapon_label.clip_text = true
	bar_label = ThemeUtil.label(root, "Barricade 100%", Vector2(500, 656), 18, ThemeUtil.TEXT)
	bar_label.name = "BarricadeLabel"
	night_label = ThemeUtil.label(root, "Night 1  •  Highland", Vector2(24, 16), 16, ThemeUtil.AMBER)
	night_label.name = "NightLabel"
	_apply_night_title_chip(root)
	dialogue_label = ThemeUtil.label(root, "", Vector2(24, 48), 15, Color(0.85, 0.78, 0.62))
	dialogue_label.name = "DialogueLabel"
	radio_panel = ThemeUtil.panel(root, "RadioPanel", Vector2(840, 16), Vector2(420, 120))
	radio_panel.visible = false
	ThemeUtil.label(radio_panel, "RADIO  —  KWKH / parish band", Vector2(12, 8), 13, ThemeUtil.AMBER)
	radio_body = ThemeUtil.label(radio_panel, "", Vector2(12, 32), 13, ThemeUtil.TEXT)
	radio_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	radio_body.size = Vector2(396, 80)
	RadioDirector.radio_toggled.connect(func(on): radio_panel.visible = on)
	RadioDirector.broadcast_changed.connect(func(e): radio_body.text = "%s\n%s" % [e.get("title", ""), e.get("body", "")])
	DialogueDirector.line_spoken.connect(func(s, t): dialogue_label.text = "%s: %s" % [s, t])
	GameState.barricade_changed.connect(func(_i, _h, p, v): bar_label.text = "Barricade %d%%  [%s]" % [int(p), v])
	## Two-row loadout bar (7 + 7) so 14 weapons fit 1280x720 without clipping AUTO-FIRE.
	pistol_button = _equip_btn(root, "1 PIS", "EquipPistolButton", Vector2(16, 656), "pistol")
	rifle_button = _equip_btn(root, "2 RFL", "EquipRifleButton", Vector2(92, 656), "hunting_rifle")
	revolver_button = _equip_btn(root, "3 REV", "EquipRevolverButton", Vector2(168, 656), "revolver")
	shotgun_button = _equip_btn(root, "4 SG", "EquipShotgunButton", Vector2(244, 656), "shotgun")
	mp5_button = _equip_btn(root, "5 MP5", "EquipMp5Button", Vector2(320, 656), "mp5")
	uzi_button = _equip_btn(root, "6 UZI", "EquipUziButton", Vector2(396, 656), "uzi")
	bat_button = _equip_btn(root, "7 BAT", "EquipBatButton", Vector2(472, 656), "baseball_bat")
	chainsaw_button = _equip_btn(root, "8 SAW", "EquipChainsawButton", Vector2(16, 688), "chainsaw")
	crossbow_button = _equip_btn(root, "9 BOW", "EquipCrossbowButton", Vector2(92, 688), "crossbow")
	luger_button = _equip_btn(root, "0 P08", "EquipLugerButton", Vector2(168, 688), "luger_p08")
	mosin_button = _equip_btn(root, "- MOS", "EquipMosinButton", Vector2(244, 688), "mosin_nagant")
	m14_button = _equip_btn(root, "= M14", "EquipM14Button", Vector2(320, 688), "m14")
	double_barrel_button = _equip_btn(root, "[ DB", "EquipDoubleBarrelButton", Vector2(396, 688), "double_barrel")
	grenade_button = _equip_btn(root, "G NADE", "EquipGrenadeButton", Vector2(472, 688), "grenade")
	uzi_ctrl_button = _upgrade_btn(root, "CTRL+", "UziControlButton", Vector2(24, 620), WeaponUpgrades.PATH_CONTROL)
	uzi_spray_button = _upgrade_btn(root, "SPRAY+", "UziSprayButton", Vector2(118, 620), WeaponUpgrades.PATH_SPRAY)
	mag_bar_bg = ColorRect.new()
	mag_bar_bg.name = "MagBarBg"
	mag_bar_bg.position = Vector2(24, 648)
	mag_bar_bg.size = Vector2(220, 6)
	mag_bar_bg.color = Color(0.12, 0.1, 0.08, 0.85)
	mag_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(mag_bar_bg)
	mag_bar = ColorRect.new()
	mag_bar.name = "MagBar"
	mag_bar.position = Vector2(24, 648)
	mag_bar.size = Vector2(220, 6)
	mag_bar.color = ThemeUtil.AMBER
	mag_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(mag_bar)
	## AUTO-FIRE sits where the old RELOAD + AUTO-FIRE pair lived so the
	## bottom-right HUD has no empty hole after the manual reload button.
	auto_fire_button = ThemeUtil.button(root, AUTO_FIRE_OFF_TEXT, Vector2(820, 616), Vector2(260, 40))
	auto_fire_button.name = "AutoFireButton"
	auto_fire_button.focus_mode = Control.FOCUS_NONE
	auto_fire_button.mouse_filter = Control.MOUSE_FILTER_STOP
	auto_fire_button.add_theme_font_size_override("font_size", 18)
	auto_fire_button.pressed.connect(_on_auto_fire_pressed)
	_refresh_auto_fire_button()
	_apply_location_hud_lift(root)


func _process(_d: float) -> void:
	var id := Net.local_id()
	var rt: Dictionary = GameState.player_runtime.get(id, GameState.ensure_player(id))
	if hp_label:
		hp_label.visible = false
		hp_label.text = ""
	var w: WeaponData = GameState.effective_weapon(str(rt.get("weapon", "pistol")))
	if w:
		ammo_label.text = ammo_readout(w, rt)
		if weapon_label and weapon_label.visible:
			weapon_label.text = w.description
			weapon_label.size = Vector2(320, 72)
		_refresh_mag_bar(w, rt)
	_refresh_uzi_upgrades(w)
	_refresh_auto_fire_button()
	var survived := int(GameState.current_survival_seconds)
	night_label.text = "Night %d  •  %s  •  zombies %d  •  %02d:%02d  •  XP %d" % [
		GameState.night_index,
		Catalog.get_location(GameState.location_id).display_name,
		GameState.zombies_alive,
		int(survived / 60.0),
		survived % 60,
		GameState.xp_total,
	]
	if bar_label and bar_label.visible:
		var bids: Array = GameState.barricades.keys()
		if bids.size() > 0:
			var parts: Array = []
			for b in bids:
				var bid := str(b)
				var segs: Array = []
				for i in range(BarricadeSystem.SECTION_COUNT):
					segs.append("%d" % int(GameState.barricade_section_hp(bid, i)))
				var gap := GameState.barricade_gap_index(bid)
				var gap_txt := " GAP%d" % (gap + 1) if gap >= 0 else ""
				parts.append("%s [%s]%s" % [bid, " ".join(segs), gap_txt])
			bar_label.text = "  |  ".join(parts)


func ammo_readout(w: WeaponData, rt: Dictionary) -> String:
	if w == null:
		return ""
	if w.is_throwable_weapon():
		var mag: int = int(rt.get("mag", 0))
		var extra := ""
		var p := _local_player()
		if p and p.has_method("is_reloading") and p.is_reloading():
			var pct := 0
			if p.has_method("reload_progress"):
				pct = int(round(float(p.reload_progress()) * 100.0))
			extra = "  COOK %d%%" % pct
		return "%s  %d | %d%s" % [w.display_name, mag, GameState.ammo_for(w.id), extra]
	if w.is_melee:
		if w.is_continuous_melee():
			var buzzing := false
			var p := _local_player()
			if p and "holding_attack" in p:
				buzzing = bool(p.holding_attack)
			if buzzing:
				return "%s  BUZZ | ∞" % w.display_name
			return "%s  Melee | ∞" % w.display_name
		return "%s  Melee | ∞" % w.display_name
	var mag: int = int(rt.get("mag", 0))
	var extra := ""
	var p := _local_player()
	if p and p.has_method("is_reloading") and p.is_reloading():
		var pct := 0
		if p.has_method("reload_progress"):
			pct = int(round(float(p.reload_progress()) * 100.0))
		extra = "  RELOAD %d%%" % pct
	if GameState.INFINITE_RESERVE:
		return "%s  %d | ∞%s" % [w.display_name, mag, extra]
	return "%s  %d | %d%s" % [w.display_name, mag, GameState.ammo_for(w.id), extra]


func _upgrade_btn(root: Control, label: String, node_name: String, pos: Vector2, path: String) -> Button:
	var b := ThemeUtil.button(root, label, pos, Vector2(90, 24))
	b.name = node_name
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_font_size_override("font_size", 11)
	b.visible = false
	b.pressed.connect(func(): GameState.request_buy_weapon_upgrade("uzi", path))
	return b


func _refresh_uzi_upgrades(w: WeaponData) -> void:
	var show := w != null and w.id == "uzi"
	if uzi_ctrl_button:
		uzi_ctrl_button.visible = show
	if uzi_spray_button:
		uzi_spray_button.visible = show
	if not show:
		return
	var ranks := GameState.weapon_ranks("uzi")
	_label_uzi_path(uzi_ctrl_button, WeaponUpgrades.PATH_CONTROL, ranks)
	_label_uzi_path(uzi_spray_button, WeaponUpgrades.PATH_SPRAY, ranks)


func _label_uzi_path(btn: Button, path: String, ranks: Dictionary) -> void:
	if btn == null:
		return
	var gate := WeaponUpgrades.can_buy("uzi", path, ranks, GameState.xp_total)
	var cur := int(ranks.get(path, 0))
	var short := WeaponUpgrades.path_short("uzi", path)
	if gate.get("ok", false):
		var spec: Dictionary = gate.get("tier", {})
		btn.text = "%s %d/2  %s" % [short, cur, spec.get("name", "")]
		btn.disabled = false
	elif str(gate.get("reason", "")) == "not_enough_xp":
		btn.text = "%s %d/2  %dXP" % [short, cur, int(gate.get("cost", 0))]
		btn.disabled = false
	elif str(gate.get("reason", "")) == "crosspath_cap":
		btn.text = "%s %d/2  LOCK" % [short, cur]
		btn.disabled = true
	else:
		btn.text = "%s %d/2" % [short, cur]
		btn.disabled = true


func _apply_night_title_chip(root: Control) -> void:
	## Dark plate behind the night title so actors cannot eat the readout
	## after the trap strip collapses.
	var loc: LocationData = Catalog.get_location(str(GameState.location_id)) if Catalog and GameState else null
	if loc == null or not loc.hide_trap_hud_at_night or root == null or night_label == null:
		return
	var bg := ColorRect.new()
	bg.name = "NightLabelBg"
	bg.position = Vector2(12, 8)
	bg.size = Vector2(640, 30)
	bg.color = Color(0.04, 0.05, 0.03, 0.82)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	root.move_child(bg, night_label.get_index())


func _apply_location_hud_lift(root: Control) -> void:
	var loc: LocationData = Catalog.get_location(str(GameState.location_id)) if Catalog and GameState else null
	if loc and loc.hide_weapon_flavor and weapon_label:
		weapon_label.visible = false
		weapon_label.text = ""
	if loc and loc.hide_weapon_flavor and bar_label:
		bar_label.visible = false
		bar_label.text = ""
	if loc and auto_fire_button:
		if loc.hud_auto_fire_x > 8.0:
			auto_fire_button.position.x = loc.hud_auto_fire_x
		if loc.hud_auto_fire_y > 8.0:
			auto_fire_button.position.y = loc.hud_auto_fire_y
	var lift := loc.hud_lift_px if loc else 0.0
	if lift <= 0.01 or root == null:
		return
	for child in root.get_children():
		if child is Control:
			var c: Control = child
			if c.position.y >= 490.0:
				c.position.y -= lift


func _equip_btn(root: Control, label: String, node_name: String, pos: Vector2, weapon_id: String) -> Button:
	var b := ThemeUtil.button(root, label, pos, Vector2(72, 24))
	b.name = node_name
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(func(): equip_weapon_id(weapon_id))
	return b


func is_auto_fire() -> bool:
	var p := _local_player()
	if p and "auto_fire" in p:
		return bool(p.auto_fire)
	return auto_fire_fallback


func set_auto_fire(on: bool) -> void:
	auto_fire_fallback = on
	var p := _local_player()
	if p and p.has_method("set_auto_fire"):
		p.set_auto_fire(on)
	_refresh_auto_fire_button()


func toggle_auto_fire() -> bool:
	set_auto_fire(not is_auto_fire())
	return is_auto_fire()


func _on_auto_fire_pressed() -> void:
	toggle_auto_fire()


func equip_weapon_id(weapon_id: String) -> bool:
	var p := _local_player()
	if p and p.has_method("abort_reload"):
		p.abort_reload()
	var ok := GameState.equip_weapon(Net.local_id(), weapon_id)
	if p and p.has_method("refresh_weapon_visual"):
		p.refresh_weapon_visual()
	return ok


func _refresh_mag_bar(w: WeaponData, rt: Dictionary) -> void:
	if mag_bar == null or mag_bar_bg == null:
		return
	if w == null or w.is_melee or w.mag_size <= 0:
		mag_bar.visible = false
		mag_bar_bg.visible = false
		return
	mag_bar.visible = true
	mag_bar_bg.visible = true
	var fill := 1.0
	var p := _local_player()
	if p and p.has_method("is_reloading") and p.is_reloading() and p.has_method("reload_progress"):
		fill = clampf(float(p.reload_progress()), 0.0, 1.0)
		mag_bar.color = Color(0.92, 0.62, 0.22, 1)
	else:
		fill = clampf(float(rt.get("mag", 0)) / float(w.mag_size), 0.0, 1.0)
		mag_bar.color = ThemeUtil.AMBER if fill > 0.35 else ThemeUtil.DANGER
	mag_bar.size.x = mag_bar_bg.size.x * fill


func _local_player() -> Node:
	if not is_inside_tree():
		return null
	for n in get_tree().get_nodes_in_group("players"):
		if n.has_method("_is_local_authority") and n._is_local_authority():
			return n
	var id := Net.local_id()
	for n in get_tree().get_nodes_in_group("players"):
		if "peer_id" in n and int(n.peer_id) == id:
			return n
	return null


func _refresh_auto_fire_button() -> void:
	if auto_fire_button == null:
		return
	var on := is_auto_fire()
	auto_fire_button.text = AUTO_FIRE_ON_TEXT if on else AUTO_FIRE_OFF_TEXT
	var lit := 1 if on else 0
	if lit == _auto_fire_button_lit:
		return
	_auto_fire_button_lit = lit
	var n := StyleBoxFlat.new()
	n.set_border_width_all(2)
	n.set_corner_radius_all(3)
	n.bg_color = Color(0.28, 0.16, 0.08, 1) if on else Color(0.14, 0.11, 0.08, 1)
	n.border_color = Color(0.92, 0.55, 0.18, 1) if on else Color(0.5, 0.38, 0.18, 1)
	var h := n.duplicate()
	h.bg_color = Color(0.36, 0.2, 0.09, 1) if on else Color(0.2, 0.15, 0.1, 1)
	auto_fire_button.add_theme_stylebox_override("normal", n)
	auto_fire_button.add_theme_stylebox_override("hover", h)
	auto_fire_button.add_theme_stylebox_override("pressed", h)
	auto_fire_button.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45) if on else ThemeUtil.AMBER)
