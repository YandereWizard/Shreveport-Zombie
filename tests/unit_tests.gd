extends Node

var failed: int = 0
var passed: int = 0
var results: Array = []
var result_path: String = "res://test_results/unit.json"


func run(args: PackedStringArray) -> void:
	GameState.test_mode = true
	GameState.seed_rng(42)
	GameState.reset_progression()
	result_path = _arg(args, "--result", ProjectSettings.globalize_path("res://test_results/unit.json"))
	await get_tree().process_frame
	await _test_scene_boot()
	_test_settings_and_pause()
	await _test_unlocks_menu()
	_test_progression()
	_test_weapons_and_combat()
	_test_movement_feel()
	_test_shooting_feel()
	_test_barricade_states()
	_test_barricade_sections()
	_test_scavenge_and_survivors()
	_test_nights_and_locations()
	_test_pause_does_not_freeze()
	await _test_skinny_zombie_anims()
	await _test_night_scene_smoke()
	_write_out()
	print("UNIT TESTS  passed=%d  failed=%d" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback


func _ok(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passed += 1
		results.append({"name": name, "ok": true})
		print("PASS  ", name)
	else:
		failed += 1
		results.append({"name": name, "ok": false, "detail": detail})
		print("FAIL  ", name, "  ", detail)


func _test_scene_boot() -> void:
	for path in [
		"res://scenes/ui/main_menu.tscn",
		"res://scenes/ui/lobby.tscn",
		"res://scenes/ui/settings.tscn",
		"res://scenes/ui/pause_menu.tscn",
		"res://scenes/ui/scavenge_map.tscn",
		"res://scenes/ui/prep.tscn",
		"res://scenes/ui/location_select.tscn",
		"res://scenes/ui/unlocks.tscn",
		"res://scenes/world/night_defense.tscn",
		"res://scenes/entities/player.tscn",
		"res://scenes/entities/zombie.tscn",
	]:
		var scn := load(path)
		_ok("load:" + path, scn != null, "missing")
	var menu: Node = load("res://scenes/ui/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	_ok("main_menu_host", menu.get_node_or_null("HostButton") != null)
	_ok("main_menu_join", menu.get_node_or_null("JoinButton") != null)
	_ok("main_menu_settings", menu.get_node_or_null("SettingsButton") != null)
	_ok("main_menu_exit", menu.get_node_or_null("ExitButton") != null)
	_ok("main_menu_unlocks", menu.get_node_or_null("UnlocksButton") != null)
	_ok("main_menu_unlocks_wired", menu.has_method("_on_unlocks"))
	_ok("main_menu_ip", menu.get_node_or_null("IpEdit") != null)
	menu.queue_free()
	var settings: Node = load("res://scenes/ui/settings.tscn").instantiate()
	add_child(settings)
	await get_tree().process_frame
	_ok("settings_master", settings.get_node_or_null("MasterSlider") != null)
	_ok("settings_music", settings.get_node_or_null("MusicSlider") != null)
	_ok("settings_sfx", settings.get_node_or_null("SfxSlider") != null)
	_ok("settings_fullscreen", settings.get_node_or_null("FullscreenToggle") != null)
	_ok("settings_vsync", settings.get_node_or_null("VsyncToggle") != null)
	settings.queue_free()
	var pause: Node = load("res://scenes/ui/pause_menu.tscn").instantiate()
	add_child(pause)
	await get_tree().process_frame
	_ok("pause_resume", pause.find_child("ResumeButton", true, false) != null)
	_ok("pause_settings", pause.find_child("SettingsButton", true, false) != null)
	_ok("pause_menu", pause.find_child("MainMenuButton", true, false) != null)
	pause.queue_free()


func _test_unlocks_menu() -> void:
	var scn: PackedScene = load("res://scenes/ui/unlocks.tscn")
	_ok("unlocks_scene_loads", scn != null)
	if scn == null:
		return
	var unlocks: Node = scn.instantiate()
	add_child(unlocks)
	await get_tree().process_frame
	var title: Label = unlocks.get_node_or_null("TitleLabel")
	_ok("unlocks_placeholder_title", title != null and title.text == "UNLOCKS", str(title.text if title else "missing"))
	var back: Button = unlocks.get_node_or_null("BackButton")
	_ok("unlocks_back_button", back != null)
	_ok("unlocks_back_wired", unlocks.has_method("_on_back"))
	_ok("unlocks_empty_no_items", unlocks.get_node_or_null("ItemList") == null and unlocks.get_node_or_null("UnlockList") == null)
	unlocks.queue_free()
	await get_tree().process_frame


func _test_progression() -> void:
	GameState.reset_progression()
	_ok("xp_rate_is_ten_per_minute", is_equal_approx(Progression.XP_PER_MINUTE, 10.0))
	_ok("xp_per_minute_60s", Progression.xp_for_seconds(60.0) == 10)
	_ok("xp_per_minute_30s", Progression.xp_for_seconds(30.0) == 5)
	_ok("xp_per_minute_0s", Progression.xp_for_seconds(0.0) == 0)
	_ok("xp_per_minute_90s", Progression.xp_for_seconds(90.0) == 15)
	_ok("level_key_per_night", Progression.level_key("residential", 1) == "residential:1")
	_ok("level_key_distinct", Progression.level_key("commercial", 1) != Progression.level_key("residential", 1))
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.start_night()
	_ok("survival_clock_starts_zero", is_equal_approx(GameState.current_survival_seconds, 0.0))
	_ok("survival_level_key", GameState.current_level_key == "residential:1")
	GameState.add_survival_time(120.0)
	_ok("survival_time_tracked", is_equal_approx(GameState.current_survival_seconds, 120.0))
	var rec: Dictionary = GameState.settle_survival()
	_ok("xp_awarded_from_time", int(rec.get("xp_gained", -1)) == 20 and GameState.xp_total == 20, str(rec))
	_ok("per_level_last_seconds", is_equal_approx(float(GameState.level_survival("residential:1").seconds), 120.0))
	_ok("per_level_best_seconds", is_equal_approx(GameState.best_survival_seconds("residential:1"), 120.0))
	_ok("settle_is_idempotent", int(GameState.settle_survival().get("xp_gained", -1)) == 0 and GameState.xp_total == 20)
	GameState.start_night()
	GameState.add_survival_time(45.0)
	GameState.settle_survival()
	_ok("best_kept_on_shorter_run", is_equal_approx(GameState.best_survival_seconds("residential:1"), 120.0))
	_ok("last_run_recorded", is_equal_approx(float(GameState.level_survival("residential:1").seconds), 45.0))
	_ok("xp_accumulates", GameState.xp_total == 20 + Progression.xp_for_seconds(45.0))
	_ok("total_survival_sums", GameState.total_survival_seconds >= 165.0)
	var xp_before_reset: int = GameState.xp_total
	GameState.reset_run_economy()
	_ok("career_survives_run_reset", GameState.xp_total == xp_before_reset)
	GameState.location_id = "commercial"
	GameState.night_index = 2
	GameState.start_night()
	GameState.add_survival_time(60.0)
	GameState.settle_survival()
	_ok("per_level_independent", GameState.best_survival_seconds("residential:1") >= 120.0 and is_equal_approx(GameState.best_survival_seconds("commercial:2"), 60.0))
	var path := ProjectSettings.globalize_path("res://test_results/progression_test.cfg")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_ok("progression_saves", GameState.save_progression(path) == OK)
	var saved_xp: int = GameState.xp_total
	var saved_best: float = GameState.best_survival_seconds("residential:1")
	GameState.reset_progression()
	_ok("reset_clears_career", GameState.xp_total == 0 and GameState.survival_by_level.is_empty())
	GameState.load_progression(path)
	_ok("progression_load_xp", GameState.xp_total == saved_xp)
	_ok("progression_load_best", is_equal_approx(GameState.best_survival_seconds("residential:1"), saved_best))
	GameState.reset_progression()
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.reset_run_economy()
	GameState.ensure_player(1, "convict")
	GameState.start_night()
	GameState.add_survival_time(30.0)
	var night_res := GameState.resolve_night_end()
	_ok("night_end_awards_xp", GameState.last_awarded_xp == 5 and GameState.xp_total == 5, "xp=%s res=%s" % [GameState.xp_total, night_res])
	GameState.reset_progression()
	GameState.reset_run_economy()
	GameState.night_index = 1
	GameState.location_id = "residential"
	GameState.phase = GameState.Phase.MENU


func _test_settings_and_pause() -> void:
	var m0 := SettingsManager.master_volume
	SettingsManager.set_master(0.4)
	_ok("settings_master_set", absf(SettingsManager.master_volume - 0.4) < 0.001)
	SettingsManager.set_master(m0)
	var idx := AudioServer.get_bus_index("Music")
	_ok("bus_music", idx >= 0)
	_ok("bus_sfx", AudioServer.get_bus_index("SFX") >= 0)


func _test_weapons_and_combat() -> void:
	var ids := ["pistol", "revolver", "hunting_rifle", "shotgun", "assault_rifle", "baseball_bat"]
	for id in ids:
		var w: WeaponData = Catalog.get_weapon(id)
		_ok("weapon_exists:" + id, w != null)
	GameState.reset_run_economy()
	GameState.ensure_player(1, "convict")
	_ok("starts_with_pistol", GameState.has_weapon("pistol"))
	_ok("not_all_unlocked_at_start", GameState.unlocked_weapons.size() == 1)
	for id in ids:
		_ok("weapon_obtainable:" + id, GameState.weapon_in_any_loot_table(id))
	var pistol: WeaponData = Catalog.get_weapon("pistol")
	var mag0: int = GameState.ensure_player(1).mag
	var fire := GameState.try_fire(1)
	_ok("pistol_fire", fire.get("ok", false) and fire.get("weapon") == "pistol")
	_ok("ammo_consumed", GameState.ensure_player(1).mag == mag0 - 1)
	GameState.ensure_player(1).mag = 0
	var empty := GameState.try_fire(1)
	_ok("empty_mag_blocks", not empty.get("ok", true))
	GameState.shared_inventory["ammo_pistol"] = 40
	var rel := GameState.try_reload(1)
	_ok("reload_ok", rel.get("ok", false))
	_ok("reload_fills", GameState.ensure_player(1).mag == pistol.mag_size)
	for id in ["revolver", "hunting_rifle", "shotgun", "assault_rifle", "baseball_bat"]:
		GameState.unlock_weapon(id)
		GameState.equip_weapon(1, id)
		if Catalog.get_weapon(id).is_melee:
			_ok("melee_fire:" + id, GameState.try_fire(1).get("ok", false))
		else:
			GameState.shared_inventory[Catalog.get_weapon(id).ammo_key] = 60
			GameState.try_reload(1)
			var r := GameState.try_fire(1)
			_ok("fire:" + id, r.get("ok", false), str(r))
			if id == "shotgun":
				_ok("shotgun_pellets", int(r.get("pellets", 0)) >= 5)
	var z := {"hp": 90.0, "helmet_hp": 0.0, "helmet_absorb": 0.85}
	var body := CombatResolver.apply_hit(z.duplicate(), pistol, "body")
	var head := CombatResolver.apply_hit({"hp": 90.0, "helmet_hp": 0.0, "helmet_absorb": 0.85}, pistol, "head")
	_ok("headshot_more_than_body", float(head.damage) > float(body.damage))
	_ok("headshot_uses_multiplier", absf(float(head.damage) - pistol.damage * pistol.headshot_multiplier) < 0.05)
	var armored := {"hp": 130.0, "helmet_hp": 46.0, "helmet_absorb": 0.85}
	var h1 := CombatResolver.apply_hit(armored, pistol, "head")
	_ok("helmet_absorbs", float(armored.hp) >= 129.0)
	_ok("helmet_took_hit", float(h1.helmet_hp) < 46.0)
	var rifle: WeaponData = Catalog.get_weapon("hunting_rifle")
	var broke := false
	for i in range(8):
		var r := CombatResolver.apply_hit(armored, rifle, "head")
		if r.get("helmet_broke", false):
			broke = true
			break
	_ok("helmet_can_break", broke or float(armored.helmet_hp) <= 0.0)
	var after := CombatResolver.apply_hit(armored, rifle, "head")
	_ok("headshot_after_helmet", float(after.damage) >= rifle.damage * rifle.headshot_multiplier * 0.9)


func _test_movement_feel() -> void:
	var dt := 1.0 / 60.0
	var vx := 0.0
	for i in range(8):
		vx = MovementFeel.apply_horizontal(vx, 1.0, true, false, dt)
	_ok("move_accel_snappy", vx >= MovementFeel.WALK_SPEED * 0.85, "vx=%s" % vx)
	_ok("move_reached_walk", vx <= MovementFeel.WALK_SPEED + 0.1, "vx=%s" % vx)
	var stopped := vx
	for i in range(6):
		stopped = MovementFeel.apply_horizontal(stopped, 0.0, true, false, dt)
	_ok("move_decel_stops", absf(stopped) < 8.0, "vx=%s" % stopped)
	var reverse := MovementFeel.WALK_SPEED
	for i in range(6):
		reverse = MovementFeel.apply_horizontal(reverse, -1.0, true, false, dt)
	_ok("move_turn_immediate", reverse < 0.0, "vx=%s" % reverse)
	var g1 := MovementFeel.apply_horizontal(0.0, 1.0, true, false, dt)
	var a1 := MovementFeel.apply_horizontal(0.0, 1.0, false, false, dt)
	_ok("move_air_less_accel_than_ground", a1 < g1, "air=%s ground=%s" % [a1, g1])
	var fall := 0.0
	for i in range(20):
		fall = MovementFeel.apply_gravity(fall, false, dt)
	_ok("gravity_commits_down", fall > 400.0, "vy=%s" % fall)
	_ok("gravity_terminal", fall <= MovementFeel.MAX_FALL_SPEED + 0.1)
	var grounded := MovementFeel.apply_gravity(40.0, true, dt)
	_ok("grounded_kills_fall", grounded == 0.0)
	var stam := MovementFeel.tick_stamina(1.0, true, true, false, 0.5)
	_ok("sprint_drains_stamina", float(stam.stamina) < 1.0 and bool(stam.sprinting))
	var empty := MovementFeel.tick_stamina(0.06, true, true, false, 0.2)
	_ok("sprint_exhausts", bool(empty.exhausted) and not bool(empty.sprinting), str(empty))
	_ok("walk_anim_idle", MovementFeel.walk_frame_delta(0.0, dt) == 0.0)
	_ok("walk_anim_moving", MovementFeel.walk_frame_delta(MovementFeel.WALK_SPEED, dt) > 0.1)


func _test_shooting_feel() -> void:
	var pistol: WeaponData = Catalog.get_weapon("pistol")
	var ar: WeaponData = Catalog.get_weapon("assault_rifle")
	_ok("pistol_semi", not ShootingFeel.is_automatic(pistol))
	_ok("ar_automatic", ShootingFeel.is_automatic(ar))
	var buf := 0.0
	buf = ShootingFeel.tick_buffer(buf, true, true, false, 1.0 / 60.0)
	_ok("fire_buffer_on_press", buf >= ShootingFeel.FIRE_BUFFER - 0.001)
	_ok("wants_shot_when_ready", ShootingFeel.wants_shot(buf, 0.0, false, false))
	_ok("no_shot_during_cooldown", not ShootingFeel.wants_shot(buf, 0.2, false, false))
	_ok("no_shot_reloading", not ShootingFeel.wants_shot(buf, 0.0, true, false))
	buf = ShootingFeel.tick_buffer(ShootingFeel.FIRE_BUFFER, false, false, false, 0.2)
	_ok("fire_buffer_expires", buf <= 0.0)
	var auto_buf := ShootingFeel.tick_buffer(0.0, false, true, true, 1.0 / 60.0)
	_ok("auto_hold_keeps_cadence", auto_buf > 0.0)
	var kicked := ShootingFeel.apply_recoil(0.0, 4.0, 1.0)
	_ok("recoil_kicks_aim", kicked != 0.0)
	var tracked := ShootingFeel.track_aim(0.0, 1.2, 1.0 / 60.0)
	_ok("aim_tracks_immediately", absf(tracked) > 0.4, "aim=%s" % tracked)
	_ok("mouse_aim_right", absf(ShootingFeel.mouse_aim(Vector2.ZERO, Vector2(10, 0))) < 0.001)
	_ok("pistol_recoil_present", ShootingFeel.recoil_degrees(pistol) > 1.0)
	_ok("fire_interval_positive", ShootingFeel.fire_interval(pistol) > 0.0)


func _test_barricade_states() -> void:
	_ok("vis_100", CombatResolver.visual_barricade_state(100) == "intact")
	_ok("vis_75", CombatResolver.visual_barricade_state(75) == "minor")
	_ok("vis_50", CombatResolver.visual_barricade_state(50) == "significant")
	_ok("vis_25", CombatResolver.visual_barricade_state(25) == "near_collapse")
	_ok("vis_0", CombatResolver.visual_barricade_state(0) == "destroyed")
	GameState.reset_run_economy()
	GameState.set_barricade_hp_pct("front", 100)
	_ok("b100", GameState.barricade_visual("front") == "intact")
	GameState.set_barricade_hp_pct("front", 75)
	_ok("b75", GameState.barricade_visual("front") == "minor")
	GameState.set_barricade_hp_pct("front", 50)
	_ok("b50", GameState.barricade_visual("front") == "significant")
	GameState.set_barricade_hp_pct("front", 25)
	_ok("b25", GameState.barricade_visual("front") == "near_collapse")
	var br := GameState._apply_barricade_damage("front", 999)
	_ok("breach_not_gameover", GameState.phase != GameState.Phase.GAME_OVER)
	_ok("breach_flag", br.get("breached", false) and GameState.barricade_visual("front") == "destroyed")
	_ok("breach_pursuit_mode", GameState.all_barricades_breached())


func _test_barricade_sections() -> void:
	GameState.reset_run_economy()
	GameState.location_id = "residential"
	GameState._init_barricades_for_location()
	var line: Dictionary = GameState.barricades["front"]
	_ok("four_sections", BarricadeSystem.SECTION_COUNT == 4 and line.sections.size() == 4)
	for i in range(4):
		_ok("section_full_%d" % i, is_equal_approx(GameState.barricade_section_hp("front", i), 100.0))
	GameState.damage_barricade_section("front", 2, 40.0)
	_ok("section_independent_hit", is_equal_approx(GameState.barricade_section_hp("front", 2), 60.0))
	_ok("other_section_untouched", is_equal_approx(GameState.barricade_section_hp("front", 0), 100.0))
	_ok("no_gap_until_zero", GameState.barricade_gap_index("front") < 0)
	GameState.damage_barricade_section("front", 1, 25.0)
	_ok("second_section_independent", is_equal_approx(GameState.barricade_section_hp("front", 1), 75.0))
	var br := GameState.damage_barricade_section("front", 2, 999.0)
	_ok("first_to_zero_breaks", GameState.barricade_gap_index("front") == 2, "gap=%s" % GameState.barricade_gap_index("front"))
	_ok("gap_flag_breached", br.get("breached", false) and GameState.barricades["front"].breached)
	_ok("remaining_sections_stand", GameState.barricade_section_hp("front", 0) > 0.0 and GameState.barricade_section_hp("front", 3) > 0.0)
	_ok("just_breached_once", br.get("just_breached", false))
	var plan := BarricadeSystem.plan_zombie_move(Vector2(600, 520), GameState.barricades["front"], 520.0, Vector2(180, 520), 0, 560.0)
	_ok("zombie_plans_gap", str(plan.action) == "enter_gap" and int(plan.section) == 2, str(plan))
	_ok("zombie_gap_pass_collision", bool(plan.pass_collision))
	var past := BarricadeSystem.plan_zombie_move(Vector2(480, 520), GameState.barricades["front"], 520.0, Vector2(180, 520), 0, 560.0)
	_ok("zombie_pursues_after_gap", str(past.action) == "pursue", str(past))
	GameState.reset_run_economy()
	GameState._init_barricades_for_location()
	var wall := BarricadeSystem.plan_zombie_move(Vector2(600, 520), GameState.barricades["front"], 520.0, Vector2(180, 520), 3, 560.0)
	_ok("zombie_approaches_intact", str(wall.action) == "approach")
	var at_wall := BarricadeSystem.plan_zombie_move(Vector2(530, 520), GameState.barricades["front"], 520.0, Vector2(180, 520), 3, 560.0)
	_ok("zombie_attacks_assigned_section", str(at_wall.action) == "attack" and int(at_wall.section) == 3, str(at_wall))


func _test_scavenge_and_survivors() -> void:
	GameState.reset_run_economy()
	GameState.seed_rng(7)
	_ok("buildings_four", Catalog.buildings.size() >= 4)
	for id in ["convenience", "houses", "garage", "business"]:
		_ok("building:" + id, Catalog.get_building(id) != null)
	var found_weapons: Dictionary = {}
	found_weapons["pistol"] = true
	for i in range(40):
		for bid in Catalog.buildings.keys():
			var loot: Dictionary = GameState.roll_loot(str(bid), 45)
			for w in loot.get("weapons", []):
				found_weapons[str(w)] = true
	for id in ["pistol", "revolver", "hunting_rifle", "shotgun", "assault_rifle", "baseball_bat"]:
		_ok("loot_can_roll:" + id, found_weapons.has(id) or GameState.weapon_in_any_loot_table(id))
	GameState.search_budget = 90
	var got := GameState.perform_search("garage", 30)
	_ok("search_sync_payload", got.has("building"))
	_ok("budget_spent", GameState.search_budget < 90)
	_ok("recruit_dee", GameState.recruit_survivor("dee"))
	_ok("assign_dee", GameState.assign_survivor("dee", "front"))
	_ok("assigned_post", str(GameState.survivors[0].get("post")) == "front")
	var hp0: float = float(GameState.survivors[0].hp)
	GameState.damage_survivor("dee", 10)
	_ok("survivor_takes_damage", float(GameState.survivors[0].hp) == hp0 - 10.0)


func _test_nights_and_locations() -> void:
	for n in [1, 2, 3]:
		var d: NightData = Catalog.get_night(n)
		_ok("night_%d" % n, d != null and d.waves.size() > 0)
	var n2: NightData = Catalog.get_night(2)
	var types: Array = []
	for w in n2.waves:
		for s in w.get("spawns", []):
			types.append(s.get("type"))
	_ok("night2_armored", "armored" in types)
	_ok("night2_armed", "armed" in types)
	var n3: NightData = Catalog.get_night(3)
	_ok("night3_heavier", n3.pressure > Catalog.get_night(1).pressure)
	_ok("loc_residential", Catalog.get_location("residential").lane_count == 1)
	_ok("loc_commercial", Catalog.get_location("commercial").lane_count >= 2)
	_ok("commercial_two_barriers", Catalog.get_location("commercial").barricade_ids.size() >= 2)
	GameState.night_index = 3
	GameState.ensure_player(1, "convict")
	GameState.ensure_player(2, "big_mike")
	GameState.player_runtime[2].downed = true
	GameState.player_runtime[2].hp = 0
	var result := GameState.resolve_night_end()
	_ok("coop_one_down_advances", result == "advance")
	_ok("downed_restored", GameState.player_runtime[2].downed == false)
	_ok("after_night3_location_select", GameState.phase == GameState.Phase.LOCATION_SELECT)
	GameState.select_location("commercial")
	_ok("selected_commercial", GameState.location_id == "commercial")
	_ok("commercial_barricades_init", GameState.barricades.has("front") and GameState.barricades.has("alley"))
	GameState.reset_run_economy()
	GameState.ensure_player(1, "convict")
	GameState.ensure_player(2, "big_mike")
	GameState.apply_player_damage(1, 999)
	GameState.apply_player_damage(2, 999)
	_ok("both_down_ends_run", GameState.phase == GameState.Phase.GAME_OVER)


func _test_pause_does_not_freeze() -> void:
	var pause: Node = load("res://scenes/ui/pause_menu.tscn").instantiate()
	add_child(pause)
	pause.visible = true
	_ok("pause_visible_without_tree_pause", pause.visible == true)
	_ok("tree_not_paused", get_tree().paused == false)
	if pause.has_method("is_tree_paused"):
		_ok("pause_api_not_paused", pause.is_tree_paused() == false)
	pause.queue_free()


func _test_night_scene_smoke() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok("night_scene_ready", night != null)
	var z: Node = night.spawn_test_zombie("standard", 0)
	await get_tree().process_frame
	_ok("zombie_spawned", z != null)
	if z:
		var w: WeaponData = Catalog.get_weapon("pistol")
		var hp0: float = z.hp
		z.take_hit(w, "body", 1)
		_ok("zombie_took_body_shot", z.hp < hp0)
		z.take_hit(Catalog.get_weapon("hunting_rifle"), "head", 1)
	var armored: Node = night.spawn_test_zombie("armored", 0)
	await get_tree().process_frame
	if armored:
		var helm0: float = armored.helmet_hp
		armored.take_hit(Catalog.get_weapon("pistol"), "head", 1)
		_ok("armored_helmet_hit", armored.helmet_hp < helm0)
	GameState.set_barricade_hp_pct("front", 0)
	_ok("breach_visual_destroyed", GameState.barricade_visual("front") == "destroyed")
	GameState.reset_run_economy()
	GameState._init_barricades_for_location()
	var runner: Node = night.spawn_test_zombie("standard", 0)
	await get_tree().process_frame
	if runner:
		runner.global_position = Vector2(548, 520)
		var x_before: float = runner.global_position.x
		GameState.damage_barricade_section("front", 0, 999.0)
		_ok("live_gap_opened", GameState.barricade_gap_index("front") == 0)
		for i in range(70):
			await get_tree().physics_frame
		_ok("zombie_walks_through_gap", runner.global_position.x < 520.0 and runner.global_position.x < x_before, "x=%s" % runner.global_position.x)
	night.queue_free()
	GameState.location_id = "commercial"
	GameState._init_barricades_for_location()
	var comm: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(comm)
	await get_tree().process_frame
	await get_tree().process_frame
	var info: Dictionary = comm.map_info
	_ok("commercial_loaded", GameState.location_id == "commercial")
	_ok("commercial_two_posts", info.get("posts", []).size() >= 2)
	_ok("commercial_two_barriers_live", GameState.barricades.size() >= 2)
	comm.queue_free()


func _test_skinny_zombie_anims() -> void:
	var tex: Texture2D = load("res://assets/sprites/zombies/skinny_zombie_sheet.png")
	_ok("skinny_sheet_loads", tex != null)
	var img: Image = tex.get_image() if tex else null
	_ok("skinny_sheet_has_size", img != null and img.get_width() > 8 and img.get_height() > 8)
	var has_alpha := img != null and img.detect_alpha() != Image.ALPHA_NONE
	_ok("skinny_sheet_rgba", img != null and (img.get_format() == Image.FORMAT_RGBA8 or has_alpha))
	_ok("skinny_sheet_transparent_corner", img != null and img.get_pixel(0, 0).a < 0.08)
	var found_opaque := false
	var y: int = 0
	while y < img.get_height() and not found_opaque:
		var x: int = 0
		while x < img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				found_opaque = true
				break
			x += 11
		y += 11
	_ok("skinny_sheet_has_opaque", found_opaque)

	_ok("lib_default_skinny", ZombieAnimationLibrary.DEFAULT_SET == "skinny")
	_ok("lib_has_skinny", ZombieAnimationLibrary.has_set("skinny"))
	_ok("lib_standard_maps_skinny", ZombieAnimationLibrary.set_for_type("standard") == "skinny")
	_ok("lib_skinny_maps_skinny", ZombieAnimationLibrary.set_for_type("skinny") == "skinny")

	var expected: Array = [
		"walk_left", "walk_right", "idle",
		"attack_left", "attack_right",
		"injured_torso", "injured_arm", "injured_leg",
		"hit_recoil", "hit_body_left", "hit_body_right",
		"hit_head_left", "hit_head_right",
		"death", "fall",
	]
	var counts := {
		"walk_left": 6, "walk_right": 6, "idle": 4,
		"attack_left": 4, "attack_right": 4,
		"injured_torso": 4, "injured_arm": 4, "injured_leg": 4,
		"hit_recoil": 4, "hit_body_left": 4, "hit_body_right": 4,
		"hit_head_left": 4, "hit_head_right": 4,
		"death": 6, "fall": 6,
	}
	var names := ZombieAnimationLibrary.animation_names()
	for n in expected:
		_ok("lib_defines:" + str(n), str(n) in names)

	var factory_sf: SpriteFrames = SpriteFactory.zombie_sprite_frames("skinny")
	_ok("factory_frames", factory_sf != null and factory_sf.has_animation("idle"))

	var sf: SpriteFrames = ZombieAnimationLibrary.sprite_frames_for("skinny")
	_ok("lib_frames_built", sf != null)
	if sf:
		for n in expected:
			_ok("sf_has:" + str(n), sf.has_animation(n))
			_ok("sf_count:" + str(n), sf.get_frame_count(n) == int(counts[n]), "got=%s" % sf.get_frame_count(n))

	ZombieAnimationLibrary.register_set(
		"bulky",
		"res://assets/sprites/zombies/skinny_zombie_sheet.png",
		"res://assets/sprites/zombies/skinny_zombie_sheet.json"
	)
	_ok("plug_bulky_has", ZombieAnimationLibrary.has_set("bulky"))
	_ok("plug_bulky_type", ZombieAnimationLibrary.set_for_type("bulky") == "bulky")
	var bulky_sf: SpriteFrames = ZombieAnimationLibrary.sprite_frames_for("bulky")
	_ok("plug_bulky_walk", bulky_sf != null and bulky_sf.has_animation("walk_left") and bulky_sf.get_frame_count("walk_left") == 6)
	_ok("plug_bulky_death", bulky_sf != null and bulky_sf.has_animation("death") and bulky_sf.get_frame_count("death") == 6)
	_ok("plug_fat_falls_back", ZombieAnimationLibrary.set_for_type("fat") == "fat" or ZombieAnimationLibrary.set_for_type("fat") == "skinny")
	ZombieAnimationLibrary.unregister_set("bulky")
	_ok("unplug_bulky", not ZombieAnimationLibrary.has_set("bulky"))

	var sm := ZombieAnimStateMachine.new()
	sm.set_moving(true)
	sm.set_facing_x(-1.0)
	sm.tick(0.016)
	_ok("sm_walk_left", sm.current_animation() == "walk_left")
	sm.set_facing_x(1.0)
	sm.tick(0.016)
	_ok("sm_walk_right", sm.current_animation() == "walk_right")
	sm.set_moving(false)
	sm.tick(0.016)
	_ok("sm_idle", sm.current_animation() == "idle")
	sm.notify_attack()
	_ok("sm_attack_right", sm.current_animation() == "attack_right")
	sm.tick(2.0)
	_ok("sm_after_attack_idle", sm.current_animation() == "idle")
	sm.notify_hit("body")
	_ok("sm_hit_body_right", sm.current_animation() == "hit_body_right")
	sm.tick(2.0)
	sm.set_moving(true)
	sm.tick(0.016)
	_ok("sm_injured_torso", sm.current_animation() == "injured_torso")
	sm.notify_hit("arm")
	_ok("sm_hit_recoil", sm.current_animation() == "hit_recoil")
	sm.tick(2.0)
	sm.tick(0.016)
	_ok("sm_injured_arm", sm.current_animation() == "injured_arm")
	sm.notify_hit("leg")
	sm.tick(2.0)
	sm.tick(0.016)
	_ok("sm_injured_leg", sm.current_animation() == "injured_leg")
	sm.set_facing_x(-1.0)
	sm.notify_hit("head")
	_ok("sm_hit_head_left", sm.current_animation() == "hit_head_left")
	sm.tick(2.0)
	sm.set_facing_x(1.0)
	sm.notify_hit("head")
	_ok("sm_hit_head_right", sm.current_animation() == "hit_head_right")
	sm.notify_death()
	_ok("sm_death", sm.current_animation() == "death")
	sm.notify_hit("body")
	_ok("sm_death_locked", sm.current_animation() == "death")
	sm.tick(2.0)
	_ok("sm_death_finished", sm.death_done)

	var scn: PackedScene = load("res://scenes/entities/zombie.tscn")
	_ok("zombie_scene_loads", scn != null)
	if scn == null:
		return
	var z: Node = scn.instantiate()
	add_child(z)
	await get_tree().process_frame
	var spr: Node = z.get_node_or_null("Sprite")
	_ok("zombie_sprite_is_animated", spr is AnimatedSprite2D)
	if spr is AnimatedSprite2D:
		var as2: AnimatedSprite2D = spr
		_ok("zombie_frames_assigned", as2.sprite_frames != null)
		if as2.sprite_frames:
			for n in expected:
				_ok("zombie_has:" + str(n), as2.sprite_frames.has_animation(n))
				_ok("zombie_count:" + str(n), as2.sprite_frames.get_frame_count(n) == int(counts[n]), "got=%s" % as2.sprite_frames.get_frame_count(n))
	_ok("zombie_uses_library_sm", z.get("anim_sm") != null)
	_ok("zombie_default_set_skinny", str(z.get("sprite_set_id")) == "skinny")
	if z.has_method("take_hit") and "hp" in z:
		var hp0: float = float(z.hp)
		z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
		_ok("zombie_hit_keeps_combat", float(z.hp) < hp0)
		if z.get("anim_sm") != null:
			_ok("zombie_hit_plays_body", str(z.anim_sm.current_animation()).begins_with("hit_body"))
	z.queue_free()
	await get_tree().process_frame


func _write_out() -> void:
	var d := {"passed": passed, "failed": failed, "results": results}
	DirAccess.make_dir_recursive_absolute(result_path.get_base_dir())
	var f := FileAccess.open(result_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "  "))
		f.close()
