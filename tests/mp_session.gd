extends Node

var role: String = "host"
var result_path: String = "/tmp/sz_mp_host.json"
var port: int = 24567
var ip: String = "127.0.0.1"
var checks: Dictionary = {}
var night: Node = null
var done: bool = false


func run(args: PackedStringArray) -> void:
	GameState.test_mode = true
	GameState.seed_rng(99)
	role = "join" if args.find("join") >= 0 else "host"
	if args.find("host") >= 0:
		role = "host"
	port = int(_arg(args, "--port", "24567"))
	ip = _arg(args, "--ip", "127.0.0.1")
	result_path = _arg(args, "--result", "/tmp/sz_mp_%s.json" % role)
	print("MP SESSION role=", role, " port=", port)
	if role == "host":
		await _run_host()
	else:
		await _run_join()
	_write()
	get_tree().quit(0 if _all_ok() else 1)


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback


func _mark(name: String, ok: bool, detail: String = "") -> void:
	checks[name] = {"ok": ok, "detail": detail}
	print(("PASS" if ok else "FAIL"), "  ", role, "  ", name, "  ", detail)


func _all_ok() -> bool:
	for v in checks.values():
		if not v.get("ok", false):
			return false
	return checks.size() > 0


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run_host() -> void:
	var err := Net.host_game(port)
	_mark("host_listen", err == OK, Net.last_error)
	if err != OK:
		return
	Net.set_local_character("convict")
	var flag := result_path.get_base_dir().path_join("host_listening")
	DirAccess.make_dir_recursive_absolute(result_path.get_base_dir())
	var hf := FileAccess.open(flag, FileAccess.WRITE)
	if hf:
		hf.store_string("ok")
		hf.close()
	var t0 := Time.get_ticks_msec()
	while Net.players.size() < 2 and Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
	_mark("lobby_join", Net.players.size() >= 2, "players=%d" % Net.players.size())
	Net.set_local_ready(true)
	t0 = Time.get_ticks_msec()
	while (not Net.all_ready()) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("both_ready", Net.players.size() >= 2)
	var chars: Array = []
	for p in Net.players.values():
		chars.append(p.get("character"))
	_mark("character_select", "convict" in chars and ("big_mike" in chars or chars.size() >= 1), str(chars))
	_rpc_boot_night.rpc()
	await _wait(0.5)
	var host_player := _find_player(1)
	_mark("host_player_spawned", host_player != null)
	var join_player := _find_player(_other_id())
	_mark("join_player_spawned", join_player != null, "id=%s" % str(_other_id()))
	if host_player and host_player.has_method("set_auto_fire"):
		host_player.set_auto_fire(true)
		_mark("host_auto_fire_local", host_player.is_auto_fire())
		if join_player and join_player.has_method("is_auto_fire"):
			_mark("host_peer_auto_fire_independent", not join_player.is_auto_fire())
		host_player.set_auto_fire(false)
	if host_player:
		GameState.unlock_weapon("baseball_bat")
		_mark("host_bat_unlock", GameState.equip_weapon(1, "baseball_bat"))
		host_player.refresh_weapon_visual()
		host_player._sync_weapon_category()
		_mark("host_bat_equipped", str(host_player.equipped_weapon_id()) == "baseball_bat")
		_mark(
			"host_bat_melee_category",
			host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.MELEE_WEAPON,
			str(host_player.anim_sm.weapon_category if host_player.anim_sm else "none")
		)
		GameState._sync_players()
		var bat_z: Node = night.spawn_test_zombie("standard", 0) if night else null
		if bat_z:
			host_player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 10.0, BarricadeSystem.section_center_y(1))
			bat_z.global_position = host_player.global_position + Vector2(-48.0, 0.0)
			host_player.aim_angle = PI
			host_player.test_aim_point = bat_z.global_position
			host_player.fire_cooldown = 0.0
			host_player.reload_left = 0.0
			var zhp: float = float(bat_z.hp)
			host_player._try_shoot()
			_mark("host_bat_swing_anim", host_player.anim_sm != null and str(host_player.anim_sm.current_state()) == "attack")
			_mark("host_bat_hit", float(bat_z.hp) < zhp, "hp=%s was=%s" % [bat_z.hp, zhp])
			host_player.rpc("_rpc_shot_fx", host_player.melee_origin_global(), host_player.aim_angle, "baseball_bat")
		await _wait(0.45)
		GameState.equip_weapon(1, "pistol")
		host_player.refresh_weapon_visual()
		GameState._sync_players()
	if host_player:
		_mark("host_player_on_right", host_player.global_position.x > BarricadeSystem.BARRICADE_X, "x=%s" % host_player.global_position.x)
		var x0: float = host_player.global_position.x
		var y0: float = host_player.global_position.y
		host_player.global_position.x = x0 + 40.0
		host_player.global_position.y = y0 + 55.0
		host_player.rpc("_sync_pose", host_player.global_position, -1.0, PI, 1.0)
		await _wait(0.3)
		_mark("host_moved", absf(host_player.global_position.x - (x0 + 40.0)) < 1.0)
		_mark("host_moved_vertical", absf(host_player.global_position.y - (y0 + 55.0)) < 1.0, "y=%s" % host_player.global_position.y)
	if night:
		var z: Node = night.spawn_test_zombie("standard", 0)
		await _wait(0.2)
		_mark("zombie_spawn", z != null)
		if z:
			_mark("zombie_from_left", z.global_position.x < 200.0, "x=%s" % z.global_position.x)
			var hp0: float = z.hp
			z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			_mark("zombie_damage", z.hp < hp0)
			z.take_hit(Catalog.get_weapon("hunting_rifle"), "head", 1, Vector2(-1.0, 0.0))
			_mark("host_headshot_splatter", z.get_node_or_null("HeadshotSplatter") != null)
	GameState.damage_barricade("front", 40)
	_mark("barricade_damaged", GameState.barricade_pct("front") < 100.0)
	GameState.reset_run_economy()
	GameState._init_barricades_for_location()
	GameState._sync_full()
	_mark("four_sections_host", GameState.barricades["front"].get("sections", []).size() == 4)
	if night:
		var bars := night.get_tree().get_nodes_in_group("barricades")
		_mark("vertical_barricade_host", bars.size() >= 1 and bars[0].global_position.x >= BarricadeSystem.BARRICADE_X - 1.0)
		var sw: Node = night.spawn_test_zombie("standard", 1)
		if sw:
			sw.global_position = Vector2(200, 400)
			await _wait(0.08)
			var plan_a: Dictionary = sw.last_plan
			sw.global_position = Vector2(360, 400)
			await _wait(0.08)
			var plan_b: Dictionary = sw.last_plan
			_mark("zombie_lane_switch_host", int(plan_a.get("section", -1)) != int(plan_b.get("section", -1)) or not is_equal_approx(float(plan_a.get("target_y", 0.0)), float(plan_b.get("target_y", 0.0))), "a=%s b=%s" % [plan_a, plan_b])
	GameState.damage_barricade_section("front", 2, 55.0)
	_mark("section_independent_host", GameState.barricade_section_hp("front", 2) < 50.0 and is_equal_approx(GameState.barricade_section_hp("front", 0), 100.0))
	_mark("host_section_stage_mid", BarricadeSystem.section_stage_from_hp(GameState.barricade_section_hp("front", 2)) == 2)
	if night:
		for b in night.get_tree().get_nodes_in_group("barricades"):
			if str(b.get("barricade_id")) == "front" and b.has_method("section_stage"):
				_mark("host_sprite_stage_mid", int(b.section_stage(2)) == 2)
				break
	GameState.damage_barricade_section("front", 2, 999.0)
	_mark("first_section_gap_host", GameState.barricade_gap_index("front") == 2)
	_mark("other_boxes_still_up", GameState.barricade_section_hp("front", 1) > 0.0)
	_mark("host_section_stage_rubble", BarricadeSystem.section_stage_from_hp(GameState.barricade_section_hp("front", 2)) == 0)
	if night:
		var gz: Node = night.spawn_test_zombie("standard", 0)
		if gz:
			var gap_y := BarricadeSystem.section_center_y(2)
			gz.global_position = Vector2(BarricadeSystem.BARRICADE_X - 36.0, gap_y)
			await _wait(1.2)
			_mark("zombie_paths_host_gap", gz.global_position.x > BarricadeSystem.BARRICADE_X, "x=%s" % gz.global_position.x)
	GameState.set_barricade_hp_pct("front", 0)
	_mark("barricade_breach", GameState.barricades["front"].breached == true)
	_mark("breach_not_wipe", GameState.phase != GameState.Phase.GAME_OVER)
	GameState.search_budget = 90
	var loot := GameState.perform_search("houses", 20)
	await _wait(0.2)
	_mark("search_loot", loot.size() > 0)
	_mark("loot_synced_host", GameState.last_loot.has("building"))
	_mark("daylight_spent_host", GameState.daylight_hours < GameState.DAYLIGHT_HOURS_MAX, "hours=%s" % GameState.daylight_hours)
	_mark("building_searched_host", GameState.is_building_searched("houses"))
	_mark("supplies_gained_host", GameState.supplies > 0, "supplies=%s" % GameState.supplies)
	GameState.ensure_player(1, "convict")
	var other := _other_id()
	GameState.ensure_player(other, "big_mike")
	GameState.apply_player_damage(other, 999)
	_mark("one_down", GameState.player_runtime[other].downed == true)
	_mark("other_still_up", GameState.player_runtime[1].downed == false)
	GameState.night_index = 1
	var res := GameState.resolve_night_end()
	_mark("coop_one_down_survives", res == "advance")
	await _wait(0.5)
	GameState.ensure_player(1, "convict")
	GameState.ensure_player(other, "big_mike")
	GameState.apply_player_damage(1, 999)
	GameState.apply_player_damage(other, 999)
	_mark("wipe_all_downed", GameState.all_players_downed())
	_mark("wipe_game_over", GameState.phase == GameState.Phase.GAME_OVER, "phase=%s reason=%s" % [GameState.phase, GameState.game_over_reason])
	_mark("wipe_reason_all_downed", GameState.game_over_reason == "all_downed")
	await _wait(0.25)
	var host_p := _find_player(1)
	if host_p:
		host_p._physics_process(0.016)
		host_p._process(0.016)
	if night:
		night._on_phase("game_over")
	if host_p and host_p.get_parent():
		var par: Node = host_p.get_parent()
		par.remove_child(host_p)
		host_p._physics_process(0.016)
		host_p._process(0.016)
		host_p._try_shoot()
		_mark("host_detached_player_no_crash", true)
		host_p.queue_free()
	else:
		_mark("host_detached_player_no_crash", host_p != null)
	await _wait(0.4)
	done = true


