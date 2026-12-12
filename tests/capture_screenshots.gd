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
	await _shot_aim_up_level_down("caleb_aim_up_level_down.png")
	await _shot_headshot_splatter("caleb_headshot_splatter.png")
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


func _shot_aim_up_level_down(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player == null:
		night.queue_free()
		await get_tree().process_frame
		return
	GameState.equip_weapon(int(player.peer_id), "pistol")
	player.refresh_weapon_visual()
	player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.zoom = Vector2(3.2, 3.2)
		cam.enabled = true
		cam.make_current()
	var poses: Array = [
		{"angle": -PI / 2.0, "label": "up"},
		{"angle": PI, "label": "level"},
		{"angle": PI / 2.0, "label": "down"},
	]
	var crops: Array = []
	for pose in poses:
		var ang: float = float(pose["angle"])
		var origin: Vector2 = player.global_position + Vector2(0.0, -46.0)
		player.test_aim_point = origin + Vector2.from_angle(ang) * 140.0
		player.aim_angle = ang
		player.facing = -1.0
		player.velocity = Vector2.ZERO
		player.reload_left = 0.0
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if cam:
			cam.position = player.global_position + Vector2(-8.0, -46.0)
		await get_tree().process_frame
		await get_tree().create_timer(0.12).timeout
		player.aim_angle = ang
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		await get_tree().process_frame
		var frame: Image = get_viewport().get_texture().get_image()
		if frame:
			crops.append(_center_crop(frame, 280, 320))
	if crops.size() == 3:
		var composite := Image.create(280 * 3, 320, false, Image.FORMAT_RGBA8)
		composite.fill(Color(0.05, 0.05, 0.06, 1))
		for i in range(3):
			composite.blit_rect(crops[i], Rect2i(0, 0, 280, 320), Vector2i(i * 280, 0))
		var dest := out_dir.path_join(filename)
		composite.save_png(dest)
		print("saved ", dest, " ", composite.get_width(), "x", composite.get_height())
	night.queue_free()
	await get_tree().process_frame


func _shot_headshot_splatter(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	var z: Node = null
	if night.has_method("spawn_test_zombie"):
		z = night.spawn_test_zombie("standard", 1)
	if z == null:
		z = load("res://scenes/entities/zombie.tscn").instantiate()
		add_child(z)
	await get_tree().process_frame
	var focus: Vector2 = Vector2(BarricadeSystem.DEFENSE_SPAWN_X - 70.0, BarricadeSystem.section_center_y(1))
	if player:
		player.global_position = focus + Vector2(54.0, 8.0)
		player.aim_angle = PI
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
	if z:
		z.global_position = focus
		z.hp = 12.0
		z.helmet_hp = 0.0
		z.take_hit(Catalog.get_weapon("hunting_rifle"), "head", 1, Vector2(-1.0, -0.05))
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = focus + Vector2(-18.0, -52.0)
		cam.zoom = Vector2(3.4, 3.4)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	var splat: Node = z.get_node_or_null("HeadshotSplatter") if z else null
	if splat and splat.has_method("_process"):
		splat._process(0.12)
	await get_tree().create_timer(0.1).timeout
	var img: Image = get_viewport().get_texture().get_image()
	if img:
		var dest := out_dir.path_join(filename)
		var crop := _center_crop(img, 520, 400)
		crop.save_png(dest)
		print("saved ", dest, " ", crop.get_width(), "x", crop.get_height())
	night.queue_free()
	await get_tree().process_frame


func _center_crop(src: Image, w: int, h: int) -> Image:
	if src.get_format() != Image.FORMAT_RGBA8:
		src.convert(Image.FORMAT_RGBA8)
	var cw := mini(w, src.get_width())
	var ch := mini(h, src.get_height())
	var x := maxi((src.get_width() - cw) / 2, 0)
	var y := maxi((src.get_height() - ch) / 2, 0)
	var out := Image.create(cw, ch, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 1))
	out.blit_rect(src, Rect2i(x, y, cw, ch), Vector2i.ZERO)
	return out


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
