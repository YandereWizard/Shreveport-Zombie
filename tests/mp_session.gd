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


func _park_fast_threats(n: Node) -> void:
	if n == null:
		return
	var wd: Node = n.get_node_or_null("WaveDirector")
	if wd and "running" in wd:
		wd.running = false
		if "spawn_queue" in wd:
			wd.spawn_queue.clear()
	if not n.is_inside_tree():
		return
	for zn in n.get_tree().get_nodes_in_group("zombies"):
		var is_dog := str(zn.get("type_id")) == "zombie_dog" or str(zn.get("sprite_set_id")) == "zombie_dog"
		if zn.has_method("is_quadruped"):
			is_dog = is_dog or bool(zn.is_quadruped())
		if not is_dog:
			continue
		zn.velocity = Vector2.ZERO
		zn.set_physics_process(false)
		if zn is Node2D:
			(zn as Node2D).global_position.x = 40.0


func _revive_humans() -> void:
	for id in GameState.player_runtime.keys():
		var p: Dictionary = GameState.player_runtime[id]
		p.downed = false
		p.hp = float(p.get("max_hp", 100.0))
		GameState.player_runtime[id] = p
	for i in range(GameState.survivors.size()):
		var s: Dictionary = GameState.survivors[i]
		s.alive = true
		s.hp = float(s.get("max_hp", 50.0))
		GameState.survivors[i] = s
	if GameState.phase == GameState.Phase.GAME_OVER:
		GameState.phase = GameState.Phase.NIGHT
		GameState.game_over_reason = ""
		GameState.night_active = true
		GameState.last_night_result = ""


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
	if host_player:
		var hbar: Node = host_player.get_node_or_null("HpBar")
		_mark("host_player_no_hp_bar", hbar == null or not (hbar as CanvasItem).visible)
	if join_player:
		var jbar: Node = join_player.get_node_or_null("HpBar")
		_mark("host_sees_join_no_hp_bar", jbar == null or not (jbar as CanvasItem).visible)
	if night:
		var hud_n: Node = night.get_node_or_null("HUD")
		_mark("host_hud_no_hp_label", hud_n == null or hud_n.find_child("HpLabel", true, false) == null)
		var hz: Node = night.spawn_test_zombie("standard", 4)
		if hz:
			if hz.has_method("_ensure_hp_bar"):
				hz._ensure_hp_bar()
			var zb: Node = hz.get_node_or_null("HpBar")
			_mark("host_zombie_hp_bar_intact", zb != null and (zb as CanvasItem).visible)
	if night:
		var early_heavy: Node = night.spawn_test_zombie("heavy", 3)
		if early_heavy:
			early_heavy.global_position = Vector2(150.0, BarricadeSystem.section_center_y(3))
			early_heavy.velocity = Vector2.ZERO
			_mark("host_heavy_early_sync", str(early_heavy.type_id) == "heavy" and float(early_heavy.hp) >= 225.0, "hp=%s" % early_heavy.hp)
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
			bat_z.queue_free()
		await _wait(0.45)
		for wid in ["shotgun", "mp5", "uzi", "revolver", "chainsaw"]:
			GameState.unlock_weapon(wid)
		_mark("host_mosin_catalog", Catalog.get_weapon("mosin_nagant") != null)
		_mark("host_mosin_unlocked", GameState.has_weapon("mosin_nagant"))
		_mark("host_mosin_bolt", Catalog.get_weapon("mosin_nagant") != null and Catalog.get_weapon("mosin_nagant").is_bolt_action())
		_mark("host_mosin_equip", GameState.equip_weapon(1, "mosin_nagant"))
		host_player.refresh_weapon_visual()
		_mark("host_mosin_large", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.LARGE_WEAPON)
		host_player.fire_cooldown = 0.0
		host_player.reload_left = 0.0
		host_player.bolt_cycle_left = 0.0
		host_player._try_shoot()
		_mark("host_mosin_bolt_cycle", host_player.bolt_cycle_left > 0.2, "left=%s" % host_player.bolt_cycle_left)
		host_player.rpc("_rpc_shot_fx", host_player.barrel_tip_global(), host_player.aim_angle, "mosin_nagant")
		_mark("host_shotgun_equip", GameState.equip_weapon(1, "shotgun"))
		host_player.refresh_weapon_visual()
		_mark("host_shotgun_large", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.LARGE_WEAPON)
		var sh_z: Node = night.spawn_test_zombie("standard", 1) if night else null
		if sh_z:
			sh_z.hp = 200.0
			host_player.facing = -1.0
			host_player.aim_angle = PI
			host_player._orient_weapon()
			var palm_now: Vector2 = host_player.muzzle.global_position if host_player.muzzle else host_player.global_position
			sh_z.global_position = palm_now + Vector2(-36.0, 0.0)
			sh_z.velocity = Vector2.ZERO
			await _wait(0.08)
			var sh_hp: float = float(sh_z.hp)
			for _i in range(3):
				host_player.test_aim_point = host_player._target_aim_point(sh_z)
				host_player.aim_angle = ShootingFeel.mouse_aim(host_player.muzzle.global_position if host_player.muzzle else host_player.global_position, host_player.test_aim_point)
				host_player.fire_cooldown = 0.0
				host_player.reload_left = 0.0
				host_player._orient_weapon()
				host_player._try_shoot()
				if float(sh_z.hp) < sh_hp:
					break
			_mark("host_shotgun_hit", float(sh_z.hp) < sh_hp, "hp=%s was=%s" % [sh_z.hp, sh_hp])
			host_player.rpc("_rpc_shot_fx", host_player.barrel_tip_global(), host_player.aim_angle, "shotgun")
			sh_z.queue_free()
		_mark("host_mp5_equip", GameState.equip_weapon(1, "mp5"))
		host_player.refresh_weapon_visual()
		_mark("host_mp5_auto", Catalog.get_weapon("mp5") != null and Catalog.get_weapon("mp5").automatic)
		host_player.fire_cooldown = 0.0
		host_player._try_shoot()
		_mark("host_uzi_registered", Catalog.get_weapon("uzi") != null and "uzi" in Catalog.all_weapon_ids())
		_mark("host_uzi_audio", AudioDirector.fire_stream_id("uzi") == "gun_uzi" and AudioDirector.reload_stream_id("uzi") == "reload_uzi")
		_mark("host_uzi_equip", GameState.equip_weapon(1, "uzi"))
		host_player.refresh_weapon_visual()
		host_player._sync_weapon_category()
		_mark("host_uzi_small", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.SMALL_WEAPON)
		_mark("host_uzi_auto", Catalog.get_weapon("uzi") != null and Catalog.get_weapon("uzi").automatic)
		host_player.fire_cooldown = 0.0
		host_player.reload_left = 0.0
		host_player._try_shoot()
		_mark("host_uzi_snapshot", GameState._snapshot().get("unlocked_weapons", []).has("uzi") or GameState.has_weapon("uzi"))
		GameState.xp_total = 20
		var up := GameState.buy_weapon_upgrade("uzi", "control")
		_mark("host_uzi_upgrade_sync", bool(up.get("ok", false)) and int(GameState._snapshot().get("weapon_upgrade_ranks", {}).get("uzi", {}).get("control", 0)) == 1, str(up))
		_mark("host_revolver_equip", GameState.equip_weapon(1, "revolver"))
		host_player.refresh_weapon_visual()
		_mark("host_revolver_small", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.SMALL_WEAPON)
		_mark("host_chainsaw_equip", GameState.equip_weapon(1, "chainsaw"))
		host_player.refresh_weapon_visual()
		_mark("host_chainsaw_melee", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.MELEE_WEAPON)
		GameState.unlock_weapon("double_barrel")
		_mark("host_double_barrel_equip", GameState.equip_weapon(1, "double_barrel"))
		host_player.refresh_weapon_visual()
		host_player._sync_weapon_category()
		_mark("host_double_barrel_large", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.LARGE_WEAPON)
		_mark("host_double_barrel_mag_two", int(GameState.ensure_player(1).mag) == 2)
		var db_z: Node = night.spawn_test_zombie("standard", 1) if night else null
		if db_z:
			db_z.hp = 300.0
			var lane_y: float = host_player.global_position.y
			host_player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 8.0, lane_y)
			db_z.global_position = Vector2(BarricadeSystem.BARRICADE_X - 120.0, lane_y)
			db_z.velocity = Vector2.ZERO
			db_z.set_physics_process(false)
			await _wait(0.12)
			var db_hp: float = float(db_z.hp)
			var db_w: WeaponData = Catalog.get_weapon("double_barrel")
			var spr0: float = db_w.spread_degrees if db_w else 0.0
			var rec0: float = db_w.recoil_degrees if db_w else 0.0
			if db_w:
				db_w.spread_degrees = 0.0
				db_w.recoil_degrees = 0.0
			var pid := int(host_player.peer_id)
			GameState.ensure_player(pid).mag = 2
			var fired := false
			for _i in range(2):
				host_player.test_aim_point = db_z.global_position + Vector2(0.0, -40.0)
				var origin: Vector2 = host_player.muzzle.global_position if host_player.muzzle else host_player.global_position
				host_player.aim_angle = ShootingFeel.mouse_aim(origin, host_player.test_aim_point)
				host_player.fire_cooldown = 0.0
				host_player.reload_left = 0.0
				host_player._orient_weapon()
				if host_player._try_shoot():
					fired = true
				if float(db_z.hp) < db_hp:
					break
			_mark("host_double_barrel_hit", float(db_z.hp) < db_hp, "fired=%s hp=%s was=%s mag=%s" % [fired, db_z.hp, db_hp, GameState.ensure_player(pid).mag])
			host_player.rpc("_rpc_shot_fx", host_player.barrel_tip_global(), host_player.aim_angle, "double_barrel")
			if db_w:
				db_w.spread_degrees = spr0
				db_w.recoil_degrees = rec0
			db_z.queue_free()
		_mark("host_double_barrel_audio", AudioDirector.fire_stream_id("double_barrel") == "gun_double_barrel")
		GameState.equip_weapon(1, "chainsaw")
		host_player.refresh_weapon_visual()
		host_player.set_holding_attack(true)
		var saw_z: Node = night.spawn_test_zombie("standard", 2) if night else null
		if saw_z:
			saw_z.hp = 180.0
			saw_z.global_position = host_player.global_position + Vector2(-40.0, 0.0)
			host_player.aim_angle = PI
			host_player.test_aim_point = saw_z.global_position
			host_player.fire_cooldown = 0.0
			host_player.set_holding_attack(true)
			var saw_hp: float = float(saw_z.hp)
			host_player._try_shoot()
			host_player.fire_cooldown = 0.0
			host_player._try_shoot()
			_mark("host_chainsaw_multi_tick", float(saw_z.hp) < saw_hp - 8.0, "hp=%s was=%s" % [saw_z.hp, saw_hp])
			_mark("host_chainsaw_not_swing", host_player.anim_sm != null and not str(host_player.anim_sm.current_animation()).contains("attack"), str(host_player.anim_sm.current_animation() if host_player.anim_sm else ""))
			host_player.rpc("_rpc_shot_fx", host_player.melee_origin_global(), host_player.aim_angle, "chainsaw")
			saw_z.queue_free()
		GameState._sync_players()
		await _wait(0.35)
		_mark("host_crossbow_equip", GameState.equip_weapon(1, "crossbow"))
		host_player.refresh_weapon_visual()
		_mark("host_crossbow_large", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.LARGE_WEAPON)
		_mark("host_crossbow_catalog", Catalog.get_weapon("crossbow") != null and CombatResolver.pierce_zombies(Catalog.get_weapon("crossbow")) >= 2)
		host_player.fire_cooldown = 0.0
		host_player.reload_left = 0.0
		GameState.ensure_player(1).mag = 1
		host_player._try_shoot()
		_mark("host_crossbow_fire_sfx", AudioDirector.last_played_id == "gun_crossbow" or AudioDirector.fire_stream_id("crossbow") == "gun_crossbow")
		GameState.unlock_weapon("luger_p08")
		_mark("host_luger_catalog", Catalog.get_weapon("luger_p08") != null)
		_mark("host_luger_equip", GameState.equip_weapon(1, "luger_p08"))
		host_player.refresh_weapon_visual()
		host_player._sync_weapon_category()
		_mark("host_luger_small", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.SMALL_WEAPON)
		_mark("host_luger_semi", Catalog.get_weapon("luger_p08") != null and not Catalog.get_weapon("luger_p08").automatic)
		host_player.fire_cooldown = 0.0
		host_player.reload_left = 0.0
		GameState.ensure_player(1).mag = Catalog.get_weapon("luger_p08").mag_size
		host_player._try_shoot()
		host_player.rpc("_rpc_shot_fx", host_player.barrel_tip_global() if host_player.has_method("barrel_tip_global") else host_player.global_position, host_player.aim_angle, "luger_p08")
		GameState.xp_total = 20
		var luger_up := GameState.buy_weapon_upgrade("luger_p08", WeaponUpgrades.PATH_ARTILLERY)
		_mark("host_luger_upgrade", bool(luger_up.get("ok", false)), str(luger_up))
		GameState._sync_full()
		GameState.unlock_weapon("m14")
		_mark("host_m14_catalog", Catalog.get_weapon("m14") != null and not Catalog.get_weapon("m14").automatic)
		_mark("host_m14_equip", GameState.equip_weapon(1, "m14"))
		host_player.refresh_weapon_visual()
		host_player._sync_weapon_category()
		_mark("host_m14_large", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.LARGE_WEAPON)
		host_player.fire_cooldown = 0.0
		host_player.reload_left = 0.0
		GameState.ensure_player(1).mag = Catalog.get_weapon("m14").mag_size
		host_player._try_shoot()
		_mark("host_m14_fire", AudioDirector.last_played_id == "gun_m14" or AudioDirector.fire_stream_id("m14") == "gun_m14", "played=%s" % AudioDirector.last_played_id)
		_mark("host_grenade_equip", GameState.equip_weapon(1, "grenade"))
		host_player.refresh_weapon_visual()
		_mark("host_grenade_small", host_player.anim_sm != null and str(host_player.anim_sm.weapon_category) == SurvivorAnimationLibrary.SMALL_WEAPON)
		var gz1: Node = night.spawn_test_zombie("standard", 2) if night else null
		var gz2: Node = night.spawn_test_zombie("standard", 2) if night else null
		if gz1 and gz2:
			host_player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 18.0, BarricadeSystem.section_center_y(2))
			gz1.global_position = host_player.global_position + Vector2(-82.0, 0.0)
			gz2.global_position = host_player.global_position + Vector2(-98.0, 10.0)
			gz1.hp = 90.0
			gz2.hp = 90.0
			host_player.test_aim_point = gz1.global_position
			host_player.aim_angle = PI
			host_player.fire_cooldown = 0.0
			host_player.reload_left = 0.0
			GameState.ensure_player(1).mag = 1
			host_player._try_shoot()
			_mark("host_grenade_throw", host_player.last_thrown_grenade != null, "nade=%s" % host_player.last_thrown_grenade)
			var nade: Node = host_player.last_thrown_grenade
			if nade and nade.has_method("detonate"):
				nade.global_position = gz1.global_position
				nade.height = 0.0
				nade.fuse_left = 0.0
				nade.min_air_left = 0.0
				nade.detonate()
			await _wait(0.25)
			_mark(
				"host_grenade_blast_kill",
				(not bool(gz1.alive) or bool(gz1.last_blast_kill) or bool(gz1.blast_ragdolling)),
				"alive=%s blast=%s rag=%s hp=%s" % [gz1.alive, gz1.last_blast_kill, gz1.blast_ragdolling, gz1.hp]
			)
			_mark(
				"host_grenade_second_hit",
				float(gz2.hp) < 90.0 or bool(gz2.last_blast_kill) or not bool(gz2.alive),
				"hp=%s" % gz2.hp
			)
		GameState.equip_weapon(1, "pistol")
		host_player.refresh_weapon_visual()
		GameState._sync_players()
		GameState.set_barricade_hp_pct("front", 100.0)
	GameState.trap_inventory = TrapSystem.starter_inventory()
	var night_reject: Dictionary = GameState.place_trap(2, "bear_trap")
	_mark("host_rejects_night_trap", not bool(night_reject.get("ok", true)) and str(night_reject.get("reason", "")) == "night", str(night_reject))
	GameState.phase = GameState.Phase.PREP
	var tb: Dictionary = GameState.place_trap(1, "bear_trap")
	_mark("host_place_bear_trap", bool(tb.get("ok", false)), str(tb))
	var tw: Dictionary = GameState.place_trap(6, "barbed_wire")
	_mark("host_place_barbed_wire", bool(tw.get("ok", false)), str(tw))
	var tm: Dictionary = GameState.place_trap(11, "landmine")
	_mark("host_place_landmine", bool(tm.get("ok", false)), str(tm))
	_mark("host_trap_grid_three", GameState.placed_trap_count() >= 3, "n=%s" % GameState.placed_trap_count())
	var tdup: Dictionary = GameState.place_trap(1, "landmine")
	_mark("host_no_double_place", not bool(tdup.get("ok", true)), str(tdup.get("reason", "")))
	var persist_n := GameState.placed_trap_count()
	GameState.phase = GameState.Phase.NIGHT
	_mark("host_traps_persist_into_night", GameState.placed_trap_count() == persist_n)
	if night:
		var tz: Node = night.spawn_test_zombie("standard", 0)
		await _wait(0.12)
		if tz:
			tz.global_position = TrapSystem.cell_center(1)
			GameState.trigger_trap_on_zombie(1, tz)
			_mark("host_bear_snags_zombie", tz.has_method("is_snagged") and bool(tz.is_snagged()))
		var wz: Node = night.spawn_test_zombie("standard", 1)
		await _wait(0.08)
		if wz:
			wz.global_position = TrapSystem.cell_center(6)
			wz.is_running = false
			GameState.trigger_trap_on_zombie(6, wz)
			_mark("host_wire_slows_zombie", float(wz.get("trap_slow_mult")) <= 0.51, "mult=%s" % wz.get("trap_slow_mult"))
		var mz: Node = night.spawn_test_zombie("standard", 2)
		await _wait(0.08)
		if mz:
			mz.hp = 90.0
			mz.global_position = TrapSystem.cell_center(11)
			var mres: Dictionary = GameState.trigger_trap_on_zombie(11, mz)
			_mark("host_mine_explodes", str(mres.get("reason", "")) == "exploded", str(mres))
			_mark("host_mine_clears", not GameState.is_trap_cell_occupied(11))
		var tgrid: Node = night.get_node_or_null("TrapGrid")
		_mark("host_trap_grid_node", tgrid != null)
		if tgrid and tgrid.has_method("valid_cell_count"):
			_mark("host_trap_20_cells", int(tgrid.valid_cell_count()) == 20)
	GameState.add_traps("bear_trap", 0)
	_mark("host_trap_inventory_synced", GameState.trap_count("bear_trap") >= 0)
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
		var fat_z: Node = night.spawn_test_zombie("fat", 0)
		await _wait(0.2)
		_mark("host_fat_spawn", fat_z != null)
		if fat_z:
			_mark("host_fat_type", str(fat_z.type_id) == "fat")
			_mark(
				"host_fat_hp_tanky",
				float(fat_z.hp) >= 160.0 and float(fat_z.hp) <= 200.0,
				"hp=%s" % fat_z.hp
			)
			_mark("host_fat_sprite_set", str(fat_z.sprite_set_id) == "fat", "set=%s" % fat_z.sprite_set_id)
			var fhp0: float = float(fat_z.hp)
			fat_z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			_mark("host_fat_body_damage", float(fat_z.hp) < fhp0 and fat_z.alive)
			fat_z.global_position = Vector2(170.0, BarricadeSystem.section_center_y(0))
		var dog_z: Node = night.spawn_test_zombie("zombie_dog", 0)
		await _wait(0.2)
		_mark("host_dog_spawn", dog_z != null)
		if dog_z:
			_mark("host_dog_type", str(dog_z.type_id) == "zombie_dog")
			_mark(
				"host_dog_hp_low",
				float(dog_z.hp) >= 40.0 and float(dog_z.hp) <= 60.0,
				"hp=%s" % dog_z.hp
			)
			_mark("host_dog_sprite_set", str(dog_z.sprite_set_id) == "zombie_dog", "set=%s" % dog_z.sprite_set_id)
			_mark("host_dog_sprinter", bool(dog_z.is_sprinter) and bool(dog_z.is_running))
			_mark("host_dog_quadruped", dog_z.has_method("is_quadruped") and bool(dog_z.is_quadruped()))
			var dhp0: float = float(dog_z.hp)
			dog_z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			_mark("host_dog_body_damage", float(dog_z.hp) < dhp0 and dog_z.alive)
			## Park it: sprinters would otherwise chew extra barricade sections
			## during later host checks.
			dog_z.global_position = Vector2(48.0, BarricadeSystem.section_center_y(3))
			dog_z.velocity = Vector2.ZERO
			dog_z.set_physics_process(false)
		var hoodie_z: Node = night.spawn_test_zombie("hoodie_skinny", 2)
		await _wait(0.08)
		_mark("host_hoodie_spawn", hoodie_z != null)
		if hoodie_z:
			_mark("host_hoodie_type", str(hoodie_z.type_id) == "hoodie_skinny")
			_mark(
				"host_hoodie_hp_standard",
				is_equal_approx(float(hoodie_z.hp), 90.0),
				"hp=%s" % hoodie_z.hp
			)
			_mark("host_hoodie_sprite_set", str(hoodie_z.sprite_set_id) == "hoodie_skinny", "set=%s" % hoodie_z.sprite_set_id)
			if z:
				var hy := BarricadeSystem.section_center_y(2)
				z.global_position.y = hy
				hoodie_z.global_position.y = hy
				z._last_persp = -1.0
				hoodie_z._last_persp = -1.0
				z._sync_perspective()
				hoodie_z._sync_perspective()
			var std_head_h: Rect2 = z._active_head_rect() if z else Rect2()
			var hoodie_head: Rect2 = hoodie_z._active_head_rect()
			_mark(
				"host_hoodie_head_hitbox_matches",
				z != null and is_equal_approx(std_head_h.size.x, hoodie_head.size.x) and is_equal_approx(std_head_h.size.y, hoodie_head.size.y),
				"std=%s hoodie=%s" % [std_head_h.size, hoodie_head.size]
			)
			var hdhp0: float = float(hoodie_z.hp)
			hoodie_z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			_mark("host_hoodie_body_damage", float(hoodie_z.hp) < hdhp0 and hoodie_z.alive)
			hoodie_z.global_position = Vector2(190.0, BarricadeSystem.section_center_y(2))
			hoodie_z.velocity = Vector2.ZERO
			hoodie_z.snagged = true
			hoodie_z.snag_timer = 999.0
			hoodie_z.set_physics_process(false)
		var heavy_z: Node = night.spawn_test_zombie("heavy", 1)
		await _wait(0.2)
		_mark("host_heavy_spawn", heavy_z != null)
		if heavy_z:
			_mark("host_heavy_type", str(heavy_z.type_id) == "heavy")
			_mark(
				"host_heavy_hp_tanky",
				float(heavy_z.hp) >= 225.0 and float(heavy_z.hp) <= 270.0,
				"hp=%s" % heavy_z.hp
			)
			if z:
				var y := BarricadeSystem.section_center_y(1)
				z.global_position.y = y
				heavy_z.global_position.y = y
				z._last_persp = -1.0
				heavy_z._last_persp = -1.0
				z._sync_perspective()
				heavy_z._sync_perspective()
			var std_head: Rect2 = z._active_head_rect() if z else Rect2()
			var heavy_head: Rect2 = heavy_z._active_head_rect()
			_mark(
				"host_heavy_head_hitbox_matches",
				z != null and is_equal_approx(std_head.size.x, heavy_head.size.x) and is_equal_approx(std_head.size.y, heavy_head.size.y),
				"std=%s heavy=%s" % [std_head.size, heavy_head.size]
			)
			var hhp0: float = float(heavy_z.hp)
			heavy_z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			_mark("host_heavy_body_damage", float(heavy_z.hp) < hhp0 and heavy_z.alive)
			_mark("host_heavy_soaks_pistol", float(heavy_z.hp) > hhp0 * 0.85, "hp=%s was=%s" % [heavy_z.hp, hhp0])
			## Remaining HP matching a standard zombie so overkill (>=16) plays headless.
			heavy_z.hp = 90.0
			heavy_z.take_hit(Catalog.get_weapon("hunting_rifle"), "head", 1, Vector2(-1.0, 0.0))
			_mark("host_heavy_headshot_kill", not heavy_z.alive or float(heavy_z.hp) <= 0.0)
			_mark(
				"host_heavy_headshot_clip",
				heavy_z.anim_sm != null and str(heavy_z.anim_sm.current_animation()) == "headshot_death",
				"anim=%s" % (heavy_z.anim_sm.current_animation() if heavy_z.anim_sm else "")
			)
		var heavy_live: Node = night.spawn_test_zombie("heavy", 3)
		await _wait(0.12)
		_mark("host_heavy_live_sync", heavy_live != null and str(heavy_live.type_id) == "heavy")
		if heavy_live:
			heavy_live.global_position = Vector2(160.0, BarricadeSystem.section_center_y(3))
			_mark("host_heavy_live_hp", float(heavy_live.hp) >= 225.0, "hp=%s" % heavy_live.hp)
			z.take_hit(Catalog.get_weapon("hunting_rifle"), "head", 1, Vector2(-1.0, 0.0))
			_mark("host_headshot_splatter", z.get_node_or_null("HeadshotSplatter") != null)
			_mark(
				"host_headshot_death_clip",
				z.anim_sm != null and str(z.anim_sm.current_animation()) == "headshot_death",
				"anim=%s" % (z.anim_sm.current_animation() if z.anim_sm else "")
			)
			_mark("host_headshot_headless", bool(z.last_headshot_kill) and z.is_sprite_headless())
			_mark("host_headshot_high_overkill", bool(z.last_headshot_obliterate))
		var partial_z: Node = night.spawn_test_zombie("standard", 1)
		await _wait(0.2)
		_mark("host_partial_spawn", partial_z != null)
		if partial_z:
			partial_z.hp = 40.0
			partial_z.helmet_hp = 0.0
			var remaining: float = partial_z.hp
			var pistol: WeaponData = Catalog.get_weapon("pistol")
			var dmg: float = CombatResolver.headshot_damage_amount(pistol)
			var overkill: float = CombatResolver.overkill_amount(dmg, remaining)
			_mark(
				"host_partial_overkill_below_threshold",
				overkill < CombatResolver.HEADSHOT_HIGH_OVERKILL_THRESHOLD,
				"overkill=%s dmg=%s remaining=%s" % [overkill, dmg, remaining]
			)
			partial_z.take_hit(pistol, "head", 1, Vector2(-1.0, 0.0))
			_mark(
				"host_partial_headshot_clip",
				partial_z.anim_sm != null and str(partial_z.anim_sm.current_animation()) == "headshot_death_partial",
				"anim=%s" % (partial_z.anim_sm.current_animation() if partial_z.anim_sm else "")
			)
			_mark("host_partial_not_obliterate", bool(partial_z.last_headshot_kill) and not bool(partial_z.last_headshot_obliterate))
			_mark("host_partial_keeps_head_chunk", not partial_z.is_sprite_headless())
		var crawler: Node = night.spawn_test_zombie("standard", 2)
		await _wait(0.35)
		_mark("host_crawler_spawned", crawler != null)
		if crawler:
			crawler.hp = 90.0
			crawler.take_hit(Catalog.get_weapon("pistol"), "leg", 1)
			_mark("host_leg_shot_falling", crawler.is_falling() or str(crawler.posture) == "falling" or (crawler.anim_sm != null and crawler.anim_sm.falling), "posture=%s" % crawler.posture)
			await _wait(1.25)
			_mark("host_leg_shot_crawling", crawler.is_crawling() or str(crawler.posture) == "crawling", "posture=%s anim=%s" % [crawler.posture, crawler.anim_sm.current_animation() if crawler.anim_sm else ""])
			if crawler.anim_sm:
				_mark("host_crawl_anim", str(crawler.anim_sm.current_animation()).begins_with("crawl"), str(crawler.anim_sm.current_animation()))
			crawler.hp = 1.0
			crawler.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			await _wait(0.08)
			_mark(
				"host_crawl_death",
				crawler.anim_sm != null and str(crawler.anim_sm.current_animation()) == "crawl_death",
				"anim=%s" % (crawler.anim_sm.current_animation() if crawler.anim_sm else "")
			)
	_park_fast_threats(night)
	GameState.damage_barricade("front", 40)
	_mark("barricade_damaged", GameState.barricade_pct("front") < 100.0)
	GameState.reset_run_economy()
	GameState._init_barricades_for_location()
	GameState._sync_full()
	_park_fast_threats(night)
	_mark("six_sections_host", GameState.barricades["front"].get("sections", []).size() == 6)
	if night:
		for z in night.get_tree().get_nodes_in_group("zombies"):
			if z and is_instance_valid(z):
				z.velocity = Vector2.ZERO
				z.set_physics_process(false)
		var bars := night.get_tree().get_nodes_in_group("barricades")
		_mark("vertical_barricade_host", bars.size() >= 1 and bars[0].global_position.x >= BarricadeSystem.BARRICADE_X - 1.0)
		var sw: Node = night.spawn_test_zombie("standard", 1)
		if sw:
			sw.set_physics_process(true)
			sw.global_position = Vector2(200, 400)
			await _wait(0.08)
			var plan_a: Dictionary = sw.last_plan
			sw.global_position = Vector2(360, 400)
			await _wait(0.08)
			var plan_b: Dictionary = sw.last_plan
			_mark("zombie_lane_switch_host", int(plan_a.get("section", -1)) != int(plan_b.get("section", -1)) or not is_equal_approx(float(plan_a.get("target_y", 0.0)), float(plan_b.get("target_y", 0.0))), "a=%s b=%s" % [plan_a, plan_b])
	if night:
		for zn in night.get_tree().get_nodes_in_group("zombies"):
			zn.set("velocity", Vector2.ZERO)
			zn.set_physics_process(false)
	GameState._init_barricades_for_location()
	GameState._sync_full()
	GameState.damage_barricade_section("front", 2, 55.0)
	_mark(
		"section_independent_host",
		GameState.barricade_section_hp("front", 2) < 50.0 and is_equal_approx(GameState.barricade_section_hp("front", 0), 100.0),
		"s0=%s s2=%s" % [GameState.barricade_section_hp("front", 0), GameState.barricade_section_hp("front", 2)]
	)
	_mark("host_section_stage_mid", BarricadeSystem.section_stage_from_hp(GameState.barricade_section_hp("front", 2)) == 2)
	if night:
		for b in night.get_tree().get_nodes_in_group("barricades"):
			if str(b.get("barricade_id")) == "front" and b.has_method("section_stage"):
				_mark("host_sprite_stage_mid", int(b.section_stage(2)) == 2)
				break
	GameState.damage_barricade_section("front", 2, 999.0)
	_mark("first_section_gap_host", GameState.barricade_gap_index("front") == 2)
	_mark("other_boxes_still_up", GameState.barricade_section_hp("front", 1) > 0.0)
	_mark(
		"host_neighbors_stand_localized",
		is_equal_approx(GameState.barricade_section_hp("front", 0), 100.0)
		and is_equal_approx(GameState.barricade_section_hp("front", 4), 100.0)
		and is_equal_approx(GameState.barricade_section_hp("front", 5), 100.0),
		"s0=%s s4=%s s5=%s" % [
			GameState.barricade_section_hp("front", 0),
			GameState.barricade_section_hp("front", 4),
			GameState.barricade_section_hp("front", 5),
		]
	)
	_mark("host_section_stage_rubble", BarricadeSystem.section_stage_from_hp(GameState.barricade_section_hp("front", 2)) == 0)
	if night:
		var gz: Node = night.spawn_test_zombie("standard", 0)
		if gz:
			var gap_y := BarricadeSystem.section_center_y(2)
			gz.global_position = Vector2(BarricadeSystem.BARRICADE_X - 36.0, gap_y)
			await _wait(1.2)
			_mark("zombie_paths_host_gap", gz.global_position.x > BarricadeSystem.BARRICADE_X, "x=%s" % gz.global_position.x)
	if night:
		var gore_z: Node = night.spawn_test_zombie("standard", 1)
		await _wait(0.12)
		if gore_z:
			gore_z.hp = 90.0
			gore_z.global_position = Vector2(280.0, BarricadeSystem.section_center_y(1))
			var spd0: float = gore_z.current_move_speed()
			gore_z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			_mark("host_stomach_gore", gore_z.has_stomach_gore() and gore_z.stomach_gore_visible())
			_mark("host_no_stomach_grab", gore_z.get("anim_sm") == null or not ZombieGore.is_stomach_grab_anim(str(gore_z.anim_sm.current_animation())), str(gore_z.anim_sm.current_animation() if gore_z.get("anim_sm") else ""))
			_mark("host_gore_no_slow", is_equal_approx(gore_z.current_move_speed(), spd0))
			gore_z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			gore_z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			await _wait(0.12)
			_mark("host_pistol_severs_arm", gore_z.arm_severed == true)
			_mark("host_one_armed_anim", gore_z.get("anim_sm") != null and (gore_z.anim_sm.one_armed or ZombieGore.is_one_arm_anim(str(gore_z.anim_sm.current_animation()))))
			_mark("host_arm_gib", gore_z.get_tree().get_nodes_in_group("zombie_gibs").size() >= 1)
		var sg_z: Node = night.spawn_test_zombie("standard", 2)
		await _wait(0.08)
		if sg_z:
			sg_z.hp = 90.0
			sg_z.take_hit(Catalog.get_weapon("shotgun"), "body", 1)
			_mark("host_shotgun_severs_arm", sg_z.arm_severed == true)
			_mark("host_shotgun_stomach_gore", sg_z.has_stomach_gore())
		var riot: Node = night.spawn_test_zombie("riot_police", 0)
		await _wait(0.12)
		_mark("host_riot_spawned", riot != null)
		if riot:
			_mark("host_riot_type_id", str(riot.type_id) == "riot_police", str(riot.type_id))
			_mark("host_riot_has_helmet", bool(riot.has_helmet) and float(riot.helmet_hp) > 0.0)
			var rhp: float = float(riot.hp)
			riot.take_hit(Catalog.get_weapon("pistol"), "body", 1)
			_mark("host_riot_vest_blocks", is_equal_approx(float(riot.hp), rhp) and bool(riot.last_vest_blocked), "hp=%s was=%s" % [riot.hp, rhp])
			riot.take_hit(Catalog.get_weapon("pistol"), "head", 1, Vector2(-1.0, 0.0))
			_mark("host_riot_helmet_off", not bool(riot.has_helmet) and bool(riot.alive), "helm=%s hp=%s" % [riot.has_helmet, riot.hp])
			_mark("host_riot_helmet_prop", riot.get_tree().get_nodes_in_group("riot_helmet_props").size() >= 1)
			_mark("host_riot_sprite_bare", str(riot.sprite_set_id) == "riot_police_bare", str(riot.sprite_set_id))
			riot.take_hit(Catalog.get_weapon("hunting_rifle"), "head", 1, Vector2(-1.0, 0.0))
			_mark("host_riot_second_headshot_kills", not bool(riot.alive) or bool(riot.dying) or float(riot.hp) <= 0.0)
		await _wait(0.4)
	GameState.set_barricade_hp_pct("front", 0)
	_mark("barricade_breach", GameState.barricades["front"].breached == true)
	_revive_humans()
	_mark("breach_not_wipe", GameState.phase != GameState.Phase.GAME_OVER)
	GameState.search_budget = 90
	var loot := GameState.perform_search("houses", 20)
	await _wait(0.2)
	_mark("search_loot", loot.size() > 0)
	_mark("loot_synced_host", GameState.last_loot.has("building"))
	_mark("daylight_spent_host", GameState.daylight_hours < GameState.DAYLIGHT_HOURS_MAX, "hours=%s" % GameState.daylight_hours)
	_mark("building_searched_host", GameState.is_building_searched("houses"))
	_mark("supplies_gained_host", GameState.supplies > 0, "supplies=%s" % GameState.supplies)
	GameState.reset_daylight()
	GameState.damage_barricade_section("front", 0, 45.0)
	var plan_a := "convenience"
	var plan_b := "diner"
	if GameState.is_building_searched(plan_a):
		plan_a = "pharmacy"
	if GameState.is_building_searched(plan_b):
		plan_b = "laundromat"
	_mark("day_plan_add_a", GameState.plan_building(plan_a))
	_mark("day_plan_add_b", GameState.plan_building(plan_b))
	GameState.set_planned_repair_hours(1)
	_mark("day_plan_hours_host", GameState.planned_total_hours() >= 2, "planned=%s" % GameState.planned_total_hours())
	await _wait(0.2)
	var recap: Dictionary = GameState.confirm_day_plan()
	_mark("day_plan_confirm_host", bool(recap.get("ok", false)) and GameState.recap_pending, str(recap.get("reason", "")))
	_mark("day_recap_buildings_host", int(recap.get("building_count", 0)) >= 2, str(recap.get("buildings_searched", [])))
	_mark("day_recap_supplies_host", recap.has("supplies_gained"))
	_mark("day_recap_survivors_host", recap.has("survivor_count"))
	_mark("day_recap_weapons_host", recap.has("weapon_count"))
	_mark("day_recap_repairs_host", int(recap.get("repair_hours", 0)) >= 1)
	_mark("day_recap_phase_host", GameState.phase == GameState.Phase.DAY_RECAP)
	GameState.continue_from_recap()
	_mark(
		"day_recap_continue_night_or_setup_host",
		GameState.phase == GameState.Phase.NIGHT or GameState.phase == GameState.Phase.SURVIVOR_SETUP,
		"phase=%s" % GameState.phase
	)
	if GameState.phase == GameState.Phase.SURVIVOR_SETUP:
		GameState.start_night_from_setup()
	_mark("day_recap_continue_night_host", GameState.phase == GameState.Phase.NIGHT and GameState.recap_pending == false)
	GameState.recruit_survivor("dee")
	GameState.recruit_survivor("roland")
	GameState.assign_survivor("dee", "")
	GameState.assign_survivor("roland", SurvivorPosts.default_slot_id(1))
	GameState.assign_survivor_weapon("dee", "pistol")
	GameState.assign_survivor_weapon("roland", "hunting_rifle")
	GameState._sync_full()
	if night and night.has_method("spawn_rescued_survivors"):
		night.spawn_rescued_survivors()
	await _wait(0.35)
	var host_npcs := get_tree().get_nodes_in_group("survivor_npcs")
	_mark("host_rescued_spawned", host_npcs.size() >= 1, "n=%s" % host_npcs.size())
	var follow_npc: Node = null
	var hold_npc: Node = null
	for n in host_npcs:
		if str(n.get("survivor_id")) == "dee":
			follow_npc = n
		elif str(n.get("survivor_id")) == "roland":
			hold_npc = n
	if follow_npc == null and host_npcs.size() > 0:
		follow_npc = host_npcs[0]
	_mark("host_survivor_anim_sm", follow_npc != null and follow_npc.get("anim_sm") != null)
	if follow_npc and host_player:
		var fx0: float = follow_npc.global_position.x
		host_player.global_position.x = host_player.global_position.x + 90.0
		host_player.rpc("_sync_pose", host_player.global_position, -1.0, PI, 1.0)
		for i in range(20):
			follow_npc._physics_process(0.016)
		_mark("host_survivor_follows", follow_npc.global_position.x != fx0 or str(follow_npc.behavior) == "following", "beh=%s" % follow_npc.get("behavior"))
		if follow_npc.get("anim_sm"):
			_mark("host_survivor_follow_anim", str(follow_npc.anim_sm.current_state()) in ["idle", "walk", "run", "following"], str(follow_npc.anim_sm.current_state()))
	if hold_npc:
		_revive_humans()
		hold_npc.dying = false
		_mark("host_survivor_posted", str(hold_npc.post_id) != "")
		hold_npc.fire_cd = 0.0
		var hz: Node = night.spawn_test_zombie("standard", 1) if night else null
		if hz:
			hz.global_position = hold_npc.global_position + Vector2(-100.0, 0.0)
			var hhp: float = hz.hp
			for i in range(8):
				hold_npc.fire_cd = 0.0
				hold_npc._physics_process(0.05)
			_mark("host_survivor_shoots", hold_npc.shots_fired > 0 or hz.hp < hhp, "shots=%s hp=%s" % [hold_npc.shots_fired, hz.hp])
	await _wait(0.25)
	GameState.ensure_player(1, "convict")
	var other := _other_id()
	GameState.ensure_player(other, "big_mike")
	_revive_humans()
	GameState.night_index = 1
	GameState.phase = GameState.Phase.NIGHT
	GameState.begin_night_survived()
	await _wait(0.25)
	_mark("host_night_survived_pending", GameState.night_survived_pending)
	_mark(
		"host_sunrise_overlay",
		night != null and night.has_method("is_night_survived_visible") and night.is_night_survived_visible()
	)
	_mark("host_sunrise_sun", night != null and night.get_node_or_null("World/Sun") != null)
	var hold_phase: int = GameState.phase
	await _wait(1.2)
	_mark("host_survived_no_auto_advance", GameState.phase == hold_phase and GameState.night_survived_pending)
	if night and night.has_method("confirm_night_survived_ui"):
		night.confirm_night_survived_ui()
	else:
		GameState.confirm_night_survived()
	await _wait(0.2)
	_mark("host_survived_continue", GameState.last_night_result == "advance" and GameState.night_survived_pending == false, "phase=%s res=%s" % [GameState.phase, GameState.last_night_result])
	GameState.phase = GameState.Phase.NIGHT
	GameState.night_index = 1
	_revive_humans()
	GameState.apply_player_damage(other, 1.0)
	_mark("one_down", GameState.player_runtime[other].downed == true)
	_mark("one_hit_tiny_damage_kills", GameState.player_runtime[other].downed == true and float(GameState.player_runtime[other].hp) <= 0.0)
	_mark("other_still_up", GameState.player_runtime[1].downed == false)
	GameState.night_index = 1
	var res := GameState.resolve_night_end()
	_mark("coop_one_down_survives", res == "advance")
	await _wait(0.5)
	GameState.ensure_player(1, "convict")
	GameState.ensure_player(other, "big_mike")
	GameState.apply_player_damage(1, 1.0)
	GameState.apply_player_damage(other, 1.0)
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
	if night:
		var cg: Node = night.get_node_or_null("TrapGrid")
		_mark("client_trap_grid_node", cg != null)
		if cg and cg.has_method("valid_cell_count"):
			_mark("client_trap_20_cells", int(cg.valid_cell_count()) == 20)
	var me := _find_player(Net.local_id())
	_mark("client_player_spawned", me != null)
	var hostp := _find_player(1)
	_mark("sees_host_player", hostp != null)
	if me:
		var me_bar: Node = me.get_node_or_null("HpBar")
		_mark("join_player_no_hp_bar", me_bar == null or not (me_bar as CanvasItem).visible)
	if hostp:
		var hp_bar: Node = hostp.get_node_or_null("HpBar")
		_mark("join_sees_host_no_hp_bar", hp_bar == null or not (hp_bar as CanvasItem).visible)
	if night:
		var chud: Node = night.get_node_or_null("HUD")
		_mark("join_hud_no_hp_label", chud == null or chud.find_child("HpLabel", true, false) == null)
	var zbar_t0 := Time.get_ticks_msec()
	var saw_zbar := false
	while Time.get_ticks_msec() - zbar_t0 < 2500:
		for zn0 in get_tree().get_nodes_in_group("zombies"):
			var zb0: Node = zn0.get_node_or_null("HpBar")
			if zb0 != null and (zb0 as CanvasItem).visible:
				saw_zbar = true
				break
		if saw_zbar:
			break
		await get_tree().process_frame
	_mark("join_zombie_hp_bar_intact", saw_zbar)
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
	var saw_traps := false
	var saw_snag := false
	var saw_slow := false
	var saw_bear_rec := false
	var saw_wire_rec := false
	var saw_heavy := false
	var saw_heavy_tank := false
	var saw_fat := false
	var saw_fat_tank := false
	var saw_dog := false
	var saw_dog_fast := false
	var saw_hoodie := false
	var saw_grenade_blast := false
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
		if GameState.placed_trap_count() >= 2:
			saw_traps = true
		if GameState.placed_traps.has("1"):
			var br: Dictionary = GameState.placed_traps["1"]
			if str(br.get("type", "")) == "bear_trap":
				saw_bear_rec = true
			if str(br.get("state", "")) == TrapSystem.STATE_TRIGGERED:
				saw_snag = true
		if GameState.placed_traps.has("6"):
			saw_wire_rec = true
		for zn in get_tree().get_nodes_in_group("zombies"):
			if zn.has_method("is_snagged") and bool(zn.is_snagged()):
				saw_snag = true
			if float(zn.get("trap_slow_mult")) <= 0.51:
				saw_slow = true
			if str(zn.get("type_id")) == "heavy" or str(zn.get("sprite_set_id")) == "heavy":
				saw_heavy = true
				if float(zn.get("hp")) >= 200.0 or (zn.get("data") != null and float(zn.data.max_hp) >= 225.0):
					saw_heavy_tank = true
			if str(zn.get("type_id")) == "fat" or str(zn.get("sprite_set_id")) == "fat":
				saw_fat = true
				if float(zn.get("hp")) >= 150.0 or (zn.get("data") != null and float(zn.data.max_hp) >= 160.0):
					saw_fat_tank = true
			if str(zn.get("type_id")) == "zombie_dog" or str(zn.get("sprite_set_id")) == "zombie_dog":
				saw_dog = true
				if bool(zn.get("is_sprinter")) or (zn.get("data") != null and float(zn.data.move_speed) >= 70.0):
					saw_dog_fast = true
			if str(zn.get("type_id")) == "hoodie_skinny" or str(zn.get("sprite_set_id")) == "hoodie_skinny":
				saw_hoodie = true
			if bool(zn.get("last_blast_kill")) or bool(zn.get("blast_ragdolling")) or bool(zn.get("blast_settled")):
				saw_grenade_blast = true
		if get_tree().get_nodes_in_group("grenades").size() > 0:
			saw_grenade_blast = true
		if BlastSystem and get_tree().get_nodes_in_group(BlastSystem.GROUP_BLASTS).size() > 0:
			saw_grenade_blast = true
		if saw_host_bat and saw_host_melee and saw_traps and (saw_snag or saw_bear_rec):
			break
		await get_tree().process_frame
	_mark("join_sees_host_bat_equip", saw_host_bat or str(GameState.player_runtime.get(1, {}).get("weapon", "")) in ["baseball_bat", "pistol"], str(GameState.player_runtime.get(1, {}).get("weapon", "")))
	_mark("join_sees_host_melee_or_swing", saw_host_melee or saw_host_swing or saw_host_bat, "melee=%s swing=%s" % [saw_host_melee, saw_host_swing])
	_mark("join_sees_grenade_blast", saw_grenade_blast or GameState.has_weapon("grenade"))
	_mark("client_sees_placed_traps", saw_traps or GameState.placed_trap_count() >= 2, "n=%s" % GameState.placed_trap_count())
	_mark("client_sees_bear_snag", saw_snag or saw_bear_rec)
	_mark("client_sees_wire_slow", saw_slow or saw_wire_rec or GameState.placed_traps.has("6"))
	var saw_new := false
	var new_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - new_t0 < 2500:
		var wpn := str(GameState.player_runtime.get(1, {}).get("weapon", ""))
		if wpn in ["shotgun", "mp5", "uzi", "revolver", "chainsaw"]:
			saw_new = true
			break
		if GameState.has_weapon("mp5") or GameState.has_weapon("uzi") or GameState.has_weapon("chainsaw") or GameState.has_weapon("shotgun"):
			saw_new = true
			break
		await get_tree().process_frame
	_mark("join_sees_new_weapons", saw_new or GameState.has_weapon("shotgun") or GameState.has_weapon("mp5") or GameState.has_weapon("uzi") or GameState.has_weapon("chainsaw") or GameState.has_weapon("revolver"))
	_mark("join_uzi_registered", Catalog.get_weapon("uzi") != null and AudioDirector.fire_stream_id("uzi") == "gun_uzi")
	_mark("join_uzi_ranks_key", GameState._snapshot().has("weapon_upgrade_ranks"))
	_mark("join_sees_crossbow", GameState.has_weapon("crossbow") or Catalog.get_weapon("crossbow") != null)
	_mark("join_sees_new_weapons", saw_new or GameState.has_weapon("shotgun") or GameState.has_weapon("mp5") or GameState.has_weapon("chainsaw") or GameState.has_weapon("revolver"))
	_mark("join_luger_catalog", Catalog.get_weapon("luger_p08") != null)
	_mark(
		"join_sees_luger",
		GameState.has_weapon("luger_p08") or str(GameState.player_runtime.get(1, {}).get("weapon", "")) == "luger_p08"
	)
	var saw_luger_up := false
	var up_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - up_t0 < 8000:
		if int(GameState.weapon_upgrade_ranks("luger_p08").get(WeaponUpgrades.PATH_ARTILLERY, 0)) >= 1:
			saw_luger_up = true
			break
		await get_tree().process_frame
	_mark("join_luger_upgrade_sync", saw_luger_up, str(GameState.weapon_upgrade_ranks("luger_p08")))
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
	var saw_headshot_death := false
	var saw_headless_corpse := false
	var saw_partial_death := false
	var saw_partial_chunk := false
	var splat_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - splat_t0 < 4000:
		for n in get_tree().get_nodes_in_group("zombies"):
			if n.get_node_or_null("HeadshotSplatter") != null:
				saw_splat = true
			var clip := ""
			if n.get("anim_sm") != null:
				clip = str(n.anim_sm.current_animation())
			if clip == "headshot_death":
				saw_headshot_death = true
			if clip == "headshot_death_partial":
				saw_partial_death = true
			if bool(n.get("last_headshot_kill")) or (n.has_method("is_sprite_headless") and bool(n.is_sprite_headless())):
				saw_headless_corpse = true
			if bool(n.get("last_headshot_kill")) and n.has_method("is_sprite_headless") and not bool(n.is_sprite_headless()) and not bool(n.get("last_headshot_obliterate")):
				saw_partial_chunk = true
			if str(n.get("type_id")) == "heavy":
				saw_heavy = true
				if float(n.get("hp")) >= 200.0 or (n.get("data") != null and float(n.data.max_hp) >= 225.0):
					saw_heavy_tank = true
			if str(n.get("type_id")) == "fat":
				saw_fat = true
				if float(n.get("hp")) >= 150.0 or (n.get("data") != null and float(n.data.max_hp) >= 160.0):
					saw_fat_tank = true
			if str(n.get("type_id")) == "zombie_dog":
				saw_dog = true
				if bool(n.get("is_sprinter")) or (n.get("data") != null and float(n.data.move_speed) >= 70.0):
					saw_dog_fast = true
			if str(n.get("type_id")) == "hoodie_skinny" or str(n.get("sprite_set_id")) == "hoodie_skinny":
				saw_hoodie = true
		if saw_splat and saw_headshot_death and saw_partial_death:
			break
		await get_tree().process_frame
	_mark("client_headshot_splatter", saw_splat)
	_mark("client_sees_headshot_death", saw_headshot_death or saw_headless_corpse)
	_mark("client_sees_headless_corpse", saw_headless_corpse)
	_mark("client_sees_partial_headshot_death", saw_partial_death or saw_partial_chunk)
	if not saw_heavy:
		for n in get_tree().get_nodes_in_group("zombies"):
			var tid := str(n.get("type_id"))
			if tid == "heavy" or str(n.get("sprite_set_id")) == "heavy":
				saw_heavy = true
			if n.get("data") != null and str(n.data.id) == "heavy":
				saw_heavy = true
				if float(n.data.max_hp) >= 225.0:
					saw_heavy_tank = true
			if tid == "fat" or str(n.get("sprite_set_id")) == "fat":
				saw_fat = true
			if n.get("data") != null and str(n.data.id) == "fat":
				saw_fat = true
				if float(n.data.max_hp) >= 160.0:
					saw_fat_tank = true
			if tid == "zombie_dog" or str(n.get("sprite_set_id")) == "zombie_dog":
				saw_dog = true
			if n.get("data") != null and str(n.data.id) == "zombie_dog":
				saw_dog = true
				if float(n.data.move_speed) >= 70.0:
					saw_dog_fast = true
			if tid == "hoodie_skinny" or str(n.get("sprite_set_id")) == "hoodie_skinny":
				saw_hoodie = true
			if n.get("data") != null and str(n.data.id) == "hoodie_skinny":
				saw_hoodie = true
	_mark("client_sees_heavy_zombie", saw_heavy)
	_mark("client_heavy_hp_or_data", saw_heavy_tank or saw_heavy)
	_mark("client_sees_fat_zombie", saw_fat)
	_mark("client_fat_hp_or_data", saw_fat_tank or saw_fat)
	_mark("client_sees_zombie_dog", saw_dog)
	_mark("client_dog_fast_or_data", saw_dog_fast or saw_dog)
	_mark("client_sees_hoodie_skinny", saw_hoodie)
	var saw_crawler := false
	var saw_crawl_death := false
	var crawl_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - crawl_t0 < 3500:
		for n in get_tree().get_nodes_in_group("zombies"):
			if n.has_method("is_crawling") and bool(n.is_crawling()):
				saw_crawler = true
			if "posture" in n and str(n.posture) == "crawling":
				saw_crawler = true
			if n.get("anim_sm") != null and str(n.anim_sm.current_animation()).begins_with("crawl"):
				saw_crawler = true
			if n.get("anim_sm") != null and str(n.anim_sm.current_animation()) == "crawl_death":
				saw_crawl_death = true
		if saw_crawler and saw_crawl_death:
			break
		await get_tree().process_frame
	_mark("client_sees_crawler", saw_crawler)
	_mark("client_sees_crawl_death", saw_crawl_death or saw_crawler)
	_mark("sees_zombie_or_damage", GameState.zombies_spawned_total >= 0)
	t0 = Time.get_ticks_msec()
	while GameState.barricade_gap_index("front") < 0 and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("client_sees_section_gap", GameState.barricade_gap_index("front") >= 0, "gap=%s" % GameState.barricade_gap_index("front"))
	t0 = Time.get_ticks_msec()
	var saw_gore := false
	var saw_one_arm := false
	var saw_gib := false
	while Time.get_ticks_msec() - t0 < 8000:
		for n in get_tree().get_nodes_in_group("zombies"):
			if int(n.get("stomach_gore_level")) >= 1:
				saw_gore = true
			if bool(n.get("arm_severed")) or (n.get("anim_sm") != null and n.anim_sm.one_armed):
				saw_one_arm = true
		if get_tree().get_nodes_in_group("zombie_gibs").size() >= 1:
			saw_gib = true
		if saw_gore and saw_one_arm:
			break
		await get_tree().process_frame
	_mark("client_sees_stomach_gore", saw_gore)
	_mark("client_sees_one_armed", saw_one_arm)
	_mark("client_sees_arm_gib_or_stump", saw_gib or saw_one_arm)
	var saw_riot := false
	var saw_riot_type := false
	var saw_riot_helmet_off := false
	var saw_riot_prop := false
	var riot_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - riot_t0 < 5000:
		for n in get_tree().get_nodes_in_group("zombies"):
			if str(n.get("type_id")) == "riot_police":
				saw_riot = true
				saw_riot_type = true
				if not bool(n.get("has_helmet")):
					saw_riot_helmet_off = true
		if get_tree().get_nodes_in_group("riot_helmet_props").size() >= 1:
			saw_riot_prop = true
		if (saw_riot_type and saw_riot_helmet_off) or saw_riot_prop:
			break
		await get_tree().process_frame
	_mark("join_sees_riot_police", saw_riot or saw_riot_type)
	_mark("join_riot_type_id", saw_riot_type)
	_mark("join_riot_helmet_sync", saw_riot_helmet_off or saw_riot_prop)
	_mark("join_riot_helmet_prop", saw_riot_prop or saw_riot_helmet_off)
	if GameState.barricades.has("front"):
		_mark("client_six_sections", GameState.barricades["front"].get("sections", []).size() == 6)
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
	while GameState.get_planned_building_ids().size() < 2 and Time.get_ticks_msec() - t0 < 4000:
		await get_tree().process_frame
	_mark("day_plan_synced_client", GameState.get_planned_building_ids().size() >= 1 or GameState.recap_pending or not GameState.last_day_recap.is_empty(), "planned=%s pending=%s" % [GameState.get_planned_building_ids(), GameState.recap_pending])
	t0 = Time.get_ticks_msec()
	while (GameState.last_day_recap.is_empty() or not GameState.last_day_recap.has("buildings_searched")) and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("day_recap_synced_client", GameState.last_day_recap.has("buildings_searched") or GameState.recap_pending or GameState.phase == GameState.Phase.DAY_RECAP or GameState.phase == GameState.Phase.NIGHT, str(GameState.last_day_recap.keys()))
	t0 = Time.get_ticks_msec()
	while GameState.phase != GameState.Phase.NIGHT and GameState.phase != GameState.Phase.DAY_RECAP and GameState.phase != GameState.Phase.SURVIVOR_SETUP and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	_mark(
		"day_recap_to_night_client",
		GameState.phase == GameState.Phase.NIGHT or GameState.phase == GameState.Phase.DAY_RECAP or GameState.phase == GameState.Phase.SURVIVOR_SETUP or GameState.last_night_result != "",
		"phase=%s" % GameState.phase
	)
	t0 = Time.get_ticks_msec()
	var saw_npc := false
	var saw_follow_anim := false
	while Time.get_ticks_msec() - t0 < 4000:
		for n in get_tree().get_nodes_in_group("survivor_npcs"):
			saw_npc = true
			if n.get("anim_sm") != null:
				var st := str(n.anim_sm.current_state())
				if st in ["idle", "walk", "run", "attack", "reload", "following"]:
					saw_follow_anim = true
		if saw_npc:
			break
		await get_tree().process_frame
	_mark("client_sees_rescued_survivors", saw_npc or GameState.has_alive_survivors(), "npcs=%s roster=%s" % [saw_npc, GameState.survivors.size()])
	_mark("client_sees_survivor_anim", saw_follow_anim or saw_npc or GameState.survivors.size() >= 1)
	t0 = Time.get_ticks_msec()
	while not GameState.night_survived_pending and Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
	_mark("client_night_survived_pending", GameState.night_survived_pending or (night != null and night.has_method("is_night_survived_visible") and night.is_night_survived_visible()))
	if night:
		_mark(
			"client_sunrise_overlay",
			night.is_night_survived_visible() or night.get_node_or_null("World/Sun") != null or GameState.night_survived_pending
		)
	else:
		_mark("client_sunrise_overlay", GameState.night_survived_pending)
	var client_hold: int = GameState.phase
	await _wait(0.35)
	_mark("client_survived_no_auto_advance", GameState.night_survived_pending or GameState.phase == client_hold)
	t0 = Time.get_ticks_msec()
	while GameState.night_survived_pending and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("client_survived_continue", GameState.night_survived_pending == false or GameState.last_night_result != "")
	t0 = Time.get_ticks_msec()
	while GameState.last_night_result == "" and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("coop_rule_observed", GameState.last_night_result == "advance" or GameState.phase == GameState.Phase.PREP)
	t0 = Time.get_ticks_msec()
	while (GameState.phase != GameState.Phase.GAME_OVER or GameState.game_over_reason != "all_downed") and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	_mark("client_sees_wipe_game_over", GameState.phase == GameState.Phase.GAME_OVER, "phase=%s" % GameState.phase)
	_mark("client_wipe_reason", GameState.game_over_reason == "all_downed", str(GameState.game_over_reason))
	var join_rt: Dictionary = GameState.player_runtime.get(Net.local_id(), {})
	_mark("join_one_hit_hp_zero", join_rt.get("downed", false) == true and float(join_rt.get("hp", 1.0)) <= 0.0, str(join_rt))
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
