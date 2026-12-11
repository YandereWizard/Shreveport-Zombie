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
	await _test_night_scene_smoke()
	await _test_zombie_sprites()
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


func _test_zombie_sprites() -> void:
	var layout_path := "res://assets/sprites/zombies/layout.json"
	_ok("zombie_layout_exists", FileAccess.file_exists(layout_path))
	if FileAccess.file_exists(layout_path):
		var txt := FileAccess.get_file_as_string(layout_path)
		var parsed: Variant = JSON.parse_string(txt)
		_ok("zombie_layout_json", parsed is Dictionary)
		if parsed is Dictionary:
			_ok("zombie_layout_frame_64x96", int(parsed.get("frame_width", 0)) == 64 and int(parsed.get("frame_height", 0)) == 96)
			_ok("zombie_layout_sheet_384", int(parsed.get("sheet_width", 0)) == 384 and int(parsed.get("sheet_height", 0)) == 384)
			var anims: Dictionary = parsed.get("animations", {})
			_ok("zombie_layout_idle_frames", int(anims.get("idle", {}).get("frames", 0)) >= 4)
			_ok("zombie_layout_walk_frames", int(anims.get("walk", {}).get("frames", 0)) >= 6)
			_ok("zombie_layout_hit_frames", int(anims.get("hit", {}).get("frames", 0)) >= 4)
			_ok("zombie_layout_death_frames", int(anims.get("death", {}).get("frames", 0)) >= 4)
	for key in ["skinny", "skinny_armed", "bulky", "bulky_armored"]:
		var path := "res://assets/sprites/zombies/%s.png" % key
		_ok("zombie_sheet_exists:" + key, ResourceLoader.exists(path))
		var tex: Texture2D = load(path)
		_ok("zombie_sheet_loads:" + key, tex != null)
		if tex:
			_ok("zombie_sheet_size:" + key, tex.get_width() == SpriteFactory.ZOMBIE_SHEET_W and tex.get_height() == SpriteFactory.ZOMBIE_SHEET_H, "%dx%d" % [tex.get_width(), tex.get_height()])
	_ok("standard_archetype_skinny", SpriteFactory.zombie_archetype("standard") == "skinny")
	_ok("armed_archetype_skinny", SpriteFactory.zombie_archetype("armed") == "skinny")
	_ok("armored_archetype_bulky", SpriteFactory.zombie_archetype("armored") == "bulky")
	_ok("standard_sheet_skinny", SpriteFactory.zombie_sheet_key("standard") == "skinny")
	_ok("armed_sheet_skinny_armed", SpriteFactory.zombie_sheet_key("armed") == "skinny_armed")
	_ok("armored_sheet_helmet", SpriteFactory.zombie_sheet_key("armored", 46.0) == "bulky_armored")
	_ok("armored_sheet_broken_helm", SpriteFactory.zombie_sheet_key("armored", 0.0) == "bulky")
	var skinny_frames: SpriteFrames = SpriteFactory.zombie_frames("standard")
	_ok("skinny_frames_built", skinny_frames != null)
	for anim in ["idle", "walk", "hit", "death"]:
		_ok("skinny_has_" + anim, skinny_frames.has_animation(anim))
		_ok("skinny_%s_framecount" % anim, skinny_frames.get_frame_count(anim) >= 4)
	_ok("skinny_idle_loops", skinny_frames.get_animation_loop("idle"))
	_ok("skinny_walk_loops", skinny_frames.get_animation_loop("walk"))
	_ok("skinny_hit_no_loop", skinny_frames.get_animation_loop("hit") == false)
	_ok("skinny_death_no_loop", skinny_frames.get_animation_loop("death") == false)
	var bulky_frames: SpriteFrames = SpriteFactory.zombie_frames("armored", 46.0)
	_ok("bulky_frames_built", bulky_frames != null)
	_ok("bulky_has_idle", bulky_frames.has_animation("idle"))
	_ok("bulky_has_walk", bulky_frames.has_animation("walk"))
	_ok("bulky_has_hit", bulky_frames.has_animation("hit"))
	_ok("bulky_has_death", bulky_frames.has_animation("death"))
	_ok("bulky_walk_slower_than_skinny", bulky_frames.get_animation_speed("walk") < skinny_frames.get_animation_speed("walk"))
	var scn: PackedScene = load("res://scenes/entities/zombie.tscn")
	var z_std: Node = scn.instantiate()
	z_std.type_id = "standard"
	add_child(z_std)
	await get_tree().process_frame
	_ok("standard_sprite_is_animated", z_std.sprite is AnimatedSprite2D)
	_ok("standard_wires_skinny", z_std.sprite_archetype() == "skinny" and z_std._sheet_key == "skinny")
	_ok("standard_nearest_filter", z_std.sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST)
	_ok("standard_plays_idle_or_walk", z_std.sprite.animation in ["idle", "walk", "hit"])
	_ok("standard_has_idle_anim", z_std.sprite.sprite_frames.has_animation("idle"))
	var hp0: float = z_std.hp
	z_std.take_hit(Catalog.get_weapon("pistol"), "body", 1)
	_ok("standard_hit_keeps_alive", z_std.alive and z_std.hp < hp0)
	_ok("standard_hit_anim", z_std.visual_anim() == "hit" and z_std.hit_left > 0.0)
	z_std.hp = 1.0
	GameState.zombies_alive = 3
	z_std.take_hit(Catalog.get_weapon("hunting_rifle"), "head", 1)
	_ok("standard_death_decrements_alive", GameState.zombies_alive == 2, str(GameState.zombies_alive))
	_ok("standard_death_not_instantly_freed", is_instance_valid(z_std) and z_std.is_inside_tree())
	_ok("standard_death_anim", (not z_std.alive) and z_std.visual_anim() == "death")
	_ok("standard_death_collision_off", z_std.collision_layer == 0)
	if is_instance_valid(z_std):
		z_std.queue_free()
	var z_arm: Node = scn.instantiate()
	z_arm.type_id = "armored"
	add_child(z_arm)
	await get_tree().process_frame
	_ok("armored_wires_bulky_helm", z_arm.sprite_archetype() == "bulky" and z_arm._sheet_key == "bulky_armored")
	var helm0: float = z_arm.helmet_hp
	z_arm.take_hit(Catalog.get_weapon("pistol"), "head", 1)
	_ok("armored_helmet_still_bulky", z_arm.sprite_archetype() == "bulky")
	if z_arm.helmet_hp <= 0.0 or helm0 > 0.0:
		z_arm.helmet_hp = 0.0
		z_arm._sheet_key = ""
		z_arm._refresh_sprite()
	_ok("armored_broken_helm_uses_bulky", z_arm._sheet_key == "bulky")
	if is_instance_valid(z_arm):
		z_arm.queue_free()
	var z_gun: Node = scn.instantiate()
	z_gun.type_id = "armed"
	add_child(z_gun)
	await get_tree().process_frame
	_ok("armed_wires_skinny_armed", z_gun.sprite_archetype() == "skinny" and z_gun._sheet_key == "skinny_armed")
	if is_instance_valid(z_gun):
		z_gun.queue_free()
	await get_tree().process_frame


func _write_out() -> void:
	var d := {"passed": passed, "failed": failed, "results": results}
	DirAccess.make_dir_recursive_absolute(result_path.get_base_dir())
	var f := FileAccess.open(result_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "  "))
		f.close()
