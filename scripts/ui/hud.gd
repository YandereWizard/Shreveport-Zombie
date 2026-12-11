extends CanvasLayer

var hp_label: Label
var ammo_label: Label
var bar_label: Label
var night_label: Label
var radio_panel: Panel
var radio_body: Label
var dialogue_label: Label
var weapon_label: Label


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
	hp_label = ThemeUtil.label(root, "HP 100", Vector2(24, 640), 18, Color(0.75, 0.85, 0.6))
	hp_label.name = "HpLabel"
	ammo_label = ThemeUtil.label(root, "Pistol  12 | 36", Vector2(180, 640), 18, ThemeUtil.AMBER)
	ammo_label.name = "AmmoLabel"
	weapon_label = ThemeUtil.label(root, "", Vector2(180, 668), 13, ThemeUtil.DIM)
	bar_label = ThemeUtil.label(root, "Barricade 100%", Vector2(500, 640), 18, ThemeUtil.TEXT)
	bar_label.name = "BarricadeLabel"
	night_label = ThemeUtil.label(root, "Night 1  •  Highland", Vector2(24, 16), 16, ThemeUtil.AMBER)
	night_label.name = "NightLabel"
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


func _process(_d: float) -> void:
	var id := Net.local_id()
	var rt: Dictionary = GameState.player_runtime.get(id, GameState.ensure_player(id))
	hp_label.text = "HP %d%s" % [int(rt.get("hp", 100)), "  DOWN" if rt.get("downed", false) else ""]
	var w: WeaponData = Catalog.get_weapon(str(rt.get("weapon", "pistol")))
	if w:
		if w.is_melee:
			ammo_label.text = "%s  —  melee" % w.display_name
		else:
			ammo_label.text = "%s  %d | %d" % [w.display_name, int(rt.get("mag", 0)), GameState.ammo_for(w.id)]
		weapon_label.text = w.description
	var survived := int(GameState.current_survival_seconds)
	night_label.text = "Night %d  •  %s  •  zombies %d  •  %02d:%02d  •  XP %d" % [
		GameState.night_index,
		Catalog.get_location(GameState.location_id).display_name,
		GameState.zombies_alive,
		int(survived / 60.0),
		survived % 60,
		GameState.xp_total,
	]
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
