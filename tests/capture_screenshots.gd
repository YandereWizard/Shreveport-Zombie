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
	await _shot_weapon_scale("weapon_scale_check.png")
	await _shot_caleb_bat("caleb_holding_baseball_bat.png", false)
	await _shot_caleb_bat("caleb_bat_swing_hit.png", true)
	await _shot_scene("res://scenes/ui/scavenge_map.tscn", "04_scavenge_map.png", "hardware")
	GameState.night_index = 3
	GameState.pending_location_select = true
	await _shot_scene("res://scenes/ui/location_select.tscn", "05_location_select.png")
	print("SCREENSHOTS written to ", out_dir)
	get_tree().quit(0)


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
	var img: Image = get_viewport().get_texture().get_image()
	if img:
		var dest := out_dir.path_join(filename)
		img.save_png(dest)
		print("saved ", dest, " ", img.get_width(), "x", img.get_height())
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
	var img: Image = get_viewport().get_texture().get_image()
	if img:
		var dest := out_dir.path_join(filename)
		img.save_png(dest)
		print("saved ", dest, " ", img.get_width(), "x", img.get_height())
	night.queue_free()
	await get_tree().process_frame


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
	var img: Image = get_viewport().get_texture().get_image()
	if img:
		var dest := out_dir.path_join(filename)
		img.save_png(dest)
		print("saved ", dest, " ", img.get_width(), "x", img.get_height())
	n.queue_free()
	await get_tree().process_frame
