extends Node

var out_dir: String = "/opt/cursor/artifacts"


func run(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	await _shot_scene("res://scenes/ui/main_menu.tscn", "01_main_menu.png")
	Net.host_game(24601)
	Net.set_local_character("convict")
	GameState.begin_lobby()
	await _shot_scene("res://scenes/ui/lobby.tscn", "02_lobby.png")
	Net.leave()
	GameState.reset_run_economy()
	GameState.location_id = "residential"
	GameState.night_index = 1
	await _shot_scene("res://scenes/world/night_defense.tscn", "03_night_defense.png")
	await _shot_zombie_gore()
	await _shot_weapon_scale("weapon_scale_check.png")
	await _shot_caleb_bat("caleb_holding_baseball_bat.png", false)
	await _shot_caleb_bat("caleb_bat_swing_hit.png", true)
	await _shot_leg_crawl_sequence()
	await _shot_scene("res://scenes/ui/scavenge_map.tscn", "04_scavenge_map.png", "hardware")
	GameState.reset_run_economy()
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.phase = GameState.Phase.SCAVENGE
	await _shot_plan_and_recap()
	GameState.night_index = 3
	GameState.pending_location_select = true
	await _shot_scene("res://scenes/ui/location_select.tscn", "05_location_select.png")
	print("SCREENSHOTS written to ", out_dir)
	get_tree().quit(0)


func _shot_zombie_gore() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var z: Node = night.spawn_test_zombie("standard", 1)
	await get_tree().process_frame
	if z == null:
		night.queue_free()
		await get_tree().process_frame
		return
	z.global_position = Vector2(BarricadeSystem.BARRICADE_X - 220.0, BarricadeSystem.section_center_y(1))
	z.hp = 90.0
	z.velocity = Vector2(z.current_move_speed(), 0.0)
	z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
	z._update_anim(0.016)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = z.global_position + Vector2(20.0, -48.0)
		cam.zoom = Vector2(2.6, 2.6)
		cam.enabled = true
		cam.make_current()
	for i in range(8):
		await get_tree().physics_frame
	await _save_shot("zombie_stomach_gore_walking.png")
	z.take_hit(Catalog.get_weapon("shotgun"), "body", 1)
	if z.get("anim_sm"):
		z.anim_sm.set_one_armed(true)
		z.anim_sm.set_moving(true)
		z.anim_sm.tick(0.016)
	for i in range(10):
		await get_tree().physics_frame
	await _save_shot("zombie_arm_sever_one_armed.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_plan_and_recap() -> void:
	var scn: PackedScene = load("res://scenes/ui/scavenge_map.tscn")
	var n: Node = scn.instantiate()
	add_child(n)
	await get_tree().process_frame
	await get_tree().process_frame
	if n.has_method("select_building"):
		n.select_building("hardware")
		n.select_building("convenience")
		n.select_building("houses")
		n.select_building("diner")
	if n.has_method("_refresh"):
		n._refresh()
	await get_tree().process_frame
	await get_tree().create_timer(0.15).timeout
	await _save_shot("04_scavenge_map_multiselect.png")
	if n.has_method("_confirm_plan"):
		n._confirm_plan()
	elif n.has_method("confirm_day_plan"):
		n.confirm_day_plan()
	else:
		GameState.confirm_day_plan()
		if n.has_method("_show_recap"):
			n._show_recap(GameState.last_day_recap)
		elif n.has_method("_refresh"):
			n._refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.15).timeout
	await _save_shot("05_day_recap.png")
	n.queue_free()
	await get_tree().process_frame


func _shot_weapon_scale(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		GameState.equip_weapon(int(player.peer_id), "pistol")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.position = player.global_position + Vector2(-36.0, -48.0)
			cam.zoom = Vector2(2.4, 2.4)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_caleb_bat(filename: String, swinging: bool) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon("baseball_bat")
	GameState.equip_weapon(1, "baseball_bat")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	var zombie: Node = null
	if night.has_method("spawn_test_zombie"):
		zombie = night.spawn_test_zombie("standard", 1)
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X - 18.0, BarricadeSystem.section_center_y(1))
		GameState.equip_weapon(int(player.peer_id), "baseball_bat")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_weapon_category"):
			player._sync_weapon_category()
		if zombie:
			zombie.global_position = player.global_position + Vector2(-56.0, 6.0)
			zombie.velocity = Vector2.ZERO
			player.test_aim_point = zombie.global_position + Vector2(0.0, -36.0)
			player.aim_angle = ShootingFeel.mouse_aim(player.melee_origin_global() if player.has_method("melee_origin_global") else player.global_position, player.test_aim_point)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if swinging:
			player.fire_cooldown = 0.0
			player.reload_left = 0.0
			player._try_shoot()
			if player.anim_sm:
				player.anim_sm.notify_attack()
				player.anim_sm.tick(0.12)
			if player.has_method("_orient_weapon"):
				player._orient_weapon()
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.position = player.global_position + Vector2(-28.0, -36.0)
			cam.zoom = Vector2(3.4, 3.4)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_leg_crawl_sequence() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var z: Node = night.spawn_test_zombie("standard", 1)
	await get_tree().process_frame
	if z == null:
		night.queue_free()
		return
	z.global_position = Vector2(BarricadeSystem.BARRICADE_X - 220.0, BarricadeSystem.section_center_y(1))
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = z.global_position + Vector2(80.0, -40.0)
		cam.zoom = Vector2(2.2, 2.2)
		cam.enabled = true
		cam.make_current()
	z.velocity = Vector2.ZERO
	z._update_anim(0.016)
	await _save_shot("legshot_01_standing.png")
	z.hp = 90.0
	z.take_hit(Catalog.get_weapon("pistol"), "leg", 1)
	for i in range(8):
		await get_tree().physics_frame
	await _save_shot("legshot_02_stun_fall.png")
	for i in range(50):
		await get_tree().physics_frame
		if z.is_crawling():
			break
	z._update_anim(0.016)
	await _save_shot("legshot_03_crawling.png")
	var stand: Node = night.spawn_test_zombie("standard", 2)
	await get_tree().process_frame
	if stand:
		stand.global_position = z.global_position + Vector2(0.0, 90.0)
		stand.hp = 1.0
		stand.take_hit(Catalog.get_weapon("pistol"), "body", 1)
	z.hp = 1.0
	z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
	for i in range(10):
		await get_tree().physics_frame
	await _save_shot("legshot_04_crawl_death_vs_standing_death.png")
	night.queue_free()
	await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await get_tree().process_frame
	await get_tree().create_timer(0.08).timeout
	var img: Image = get_viewport().get_texture().get_image()
	if img:
		var dest := out_dir.path_join(filename)
		img.save_png(dest)
		print("saved ", dest, " ", img.get_width(), "x", img.get_height())


func _shot_scene(path: String, filename: String, select_id: String = "") -> void:
	var scn: PackedScene = load(path)
	var n: Node = scn.instantiate()
	add_child(n)
	await get_tree().process_frame
	await get_tree().process_frame
	if select_id != "" and n.has_method("select_building"):
		n.select_building(select_id)
		await get_tree().process_frame
	await get_tree().create_timer(0.15).timeout
	await _save_shot(filename)
	n.queue_free()
	await get_tree().process_frame