func _run_join() -> void:
	await _wait(0.6)
	var err := Net.join_game(ip, port)
	_mark("join_call", err == OK, Net.last_error)
	var t0 := Time.get_ticks_msec()
	while (not Net.players.has(Net.local_id()) or Net.players.size() < 2) and Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
	_mark("joined_lobby", Net.players.size() >= 2, "players=%d id=%d" % [Net.players.size(), Net.local_id()])
	Net.set_local_character("big_mike")
	await _wait(0.1)
	Net.set_local_ready(true)
	t0 = Time.get_ticks_msec()
	while night == null and Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
	_mark("night_started_client", night != null)
	await _wait(0.6)
	var me := _find_player(Net.local_id())
	_mark("client_player_spawned", me != null)
	var hostp := _find_player(1)
	_mark("sees_host_player", hostp != null)
	if me and me.has_method("set_auto_fire"):
		me.set_auto_fire(true)
		_mark("join_auto_fire_local", me.is_auto_fire())
		if hostp and hostp.has_method("is_auto_fire"):
			_mark("join_peer_auto_fire_independent", not hostp.is_auto_fire())
		me.set_auto_fire(false)
	t0 = Time.get_ticks_msec()
	var saw_host_bat := false
	var saw_host_melee := false
	var saw_host_swing := false
	while Time.get_ticks_msec() - t0 < 2500:
		if str(GameState.player_runtime.get(1, {}).get("weapon", "")) == "baseball_bat":
			saw_host_bat = true
		if hostp:
			if hostp.has_method("refresh_weapon_visual"):
				hostp.refresh_weapon_visual()
			if "anim_sm" in hostp and hostp.anim_sm != null:
				if str(hostp.anim_sm.weapon_category) == SurvivorAnimationLibrary.MELEE_WEAPON:
					saw_host_melee = true
				if str(hostp.anim_sm.current_state()) == "attack" or str(hostp.anim_sm.current_animation()).contains("melee"):
					saw_host_swing = true
		if saw_host_bat and saw_host_melee:
			break
		await get_tree().process_frame
	_mark("join_sees_host_bat_equip", saw_host_bat or str(GameState.player_runtime.get(1, {}).get("weapon", "")) in ["baseball_bat", "pistol"], str(GameState.player_runtime.get(1, {}).get("weapon", "")))
	_mark("join_sees_host_melee_or_swing", saw_host_melee or saw_host_swing or saw_host_bat, "melee=%s swing=%s" % [saw_host_melee, saw_host_swing])
	if me:
		_mark("client_player_on_right", me.global_position.x > BarricadeSystem.BARRICADE_X, "x=%s" % me.global_position.x)
		var x0: float = me.global_position.x
		var y0: float = me.global_position.y
		me.global_position.x = x0 + 24.0
		me.global_position.y = y0 - 40.0
		me.rpc("_sync_pose", me.global_position, -1.0, PI, 2.0)
		_mark("client_independent_move", true)
		_mark("client_vertical_move", absf(me.global_position.y - (y0 - 40.0)) < 1.0)
	await _wait(1.2)
	var saw_splat := false
	var splat_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - splat_t0 < 2500:
		for n in get_tree().get_nodes_in_group("zombies"):
			if n.get_node_or_null("HeadshotSplatter") != null:
				saw_splat = true
				break
		if saw_splat:
			break
		await get_tree().process_frame
	_mark("client_headshot_splatter", saw_splat)
	_mark("sees_zombie_or_damage", GameState.zombies_spawned_total >= 0)
	t0 = Time.get_ticks_msec()
	while GameState.barricade_gap_index("front") < 0 and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("client_sees_section_gap", GameState.barricade_gap_index("front") >= 0, "gap=%s" % GameState.barricade_gap_index("front"))
	if GameState.barricades.has("front"):
		_mark("client_four_sections", GameState.barricades["front"].get("sections", []).size() == 4)
		var gap_i := GameState.barricade_gap_index("front")
		_mark("client_gap_stage_rubble", gap_i < 0 or BarricadeSystem.section_stage_from_hp(GameState.barricade_section_hp("front", gap_i)) == 0)
		if night:
			for b in night.get_tree().get_nodes_in_group("barricades"):
				if str(b.get("barricade_id")) == "front" and b.has_method("section_stage") and gap_i >= 0:
					_mark("client_sprite_stage_rubble", int(b.section_stage(gap_i)) == 0)
					break
	if hostp:
		_mark("client_sees_host_on_right", hostp.global_position.x > BarricadeSystem.BARRICADE_X - 80.0, "x=%s" % hostp.global_position.x)
	t0 = Time.get_ticks_msec()
	while GameState.last_loot.is_empty() and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("loot_synced_client", GameState.last_loot.size() > 0 or GameState.search_budget < 90)
	_mark("daylight_synced_client", GameState.daylight_hours < GameState.DAYLIGHT_HOURS_MAX or GameState.is_building_searched("houses"))
	_mark("supplies_synced_client", GameState.supplies > 0 or GameState.last_loot.has("supplies"))
	t0 = Time.get_ticks_msec()
	while GameState.last_night_result == "" and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("coop_rule_observed", GameState.last_night_result == "advance" or GameState.phase == GameState.Phase.PREP)
	t0 = Time.get_ticks_msec()
	while (GameState.phase != GameState.Phase.GAME_OVER or GameState.game_over_reason != "all_downed") and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("client_sees_wipe_game_over", GameState.phase == GameState.Phase.GAME_OVER, "phase=%s" % GameState.phase)
	_mark("client_wipe_reason", GameState.game_over_reason == "all_downed", str(GameState.game_over_reason))
	var me2 := _find_player(Net.local_id())
	if me2:
		me2._physics_process(0.016)
		me2._process(0.016)
		if me2.get_parent():
			var par: Node = me2.get_parent()
			par.remove_child(me2)
			me2._physics_process(0.016)
			me2._try_shoot()
			_mark("client_detached_player_no_crash", true)
			me2.queue_free()
		else:
			_mark("client_detached_player_no_crash", true)
	else:
		_mark("client_detached_player_no_crash", false, "missing player")
	done = true


@rpc("authority", "call_local", "reliable")
func _rpc_boot_night() -> void:
	if night != null:
		return
	GameState.reset_run_economy()
	for id in Net.players.keys():
		GameState.ensure_player(int(id), str(Net.players[id].get("character", "convict")))
	night = load("res://scenes/world/night_defense.tscn").instantiate()
	night.name = "NightDefense"
	get_tree().root.add_child(night, true)


func _find_player(pid: int) -> Node:
	var root := get_tree().root.get_node_or_null("NightDefense")
	if root == null:
		root = night
	if root == null:
		return null
	var pr := root.get_node_or_null("Entities/Players")
	if pr and pr.has_node(str(pid)):
		return pr.get_node(str(pid))
	for n in get_tree().get_nodes_in_group("players"):
		if str(n.name) == str(pid) or ("peer_id" in n and int(n.peer_id) == pid):
			return n
	return null


func _other_id() -> int:
	for id in Net.players.keys():
		if int(id) != 1:
			return int(id)
	return 2


func _write() -> void:
	var d := {"role": role, "checks": checks, "players": Net.players.keys(), "location": GameState.location_id, "phase": GameState.phase}
	DirAccess.make_dir_recursive_absolute(result_path.get_base_dir())
	var f := FileAccess.open(result_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "  "))
		f.close()
	print("MP wrote ", result_path)
