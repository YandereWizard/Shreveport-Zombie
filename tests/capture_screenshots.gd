extends Node

var out_dir: String = "/opt/cursor/artifacts"
## Uniform 2x of gameplay pixels for every QA frame (do not per-frame fit-to-300).
var _qa_scale: float = 2.0
var _qa_frame_h: int = 300
var _qa_ground_row: int = 260


func capture_pistol_reload(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	await _shot_character_porch_closeup("convict", "convict_holding_pistol.png", "pistol", "The Convict", 3.8, Vector2(-36.0, -42.0))
	await _shot_caleb_weapon("pistol", "caleb_holding_pistol.png", false)
	await _shot_caleb_weapon("luger_p08", "caleb_holding_luger_vs_pistol.png", false)
	await _shot_weapon_scale("pistol_scale_vs_character.png")
	await _shot_pistol_reload_frame(0.32, "pistol_reload_mag_out.png")
	await _shot_pistol_reload_frame(0.62, "pistol_reload_mag_in.png")
	await _shot_pistol_reload_frame(0.88, "pistol_reload_slide_rack.png")
	await _shot_grip_pose("pistol", WeaponGrip.POSE_AIM, "caleb_pistol_grip_idle.png")
	await _shot_grip_pose("pistol", WeaponGrip.POSE_RELOAD, "caleb_pistol_grip_reload.png")
	if "--capture-pistol-reload" in args:
		print("PISTOL RELOAD SCREENSHOTS written to ", out_dir)
		get_tree().quit(0)


func capture_two_arms(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	await _capture_owner_grip_review()
	if "--owner-grips-only" in args:
		print("OWNER GRIPS ONLY written to ", out_dir)
		if "--capture-two-arms" in args:
			get_tree().quit(0)
		return
	for weapon_id in ["pistol", "assault_rifle", "shotgun"]:
		await _shot_two_arm(weapon_id, "level", 0.0, "")
		## Godot 2D Y-down: facing left, PI + positive aims up, PI - positive aims down.
		await _shot_two_arm(weapon_id, "aim_up", 0.58, "")
		await _shot_two_arm(weapon_id, "aim_down", -0.52, "")
		await _shot_two_arm(weapon_id, "fire", 0.0, "fire")
		await _shot_two_arm(weapon_id, "reload", 0.0, "reload")
		if weapon_id != "pistol":
			await _shot_two_arm(weapon_id, "walk", 0.0, "walk")
	if weapon_has_pistol_reload():
		await _shot_two_arm("pistol", "reload_mag_out", 0.0, "reload", 0.32)
		await _shot_two_arm("pistol", "reload_mag_in", 0.0, "reload", 0.62)
		await _shot_two_arm("pistol", "reload_slide_rack", 0.0, "reload", 0.88)
	for extra_id in ["hunting_rifle", "mp5", "m14", "mosin_nagant", "double_barrel", "chainsaw", "crossbow"]:
		await _shot_two_arm(extra_id, "level", 0.0, "")
	await _shot_long_gun_lineup()
	print("TWO-ARM SCREENSHOTS written to ", out_dir)
	if "--capture-two-arms" in args:
		get_tree().quit(0)


func weapon_has_pistol_reload() -> bool:
	return SpriteFactory.weapon_has_reload_frames("pistol")


func _capture_owner_grip_review() -> void:
	## Actual gameplay camera (CAMERA_CENTER + location zoom). Convict stays
	## on the porch spawn — no debug follow/offset.
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	for wid in ["pistol", "assault_rifle", "shotgun", "hunting_rifle", "m14", "mosin_nagant", "double_barrel", "mp5", "crossbow"]:
		GameState.unlock_weapon(wid)
	GameState.equip_weapon(1, "pistol")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player == null:
		night.queue_free()
		await get_tree().process_frame
		return
	player.character_id = "convict"
	if player.has_method("_setup_animation"):
		player._setup_animation()
	if player.name_label:
		player.name_label.visible = false
	player.global_position = BarricadeSystem.player_spawn(0)
	player.set_process(false)
	player.set_physics_process(false)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	_lock_gameplay_camera(cam)
	var shots: Array = [
		["pistol", "idle", "", 0.0],
		["pistol", "aim", "", 0.0],
		["pistol", "fire", "fire", 0.0],
		["pistol", "reload_mag_out", "reload", 0.32],
		["pistol", "reload_mag_in", "reload", 0.62],
		["pistol", "reload_slide_rack", "reload", 0.88],
		["assault_rifle", "swap", "", 0.0],
		["assault_rifle", "idle", "", 0.0],
		["assault_rifle", "aim", "", 0.0],
		["assault_rifle", "fire", "fire", 0.0],
		["assault_rifle", "reload_mag_out", "reload", 0.32],
		["assault_rifle", "reload_mag_in", "reload", 0.62],
		["assault_rifle", "reload_slide_rack", "reload", 0.88],
		["shotgun", "swap", "", 0.0],
		["shotgun", "idle", "", 0.0],
		["shotgun", "aim", "", 0.0],
		["shotgun", "fire", "fire", 0.0],
		["shotgun", "reload_mag_out", "reload", 0.32],
		["shotgun", "reload_mag_in", "reload", 0.62],
		["shotgun", "reload_slide_rack", "reload", 0.88],
		["pistol", "swap", "", 0.0],
		["hunting_rifle", "aim", "", 0.0],
		["m14", "aim", "", 0.0],
		["mosin_nagant", "aim", "", 0.0],
		["double_barrel", "aim", "", 0.0],
		["mp5", "aim", "", 0.0],
		["crossbow", "aim", "", 0.0],
	]
	for row in shots:
		await _owner_grip_pose(player, cam, str(row[0]), str(row[2]), float(row[3]))
		await get_tree().process_frame
		await _save_shot("convict_grip_%s_%s.png" % [str(row[0]), str(row[1])])
		await _save_hand_crop(player, "convict_grip_%s_%s_hands.png" % [str(row[0]), str(row[1])])
	night.queue_free()
	await get_tree().process_frame
	print("OWNER GRIP REVIEW written to ", out_dir)


func _lock_gameplay_camera(cam: Camera2D) -> void:
	if cam == null:
		return
	cam.set_process(false)
	cam.offset = Vector2.ZERO
	cam.position = BarricadeSystem.CAMERA_CENTER
	var z := ThreatCamera.BASE_ZOOM
	var loc: LocationData = Catalog.get_location(GameState.location_id) if Catalog else null
	if loc and loc.camera_zoom > 0.01:
		z = loc.camera_zoom
	cam.zoom = Vector2(z, z)
	cam.enabled = true
	cam.make_current()


func _save_hand_crop(player: Node, filename: String) -> void:
	if player == null:
		return
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		return
	var grip: Vector2 = player.to_global(player.grip_hand_local())
	var support: Vector2 = grip
	if player.uses_support_arm():
		support = player.to_global(player.support_palm_local())
	var world_mid: Vector2 = (grip + support) * 0.5
	var screen: Vector2 = player.get_viewport_transform() * world_mid
	var half := Vector2(120.0, 90.0)
	var x := clampi(int(screen.x - half.x), 0, img.get_width() - 1)
	var y := clampi(int(screen.y - half.y), 0, img.get_height() - 1)
	var w := clampi(int(half.x * 2.0), 8, img.get_width() - x)
	var h := clampi(int(half.y * 2.0), 8, img.get_height() - y)
	var crop := img.get_region(Rect2i(x, y, w, h))
	crop.resize(w * 2, h * 2, Image.INTERPOLATE_NEAREST)
	var dest := out_dir.path_join(filename)
	crop.save_png(dest)
	print("saved ", dest, " ", crop.get_width(), "x", crop.get_height())


func _owner_grip_pose(player: Node, cam: Camera2D, weapon_id: String, mode: String, reload_progress: float) -> void:
	GameState.unlock_weapon(weapon_id)
	GameState.equip_weapon(int(player.peer_id), weapon_id)
	player.abort_reload()
	player.refresh_weapon_visual()
	player.aim_angle = PI
	player.facing = -1.0
	player.test_aim_point = player.global_position + Vector2(-90.0, 0.0)
	player.reload_left = 0.0
	player.recoil_kick = 0.0
	player.muzzle_flash = 0.0
	player.test_force_pose = ""
	player.velocity = Vector2.ZERO
	if mode == "fire":
		player.test_force_pose = WeaponGrip.POSE_FIRE
		player.muzzle_flash = 0.55
		player.recoil_kick = 14.0
		if player.anim_sm:
			player.anim_sm.notify_attack()
	elif mode == "reload":
		GameState.ensure_player(int(player.peer_id)).mag = 0
		player.request_reload()
		var w: WeaponData = Catalog.get_weapon(weapon_id)
		var dur: float = w.reload_seconds if w and w.reload_seconds > 0.001 else 1.0
		player.reload_left = dur * (1.0 - reload_progress)
		if player.anim_sm:
			player.anim_sm.notify_reload()
	if player.has_method("_sync_weapon_category"):
		player._sync_weapon_category()
	player._update_anim(0.0)
	player._orient_weapon()
	_lock_gameplay_camera(cam)
	await get_tree().process_frame


func _shot_two_arm(weapon_id: String, tag: String, aim_delta: float, mode: String, reload_progress: float = 0.45) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon(weapon_id)
	GameState.equip_weapon(1, weapon_id)
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.character_id = "convict"
		if player.has_method("_setup_animation"):
			player._setup_animation()
		if player.name_label:
			player.name_label.visible = false
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X - 18.0, BarricadeSystem.section_center_y(1))
		GameState.equip_weapon(int(player.peer_id), weapon_id)
		player.refresh_weapon_visual()
		player.aim_angle = PI + aim_delta
		player.facing = -1.0
		player.test_aim_point = player.global_position + Vector2.from_angle(PI + aim_delta) * 90.0
		player.reload_left = 0.0
		player.recoil_kick = 0.0
		player.muzzle_flash = 0.0
		player.test_force_pose = ""
		if mode == "fire":
			player.test_force_pose = WeaponGrip.POSE_FIRE
			player.muzzle_flash = 0.55
			player.recoil_kick = 14.0
			if player.anim_sm:
				player.anim_sm.notify_attack()
		elif mode == "reload":
			GameState.ensure_player(int(player.peer_id)).mag = 0
			player.request_reload()
			var w: WeaponData = Catalog.get_weapon(weapon_id)
			var dur: float = w.reload_seconds if w and w.reload_seconds > 0.001 else 1.0
			player.reload_left = dur * (1.0 - reload_progress)
			if player.anim_sm:
				player.anim_sm.notify_reload()
		elif mode == "walk":
			player.velocity = Vector2(-90.0, 0.0)
			player.walk_frame = 2.4
			if player.anim_sm:
				player.anim_sm.moving = true
				if player.anim_sm.has_method("set_moving"):
					player.anim_sm.set_moving(true)
		if player.has_method("_sync_weapon_category"):
			player._sync_weapon_category()
		player._update_anim(0.016)
		player._orient_weapon()
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.set_process(false)
			cam.zoom = Vector2(3.5, 3.5)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	if player:
		player.aim_angle = PI + aim_delta
		player.facing = -1.0
		if mode == "fire":
			player.test_force_pose = WeaponGrip.POSE_FIRE
			player.muzzle_flash = 0.55
			player.recoil_kick = 14.0
		elif mode == "reload":
			var w2: WeaponData = Catalog.get_weapon(weapon_id)
			var dur2: float = w2.reload_seconds if w2 and w2.reload_seconds > 0.001 else 1.0
			player.reload_left = dur2 * (1.0 - reload_progress)
		elif mode == "walk":
			player.velocity = Vector2(-90.0, 0.0)
			player.walk_frame = 2.4
			if player.anim_sm:
				player.anim_sm.moving = true
				if player.anim_sm.has_method("set_moving"):
					player.anim_sm.set_moving(true)
		player._update_anim(0.08 if mode == "walk" else 0.0)
		player._orient_weapon()
		if mode == "walk" and player.sprite and player.sprite.sprite_frames:
			var nwalk: int = player.sprite.sprite_frames.get_frame_count(player.sprite.animation)
			if nwalk > 2:
				player.sprite.frame = 2
			player._orient_weapon()
		player.set_process(false)
		player.set_physics_process(false)
		if player.sprite:
			player.sprite.pause()
		var cam2: Camera2D = night.get_node_or_null("Camera2D")
		if cam2:
			cam2.set_process(false)
			var aim := PI + aim_delta
			var long_gun := WeaponGrip.support_style(weapon_id) == "forend"
			var cam_off := Vector2(-24.0, -100.0) + Vector2.from_angle(aim) * (72.0 if long_gun else 46.0)
			cam2.position = player.global_position + cam_off
			cam2.zoom = Vector2(2.7, 2.7) if long_gun else Vector2(3.05, 3.05)
			cam2.enabled = true
			cam2.make_current()
	await get_tree().process_frame
	await _save_shot("convict_twoarm_%s_%s.png" % [weapon_id, tag])
	night.queue_free()
	await get_tree().process_frame


func _shot_long_gun_lineup() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon("pistol")
	GameState.equip_weapon(1, "pistol")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.character_id = "convict"
		if player.has_method("_setup_animation"):
			player._setup_animation()
		if player.name_label:
			player.name_label.visible = false
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X + 80.0, BarricadeSystem.section_center_y(1))
		GameState.equip_weapon(int(player.peer_id), "pistol")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		player.test_aim_point = player.global_position + Vector2(-90.0, 0.0)
		player.reload_left = 0.0
		player.recoil_kick = 0.0
		player.muzzle_flash = 0.0
		if player.has_method("_sync_weapon_category"):
			player._sync_weapon_category()
		player._update_anim(0.016)
		player._orient_weapon()
		var actor: float = player._arm_scale() if player.has_method("_arm_scale") else 2.28
		var guns := PackedStringArray([
			"assault_rifle", "shotgun", "hunting_rifle",
			"mp5", "m14", "mosin_nagant",
			"double_barrel", "chainsaw", "crossbow",
		])
		for i in range(guns.size()):
			var wid := str(guns[i])
			var spr := Sprite2D.new()
			spr.name = "Lineup_%s" % wid
			spr.texture = SpriteFactory.weapon_texture(wid)
			spr.texture_filter = SpriteFactory.weapon_texture_filter(wid)
			spr.centered = true
			var vis := SpriteFactory.weapon_overlay_scale(wid, actor)
			spr.scale = Vector2(vis, vis)
			spr.z_index = 20
			night.add_child(spr)
			var col := i % 2
			var row := int(i / 2)
			spr.global_position = player.global_position + Vector2(-430.0 + float(col) * 210.0, -105.0 + float(row) * 50.0)
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.set_process(false)
			cam.zoom = Vector2(1.62, 1.62)
			cam.position = player.global_position + Vector2(-155.0, -8.0)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	if player:
		player.set_process(false)
		player.set_physics_process(false)
		if player.sprite:
			player.sprite.pause()
		player._orient_weapon()
	await get_tree().process_frame
	await _save_shot("convict_twoarm_long_guns_lineup.png")
	night.queue_free()
	await get_tree().process_frame


func capture_grenade_blast(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	await _shot_grenade_in_hand("grenade_in_hand.png")
	await _shot_grenade_throwing("grenade_throwing.png")
	await _shot_grenade_explosion("grenade_explosion_airline_dr.png")
	await _shot_grenade_ragdoll("grenade_blast_ragdoll_airborne.png", false)
	await _shot_grenade_ragdoll("grenade_blast_ragdoll_settled.png", true)
	if "--capture-grenade" in args:
		print("GRENADE SCREENSHOTS written to ", out_dir)
		get_tree().quit(0)


func _shot_grenade_in_hand(filename: String) -> void:
	var pack := _grenade_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = true
		if hud.has_method("bind"):
			hud.bind()
	var player: Node = _grenade_player(night)
	var lane_y: float = BarricadeSystem.section_center_y(2)
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 20.0, lane_y)
		GameState.equip_weapon(int(player.peer_id), "grenade")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		player.test_aim_point = player.global_position + Vector2(-90.0, 0.0)
		if player.anim_sm:
			player.anim_sm.notify_attack()
		player._orient_weapon()
		if player.weapon_sprite:
			player.weapon_sprite.visible = true
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		player._orient_weapon()
		player._update_throw_arc()
		_lock_grenade_cam(night, player.global_position + Vector2(-32.0, -18.0), 3.35)
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _grenade_night() -> Dictionary:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.equip_weapon(1, "grenade")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	return {"night": night}


func _grenade_player(night: Node) -> Node:
	for n in night.get_tree().get_nodes_in_group("players"):
		return n
	return null


func _lock_grenade_cam(night: Node, look: Vector2, zoom: float = 2.4) -> void:
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam == null:
		return
	cam.set_process(false)
	cam.position = look
	cam.zoom = Vector2(zoom, zoom)
	cam.enabled = true
	cam.make_current()
	cam.offset = Vector2.ZERO


func _shot_grenade_throwing(filename: String) -> void:
	var pack := _grenade_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = true
		if hud.has_method("bind"):
			hud.bind()
	var player: Node = _grenade_player(night)
	var lane_y: float = BarricadeSystem.section_center_y(2)
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 20.0, lane_y)
		GameState.equip_weapon(int(player.peer_id), "grenade")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		player.test_aim_point = Vector2(BarricadeSystem.BARRICADE_X - 90.0, lane_y)
		player._orient_weapon()
		player._update_throw_arc()
		if player.anim_sm:
			player.anim_sm.notify_attack()
			player._orient_weapon()
		player.fire_cooldown = 0.0
		player.reload_left = 0.0
		GameState.ensure_player(int(player.peer_id)).mag = 1
		player._try_shoot()
		player._update_throw_arc()
		if player.arc_preview:
			player.arc_preview.visible = true
		_lock_grenade_cam(night, player.global_position + Vector2(-70.0, -28.0), 2.8)
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _spawn_blast_cluster(night: Node, origin: Vector2) -> Array:
	var types: Array = ["standard", "standard", "armed", "fat", "heavy"]
	var out: Array = []
	for i in range(types.size()):
		var z: Node = night.spawn_test_zombie(str(types[i]), 2)
		if z == null:
			continue
		var ang := -0.55 + 0.28 * float(i)
		z.global_position = origin + Vector2(cos(ang), sin(ang) * 0.35) * (28.0 + float(i) * 14.0)
		z.hp = 80.0 if str(types[i]) == "standard" or str(types[i]) == "runner" else 160.0
		z.velocity = Vector2.ZERO
		out.append(z)
	return out


func _detonate_at(night: Node, player: Node, origin: Vector2) -> void:
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 16.0, origin.y)
		GameState.equip_weapon(int(player.peer_id), "grenade")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		player.test_aim_point = origin
		player.fire_cooldown = 0.0
		player.reload_left = 0.0
		GameState.ensure_player(int(player.peer_id)).mag = 1
		player._try_shoot()
		var nade: Node = player.last_thrown_grenade
		if nade and nade.has_method("detonate"):
			nade.global_position = origin
			nade.height = 4.0
			nade.fuse_left = 0.0
			nade.min_air_left = 0.0
			nade.detonate()
		else:
			BlastSystem.apply_explosion(night.get_tree(), origin, 140.0, 180.0, 420.0, true, true)


func _shot_grenade_explosion(filename: String) -> void:
	var pack := _grenade_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = true
	var origin := Vector2(BarricadeSystem.BARRICADE_X - 120.0, BarricadeSystem.section_center_y(2))
	_spawn_blast_cluster(night, origin)
	var player: Node = _grenade_player(night)
	_detonate_at(night, player, origin)
	_lock_grenade_cam(night, origin + Vector2(40.0, -20.0), 1.55)
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_grenade_ragdoll(filename: String, settled: bool) -> void:
	var pack := _grenade_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var origin := Vector2(BarricadeSystem.BARRICADE_X - 110.0, BarricadeSystem.section_center_y(2))
	var zs: Array = _spawn_blast_cluster(night, origin)
	var player: Node = _grenade_player(night)
	_detonate_at(night, player, origin)
	if settled:
		for _i in range(220):
			for z in zs:
				if z and is_instance_valid(z) and z.has_method("_tick_blast_ragdoll"):
					z._tick_blast_ragdoll(0.016)
		for z in zs:
			if z == null or not is_instance_valid(z):
				continue
			if z.has_method("_settle_blast_ragdoll") and not bool(z.get("blast_settled")):
				z._settle_blast_ragdoll()
			for _j in range(24):
				if z.has_method("_apply_blast_sprite_pose"):
					z._apply_blast_sprite_pose(0.016)
		await get_tree().process_frame
		await get_tree().create_timer(0.08).timeout
	else:
		await get_tree().create_timer(0.22).timeout
	_lock_grenade_cam(night, origin + Vector2(10.0, -24.0), 1.85)
	await get_tree().process_frame
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func capture_depth_shots(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var casino_name := "casino_depth_after.png"
	var maps_name := "maps_depth_after.png"
	var cf := args.find("--casino-file")
	if cf >= 0 and cf + 1 < args.size():
		casino_name = args[cf + 1]
	var mf := args.find("--maps-file")
	if mf >= 0 and mf + 1 < args.size():
		maps_name = args[mf + 1]
	await _shot_depth_map("casino", casino_name, true)
	var ids: PackedStringArray = PackedStringArray(["casino", "residential", "farm", "commercial"])
	var panels: Array = []
	for loc_id in ids:
		var img: Image = await _shot_depth_still(loc_id, true)
		if img:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			panels.append(img)
	if panels.size() >= 2:
		var w: int = panels[0].get_width()
		var h: int = panels[0].get_height()
		var cols := 2
		var rows := int(ceil(float(panels.size()) / float(cols)))
		var combo := Image.create(w * cols, h * rows, false, Image.FORMAT_RGBA8)
		combo.fill(Color(0.03, 0.03, 0.04, 1))
		for p in range(panels.size()):
			var gx: int = (p % cols) * w
			var gy: int = int(p / cols) * h
			combo.blit_rect(panels[p], Rect2i(0, 0, panels[p].get_width(), panels[p].get_height()), Vector2i(gx, gy))
		var dest := out_dir.path_join(maps_name)
		combo.save_png(dest)
		print("saved ", dest, " ", combo.get_width(), "x", combo.get_height())
	get_tree().quit(0)


func _shot_depth_map(location_id: String, filename: String, show_hud: bool) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = location_id
	GameState.night_index = 3 if location_id == "casino" else 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = show_hud
		if hud.has_method("bind"):
			hud.bind()
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = BarricadeSystem.player_spawn(0)
		var lay: Dictionary = BarricadeSystem.layout_for(location_id, "front")
		player.global_position.y = BarricadeSystem.section_center_y(2, float(lay.top), float(lay.section_h))
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		DepthSort.apply(player, 2)
	if night.has_method("spawn_test_zombie"):
		var lay_z: Dictionary = BarricadeSystem.layout_for(location_id, "front")
		var spots: Array = [
			Vector2(180.0, BarricadeSystem.section_center_y(0, float(lay_z.top), float(lay_z.section_h))),
			Vector2(320.0, BarricadeSystem.section_center_y(1, float(lay_z.top), float(lay_z.section_h))),
			Vector2(460.0, BarricadeSystem.section_center_y(2, float(lay_z.top), float(lay_z.section_h))),
			Vector2(600.0, BarricadeSystem.section_center_y(3, float(lay_z.top), float(lay_z.section_h))),
			Vector2(240.0, BarricadeSystem.section_center_y(4, float(lay_z.top), float(lay_z.section_h))),
			Vector2(380.0, BarricadeSystem.section_center_y(5, float(lay_z.top), float(lay_z.section_h))),
		]
		for s in range(spots.size()):
			var z: Node = night.spawn_test_zombie("standard", s % BarricadeSystem.SECTION_COUNT)
			if z == null:
				continue
			z.global_position = spots[s]
			if z.has_method("clamp_to_walkable"):
				z.clamp_to_walkable()
			z.velocity = Vector2.ZERO
			if z.has_method("_sync_perspective"):
				z._last_persp = -1.0
				z._sync_perspective()
			if z.has_method("_update_anim"):
				z._update_anim(0.016)
			DepthSort.apply(z)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.set_process(false)
		cam.position = BarricadeSystem.CAMERA_CENTER
		cam.zoom = Vector2(ThreatCamera.WIDE_ZOOM, ThreatCamera.WIDE_ZOOM)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.45).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_depth_still(location_id: String, show_hud: bool) -> Image:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = location_id
	GameState.night_index = 2
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = show_hud
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		var lay: Dictionary = BarricadeSystem.layout_for(location_id, "front")
		player.global_position = Vector2(
			BarricadeSystem.player_spawn(0).x,
			BarricadeSystem.section_center_y(2, float(lay.top), float(lay.section_h))
		)
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		DepthSort.apply(player, 2)
	if night.has_method("spawn_test_zombie"):
		for i in range(4):
			var z: Node = night.spawn_test_zombie("standard", i)
			if z == null:
				continue
			var lay_z: Dictionary = BarricadeSystem.layout_for(location_id, "front")
			z.global_position = Vector2(
				160.0 + float(i) * 110.0,
				BarricadeSystem.section_center_y(i + 1, float(lay_z.top), float(lay_z.section_h))
			)
			if z.has_method("clamp_to_walkable"):
				z.clamp_to_walkable()
			z.velocity = Vector2.ZERO
			if z.has_method("_sync_perspective"):
				z._last_persp = -1.0
				z._sync_perspective()
			DepthSort.apply(z)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.set_process(false)
		cam.position = BarricadeSystem.CAMERA_CENTER
		cam.zoom = Vector2(ThreatCamera.WIDE_ZOOM, ThreatCamera.WIDE_ZOOM)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.28).timeout
	var img: Image = get_viewport().get_texture().get_image()
	night.queue_free()
	await get_tree().process_frame
	return img


func capture_casino_gameplay(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	var filename := "casino_gameplay.png"
	var f := args.find("--filename")
	if f >= 0 and f + 1 < args.size():
		filename = args[f + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "casino"
	GameState.night_index = 3
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = BarricadeSystem.player_spawn(0)
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		DepthSort.apply(player, 2)
	if night.has_method("spawn_test_zombie"):
		var lay_z: Dictionary = BarricadeSystem.layout_for("casino", "front")
		var spots: Array = [
			Vector2(90.0, BarricadeSystem.section_center_y(0, float(lay_z.top), float(lay_z.section_h))),
			Vector2(170.0, BarricadeSystem.section_center_y(1, float(lay_z.top), float(lay_z.section_h))),
			Vector2(260.0, BarricadeSystem.section_center_y(2, float(lay_z.top), float(lay_z.section_h))),
			Vector2(360.0, BarricadeSystem.section_center_y(3, float(lay_z.top), float(lay_z.section_h))),
			Vector2(130.0, BarricadeSystem.section_center_y(4, float(lay_z.top), float(lay_z.section_h))),
			Vector2(220.0, BarricadeSystem.section_center_y(5, float(lay_z.top), float(lay_z.section_h))),
		]
		for s in range(spots.size()):
			var z: Node = night.spawn_test_zombie("standard", s % BarricadeSystem.SECTION_COUNT)
			if z == null:
				continue
			z.global_position = spots[s]
			if z.has_method("clamp_to_walkable"):
				z.clamp_to_walkable()
			z.velocity = Vector2(48.0, 0.0)
			if z.has_method("_sync_perspective"):
				z._last_persp = -1.0
				z._sync_perspective()
			if z.has_method("_update_anim"):
				z._update_anim(0.016)
			DepthSort.apply(z)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.set_process(false)
		cam.position = BarricadeSystem.CAMERA_CENTER
		## Native 1280×720 so the eye-level plate is crisp and unpadded.
		cam.zoom = Vector2(ThreatCamera.BASE_ZOOM, ThreatCamera.BASE_ZOOM)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.55).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)


func run(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	if "--agent2-anims" in args:
		await _shot_agent2_player_states_fixed()
		await _shot_agent2_player_weapons_fixed()
		print("AGENT2 SHEETS written to ", out_dir)
		get_tree().quit(0)
		return
	if "--capture-paper-doll" in args:
		await capture_paper_doll(args)
		return
	if "--skinny-verify" in args:
		await _shot_leg_crawl_sequence()
		await _shot_skinny_walk_vs_convict()
		await _shot_zombie_dog_scale_lineup()
		await _shot_zombie_animation_audit()
		await _shot_zombie_height_match()
		await _shot_zombie_dog_ingame()
		await _shot_hoodie_skinny_ingame()
		print("SKINNY VERIFY written to ", out_dir)
		get_tree().quit(0)
		return
	if "--uzi-verify" in args:
		await _shot_caleb_weapon("uzi", "caleb_holding_uzi.png", false)
		await _shot_caleb_weapon("uzi", "caleb_holding_illustrated_uzi.png", false)
		await _shot_caleb_weapon("uzi", "caleb_illustrated_uzi_hold_verify.png", false)
		await _shot_caleb_weapon("uzi", "caleb_firing_uzi.png", true)
		await _shot_caleb_weapon("uzi", "caleb_firing_illustrated_uzi.png", true)
		await _shot_caleb_weapon("uzi", "caleb_illustrated_uzi_fire_verify.png", true)
		await _shot_grip_pose("uzi", WeaponGrip.POSE_AIM, "caleb_uzi_grip_idle.png")
		await _shot_grip_pose("uzi", WeaponGrip.POSE_FIRE, "caleb_uzi_grip_fire.png")
		await _shot_grip_pose("uzi", WeaponGrip.POSE_RELOAD, "caleb_uzi_grip_reload.png")
		print("UZI VERIFY written to ", out_dir)
		get_tree().quit(0)
		return
	if "--loot-popup-cycle" in args:
		await _shot_next_cycle_building_search()
		print("LOOT POPUP CYCLE written to ", out_dir)
		get_tree().quit(0)
		return
	await _shot_scene("res://scenes/ui/main_menu.tscn", "01_main_menu.png")
	Net.host_game(24601)
	Net.set_local_character("convict")
	GameState.begin_lobby()
	await _shot_scene("res://scenes/ui/lobby.tscn", "02_lobby.png")
	Net.leave()
	GameState.reset_run_economy()
	GameState.location_id = "residential"
	GameState.night_index = 1
	await _shot_airline_dr_verify("airline_dr_residential.png", false)
	await _shot_convict_porch_closeup("convict_airline_dr_verify.png")
	await capture_character_fix(args, false)
	await _shot_airline_dr_verify("airline_dr_scale_fence.png", false)
	await _shot_airline_dr_verify("airline_dr_scale_fence_hud.png", true)
	await _shot_default_map_preview("default_map_last_stand_preview.png")
	await _shot_map_preview("farm", "farm_map_preview.png")
	await _shot_casino_map_preview("casino_map_preview.png")
	await _shot_scene("res://scenes/world/night_defense.tscn", "03_night_defense.png")
	await _shot_hud_no_reload_button("hud_no_reload_button.png")
	await _shot_trap_grid()
	await _shot_zombie_gore()
	await _shot_weapon_scale("weapon_scale_check.png")
	await _shot_aim_up_level_down("caleb_aim_up_level_down.png")
	await _shot_headshot_splatter("caleb_headshot_splatter.png")
	await _shot_caleb_bat("caleb_holding_baseball_bat.png", false)
	await _shot_caleb_bat("caleb_bat_swing_hit.png", true)
	await _shot_caleb_weapon("shotgun", "caleb_holding_shotgun.png", false)
	await _shot_caleb_weapon("shotgun", "caleb_firing_shotgun.png", true)
	await _shot_caleb_weapon("double_barrel", "caleb_holding_double_barrel.png", false)
	await _shot_caleb_weapon("double_barrel", "caleb_firing_double_barrel.png", true)
	await _shot_grip_pose("double_barrel", WeaponGrip.POSE_RELOAD, "caleb_reloading_double_barrel.png")
	await _shot_caleb_weapon("mp5", "caleb_holding_mp5.png", false)
	await _shot_caleb_weapon("mp5", "caleb_firing_mp5.png", true)
	await _shot_caleb_weapon("uzi", "caleb_holding_uzi.png", false)
	await _shot_caleb_weapon("uzi", "caleb_firing_uzi.png", true)
	await _shot_caleb_weapon("revolver", "caleb_holding_revolver.png", false)
	await _shot_caleb_weapon("revolver", "caleb_firing_revolver.png", true)
	await _shot_caleb_weapon("luger_p08", "caleb_holding_luger_p08.png", false)
	await _shot_caleb_weapon("luger_p08", "caleb_firing_luger_p08.png", true)
	await _shot_caleb_weapon("luger_p08", "caleb_holding_illustrated_luger_p08.png", false)
	await _shot_caleb_weapon("luger_p08", "caleb_firing_illustrated_luger_p08.png", true)
	await _shot_caleb_weapon("chainsaw", "caleb_holding_chainsaw.png", false)
	await _shot_caleb_weapon("chainsaw", "caleb_chainsaw_buzz.png", true)
	await _shot_caleb_weapon("crossbow", "caleb_holding_crossbow.png", false)
	await _shot_caleb_weapon("crossbow", "caleb_firing_crossbow.png", true)
	await _shot_caleb_weapon("pistol", "caleb_holding_pistol.png", false)
	await _shot_pistol_reload_frame(0.32, "pistol_reload_mag_out.png")
	await _shot_pistol_reload_frame(0.62, "pistol_reload_mag_in.png")
	await _shot_pistol_reload_frame(0.88, "pistol_reload_slide_rack.png")
	await _shot_crossbow_reload("caleb_reloading_crossbow.png")
	await _shot_leg_crawl_sequence()
	await _shot_weapon_grip_proof()
	await _shot_player_guns_reload_check()
	await _shot_agent2_player_states_fixed()
	await _shot_agent2_player_weapons_fixed()
	await _shot_zombie_animation_audit()
	await _shot_ankle_monitor()
	await _shot_zombie_height_match()
	await _shot_heavy_vs_skinny()
	await _shot_fat_zombie_ingame()
	await _shot_zombie_dog_ingame()
	await _shot_hoodie_skinny_ingame()
	await _shot_riot_police_ingame()
	await _shot_survivor_setup()
	await _shot_scene("res://scenes/ui/scavenge_map.tscn", "04_scavenge_map.png", "hardware")
	GameState.reset_run_economy()
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.phase = GameState.Phase.SCAVENGE
	await _shot_plan_and_recap()
	await _shot_rescued_survivors()
	await _shot_aim_vs_recoil()
	GameState.night_index = 3
	GameState.pending_location_select = true
	await _shot_scene("res://scenes/ui/location_select.tscn", "05_location_select.png")
	await _shot_integrated_maps("integrated_smoke_maps.png")
	await _shot_integrated_combat("integrated_smoke_combat.png")
	await _shot_human_one_hit_hud("human_one_hit_no_hp_hud.png")
	await _shot_integrated_live_map("residential", "integrated_default_map.png")
	await _shot_integrated_live_map("casino", "integrated_casino_map.png")
	await _shot_integrated_airline_dr_porch("integrated_airline_dr_porch.png")
	await _shot_integrated_weapons_and_blast("integrated_weapons_and_blast.png")
	print("SCREENSHOTS written to ", out_dir)
	get_tree().quit(0)


func capture_test_lanes(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	await _shot_test_lanes_layout("test_lanes_layout.png")
	await _shot_test_lanes_fight("test_lanes_mid_fight.png")
	print("TEST LANES SCREENSHOTS written to ", out_dir)
	get_tree().quit(0)


func _shot_test_lanes_layout(filename: String) -> void:
	## Full-field still: player in the middle, zombies walking in from both lanes.
	var pack := _test_lanes_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var loc: LocationData = Catalog.get_location("test_lanes")
	var left_lay: Dictionary = BarricadeSystem.layout_for("test_lanes", "left")
	var right_lay: Dictionary = BarricadeSystem.layout_for("test_lanes", "right")
	var player: Node = _grenade_player(night)
	if player:
		var py: float = BarricadeSystem.section_center_y(2, float(left_lay.top), float(left_lay.section_h))
		if loc:
			py = clampf(py, loc.player_min_y, loc.player_max_y)
		player.global_position = Vector2(loc.defense_spawn_x() if loc else 640.0, py)
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("refresh_weapon_visual"):
			player.refresh_weapon_visual()
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if player.has_method("_update_anim"):
			player._update_anim(0.016)
		if player.has_method("_strip_overhead_hp_bar"):
			player._strip_overhead_hp_bar()
		var nametag: Node = player.get_node_or_null("NameLabel")
		if nametag:
			nametag.visible = false
		DepthSort.apply(player, 2)
	var left_types: PackedStringArray = PackedStringArray(["standard", "hoodie_skinny", "fat"])
	var right_types: PackedStringArray = PackedStringArray(["standard", "fat", "hoodie_skinny"])
	for i in range(left_types.size()):
		var z: Node = night.spawn_test_zombie(left_types[i], i) if night.has_method("spawn_test_zombie") else null
		if z == null:
			continue
		z.target_barricade = "left"
		z.target_section = i + 1
		var y: float = BarricadeSystem.section_center_y(i + 1, float(left_lay.top), float(left_lay.section_h))
		var x: float = 150.0 + float(i) * 72.0
		z.global_position = loc.clamp_walkable(Vector2(x, y)) if loc else Vector2(x, y)
		z.velocity = Vector2(40.0, 0.0)
		z.last_plan = {"action": "approach", "target_x": float(left_lay.x), "approach_dir": 1.0}
		if z.has_method("_sync_perspective"):
			z._last_persp = -1.0
			z._sync_perspective()
		if z.has_method("_update_anim"):
			z._update_anim(0.016)
		if z.anim_sm:
			z.anim_sm.set_facing_x(1.0)
		_hide_actor_hp(z)
		DepthSort.apply(z)
	for i in range(right_types.size()):
		var z: Node = night.spawn_test_zombie(right_types[i], i) if night.has_method("spawn_test_zombie") else null
		if z == null:
			continue
		z.target_barricade = "right"
		z.target_section = i + 1
		var y: float = BarricadeSystem.section_center_y(i + 1, float(right_lay.top), float(right_lay.section_h))
		var x: float = 1130.0 - float(i) * 72.0
		z.global_position = loc.clamp_walkable(Vector2(x, y)) if loc else Vector2(x, y)
		z.velocity = Vector2(-40.0, 0.0)
		z.last_plan = {"action": "approach", "target_x": float(right_lay.x), "approach_dir": -1.0}
		if z.has_method("_sync_perspective"):
			z._last_persp = -1.0
			z._sync_perspective()
		if z.has_method("_update_anim"):
			z._update_anim(0.016)
		if z.anim_sm:
			z.anim_sm.set_facing_x(-1.0)
		_hide_actor_hp(z)
		DepthSort.apply(z)
	_lock_test_lanes_cam(night, 1.18)
	await get_tree().process_frame
	await get_tree().create_timer(0.28).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame
	GameState.location_id = "residential"


func _shot_test_lanes_fight(filename: String) -> void:
	## Mid-fight: zombies chewing both walls, player aiming left then we freeze.
	var pack := _test_lanes_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = true
		if hud.has_method("bind"):
			hud.bind()
		var dialogue: Node = hud.find_child("DialogueLabel", true, false)
		if dialogue:
			dialogue.visible = false
		var radio: Node = hud.find_child("RadioPanel", true, false)
		if radio:
			radio.visible = false
		var flavor: Node = hud.find_child("WeaponFlavorLabel", true, false)
		if flavor:
			flavor.visible = false
	var loc: LocationData = Catalog.get_location("test_lanes")
	var left_lay: Dictionary = BarricadeSystem.layout_for("test_lanes", "left")
	var right_lay: Dictionary = BarricadeSystem.layout_for("test_lanes", "right")
	var player: Node = _grenade_player(night)
	if player:
		var py: float = BarricadeSystem.section_center_y(3, float(left_lay.top), float(left_lay.section_h))
		if loc:
			py = clampf(py, loc.player_min_y, loc.player_max_y)
		player.global_position = Vector2(loc.defense_spawn_x() if loc else 640.0, py)
		GameState.equip_weapon(int(player.peer_id), "shotgun")
		if player.has_method("refresh_weapon_visual"):
			player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		player.test_aim_point = Vector2(float(left_lay.x) - 40.0, py)
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if player.has_method("_update_anim"):
			player._update_anim(0.016)
		if player.has_method("_strip_overhead_hp_bar"):
			player._strip_overhead_hp_bar()
		var nametag: Node = player.get_node_or_null("NameLabel")
		if nametag:
			nametag.visible = false
		if player.anim_sm:
			player.anim_sm.notify_attack()
		DepthSort.apply(player, 2)
	var standoff := BarricadeSystem.attack_standoff()
	var left_types: PackedStringArray = PackedStringArray(["standard", "fat", "hoodie_skinny"])
	for i in range(left_types.size()):
		var z: Node = night.spawn_test_zombie(left_types[i], i) if night.has_method("spawn_test_zombie") else null
		if z == null:
			continue
		var section := i + 1
		z.target_barricade = "left"
		z.target_section = section
		var y: float = BarricadeSystem.section_center_y(section, float(left_lay.top), float(left_lay.section_h))
		z.global_position = Vector2(float(left_lay.x) - standoff - 28.0, y)
		z.velocity = Vector2.ZERO
		z.last_plan = {"action": "attack", "section": section, "target_x": z.global_position.x, "approach_dir": 1.0}
		if z.has_method("_sync_perspective"):
			z._last_persp = -1.0
			z._sync_perspective()
		if z.anim_sm:
			z.anim_sm.set_facing_x(1.0)
			z.anim_sm.notify_attack()
		if z.has_method("_update_anim"):
			z._update_anim(0.016)
		_hide_actor_hp(z)
		DepthSort.apply(z)
	var right_types: PackedStringArray = PackedStringArray(["hoodie_skinny", "standard", "fat"])
	for i in range(right_types.size()):
		var z: Node = night.spawn_test_zombie(right_types[i], i) if night.has_method("spawn_test_zombie") else null
		if z == null:
			continue
		var section := i + 1
		z.target_barricade = "right"
		z.target_section = section
		var y: float = BarricadeSystem.section_center_y(section, float(right_lay.top), float(right_lay.section_h))
		z.global_position = Vector2(float(right_lay.x) + standoff + 28.0, y)
		z.velocity = Vector2.ZERO
		z.last_plan = {"action": "attack", "section": section, "target_x": z.global_position.x, "approach_dir": -1.0}
		if z.has_method("_sync_perspective"):
			z._last_persp = -1.0
			z._sync_perspective()
		if z.anim_sm:
			z.anim_sm.set_facing_x(-1.0)
			z.anim_sm.notify_attack()
		if z.has_method("_update_anim"):
			z._update_anim(0.016)
		_hide_actor_hp(z)
		DepthSort.apply(z)
	_lock_test_lanes_cam(night, 1.28)
	await get_tree().process_frame
	await get_tree().create_timer(0.28).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame
	GameState.location_id = "residential"


func _test_lanes_night() -> Dictionary:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "test_lanes"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon("shotgun")
	GameState.equip_weapon(1, "shotgun")
	GameState._init_barricades_for_location()
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	return {"night": night}


func _lock_test_lanes_cam(night: Node, zoom: float = 1.18) -> void:
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam == null:
		return
	cam.set_process(false)
	cam.position = BarricadeSystem.CAMERA_CENTER
	cam.zoom = Vector2(zoom, zoom)
	cam.enabled = true
	cam.make_current()
	cam.offset = Vector2.ZERO
	if cam.has_method("reset_smoothing"):
		cam.reset_smoothing()
	if cam.has_method("force_update_scroll"):
		cam.force_update_scroll()


func capture_integrated_pr_maps(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _shot_integrated_live_map("residential", "integrated_default_map.png")
	await _shot_integrated_live_map("casino", "integrated_casino_map.png")
	print("INTEGRATED MAPS written to ", out_dir)
	get_tree().quit(0)


func _shot_integrated_live_map(location_id: String, filename: String) -> void:
	## Full 1280×720 still with live actors, barricade, fat zombie, and the
	## combined HUD (ammo flush left, AUTO-FIRE right, no RELOAD, no HP).
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = location_id
	GameState.night_index = 1 if location_id == "residential" else 3
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon("assault_rifle")
	GameState.equip_weapon(1, "assault_rifle")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = true
		if hud.has_method("bind"):
			hud.bind()
		var dialogue: Node = hud.find_child("DialogueLabel", true, false)
		if dialogue:
			dialogue.visible = false
		var radio: Node = hud.find_child("RadioPanel", true, false)
		if radio:
			radio.visible = false
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		var trap_hud: Node = grid.get_node_or_null("TrapHud")
		if trap_hud:
			trap_hud.visible = false
	for n in night.get_tree().get_nodes_in_group("map_built"):
		if n is Label:
			n.visible = false
	var loc: LocationData = Catalog.get_location(location_id)
	var lay: Dictionary = BarricadeSystem.layout_for(location_id, "front")
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		var py: float = BarricadeSystem.section_center_y(2, float(lay.top), float(lay.section_h))
		if loc:
			py = clampf(py, loc.player_min_y, loc.player_max_y)
		var px: float = loc.defense_spawn_x() if loc else BarricadeSystem.DEFENSE_SPAWN_X
		player.global_position = Vector2(px, py)
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("refresh_weapon_visual"):
			player.refresh_weapon_visual()
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if player.has_method("_strip_overhead_hp_bar"):
			player._strip_overhead_hp_bar()
		var nametag: Node = player.get_node_or_null("NameLabel")
		if nametag:
			nametag.visible = false
		DepthSort.apply(player, 2)
	if night.has_method("spawn_test_zombie"):
		var types: PackedStringArray = PackedStringArray(["fat", "standard", "hoodie_skinny", "standard", "fat", "hoodie_skinny"])
		for i in range(types.size()):
			var z: Node = night.spawn_test_zombie(types[i], i % BarricadeSystem.SECTION_COUNT)
			if z == null:
				continue
			var y: float = BarricadeSystem.section_center_y(i % BarricadeSystem.SECTION_COUNT, float(lay.top), float(lay.section_h))
			var x: float = 140.0 + float(i) * 95.0
			if loc:
				z.global_position = loc.clamp_walkable(Vector2(x, y))
			else:
				z.global_position = Vector2(x, y)
			if z.has_method("clamp_to_walkable"):
				z.clamp_to_walkable()
			z.velocity = Vector2.ZERO
			if z.has_method("_sync_perspective"):
				z._last_persp = -1.0
				z._sync_perspective()
			if z.has_method("_update_anim"):
				z._update_anim(0.016)
			if z.has_method("_ensure_hp_bar"):
				z._ensure_hp_bar()
			if z.has_method("_update_hp_bar"):
				z._update_hp_bar()
			DepthSort.apply(z)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.set_process(false)
		cam.position = BarricadeSystem.CAMERA_CENTER
		cam.zoom = Vector2(ThreatCamera.BASE_ZOOM, ThreatCamera.BASE_ZOOM)
		cam.enabled = true
		cam.make_current()
		if cam.has_method("reset_smoothing"):
			cam.reset_smoothing()
		if cam.has_method("force_update_scroll"):
			cam.force_update_scroll()
	await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame
	GameState.location_id = "residential"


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


func _shot_next_cycle_building_search() -> void:
	## After a night, the leftover recap must not block a new building search.
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState._init_barricades_for_location()
	GameState.phase = GameState.Phase.SCAVENGE
	var first := "convenience"
	var second := "diner"
	var map: Node = load("res://scenes/ui/scavenge_map.tscn").instantiate()
	add_child(map)
	await get_tree().process_frame
	await get_tree().process_frame
	if map.has_method("select_building"):
		map.select_building(first)
	if map.has_method("_confirm_plan"):
		map._confirm_plan()
	await get_tree().process_frame
	GameState.continue_from_recap()
	if GameState.phase == GameState.Phase.SURVIVOR_SETUP:
		GameState.start_night_from_setup()
	GameState.start_night()
	GameState.resolve_night_end()
	map.queue_free()
	await get_tree().process_frame
	var map2: Node = load("res://scenes/ui/scavenge_map.tscn").instantiate()
	add_child(map2)
	await get_tree().process_frame
	await get_tree().process_frame
	if map2.has_method("select_building"):
		map2.select_building(second)
	if map2.has_method("_search"):
		map2._search(second)
	elif map2.has_method("_confirm_plan"):
		map2._confirm_plan()
	await get_tree().process_frame
	await get_tree().create_timer(0.15).timeout
	await _save_shot("next_cycle_building_search.png")
	map2.queue_free()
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


func _shot_caleb_weapon(weapon_id: String, filename: String, firing: bool) -> void:
	if weapon_id == "uzi":
		await _shot_uzi_hold_or_fire(filename, firing)
		return
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon(weapon_id)
	GameState.equip_weapon(1, weapon_id)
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
		GameState.equip_weapon(int(player.peer_id), weapon_id)
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_weapon_category"):
			player._sync_weapon_category()
		if zombie:
			var z_off := Vector2(-240.0, 4.0) if weapon_id == "mosin_nagant" else Vector2(-56.0, 6.0)
			zombie.global_position = player.global_position + z_off
			zombie.velocity = Vector2.ZERO
			zombie.hp = 400.0
			player.test_aim_point = zombie.global_position + Vector2(0.0, -24.0)
			var origin: Vector2 = player.melee_origin_global() if player.has_method("melee_origin_global") else player.global_position
			player.aim_angle = ShootingFeel.mouse_aim(origin, player.test_aim_point)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		var wdat: WeaponData = Catalog.get_weapon(weapon_id)
		if player.anim_sm and wdat and not wdat.is_melee:
			## Aim-arm idle hides the overlay gun; pop a fire pose so the model shows.
			player.anim_sm.notify_attack()
			player._orient_weapon()
		if firing:
			player.fire_cooldown = 0.0
			player.reload_left = 0.0
			if weapon_id == "chainsaw" and player.has_method("set_holding_attack"):
				player.set_holding_attack(true)
			player._try_shoot()
			if weapon_id == "chainsaw":
				player.fire_cooldown = 0.0
				player._try_shoot()
			if player.has_method("_orient_weapon"):
				player._orient_weapon()
			if player.has_method("_update_anim"):
				player._update_anim(0.016)
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			var zoom := 2.35 if weapon_id == "mosin_nagant" else 3.4
			cam.position = player.global_position + Vector2(-48.0 if weapon_id == "mosin_nagant" else -28.0, -36.0)
			cam.zoom = Vector2(zoom, zoom)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_uzi_hold_or_fire(filename: String, firing: bool) -> void:
	## Horizontal in-hand pose so the illustrated mag-hang plate reads as a
	## compact SMG in Caleb's fist, not a punch-up overlay on a mashed zombie.
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon("uzi")
	GameState.equip_weapon(1, "uzi")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		var trap_hud: Node = grid.get_node_or_null("TrapHud")
		if trap_hud:
			trap_hud.visible = false
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	var zombie: Node = null
	if night.has_method("spawn_test_zombie"):
		zombie = night.spawn_test_zombie("standard", 1)
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
		GameState.equip_weapon(int(player.peer_id), "uzi")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		player.reload_left = 0.0
		player.test_weapon_lowered = false
		player.test_force_pose = WeaponGrip.POSE_FIRE if firing else WeaponGrip.POSE_AIM
		player.test_aim_point = player.global_position + Vector2(-280.0, 0.0)
		if player.has_method("_sync_weapon_category"):
			player._sync_weapon_category()
		if zombie:
			zombie.global_position = player.global_position + Vector2(-168.0, 10.0)
			zombie.velocity = Vector2.ZERO
			zombie.hp = 400.0
			if zombie.has_method("_update_anim"):
				zombie._update_anim(0.016)
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if firing:
			## Keep the in-hand SMG pose. notify_attack() would drop the arm
			## into a punch/reload frame; the orange muzzle flash is the fire tell.
			player.reload_left = 0.0
			player.test_force_pose = WeaponGrip.POSE_FIRE
			player.muzzle_flash = 0.55
			if player.has_method("_update_anim"):
				player._update_anim(0.0)
			if player.has_method("_orient_weapon"):
				player._orient_weapon()
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.set_process(false)
			cam.position = player.global_position + Vector2(-40.0, -28.0)
			cam.zoom = Vector2(3.6, 3.6)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame

func _shot_pistol_reload_frame(progress: float, filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.equip_weapon(1, "pistol")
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
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X - 18.0, BarricadeSystem.section_center_y(1))
		GameState.equip_weapon(int(player.peer_id), "pistol")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		GameState.ensure_player(int(player.peer_id)).mag = 0
		player.reload_left = 0.0
		player.request_reload()
		var pistol: WeaponData = Catalog.get_weapon("pistol")
		## `progress` is 0→1 through the reload, so remaining time is (1 - progress).
		player.reload_left = pistol.reload_seconds * (1.0 - progress) if pistol else 0.4
		if player.anim_sm:
			player.anim_sm.notify_reload()
		player._update_anim(0.016)
		player._orient_weapon()
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.set_process(false)
			cam.zoom = Vector2(3.6, 3.6)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	if player:
		player.aim_angle = PI
		player.facing = -1.0
		var pistol_w: WeaponData = Catalog.get_weapon("pistol")
		player.reload_left = pistol_w.reload_seconds * (1.0 - progress) if pistol_w else 0.4
		player._update_anim(0.0)
		player._orient_weapon()
		player.set_process(false)
		player.set_physics_process(false)
		var cam2: Camera2D = night.get_node_or_null("Camera2D")
		if cam2:
			cam2.set_process(false)
			## Origin sits at the feet; pull the camera up to the gun/torso
			## and leave room under the fist for the falling mag.
			cam2.position = player.global_position + Vector2(-32.0, -96.0)
			cam2.zoom = Vector2(3.5, 3.5)
			cam2.enabled = true
			cam2.make_current()
	await get_tree().process_frame
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_crossbow_reload(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon("crossbow")
	GameState.equip_weapon(1, "crossbow")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X - 18.0, BarricadeSystem.section_center_y(1))
		GameState.equip_weapon(int(player.peer_id), "crossbow")
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		GameState.ensure_player(int(player.peer_id)).mag = 0
		player.reload_left = 0.0
		player.request_reload()
		player.reload_left = Catalog.get_weapon("crossbow").reload_seconds * 0.45
		if player.anim_sm:
			player.anim_sm.notify_reload()
		player._update_anim(0.016)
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


func _place_actor(n: Node, x: float, y: float) -> void:
	if n == null:
		return
	n.global_position = Vector2(x, y)
	if n.get("velocity") != null:
		n.velocity = Vector2.ZERO
	if n.has_method("_sync_perspective"):
		n.set("_last_persp", -1.0)
		n._sync_perspective()


func _night_player(night: Node) -> Node:
	for n in night.get_tree().get_nodes_in_group("players"):
		return n
	return null


func _aim_camera(night: Node, pos: Vector2, zoom: float) -> void:
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam == null:
		return
	## ThreatCamera lerps zoom back to 1.0 every frame; freeze it or a
	## close-up crop plus default zoom makes the Convict look like he
	## floated up into the porch roof.
	cam.set_process(false)
	cam.offset = Vector2.ZERO
	cam.position = pos
	cam.zoom = Vector2(zoom, zoom)
	cam.enabled = true
	cam.make_current()


func _gameplay_camera(night: Node) -> void:
	## Rest pose of ThreatCamera: playfield center, zoom 1.0. Do not close-up
	## crop the far lane onto the painted roofs.
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam == null:
		return
	cam.set_process(false)
	cam.offset = Vector2.ZERO
	cam.position = BarricadeSystem.CAMERA_CENTER
	cam.zoom = Vector2(ThreatCamera.BASE_ZOOM, ThreatCamera.BASE_ZOOM)
	cam.enabled = true
	cam.make_current()


func _wait_crawler_and_grounded_gib(z: Node, pin_x: float = NAN, pin_y: float = NAN) -> void:
	var pin := not is_nan(pin_x) and not is_nan(pin_y)
	for i in range(140):
		await get_tree().process_frame
		if z == null or not is_instance_valid(z):
			return
		if pin:
			z.global_position.x = pin_x
			z.global_position.y = pin_y
			z.velocity = Vector2.ZERO
		if not z.is_crawling():
			continue
		var all_down := true
		var any_gib := false
		for g in get_tree().get_nodes_in_group("zombie_leg_gibs"):
			any_gib = true
			if not bool(g.get("grounded")):
				all_down = false
		if any_gib and all_down:
			break
	for i in range(16):
		await get_tree().process_frame
		if pin and z != null and is_instance_valid(z):
			z.global_position.x = pin_x
			z.global_position.y = pin_y
			z.velocity = Vector2.ZERO


func _hide_name_and_hp(n: Node) -> void:
	if n == null:
		return
	var lab: Node = n.get_node_or_null("NameLabel")
	if lab:
		lab.visible = false
	var hp: Node = n.get_node_or_null("HpBar")
	if hp:
		hp.visible = false
	var bg: Node = n.get_node_or_null("HpBarBg")
	if bg:
		bg.visible = false


func _park_leg_gibs(beside: Node, x_off: float = 48.0) -> void:
	if beside == null:
		return
	var gy: float = beside.global_position.y + 2.0
	var gx: float = beside.global_position.x + x_off
	for g in get_tree().get_nodes_in_group("zombie_leg_gibs"):
		g.ground_y = gy
		g.global_position.x = gx
		g.velocity = Vector2.ZERO
		if g.has_method("_rest_on_ground"):
			g._rest_on_ground()
		else:
			g.grounded = true
			g.global_position.y = gy
			g.rotation = 0.0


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
	var lane := 3
	var y: float = BarricadeSystem.section_center_y(lane)
	var px: float = BarricadeSystem.DEFENSE_SPAWN_X
	var zx: float = BarricadeSystem.BARRICADE_X - 180.0
	var player: Node = _night_player(night)
	var z: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	if z == null:
		night.queue_free()
		return
	_place_actor(player, px, y)
	_place_actor(z, zx, y)
	_gameplay_camera(night)
	if z.has_method("_update_anim"):
		z._update_anim(0.016)
	await get_tree().process_frame
	_hide_name_and_hp(z)
	print(
		"LEGSHOT stand origin_y=",
		z.global_position.y,
		" sprite_y=",
		z.sprite.position.y if z.sprite else 0.0,
		" display_h=",
		z.display_standing_height() if z.has_method("display_standing_height") else 0.0
	)
	await _save_shot("legshot_01_standing.png")
	z.hp = 90.0
	z.take_hit(Catalog.get_weapon("pistol"), "leg", 1)
	for i in range(90):
		await get_tree().process_frame
		_place_actor(z, zx, y)
		_gameplay_camera(night)
		_hide_name_and_hp(z)
		if z.get("anim_sm") != null:
			var clip := str(z.anim_sm.one_shot)
			if clip == "fall_down" or (z.has_method("is_crawling") and z.is_crawling()):
				break
	for i in range(8):
		await get_tree().process_frame
		_place_actor(z, zx, y)
		_gameplay_camera(night)
		_hide_name_and_hp(z)
	await _save_shot("legshot_02_stun_fall.png")
	await _wait_crawler_and_grounded_gib(z, zx, y)
	_place_actor(z, zx, y)
	z.velocity = Vector2.ZERO
	_hide_name_and_hp(z)
	_park_leg_gibs(z, 48.0)
	_gameplay_camera(night)
	if z.has_method("_update_anim"):
		z._update_anim(0.016)
	for g in get_tree().get_nodes_in_group("zombie_leg_gibs"):
		print(
			"LEGSHOT crawl origin_y=",
			z.global_position.y,
			" gib_y=",
			g.global_position.y,
			" gib_long=",
			g.displayed_long_px() if g.has_method("displayed_long_px") else 0.0,
			" stand_h=",
			z.display_standing_height() if z.has_method("display_standing_height") else 0.0
		)
	await _save_shot("legshot_03_crawling.png")
	var stand: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	if stand:
		_place_actor(stand, zx - 90.0, y)
		_hide_name_and_hp(stand)
		stand.hp = 1.0
		stand.take_hit(Catalog.get_weapon("pistol"), "body", 1)
	z.hp = 1.0
	z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
	_place_actor(z, zx, y)
	_park_leg_gibs(z, 48.0)
	_hide_name_and_hp(z)
	_gameplay_camera(night)
	for i in range(16):
		await get_tree().process_frame
		_place_actor(z, zx, y)
		_park_leg_gibs(z, 48.0)
		_gameplay_camera(night)
		_hide_name_and_hp(z)
		if stand:
			_hide_name_and_hp(stand)
	await _save_shot("legshot_04_crawl_death_vs_standing_death.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_skinny_walk_vs_convict() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var y: float = BarricadeSystem.section_center_y(1)
	var player: Node = _night_player(night)
	var z: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	_place_actor(player, BarricadeSystem.DEFENSE_SPAWN_X, y)
	_place_actor(z, BarricadeSystem.BARRICADE_X - 150.0, y)
	if z:
		z.velocity = Vector2(16.0, 0.0)
		if z.get("anim_sm") != null:
			z.anim_sm.set_facing_x(1.0)
			z.anim_sm.set_moving(true)
			z.anim_sm.set_running(false)
		if z.has_method("_update_anim"):
			z._update_anim(0.12)
	_aim_camera(night, Vector2(BarricadeSystem.BARRICADE_X - 70.0, y - 36.0), 2.35)
	await get_tree().process_frame
	await _save_shot("skinny_walk_vs_convict.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_zombie_dog_scale_lineup() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var y: float = BarricadeSystem.section_center_y(1)
	var player: Node = _night_player(night)
	var skinny: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	var dog: Node = night.spawn_test_zombie("zombie_dog", 1) if night.has_method("spawn_test_zombie") else null
	_place_actor(player, BarricadeSystem.DEFENSE_SPAWN_X, y)
	_place_actor(skinny, BarricadeSystem.BARRICADE_X - 160.0, y)
	_place_actor(dog, BarricadeSystem.BARRICADE_X - 72.0, y)
	if skinny:
		if skinny.get("anim_sm") != null:
			skinny.anim_sm.set_facing_x(1.0)
			skinny.anim_sm.set_moving(true)
			skinny.anim_sm.set_running(false)
		if skinny.has_method("_update_anim"):
			skinny._update_anim(0.08)
	if dog:
		if dog.get("anim_sm") != null:
			dog.anim_sm.set_facing_x(1.0)
			dog.anim_sm.set_moving(true)
			dog.anim_sm.set_running(true)
		if dog.has_method("_update_anim"):
			dog._update_anim(0.016)
	_aim_camera(night, Vector2(BarricadeSystem.BARRICADE_X - 70.0, y - 36.0), 2.35)
	await get_tree().process_frame
	await _save_shot("zombie_dog_vs_convict_skinny.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_trap_grid() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.trap_inventory = TrapSystem.starter_inventory()
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	GameState.phase = GameState.Phase.PREP
	GameState.select_trap("bear_trap")
	# Place on a visible diagonal in the street-approach grid (not under the HUD).
	GameState.place_trap(4, "bear_trap")
	GameState.place_trap(9, "barbed_wire")
	GameState.place_trap(14, "landmine")
	GameState.select_trap("bear_trap")
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		grid.placing = true
		if grid.has_method("_on_traps_changed"):
			grid._on_traps_changed()
		if grid.has_method("_update_highlights"):
			grid._update_highlights()
		grid.queue_redraw()
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		var bounds: Rect2 = TrapSystem.grid_bounds()
		cam.position = bounds.get_center() + Vector2(36, 48)
		cam.zoom = Vector2(1.02, 1.02)
		cam.enabled = true
		cam.make_current()
	for i in range(10):
		await get_tree().process_frame
	await _save_shot("trap_grid_placed.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_rescued_survivors() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.recruit_survivor("dee")
	GameState.recruit_survivor("roland")
	GameState.apply_survivor_setup_defaults()
	var setup: Node = load("res://scenes/ui/survivor_setup.tscn").instantiate()
	add_child(setup)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	await _save_shot("pre_night_survivor_setup.png")
	setup.queue_free()
	await get_tree().process_frame
	GameState.assign_survivor("dee", SurvivorPosts.default_slot_id(0))
	GameState.assign_survivor("roland", SurvivorPosts.default_slot_id(1))
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
	if night.has_method("_spread_defender_crowd"):
		night._spread_defender_crowd()
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	var cluster := Vector2.ZERO
	var cluster_n := 0
	if player:
		cluster += player.global_position
		cluster_n += 1
	for n in night.get_tree().get_nodes_in_group("survivor_npcs"):
		if n.has_method("_physics_process"):
			n._physics_process(0.016)
			n._physics_process(0.016)
		if n.has_method("_orient_weapon"):
			n._orient_weapon()
		if n is Node2D:
			cluster += (n as Node2D).global_position
			cluster_n += 1
	if cam:
		var focus: Vector2 = cluster / float(maxi(cluster_n, 1))
		cam.position = Vector2(clampf(focus.x - 90.0, 820.0, 1100.0), clampf(focus.y - 10.0, 400.0, 540.0))
		cam.zoom = Vector2(1.0, 1.0)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await _save_shot("rescued_survivors_airline_dr.png")
	await _save_shot("rescued_survivors_with_caleb.png")
	if player:
		player.global_position.x += 90.0
		for n in night.get_tree().get_nodes_in_group("survivor_npcs"):
			n._physics_process(0.05)
			n._physics_process(0.05)
			n._physics_process(0.05)
	await get_tree().process_frame
	await _save_shot("rescued_survivors_following.png")
	var hold: Node = null
	for n in night.get_tree().get_nodes_in_group("survivor_npcs"):
		if str(n.get("post_id")) != "":
			hold = n
			break
	if hold:
		var z: Node = night.spawn_test_zombie("standard", 1)
		if z:
			z.global_position = hold.global_position + Vector2(-110.0, 0.0)
			hold.fire_cd = 0.0
			hold._physics_process(0.05)
			if cam:
				cam.position = hold.global_position + Vector2(-40.0, -40.0)
				cam.zoom = Vector2(2.0, 2.0)
	await get_tree().process_frame
	await _save_shot("survivors_defending_night.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_weapon_grip_proof() -> void:
	await _shot_grip_pose("pistol", WeaponGrip.POSE_AIM, "caleb_pistol_grip_idle.png")
	await _shot_grip_pose("pistol", WeaponGrip.POSE_LOWERED, "caleb_pistol_grip_lowered.png")
	await _shot_grip_pose("pistol", WeaponGrip.POSE_RELOAD, "caleb_pistol_grip_reload.png")
	await _shot_grip_pose("pistol", WeaponGrip.POSE_FIRE, "caleb_pistol_grip_fire.png")
	await _shot_grip_pose("hunting_rifle", WeaponGrip.POSE_AIM, "caleb_rifle_grip_idle.png")
	await _shot_grip_pose("hunting_rifle", WeaponGrip.POSE_RELOAD, "caleb_rifle_grip_reload.png")
	await _shot_grip_pose("mosin_nagant", WeaponGrip.POSE_AIM, "caleb_mosin_grip_idle.png")
	await _shot_grip_pose("mosin_nagant", WeaponGrip.POSE_BOLT, "caleb_mosin_grip_bolt.png")
	await _shot_grip_pose("mosin_nagant", WeaponGrip.POSE_RELOAD, "caleb_mosin_grip_reload.png")
	await _shot_grip_pose("revolver", WeaponGrip.POSE_LOWERED, "caleb_revolver_grip_lowered.png")
	await _shot_grip_pose("luger_p08", WeaponGrip.POSE_AIM, "caleb_luger_p08_grip_idle.png")
	await _shot_grip_pose("luger_p08", WeaponGrip.POSE_RELOAD, "caleb_luger_p08_grip_reload.png")
	await _shot_grip_pose("shotgun", WeaponGrip.POSE_AIM, "caleb_shotgun_grip_idle.png")
	await _shot_grip_pose("double_barrel", WeaponGrip.POSE_AIM, "caleb_double_barrel_grip_idle.png")
	await _shot_grip_pose("double_barrel", WeaponGrip.POSE_RELOAD, "caleb_double_barrel_grip_reload.png")
	await _shot_grip_pose("mp5", WeaponGrip.POSE_RELOAD, "caleb_mp5_grip_reload.png")
	await _shot_grip_pose("uzi", WeaponGrip.POSE_AIM, "caleb_uzi_grip_idle.png")
	await _shot_grip_pose("uzi", WeaponGrip.POSE_FIRE, "caleb_uzi_grip_fire.png")
	await _shot_grip_pose("uzi", WeaponGrip.POSE_RELOAD, "caleb_uzi_grip_reload.png")
	await _shot_grip_pose("chainsaw", WeaponGrip.POSE_LOWERED, "caleb_chainsaw_grip_lowered.png")
	await _shot_grip_pose("baseball_bat", WeaponGrip.POSE_AIM, "caleb_bat_grip_idle.png")


func _shot_grip_pose(weapon_id: String, pose: String, filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon(weapon_id)
	GameState.equip_weapon(1, weapon_id)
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
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
		GameState.equip_weapon(int(player.peer_id), weapon_id)
		player.refresh_weapon_visual()
		player.aim_angle = PI
		player.facing = -1.0
		player.reload_left = 0.0
		player.test_weapon_lowered = pose == WeaponGrip.POSE_LOWERED
		player.test_force_pose = pose
		if pose == WeaponGrip.POSE_RELOAD:
			var w: WeaponData = Catalog.get_weapon(weapon_id)
			player.reload_left = (w.reload_seconds if w else 1.0) * 0.45
		if pose == WeaponGrip.POSE_FIRE:
			player.muzzle_flash = 0.4
		if pose == WeaponGrip.POSE_BOLT:
			player.bolt_cycle_left = 0.8
			player.muzzle_flash = 0.0
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.position = player.global_position + Vector2(-28.0, -36.0)
			cam.zoom = Vector2(3.6, 3.6)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_ankle_monitor() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.phase = GameState.Phase.NIGHT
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
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
		player.aim_angle = PI
		if player.has_method("pulse_ankle_monitor"):
			player.pulse_ankle_monitor(false)
			player.ankle_pulse = 2.6
			if player.has_method("_refresh_ankle_visual"):
				player._refresh_ankle_visual()
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.position = player.global_position + Vector2(-8.0, 10.0)
			cam.zoom = Vector2(4.4, 4.4)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	await _save_shot("convict_ankle_monitor_light.png")
	night.queue_free()
	await get_tree().process_frame
	GameState.phase = GameState.Phase.MENU


func _shot_zombie_height_match() -> void:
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
	var z: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	if player and z:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
		z.global_position = player.global_position + Vector2(-70.0, 0.0)
		z.velocity = Vector2.ZERO
		if z.has_method("_update_anim"):
			z._update_anim(0.016)
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.position = player.global_position + Vector2(-36.0, -40.0)
			cam.zoom = Vector2(2.8, 2.8)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await _save_shot("zombie_height_vs_caleb.png")
	if z:
		z.take_hit(Catalog.get_weapon("pistol"), "leg", 1)
		for i in range(10):
			await get_tree().physics_frame
		await _save_shot("zombie_leg_gib_default.png")
	var skinny: Node = night.spawn_test_zombie("skinny", 2) if night.has_method("spawn_test_zombie") else null
	if skinny:
		skinny.global_position = (z.global_position if z else Vector2(400, 300)) + Vector2(0.0, 80.0)
		skinny.take_hit(Catalog.get_weapon("pistol"), "leg", 1)
		for i in range(8):
			await get_tree().physics_frame
		var cam2: Camera2D = night.get_node_or_null("Camera2D")
		if cam2:
			cam2.position = skinny.global_position + Vector2(20.0, -30.0)
		await _save_shot("zombie_leg_gib_skinny.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_heavy_vs_skinny() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 2
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var std: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	var heavy: Node = night.spawn_test_zombie("heavy", 1) if night.has_method("spawn_test_zombie") else null
	var y := BarricadeSystem.section_center_y(1)
	if std:
		std.global_position = Vector2(BarricadeSystem.BARRICADE_X - 140.0, y)
		std.velocity = Vector2.ZERO
		if std.has_method("_update_anim"):
			std._update_anim(0.016)
	if heavy:
		heavy.global_position = Vector2(BarricadeSystem.BARRICADE_X - 70.0, y)
		heavy.velocity = Vector2.ZERO
		if heavy.has_method("_update_anim"):
			heavy._update_anim(0.016)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		var mid: Vector2 = Vector2(BarricadeSystem.BARRICADE_X - 105.0, y - 40.0)
		cam.position = mid
		cam.zoom = Vector2(2.6, 2.6)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await _save_shot("heavy_zombie_ingame.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_fat_zombie_ingame() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var std: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	var fat: Node = night.spawn_test_zombie("fat", 1) if night.has_method("spawn_test_zombie") else null
	var y := BarricadeSystem.section_center_y(1)
	if std:
		std.global_position = Vector2(BarricadeSystem.BARRICADE_X - 150.0, y)
		std.velocity = Vector2.ZERO
		if std.has_method("_update_anim"):
			std._update_anim(0.016)
	if fat:
		fat.global_position = Vector2(BarricadeSystem.BARRICADE_X - 70.0, y)
		fat.velocity = Vector2.ZERO
		if fat.has_method("_update_anim"):
			fat._update_anim(0.016)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		var mid: Vector2 = Vector2(BarricadeSystem.BARRICADE_X - 110.0, y - 40.0)
		cam.position = mid
		cam.zoom = Vector2(2.6, 2.6)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await _save_shot("fat_zombie_ingame.png")
	night.queue_free()
	await get_tree().process_frame


func capture_hoodie_shots(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	await _shot_hoodie_skinny_ingame()
	await _shot_hoodie_skinny_wave()
	print("HOODIE SHOTS written to ", out_dir)
	get_tree().quit(0)

func _shot_hoodie_skinny_wave() -> void:
	## Wider Airline Dr. porch shot: tank-top and hoodie skinny in the same wave.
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
		hud.visible = true
		if hud.has_method("bind"):
			hud.bind()
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	var y := BarricadeSystem.section_center_y(1)
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, y)
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
	var std: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	var hoodie: Node = night.spawn_test_zombie("hoodie_skinny", 2) if night.has_method("spawn_test_zombie") else null
	var std2: Node = night.spawn_test_zombie("standard", 0) if night.has_method("spawn_test_zombie") else null
	if std:
		std.global_position = Vector2(BarricadeSystem.BARRICADE_X - 220.0, y)
		std.velocity = Vector2.ZERO
		if std.has_method("_update_anim"):
			std._update_anim(0.016)
	if hoodie:
		hoodie.global_position = Vector2(BarricadeSystem.BARRICADE_X - 130.0, y + 8.0)
		hoodie.velocity = Vector2.ZERO
		if hoodie.has_method("_update_anim"):
			hoodie._update_anim(0.016)
	if std2:
		std2.global_position = Vector2(BarricadeSystem.BARRICADE_X - 280.0, BarricadeSystem.section_center_y(0))
		std2.velocity = Vector2.ZERO
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = Vector2(BarricadeSystem.BARRICADE_X - 40.0, y - 24.0)
		cam.zoom = Vector2(1.55, 1.55)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await _save_shot("hoodie_skinny_airline_dr.png")
	night.queue_free()
	await get_tree().process_frame

func _shot_zombie_dog_ingame() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var std: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	var dog: Node = night.spawn_test_zombie("zombie_dog", 1) if night.has_method("spawn_test_zombie") else null
	var y := BarricadeSystem.section_center_y(1)
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X - 8.0, y)
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
	if std:
		std.global_position = Vector2(BarricadeSystem.BARRICADE_X - 170.0, y)
		std.velocity = Vector2.ZERO
		if std.has_method("_update_anim"):
			std._update_anim(0.016)
	if dog:
		dog.global_position = Vector2(BarricadeSystem.BARRICADE_X - 78.0, y)
		dog.velocity = Vector2(82.0, 0.0)
		dog.is_running = true
		if dog.get("anim_sm") != null:
			dog.anim_sm.set_facing_x(1.0)
			dog.anim_sm.set_running(true)
			dog.anim_sm.set_moving(true)
			dog.anim_sm.notify_bark()
		if dog.has_method("_update_anim"):
			dog._update_anim(0.016)
		if dog.has_method("_sync_perspective"):
			dog._last_persp = -1.0
			dog._sync_perspective()
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		var mid: Vector2 = Vector2(BarricadeSystem.BARRICADE_X - 90.0, y - 36.0)
		cam.position = mid
		cam.zoom = Vector2(2.6, 2.6)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await _save_shot("zombie_dog_ingame.png")
	night.queue_free()
	await get_tree().process_frame

func _shot_hoodie_skinny_ingame() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var std: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	var hoodie: Node = night.spawn_test_zombie("hoodie_skinny", 1) if night.has_method("spawn_test_zombie") else null
	var y := BarricadeSystem.section_center_y(1)
	if std:
		std.global_position = Vector2(BarricadeSystem.BARRICADE_X - 150.0, y)
		std.velocity = Vector2.ZERO
		if std.has_method("_update_anim"):
			std._update_anim(0.016)
	if hoodie:
		hoodie.global_position = Vector2(BarricadeSystem.BARRICADE_X - 70.0, y)
		hoodie.velocity = Vector2.ZERO
		if hoodie.has_method("_update_anim"):
			hoodie._update_anim(0.016)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		var mid: Vector2 = Vector2(BarricadeSystem.BARRICADE_X - 110.0, y - 40.0)
		cam.position = mid
		cam.zoom = Vector2(2.6, 2.6)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await _save_shot("hoodie_skinny_ingame.png")
	night.queue_free()
	await get_tree().process_frame

func _shot_riot_police_ingame() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 3
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	var riot: Node = night.spawn_test_zombie("riot_police", 1) if night.has_method("spawn_test_zombie") else null
	var walker: Node = night.spawn_test_zombie("standard", 2) if night.has_method("spawn_test_zombie") else null
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
	if riot:
		riot.global_position = Vector2(BarricadeSystem.BARRICADE_X - 180.0, BarricadeSystem.section_center_y(1))
		riot.velocity = Vector2(riot.current_move_speed(), 0.0)
		if riot.has_method("_update_anim"):
			riot._update_anim(0.016)
	if walker:
		walker.global_position = Vector2(BarricadeSystem.BARRICADE_X - 250.0, BarricadeSystem.section_center_y(2))
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		var focus: Vector2 = riot.global_position if riot else Vector2(BarricadeSystem.BARRICADE_X - 160.0, BarricadeSystem.section_center_y(1))
		cam.position = focus + Vector2(80.0, -36.0)
		cam.zoom = Vector2(1.7, 1.7)
		cam.enabled = true
		cam.make_current()
	for i in range(8):
		await get_tree().physics_frame
	await _save_shot("riot_zombie_ingame.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_survivor_setup() -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.survivors.clear()
	GameState.phase = GameState.Phase.SURVIVOR_SETUP
	var setup: Node = load("res://scenes/ui/survivor_setup.tscn").instantiate()
	add_child(setup)
	await get_tree().process_frame
	await get_tree().process_frame
	await _save_shot("survivor_setup_zero_survivors.png")
	setup.queue_free()
	await get_tree().process_frame
	GameState.recruit_survivor("dee")
	GameState.recruit_survivor("roland")
	GameState.apply_survivor_setup_defaults()
	var setup2: Node = load("res://scenes/ui/survivor_setup.tscn").instantiate()
	add_child(setup2)
	await get_tree().process_frame
	await get_tree().process_frame
	await _save_shot("survivor_setup_with_rescued.png")
	setup2.queue_free()
	await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await get_tree().process_frame
	await get_tree().create_timer(0.08).timeout
	var img: Image = get_viewport().get_texture().get_image()
	if img:
		var dest := out_dir.path_join(filename)
		img.save_png(dest)
		print("saved ", dest, " ", img.get_width(), "x", img.get_height())


func _shot_hud_no_reload_button(filename: String) -> void:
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
		hud.visible = true
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		GameState.ensure_player(int(player.peer_id)).mag = 4
		var pistol: WeaponData = Catalog.get_weapon("pistol")
		if pistol:
			player.reload_left = pistol.reload_seconds * 0.45
		if player.anim_sm:
			player.anim_sm.notify_reload()
		if player.has_method("_update_anim"):
			player._update_anim(0.016)
	if hud and hud.has_method("_process"):
		hud._process(0.016)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.zoom = Vector2(1.0, 1.0)
		cam.enabled = true
		cam.make_current()
	await _save_shot(filename)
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


func _shot_player_guns_reload_check() -> void:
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
	player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if player.name_label:
		player.name_label.visible = false
	if player.hp_bar:
		player.hp_bar.visible = false
	if player.ankle_light:
		player.ankle_light.visible = false
	if player.ankle_glow:
		player.ankle_glow.visible = false
	player.set_physics_process(false)
	player.set_process(false)
	for n in night.get_children():
		if n is CanvasLayer:
			n.visible = false
	if cam:
		cam.set_process(false)
		cam.position_smoothing_enabled = false
		cam.position = player.global_position + Vector2(-24.0, -44.0)
		cam.zoom = Vector2(4.1, 4.1)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().process_frame
	var ids: PackedStringArray = WeaponGrip.all_weapon_ids()
	var cell_w := 300
	var cell_h := 250
	var cols := 4
	var rows := int(ceil(float(ids.size() * 2) / float(cols)))
	var composite := Image.create(cell_w * cols, cell_h * rows, false, Image.FORMAT_RGBA8)
	composite.fill(Color(0.08, 0.07, 0.08, 1))
	var slot := 0
	for wid in ids:
		GameState.unlock_weapon(str(wid))
		GameState.equip_weapon(int(player.peer_id), str(wid))
		player.refresh_weapon_visual()
		player.test_aim_point = player.global_position + Vector2(-160.0, -18.0)
		var w: WeaponData = Catalog.get_weapon(str(wid))
		var poses: Array = [
			{"reload": 0.0, "flash": 0.0, "force": WeaponGrip.POSE_AIM},
			{"reload": 0.45, "flash": 0.0, "force": WeaponGrip.POSE_RELOAD},
		]
		if w and w.is_melee:
			poses[1] = {"reload": 0.0, "flash": 0.0, "force": WeaponGrip.POSE_FIRE}
		for pose in poses:
			player.test_force_pose = str(pose["force"])
			player.aim_angle = PI
			player.facing = -1.0
			player.velocity = Vector2.ZERO
			player.fire_buffer = 0.0
			player.holding_attack = false
			player.muzzle_flash = float(pose["flash"])
			if w and not w.is_melee:
				player.reload_left = w.reload_seconds * float(pose["reload"])
				if player.anim_sm and str(pose["force"]) == WeaponGrip.POSE_RELOAD:
					player.anim_sm.set_reloading(true)
			else:
				player.reload_left = 0.0
				if player.anim_sm:
					player.anim_sm.set_reloading(false)
				if str(pose["force"]) == WeaponGrip.POSE_FIRE:
					player.muzzle_flash = 0.25
			if player.has_method("_update_anim"):
				player._update_anim(0.0)
			if player.has_method("_orient_weapon"):
				player._orient_weapon()
			player.muzzle_flash = 0.0 if str(pose["force"]) != WeaponGrip.POSE_FIRE else player.muzzle_flash
			if player.flash:
				player.flash.visible = str(pose["force"]) == WeaponGrip.POSE_FIRE and player.muzzle_flash > 0.0
			if cam:
				cam.set_process(false)
				cam.zoom = Vector2(4.1, 4.1)
				cam.position = player.global_position + Vector2(-24.0, -44.0)
			if player.ankle_light:
				player.ankle_light.visible = false
			if player.ankle_glow:
				player.ankle_glow.visible = false
			await get_tree().process_frame
			await get_tree().create_timer(0.08).timeout
			if player.has_method("_orient_weapon"):
				player._orient_weapon()
			if str(pose["force"]) != WeaponGrip.POSE_FIRE or (w and w.is_melee):
				player.muzzle_flash = 0.0
			if player.flash:
				player.flash.visible = player.muzzle_flash > 0.0 and str(pose["force"]) == WeaponGrip.POSE_FIRE and not (w and w.is_melee)
			if player.ankle_light:
				player.ankle_light.visible = false
			if player.ankle_glow:
				player.ankle_glow.visible = false
			var frame: Image = get_viewport().get_texture().get_image()
			if frame:
				var crop := _center_crop(frame, cell_w, cell_h)
				var gx := (slot % cols) * cell_w
				var gy := int(slot / cols) * cell_h
				composite.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i(gx, gy))
			slot += 1
	player.test_force_pose = ""
	var dest := out_dir.path_join("player_guns_reload_check.png")
	composite.save_png(dest)
	print("saved ", dest, " ", composite.get_width(), "x", composite.get_height())
	night.queue_free()
	await get_tree().process_frame


func _shot_zombie_animation_audit() -> void:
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
	var clips: Array = [
		{"anim": "walk_right", "label": "walk"},
		{"anim": "attack_right", "label": "attack"},
		{"anim": "fall_down", "label": "fall_down"},
		{"anim": "crawl_right", "label": "crawl"},
		{"anim": "crawl_attack_right", "label": "crawl_attack"},
		{"anim": "headshot_death", "label": "headshot_hi"},
		{"anim": "headshot_death_partial", "label": "headshot_lo"},
	]
	var zombies: Array = []
	var y0: float = BarricadeSystem.section_center_y(1)
	var x0: float = BarricadeSystem.BARRICADE_X - 280.0
	for i in range(clips.size()):
		var z: Node = night.spawn_test_zombie("standard", i % 4) if night.has_method("spawn_test_zombie") else null
		if z == null:
			continue
		z.global_position = Vector2(x0 + float(i) * 70.0, y0)
		z.velocity = Vector2.ZERO
		z.set_physics_process(false)
		if z.anim_sm:
			var anim := str(clips[i]["anim"])
			if anim.begins_with("crawl"):
				z.anim_sm.set_crawling(true)
			if anim == "fall_down":
				z.anim_sm.falling = true
				z.anim_sm.notify_leg_knockdown()
				z.anim_sm.tick(ZombieAnimationLibrary.one_shot_duration("leg_stun") + 0.02)
			elif anim == "headshot_death":
				z.anim_sm.notify_death(true, true)
			elif anim == "headshot_death_partial":
				z.anim_sm.notify_death(true, false)
			elif anim.begins_with("attack") or anim.begins_with("crawl_attack"):
				z.anim_sm.notify_attack()
			else:
				z.anim_sm.set_moving(anim.begins_with("walk") or anim.begins_with("crawl"))
				z.anim_sm.set_facing_x(1.0)
				z.anim_sm.tick(0.016)
			if z.sprite and z.sprite.sprite_frames and z.sprite.sprite_frames.has_animation(anim):
				z.sprite.animation = anim
				var n: int = z.sprite.sprite_frames.get_frame_count(anim)
				z.sprite.frame = maxi(n / 2, 0)
		zombies.append(z)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = Vector2(x0 + 210.0, y0 - 36.0)
		cam.zoom = Vector2(2.4, 2.4)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	await _save_shot("zombie_animation_audit_live.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_agent2_player_states_fixed() -> void:
	var player := await _agent2_spawn_player()
	if player == null:
		return
	var night: Node = player.get_meta("capture_night")
	var cam: Camera2D = night.get_node_or_null("Camera2D") if night else null
	var rows: Array = [
		{"title": "idle", "clip": "idle", "frames": 4, "pose": WeaponGrip.POSE_AIM},
		{"title": "walk", "clip": "walk", "frames": 6, "pose": WeaponGrip.POSE_AIM, "moving": true},
		{"title": "run", "clip": "run", "frames": 6, "pose": WeaponGrip.POSE_AIM, "moving": true, "running": true},
		{"title": "hurt", "clip": "hurt", "frames": 3, "pose": WeaponGrip.POSE_AIM, "hurt": true},
		{"title": "death", "clip": "death", "frames": 5, "pose": WeaponGrip.POSE_LOWERED, "dead": true},
	]
	var cell_w := 300
	var cell_h := 250
	var max_f := 6
	var composite := Image.create(cell_w * max_f, cell_h * rows.size(), false, Image.FORMAT_RGBA8)
	composite.fill(Color(0.07, 0.06, 0.07, 1))
	GameState.unlock_weapon("pistol")
	GameState.equip_weapon(int(player.peer_id), "pistol")
	player.refresh_weapon_visual()
	player.aim_angle = PI
	player.facing = -1.0
	var ry := 0
	for spec in rows:
		for i in range(int(spec.frames)):
			await _agent2_pose(player, spec, i)
			if bool(spec.get("dead", false)):
				_agent2_lock_cam(cam, player, Vector2(-10.0, 18.0), Vector2(3.2, 3.2))
			elif bool(spec.get("hurt", false)):
				_agent2_lock_cam(cam, player, Vector2(-24.0, -44.0), Vector2(4.1, 4.1))
			else:
				_agent2_lock_cam(cam, player)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			await get_tree().create_timer(0.08).timeout
			if player.has_method("_orient_weapon"):
				player._orient_weapon()
			var frame: Image = get_viewport().get_texture().get_image()
			if frame:
				var crop := _center_crop(frame, cell_w, cell_h)
				composite.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i(i * cell_w, ry * cell_h))
		ry += 1
	var dest := out_dir.path_join("agent2_player_states_fixed.png")
	composite.save_png(dest)
	print("saved ", dest, " ", composite.get_width(), "x", composite.get_height())
	if night:
		night.queue_free()
	await get_tree().process_frame


func _shot_agent2_player_weapons_fixed() -> void:
	var player := await _agent2_spawn_player()
	if player == null:
		return
	var night: Node = player.get_meta("capture_night")
	var cam: Camera2D = night.get_node_or_null("Camera2D") if night else null
	var ids: PackedStringArray = WeaponGrip.all_weapon_ids()
	var poses: Array = [
		{"label": "AIM", "force": WeaponGrip.POSE_AIM, "frame": 0, "reload": 0.0, "flash": 0.0},
		{"label": "FIRE0", "force": WeaponGrip.POSE_FIRE, "frame": 0, "reload": 0.0, "flash": 0.35},
		{"label": "FIRE1", "force": WeaponGrip.POSE_FIRE, "frame": 1, "reload": 0.0, "flash": 0.35},
		{"label": "FIRE2", "force": WeaponGrip.POSE_FIRE, "frame": 2, "reload": 0.0, "flash": 0.2},
		{"label": "FIRE3", "force": WeaponGrip.POSE_FIRE, "frame": 3, "reload": 0.0, "flash": 0.0},
		{"label": "REL0", "force": WeaponGrip.POSE_RELOAD, "frame": 0, "reload": 0.08, "flash": 0.0},
		{"label": "REL1", "force": WeaponGrip.POSE_RELOAD, "frame": 1, "reload": 0.35, "flash": 0.0},
		{"label": "REL2", "force": WeaponGrip.POSE_RELOAD, "frame": 2, "reload": 0.55, "flash": 0.0},
		{"label": "REL3", "force": WeaponGrip.POSE_RELOAD, "frame": 3, "reload": 0.85, "flash": 0.0},
	]
	var cell_w := 220
	var cell_h := 200
	var composite := Image.create(cell_w * poses.size(), cell_h * ids.size(), false, Image.FORMAT_RGBA8)
	composite.fill(Color(0.07, 0.06, 0.07, 1))
	var wy := 0
	for wid in ids:
		GameState.unlock_weapon(str(wid))
		GameState.equip_weapon(int(player.peer_id), str(wid))
		player.refresh_weapon_visual()
		player.aim_angle = PI
		var w: WeaponData = Catalog.get_weapon(str(wid))
		var melee := w != null and w.is_melee
		var px := 0
		for pose in poses:
			var spec: Dictionary = pose
			if melee and str(spec["force"]) == WeaponGrip.POSE_RELOAD:
				spec = {"label": "SWING", "force": WeaponGrip.POSE_FIRE, "frame": int(spec["frame"]), "reload": 0.0, "flash": 0.0}
			await _agent2_weapon_pose(player, str(wid), spec, melee)
			_agent2_lock_cam(cam, player)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			await get_tree().create_timer(0.08).timeout
			if player.has_method("_orient_weapon"):
				player._orient_weapon()
			var frame: Image = get_viewport().get_texture().get_image()
			if frame:
				var crop := _center_crop(frame, cell_w, cell_h)
				composite.blit_rect(crop, Rect2i(0, 0, cell_w, cell_h), Vector2i(px * cell_w, wy * cell_h))
			px += 1
		wy += 1
	var dest := out_dir.path_join("agent2_player_weapons_fixed.png")
	composite.save_png(dest)
	print("saved ", dest, " ", composite.get_width(), "x", composite.get_height())
	if night:
		night.queue_free()
	await get_tree().process_frame


func _agent2_spawn_player() -> Node:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	for n in night.get_children():
		if n is CanvasLayer:
			n.visible = false
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player == null:
		night.queue_free()
		await get_tree().process_frame
		return null
	player.set_meta("capture_night", night)
	player.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
	player.set_physics_process(false)
	player.set_process(false)
	if player.name_label:
		player.name_label.visible = false
	if player.hp_bar:
		player.hp_bar.visible = false
	if player.ankle_light:
		player.ankle_light.visible = false
	if player.ankle_glow:
		player.ankle_glow.visible = false
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	_agent2_lock_cam(cam, player)
	await get_tree().process_frame
	await get_tree().process_frame
	return player


func _agent2_lock_cam(cam: Camera2D, player: Node, offset: Vector2 = Vector2(-24.0, -44.0), zoom: Vector2 = Vector2(4.1, 4.1)) -> void:
	if cam == null or player == null:
		return
	cam.set_process(false)
	cam.set_physics_process(false)
	cam.position_smoothing_enabled = false
	cam.enabled = true
	cam.make_current()
	cam.zoom = zoom
	cam.position = player.global_position + offset
	if cam.has_method("reset_smoothing"):
		cam.reset_smoothing()
	if cam.has_method("force_update_scroll"):
		cam.force_update_scroll()


func _agent2_pose(player: Node, spec: Dictionary, frame_i: int) -> void:
	player.test_force_pose = str(spec.get("pose", WeaponGrip.POSE_AIM))
	player.reload_left = 0.0
	player.muzzle_flash = 0.0
	player.holding_attack = false
	player.aim_angle = PI
	player.velocity = Vector2(180.0, 0.0) if bool(spec.get("moving", false)) else Vector2.ZERO
	player.sprinting = bool(spec.get("running", false))
	if player.anim_sm:
		if bool(spec.get("dead", false)):
			player.anim_sm.notify_death()
		elif bool(spec.get("hurt", false)):
			player.anim_sm.notify_hit()
		player.anim_sm.set_moving(bool(spec.get("moving", false)))
		player.anim_sm.set_running(bool(spec.get("running", false)))
		player.anim_sm.tick(0.016)
	if player.has_method("_update_anim"):
		player._update_anim(0.0)
	var clip := str(spec["clip"])
	if player.sprite and player.sprite.sprite_frames and player.sprite.sprite_frames.has_animation(clip):
		player.sprite.animation = clip
		var n: int = player.sprite.sprite_frames.get_frame_count(clip)
		player.sprite.frame = clampi(frame_i, 0, maxi(n - 1, 0))
		player.sprite.pause()
	if player.has_method("_orient_weapon"):
		player._orient_weapon()


func _agent2_weapon_pose(player: Node, wid: String, spec: Dictionary, melee: bool) -> void:
	player.test_force_pose = str(spec["force"])
	player.aim_angle = PI
	player.velocity = Vector2.ZERO
	player.sprinting = false
	player.holding_attack = false
	var w: WeaponData = Catalog.get_weapon(wid)
	player.reload_left = 0.0
	if not melee and w:
		player.reload_left = w.reload_seconds * float(spec["reload"])
		if player.anim_sm and str(spec["force"]) == WeaponGrip.POSE_RELOAD:
			player.anim_sm.set_reloading(true)
			player.anim_sm.notify_reload()
	elif player.anim_sm:
		player.anim_sm.set_reloading(false)
	player.muzzle_flash = float(spec["flash"])
	if melee and str(spec["force"]) == WeaponGrip.POSE_FIRE and player.anim_sm:
		player.anim_sm.notify_attack()
	if player.has_method("_update_anim"):
		player._update_anim(0.0)
	var clip := "melee_attack" if melee and str(spec["force"]) == WeaponGrip.POSE_FIRE else ""
	if clip == "" and str(spec["force"]) == WeaponGrip.POSE_FIRE:
		clip = "small_attack" if SurvivorAnimationLibrary.category_for_weapon_id(wid) == SurvivorAnimationLibrary.SMALL_WEAPON else "large_attack"
	if clip == "" and str(spec["force"]) == WeaponGrip.POSE_RELOAD:
		clip = "small_reload" if SurvivorAnimationLibrary.category_for_weapon_id(wid) == SurvivorAnimationLibrary.SMALL_WEAPON else "large_reload"
	if clip == "":
		clip = "small_idle" if SurvivorAnimationLibrary.category_for_weapon_id(wid) == SurvivorAnimationLibrary.SMALL_WEAPON else (
			"melee_idle" if melee else "large_idle"
		)
	if player.sprite and player.sprite.sprite_frames and player.sprite.sprite_frames.has_animation(clip):
		player.sprite.animation = clip
		var n: int = player.sprite.sprite_frames.get_frame_count(clip)
		player.sprite.frame = clampi(int(spec["frame"]), 0, maxi(n - 1, 0))
		player.sprite.pause()
	if player.has_method("_orient_weapon"):
		player._orient_weapon()
	if player.flash:
		player.flash.visible = player.muzzle_flash > 0.0 and not melee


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


func _shot_map_preview(location_id: String, filename: String) -> void:
	var saved := GameState.location_id
	GameState.location_id = location_id
	await _shot_default_map_preview(filename)
	GameState.location_id = saved


func _shot_aim_vs_recoil() -> void:
	## Zoomed idle-aim vs mid-recoil for The Convict, Dee, and Roland.
	await _shot_subject_aim_recoil("player", "hunting_rifle", "aim_recoil_player_idle.png", "aim_recoil_player_kick.png")
	await _shot_subject_aim_recoil("dee", "pistol", "aim_recoil_dee_idle.png", "aim_recoil_dee_kick.png")
	await _shot_subject_aim_recoil("roland", "hunting_rifle", "aim_recoil_roland_idle.png", "aim_recoil_roland_kick.png")


func _shot_subject_aim_recoil(who: String, weapon_id: String, idle_file: String, kick_file: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.unlock_weapon(weapon_id)
	GameState.equip_weapon(1, weapon_id)
	if who != "player":
		GameState.recruit_survivor(who)
		GameState.assign_survivor(who, SurvivorPosts.default_slot_id(0))
		GameState.assign_survivor_weapon(who, weapon_id)
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var subject: Node = null
	if who == "player":
		for n in night.get_tree().get_nodes_in_group("players"):
			subject = n
			break
	else:
		for n in night.get_tree().get_nodes_in_group("survivor_npcs"):
			if str(n.get("survivor_id")) == who:
				subject = n
				break
	if subject:
		subject.global_position = Vector2(BarricadeSystem.DEFENSE_SPAWN_X, BarricadeSystem.section_center_y(1))
		if who == "player":
			GameState.equip_weapon(int(subject.peer_id), weapon_id)
			if subject.has_method("refresh_weapon_visual"):
				subject.refresh_weapon_visual()
		else:
			subject.behavior = "holding"
			if subject.has_method("_sync_weapon_category"):
				subject._sync_weapon_category()
			if subject.has_method("_refresh_weapon_visual"):
				subject._refresh_weapon_visual()
		subject.aim_angle = PI
		subject.facing = -1.0
		subject.recoil_kick = 0.0
		subject.muzzle_flash = 0.0
		if "reload_left" in subject:
			subject.reload_left = 0.0
		if subject.has_method("_update_anim"):
			subject._update_anim(0.0)
		if subject.has_method("_orient_weapon"):
			subject._orient_weapon()
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.position = subject.global_position + Vector2(-24.0, -40.0)
			cam.zoom = Vector2(3.8, 3.8)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.10).timeout
	await _save_shot(idle_file)
	if subject:
		subject.recoil_kick = 18.0
		subject.muzzle_flash = 0.25
		if subject.has_method("_orient_weapon"):
			subject._orient_weapon()
	await get_tree().process_frame
	await get_tree().create_timer(0.08).timeout
	await _save_shot(kick_file)
	night.queue_free()
	await get_tree().process_frame


func capture_convict_holes(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _shot_convict_porch_closeup("convict_airline_dr_verify.png")
	await _shot_aim_vs_recoil()
	get_tree().quit(0)


func capture_character_fix(args: PackedStringArray, quit_when_done: bool = true) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _shot_character_porch_closeup("convict", "convict_airline_dr_pistol.png", "pistol", "The Convict")
	await _shot_character_porch_closeup("convict", "convict_airline_dr_rifle.png", "hunting_rifle", "The Convict")
	await _shot_character_porch_closeup("convict", "convict_airline_dr_pistol_armless_fix.png", "pistol", "The Convict")
	await _shot_character_porch_closeup("convict", "convict_airline_dr_rifle_armless_fix.png", "hunting_rifle", "The Convict")
	await _shot_character_porch_closeup("big_mike", "mike_airline_dr_verify.png", "pistol", "Big Mike")
	await _shot_character_porch_closeup("big_mike", "mike_airline_dr_rifle.png", "hunting_rifle", "Big Mike")
	await _shot_character_porch_closeup("dee", "dee_airline_dr_verify.png", "pistol", "Dee")
	await _shot_character_porch_closeup("dee", "dee_airline_dr_rifle.png", "hunting_rifle", "Dee")
	await _shot_character_porch_closeup("roland", "roland_airline_dr_pistol.png", "pistol", "Roland")
	await _shot_character_porch_closeup("roland", "roland_airline_dr_verify.png", "hunting_rifle", "Roland")
	await _shot_character_porch_closeup(
		"convict", "convict_shoulder_idle_closeup.png", "pistol", "The Convict",
		4.6, Vector2(-42.0, -168.0), 0.0, -1, false
	)
	await _shot_character_porch_closeup(
		"convict", "convict_shoulder_walk_closeup.png", "pistol", "The Convict",
		4.6, Vector2(-42.0, -168.0), 0.0, 2, false
	)
	await _shot_character_porch_closeup(
		"convict", "convict_aim_up_closeup.png", "pistol", "The Convict",
		4.6, Vector2(-42.0, -168.0), 0.28, -1, false
	)
	await _shot_character_porch_closeup(
		"convict", "convict_aim_down_closeup.png", "pistol", "The Convict",
		4.6, Vector2(-42.0, -168.0), -0.28, -1, false
	)
	if quit_when_done:
		print("CHARACTER FIX SCREENSHOTS written to ", out_dir)
		get_tree().quit(0)


func _shot_convict_porch_closeup(filename: String) -> void:
	await _shot_character_porch_closeup("convict", filename, "mp5", "The Convict")


func _shot_character_porch_closeup(
	character_id: String,
	filename: String,
	weapon_id: String,
	label: String,
	zoom: float = 2.55,
	cam_off: Vector2 = Vector2(-52.0, -48.0),
	aim_delta: float = 0.0,
	walk_frame: int = -1,
	show_name: bool = true
) -> void:
	## Zoomed Airline Dr. porch: shared aim-arm pipeline, per-character art.
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	if Net.has_method("set_local_character"):
		Net.set_local_character(character_id)
	GameState.ensure_player(1, character_id)
	GameState.unlock_weapon(weapon_id)
	GameState.equip_weapon(1, weapon_id)
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		grid.visible = false
		var trap_hud: Node = grid.get_node_or_null("TrapHud")
		if trap_hud:
			trap_hud.visible = false
	var trap_hud2: Node = night.find_child("TrapHud", true, false)
	if trap_hud2:
		trap_hud2.visible = false
	for n in night.get_tree().get_nodes_in_group("map_built"):
		if n is Label:
			n.visible = false
	var loc: LocationData = Catalog.get_location("residential")
	var lay: Dictionary = BarricadeSystem.layout_for("residential", "front")
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = Vector2(
			loc.defense_spawn_x() - 8.0,
			BarricadeSystem.section_center_y(2, float(lay.top), float(lay.section_h))
		)
		player.character_id = character_id
		if player.has_method("_setup_animation"):
			player._setup_animation()
		GameState.equip_weapon(int(player.peer_id), weapon_id)
		player.refresh_weapon_visual()
		player.aim_angle = PI + aim_delta
		player.facing = -1.0
		var aim_y := 0.0
		if absf(aim_delta) > 0.001:
			aim_y = 90.0 * tan(aim_delta)
		player.test_aim_point = player.global_position + Vector2(-90.0, aim_y)
		if player.has_method("_sync_weapon_category"):
			player._sync_weapon_category()
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		var nametag: Node = player.get_node_or_null("NameLabel")
		if nametag:
			nametag.visible = show_name
			if nametag is Label:
				nametag.text = label
		if player.anim_sm:
			if walk_frame >= 0:
				player.anim_sm.moving = true
				player.anim_sm.one_shot = ""
				if player.has_method("_update_anim"):
					player._update_anim(0.0)
				if player.sprite:
					player.sprite.speed_scale = 0.0
					player.sprite.pause()
					var clip := str(player.sprite.animation)
					var n: int = 1
					if player.sprite.sprite_frames:
						n = player.sprite.sprite_frames.get_frame_count(clip)
					player.sprite.frame = clampi(walk_frame, 0, maxi(n - 1, 0))
			else:
				player.anim_sm.notify_attack()
			if player.has_method("_orient_weapon"):
				player._orient_weapon()
			if player.has_method("_apply_aim_arms"):
				player._apply_aim_arms()
			if walk_frame < 0 and player.has_method("_update_anim"):
				player._update_anim(0.0)
		player.set_physics_process(false)
		player.set_process(false)
		DepthSort.apply(player, 2)
		var cam: Camera2D = night.get_node_or_null("Camera2D")
		if cam:
			cam.position = player.global_position + cam_off
			cam.zoom = Vector2(zoom, zoom)
			cam.enabled = true
			cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.16).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_airline_dr_verify(filename: String, show_hud: bool = false) -> void:
	## Single 1280×720 verification still of the rebuilt Residential House.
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
		hud.visible = show_hud
		if show_hud and hud.has_method("bind"):
			hud.bind()
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		grid.visible = show_hud
		var trap_hud: Node = grid.get_node_or_null("TrapHud")
		if trap_hud:
			trap_hud.visible = show_hud
	for n in night.get_tree().get_nodes_in_group("map_built"):
		if n is Label:
			n.visible = false
	var loc: LocationData = Catalog.get_location("residential")
	var lay: Dictionary = BarricadeSystem.layout_for("residential", "front")
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = Vector2(loc.defense_spawn_x(), BarricadeSystem.section_center_y(2, float(lay.top), float(lay.section_h)))
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		var nametag: Node = player.get_node_or_null("NameLabel")
		if nametag:
			nametag.visible = false
		DepthSort.apply(player, 2)
	if night.has_method("spawn_test_zombie"):
		for i in range(BarricadeSystem.SECTION_COUNT):
			var z: Node = night.spawn_test_zombie("standard", i)
			if z == null:
				continue
			var y: float = BarricadeSystem.section_center_y(i, float(lay.top), float(lay.section_h))
			z.global_position = loc.clamp_walkable(Vector2(120.0 + float(i) * 110.0, y))
			z.velocity = Vector2.ZERO
			if z.has_method("_sync_perspective"):
				z._last_persp = -1.0
				z._sync_perspective()
			if z.has_method("_update_anim"):
				z._update_anim(0.016)
			DepthSort.apply(z)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = BarricadeSystem.CAMERA_CENTER
		cam.zoom = Vector2(1.0, 1.0)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.18).timeout
	var img: Image = get_viewport().get_texture().get_image()
	if img:
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		var dest := out_dir.path_join(filename)
		img.save_png(dest)
		print("saved ", dest, " ", img.get_width(), "x", img.get_height())
	night.queue_free()
	await get_tree().process_frame


func _shot_default_map_preview(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		grid.visible = false
		var trap_hud: Node = grid.get_node_or_null("TrapHud")
		if trap_hud:
			trap_hud.visible = false
	for n in night.get_tree().get_nodes_in_group("map_built"):
		if n is Label:
			n.visible = false
	for bar in night.get_tree().get_nodes_in_group("barricades"):
		var title: Node = bar.get_node_or_null("Label")
		if title:
			title.visible = false
		for i in range(BarricadeSystem.SECTION_COUNT):
			var sl: Node = bar.get_node_or_null("Section%d/Label" % i)
			if sl:
				sl.visible = false
	var loc: LocationData = Catalog.get_location(GameState.location_id)
	var lay: Dictionary = BarricadeSystem.layout_for(str(GameState.location_id), "front")
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		## Stand immediately behind the wall on the grass/porch band.
		var py: float = BarricadeSystem.section_center_y(2, float(lay.top), float(lay.section_h))
		if loc:
			py = clampf(py, loc.player_min_y, loc.player_max_y)
		player.global_position = Vector2((loc.defense_spawn_x() if loc else BarricadeSystem.DEFENSE_SPAWN_X), py)
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		var nametag: Node = player.get_node_or_null("NameLabel")
		if nametag:
			nametag.visible = false
		DepthSort.apply(player, 2)
	if night.has_method("spawn_test_zombie"):
		var y0: float = BarricadeSystem.section_center_y(0, float(lay.top), float(lay.section_h))
		var y1: float = BarricadeSystem.section_center_y(1, float(lay.top), float(lay.section_h))
		var y2: float = BarricadeSystem.section_center_y(2, float(lay.top), float(lay.section_h))
		var y3: float = BarricadeSystem.section_center_y(3, float(lay.top), float(lay.section_h))
		var y5: float = BarricadeSystem.section_center_y(5, float(lay.top), float(lay.section_h))
		var spots: Array = [
			Vector2(110.0, y0),
			Vector2(210.0, y0),
			Vector2(340.0, y1),
			Vector2(520.0, y2),
			Vector2(700.0, y3),
			Vector2(160.0, y5),
			Vector2(300.0, y5 - 16.0),
			Vector2(460.0, y3 + 12.0),
		]
		for i in range(spots.size()):
			var z: Node = night.spawn_test_zombie("standard", i % BarricadeSystem.SECTION_COUNT)
			if z == null:
				continue
			z.global_position = spots[i]
			z.velocity = Vector2.ZERO
			if z.has_method("_sync_perspective"):
				z._last_persp = -1.0
				z._sync_perspective()
			if z.has_method("_update_anim"):
				z._update_anim(0.016)
			DepthSort.apply(z)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = BarricadeSystem.CAMERA_CENTER
		cam.zoom = Vector2(1.0, 1.0)
		cam.enabled = true
		cam.make_current()
	_preview_caption(night, "INTACT  —  100% drawn wall, six organic bays")
	await get_tree().process_frame
	await get_tree().create_timer(0.18).timeout
	var left: Image = get_viewport().get_texture().get_image()
	## Battle-damaged panel: 100 / 60 / 30 / 0% rubble / 60 / 100 side-by-side.
	GameState.damage_barricade_section("front", 1, 50.0)
	GameState.damage_barricade_section("front", 2, 80.0)
	GameState.damage_barricade_section("front", 3, 999.0)
	GameState.damage_barricade_section("front", 4, 50.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_preview_caption(night, "DRAWN STAGES  —  100% / 60% / 30% / 0% rubble")
	await get_tree().process_frame
	await get_tree().create_timer(0.18).timeout
	var right: Image = get_viewport().get_texture().get_image()
	if left and right:
		if left.get_format() != Image.FORMAT_RGBA8:
			left.convert(Image.FORMAT_RGBA8)
		if right.get_format() != Image.FORMAT_RGBA8:
			right.convert(Image.FORMAT_RGBA8)
		var w: int = left.get_width()
		var h: int = left.get_height()
		var combo := Image.create(w * 2, h, false, Image.FORMAT_RGBA8)
		combo.fill(Color(0, 0, 0, 1))
		combo.blit_rect(left, Rect2i(0, 0, w, h), Vector2i.ZERO)
		combo.blit_rect(right, Rect2i(0, 0, right.get_width(), right.get_height()), Vector2i(w, 0))
		for y in range(h):
			combo.set_pixel(w - 1, y, Color(0.92, 0.82, 0.55, 1))
			combo.set_pixel(w, y, Color(0.92, 0.82, 0.55, 1))
		var dest := out_dir.path_join(filename)
		combo.save_png(dest)
		print("saved ", dest, " ", combo.get_width(), "x", combo.get_height())
	night.queue_free()
	await get_tree().process_frame


func _shot_casino_map_preview(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "casino"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		grid.visible = false
		var trap_hud: Node = grid.get_node_or_null("TrapHud")
		if trap_hud:
			trap_hud.visible = false
	for n in night.get_tree().get_nodes_in_group("map_built"):
		if n is Label:
			n.visible = false
	for bar in night.get_tree().get_nodes_in_group("barricades"):
		var title: Node = bar.get_node_or_null("Label")
		if title:
			title.visible = false
		for i in range(BarricadeSystem.SECTION_COUNT):
			var sl: Node = bar.get_node_or_null("Section%d/Label" % i)
			if sl:
				sl.visible = false
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 20.0, BarricadeSystem.section_center_y(2))
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_sync_perspective"):
			player._last_persp = -1.0
			player._sync_perspective()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		var nametag: Node = player.get_node_or_null("NameLabel")
		if nametag:
			nametag.visible = false
		DepthSort.apply(player, 2)
	if night.has_method("spawn_test_zombie"):
		var spots: Array = [
			Vector2(120.0, BarricadeSystem.PLAYABLE_TOP + 20.0),
			Vector2(240.0, BarricadeSystem.section_center_y(0)),
			Vector2(380.0, BarricadeSystem.section_center_y(1)),
			Vector2(540.0, BarricadeSystem.section_center_y(3)),
			Vector2(680.0, BarricadeSystem.section_center_y(4)),
			Vector2(180.0, BarricadeSystem.PLAYABLE_BOTTOM - 24.0),
			Vector2(330.0, BarricadeSystem.PLAYABLE_BOTTOM - 40.0),
			Vector2(500.0, BarricadeSystem.PLAYABLE_BOTTOM - 16.0),
		]
		for i in range(spots.size()):
			var z: Node = night.spawn_test_zombie("standard", i % BarricadeSystem.SECTION_COUNT)
			if z == null:
				continue
			z.global_position = spots[i]
			z.velocity = Vector2.ZERO
			if z.has_method("_sync_perspective"):
				z._last_persp = -1.0
				z._sync_perspective()
			if z.has_method("_update_anim"):
				z._update_anim(0.016)
			DepthSort.apply(z)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = BarricadeSystem.CAMERA_CENTER
		cam.zoom = Vector2(1.0, 1.0)
		cam.enabled = true
		cam.make_current()
	_preview_caption(night, "RIVERFRONT CASINO  —  intact slot wall, Red River")
	await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout
	var left: Image = get_viewport().get_texture().get_image()
	GameState.damage_barricade_section("front", 1, 50.0)
	GameState.damage_barricade_section("front", 2, 80.0)
	GameState.damage_barricade_section("front", 3, 999.0)
	GameState.damage_barricade_section("front", 4, 50.0)
	await get_tree().process_frame
	await get_tree().process_frame
	for bar in night.get_tree().get_nodes_in_group("barricades"):
		var intact: Node = bar.get_node_or_null("Section0")
		if intact:
			BarricadeHooks.trigger_hit(intact, 1)
	_preview_caption(night, "SLOT STAGES  —  100% / 60% / 30% / 0% rubble")
	await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	var right: Image = get_viewport().get_texture().get_image()
	if left and right:
		if left.get_format() != Image.FORMAT_RGBA8:
			left.convert(Image.FORMAT_RGBA8)
		if right.get_format() != Image.FORMAT_RGBA8:
			right.convert(Image.FORMAT_RGBA8)
		var w: int = left.get_width()
		var h: int = left.get_height()
		var combo := Image.create(w * 2, h, false, Image.FORMAT_RGBA8)
		combo.fill(Color(0, 0, 0, 1))
		combo.blit_rect(left, Rect2i(0, 0, w, h), Vector2i.ZERO)
		combo.blit_rect(right, Rect2i(0, 0, right.get_width(), right.get_height()), Vector2i(w, 0))
		for y in range(h):
			combo.set_pixel(w - 1, y, Color(1.0, 0.72, 0.38, 1))
			combo.set_pixel(w, y, Color(1.0, 0.55, 0.82, 1))
		var dest := out_dir.path_join(filename)
		combo.save_png(dest)
		print("saved ", dest, " ", combo.get_width(), "x", combo.get_height())
	night.queue_free()
	await get_tree().process_frame
	GameState.location_id = "residential"


func _hide_actor_hp(actor: Node) -> void:
	if actor == null:
		return
	if actor.has_method("_strip_overhead_hp_bar"):
		actor._strip_overhead_hp_bar()
	for n in actor.get_children():
		var nm := str(n.name).to_lower()
		if n is Control and ("hp" in nm or "health" in nm or "bar" in nm):
			n.visible = false


func _hide_night_chrome(night: Node) -> void:
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var pause: Node = night.get_node_or_null("PauseMenu")
	if pause:
		pause.visible = false
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		grid.visible = false
		var trap_hud: Node = grid.get_node_or_null("TrapHud")
		if trap_hud:
			trap_hud.visible = false
	for n in night.get_tree().get_nodes_in_group("map_built"):
		if n is Label:
			n.visible = false


func _shot_map_still(location_id: String) -> Image:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = location_id
	GameState.night_index = 2 if location_id != "casino" else 3
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 28.0, BarricadeSystem.section_center_y(2))
		player.aim_angle = PI
		player.facing = -1.0
		GameState.equip_weapon(1, "assault_rifle")
		if player.has_method("refresh_weapon_visual"):
			player.refresh_weapon_visual()
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
	var std: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	var heavy: Node = night.spawn_test_zombie("heavy", 2) if night.has_method("spawn_test_zombie") else null
	var fat: Node = night.spawn_test_zombie("fat", 0) if night.has_method("spawn_test_zombie") else null
	var hoodie: Node = night.spawn_test_zombie("hoodie_skinny", 4) if night.has_method("spawn_test_zombie") else null
	var riot: Node = night.spawn_test_zombie("riot_police", 3) if night.has_method("spawn_test_zombie") else null
	if std:
		std.global_position = Vector2(BarricadeSystem.BARRICADE_X - 160.0, BarricadeSystem.section_center_y(1))
		std.velocity = Vector2.ZERO
	if heavy:
		heavy.global_position = Vector2(BarricadeSystem.BARRICADE_X - 120.0, BarricadeSystem.section_center_y(2))
		heavy.velocity = Vector2.ZERO
	if fat:
		fat.global_position = Vector2(BarricadeSystem.BARRICADE_X - 200.0, BarricadeSystem.section_center_y(0))
		fat.velocity = Vector2.ZERO
		if fat.has_method("_update_anim"):
			fat._update_anim(0.016)
	if hoodie:
		hoodie.global_position = Vector2(BarricadeSystem.BARRICADE_X - 230.0, BarricadeSystem.section_center_y(4))
		hoodie.velocity = Vector2.ZERO
		if hoodie.has_method("_update_anim"):
			hoodie._update_anim(0.016)
	if riot:
		riot.global_position = Vector2(BarricadeSystem.BARRICADE_X - 140.0, BarricadeSystem.section_center_y(3))
		riot.velocity = Vector2.ZERO
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = Vector2(BarricadeSystem.BARRICADE_X - 40.0, BarricadeSystem.section_center_y(2) - 20.0)
		cam.zoom = Vector2(1.15, 1.15)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	var img: Image = get_viewport().get_texture().get_image()
	night.queue_free()
	await get_tree().process_frame
	return img


func _shot_integrated_maps(filename: String) -> void:
	var panels: Array = []
	for loc_id in PackedStringArray(["residential", "farm", "casino"]):
		var img: Image = await _shot_map_still(loc_id)
		if img:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			panels.append(img)
	if panels.size() != 3:
		return
	var w: int = panels[0].get_width()
	var h: int = panels[0].get_height()
	var combo := Image.create(w * 3, h, false, Image.FORMAT_RGBA8)
	combo.fill(Color(0.05, 0.04, 0.05, 1))
	for i in range(3):
		combo.blit_rect(panels[i], Rect2i(0, 0, panels[i].get_width(), panels[i].get_height()), Vector2i(w * i, 0))
		for y in range(h):
			combo.set_pixel(w * i, y, Color(0.92, 0.82, 0.55, 1))
	var dest := out_dir.path_join(filename)
	combo.save_png(dest)
	print("saved ", dest, " ", combo.get_width(), "x", combo.get_height())


func _shot_human_one_hit_hud(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.recruit_survivor("dee")
	GameState.assign_survivor("dee", "")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 36.0, BarricadeSystem.section_center_y(2))
		player.aim_angle = PI
		player.facing = -1.0
		if player.has_method("_strip_overhead_hp_bar"):
			player._strip_overhead_hp_bar()
		if player.has_method("_update_hp_bar"):
			player._update_hp_bar()
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
	var npc: Node = null
	for n in night.get_tree().get_nodes_in_group("survivor_npcs"):
		npc = n
		break
	if npc:
		npc.global_position = player.global_position + Vector2(-28.0, 48.0) if player else Vector2(BarricadeSystem.DEFENSE_MIN_X + 20.0, BarricadeSystem.section_center_y(3))
		if npc.has_method("_strip_overhead_hp_bar"):
			npc._strip_overhead_hp_bar()
		if npc.has_method("_update_hp_bar"):
			npc._update_hp_bar()
	var z: Node = night.spawn_test_zombie("standard", 1) if night.has_method("spawn_test_zombie") else null
	var heavy: Node = night.spawn_test_zombie("heavy", 2) if night.has_method("spawn_test_zombie") else null
	if z:
		z.global_position = Vector2(BarricadeSystem.BARRICADE_X - 150.0, BarricadeSystem.section_center_y(2))
		z.velocity = Vector2.ZERO
		if z.has_method("_ensure_hp_bar"):
			z._ensure_hp_bar()
		if z.has_method("_update_hp_bar"):
			z._update_hp_bar()
	if heavy:
		heavy.global_position = Vector2(BarricadeSystem.BARRICADE_X - 90.0, BarricadeSystem.section_center_y(3))
		heavy.velocity = Vector2.ZERO
		if heavy.has_method("_ensure_hp_bar"):
			heavy._ensure_hp_bar()
		if heavy.has_method("_update_hp_bar"):
			heavy._update_hp_bar()
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = true
		if hud.has_method("bind"):
			hud.bind()
		var night_lab: Node = hud.find_child("NightLabel", true, false)
		if night_lab:
			night_lab.visible = false
		var dialogue: Node = hud.find_child("DialogueLabel", true, false)
		if dialogue:
			dialogue.visible = false
		var radio: Node = hud.find_child("RadioPanel", true, false)
		if radio:
			radio.visible = false
	var grid: Node = night.get_node_or_null("TrapGrid")
	if grid:
		var trap_hud: Node = grid.get_node_or_null("TrapHud")
		if trap_hud:
			trap_hud.visible = false
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = Vector2(BarricadeSystem.BARRICADE_X + 40.0, BarricadeSystem.section_center_y(2) - 10.0)
		cam.zoom = Vector2(1.35, 1.35)
		cam.enabled = true
		cam.make_current()
	_preview_caption(night, "HUMANS: no overhead HP bar, no HP HUD readout   •   ZOMBIES keep health bars")
	await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_integrated_combat(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 3
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var y0 := BarricadeSystem.section_center_y(2)
	var x0 := BarricadeSystem.BARRICADE_X - 220.0
	var std: Node = night.spawn_test_zombie("standard", 1)
	var heavy: Node = night.spawn_test_zombie("heavy", 1)
	var fat: Node = night.spawn_test_zombie("fat", 1)
	var riot_on: Node = night.spawn_test_zombie("riot_police", 1)
	var riot_off: Node = night.spawn_test_zombie("riot_police", 2)
	var riot_hi: Node = night.spawn_test_zombie("riot_police", 3)
	var riot_lo: Node = night.spawn_test_zombie("riot_police", 4)
	if std:
		std.global_position = Vector2(x0, y0 - 70.0)
		std.velocity = Vector2.ZERO
	if heavy:
		heavy.global_position = Vector2(x0 + 90.0, y0 - 70.0)
		heavy.velocity = Vector2.ZERO
	if fat:
		fat.global_position = Vector2(x0 - 80.0, y0 - 70.0)
		fat.velocity = Vector2.ZERO
		if fat.has_method("_update_anim"):
			fat._update_anim(0.016)
	if riot_on:
		riot_on.global_position = Vector2(x0 + 180.0, y0 - 70.0)
		riot_on.velocity = Vector2.ZERO
	if riot_off:
		riot_off.global_position = Vector2(x0, y0 + 40.0)
		riot_off.take_hit(Catalog.get_weapon("pistol"), "head", 1, Vector2(-1.0, 0.0))
	if riot_hi:
		riot_hi.global_position = Vector2(x0 + 90.0, y0 + 40.0)
		riot_hi.take_hit(Catalog.get_weapon("pistol"), "head", 1, Vector2(-1.0, 0.0))
		riot_hi.take_hit(Catalog.get_weapon("hunting_rifle"), "head", 1, Vector2(-1.0, 0.0))
	if riot_lo:
		riot_lo.global_position = Vector2(x0 + 180.0, y0 + 40.0)
		riot_lo.take_hit(Catalog.get_weapon("pistol"), "head", 1, Vector2(-1.0, 0.0))
		riot_lo.hp = 40.0
		riot_lo.take_hit(Catalog.get_weapon("pistol"), "head", 1, Vector2(-1.0, 0.0))
	_preview_caption(night, "FAT  |  STANDARD  |  HEAVY  |  RIOT HELMET ON   /   HELMET OFF + TUMBLING PROP  |  HEADSHOT >=16  |  HEADSHOT <16")
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 24.0, y0)
		player.aim_angle = PI
		GameState.unlock_weapon("assault_rifle")
		GameState.equip_weapon(1, "assault_rifle")
		if player.has_method("refresh_weapon_visual"):
			player.refresh_weapon_visual()
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = Vector2(x0 + 80.0, y0 - 10.0)
		cam.zoom = Vector2(1.85, 1.85)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.18).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _preview_caption(night: Node, text: String) -> void:
	var layer: CanvasLayer = night.get_node_or_null("PreviewCaption")
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "PreviewCaption"
		layer.layer = 80
		night.add_child(layer)
		var lab := Label.new()
		lab.name = "Text"
		lab.position = Vector2(24, 14)
		lab.add_theme_font_size_override("font_size", 22)
		lab.add_theme_color_override("font_color", Color(0.95, 0.86, 0.55))
		lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		lab.add_theme_constant_override("outline_size", 8)
		layer.add_child(lab)
	var caption: Label = layer.get_node("Text")
	caption.text = text


func _shot_integrated_airline_dr_porch(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.recruit_survivor("dee")
	GameState.recruit_survivor("roland")
	GameState.apply_survivor_setup_defaults()
	GameState.assign_survivor("dee", SurvivorPosts.default_slot_id(0))
	GameState.assign_survivor("roland", SurvivorPosts.default_slot_id(1))
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = true
		if hud.has_method("bind"):
			hud.bind()
	if night.has_method("_spread_defender_crowd"):
		night._spread_defender_crowd()
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		if night.is_ancestor_of(n):
			player = n
			break
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 18.0, BarricadeSystem.section_center_y(2))
		player.aim_angle = PI
		player.facing = -1.0
		GameState.equip_weapon(1, "uzi")
		if player.has_method("refresh_weapon_visual"):
			player.refresh_weapon_visual()
		if player.has_method("_update_anim"):
			player._update_anim(0.0)
		if player.has_method("_orient_weapon"):
			player._orient_weapon()
	for n in night.get_tree().get_nodes_in_group("survivor_npcs"):
		if not night.is_ancestor_of(n):
			continue
		if n.has_method("_physics_process"):
			n._physics_process(0.016)
			n._physics_process(0.016)
		if n.has_method("_orient_weapon"):
			n._orient_weapon()
	if night.has_method("_spread_defender_crowd"):
		night._spread_defender_crowd()
	if night.has_method("spawn_test_zombie"):
		var dog: Node = night.spawn_test_zombie("zombie_dog", 1)
		if dog:
			dog.global_position = Vector2(BarricadeSystem.BARRICADE_X - 180.0, BarricadeSystem.section_center_y(1))
			dog.velocity = Vector2.ZERO
		var hoodie: Node = night.spawn_test_zombie("hoodie_skinny", 2)
		if hoodie:
			hoodie.global_position = Vector2(BarricadeSystem.BARRICADE_X - 250.0, BarricadeSystem.section_center_y(3))
			hoodie.velocity = Vector2.ZERO
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.position = BarricadeSystem.CAMERA_CENTER
		cam.zoom = Vector2(1.0, 1.0)
		cam.enabled = true
		cam.make_current()
	await get_tree().process_frame
	await get_tree().create_timer(0.18).timeout
	await _save_shot(filename)
	night.queue_free()
	await get_tree().process_frame


func _shot_integrated_weapons_and_blast(filename: String) -> void:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	GameState.equip_weapon(1, "grenade")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var hud: Node = night.get_node_or_null("HUD")
	if hud:
		hud.visible = true
		if hud.has_method("bind"):
			hud.bind()
	var origin := Vector2(BarricadeSystem.BARRICADE_X - 120.0, BarricadeSystem.section_center_y(2))
	if night.has_method("_spawn_blast_cluster") == false:
		pass
	_spawn_blast_cluster(night, origin)
	var player: Node = _grenade_player(night)
	if player:
		player.global_position = Vector2(BarricadeSystem.DEFENSE_MIN_X + 20.0, BarricadeSystem.section_center_y(2))
		player.aim_angle = PI
		GameState.equip_weapon(1, "grenade")
		if player.has_method("refresh_weapon_visual"):
			player.refresh_weapon_visual()
	_detonate_at(night, player, origin)
	_lock_grenade_cam(night, origin + Vector2(40.0, -20.0), 1.45)
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	await _save_shot(filename)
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
	await _save_shot(filename)
	n.queue_free()
	await get_tree().process_frame


func capture_sheet_fall(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("qa_frames"))
	GameState.test_mode = true
	GameState.use_paper_doll_skinny = false
	var pack := _pd_night()
	GameState.use_paper_doll_skinny = false
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var lane := 3
	var y: float = BarricadeSystem.section_center_y(lane)
	var zx: float = BarricadeSystem.BARRICADE_X - 220.0
	var player: Node = _pd_player(night)
	_pd_place(player, BarricadeSystem.DEFENSE_SPAWN_X, y)
	if player:
		player.visible = false
	var z: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	_pd_place(z, zx, y)
	_pd_hide_bars(z)
	_pd_face_barricade(z)
	_pd_freeze_zombie(z)
	if z.sprite and z.sprite.sprite_frames:
		z.sprite.animation = "walk_right"
		z.sprite.frame = 2
		z.sprite.pause()
		z.sprite.flip_h = false
	z._remember_sheet_fall_frame()
	_pd_aim_gameplay_cam(night, z.global_position + Vector2(20.0, -90.0))
	var origin_s: Vector2 = _pd_world_to_screen(night, z.global_position)
	## walk, hit, tip, falling, falling, impact, crawl, crawl with the leg on the grass
	var phases := [0.0, 0.0, 0.25, 0.48, 0.68, 0.86, 1.0, 1.0]
	var gib: Node = ZombieLegGib.spawn(z, z.global_position + Vector2(-140.0, -40.0), Vector2(-90.0, 20.0), -2.2, y + 2.0, str(z.type_id))
	if gib:
		gib.set_process(false)
	var crops: Array = []
	for n in range(phases.size()):
		var u := float(phases[n])
		if n == 0:
			z._clear_sheet_fall_visual()
			z.sprite.animation = "walk_right"
			z.sprite.frame = 2
			z.sprite.pause()
			z.sprite.rotation = 0.0
			z.sprite.modulate.a = 1.0
		else:
			z.pose_sheet_fall(u)
		if gib:
			if n < 2:
				## Hit frame keeps the leg inside the burst. It leaves on the next frame.
				gib.visible = false
			else:
				## Launch clear of the torso and land one body-width behind him.
				var launch: Vector2 = z.global_position + Vector2(-150.0, -48.0)
				var land: Vector2 = z.global_position + Vector2(-210.0, 2.0)
				gib.visible = true
				var drops: Node = gib.get_node_or_null("BloodBurst")
				if drops:
					drops.visible = false
				if n >= 6:
					gib.rotation = 0.0
					gib.global_position = land
					if gib.has_method("_rest_on_ground"):
						gib._rest_on_ground()
					gib.global_position.x = land.x
				else:
					var t := clampf(float(n - 1) / 5.0, 0.0, 1.0)
					var drop := t * t
					gib.global_position = launch.lerp(land, drop) + Vector2(0.0, -sin(t * PI) * 42.0)
					gib.rotation = t * 2.4
		await get_tree().process_frame
		var img := await _pd_grab()
		var crop := _sheet_fall_window(img, origin_s)
		if crop:
			crop.save_png(out_dir.path_join("qa_frames/sheet_fall_%d.png" % n))
			print("saved sheet_fall_", n, " ", crop.get_width(), "x", crop.get_height(), " u=", u)
		crops.append(crop)
	_pd_stitch(crops, "qa_sheet_fall.png")
	print("SHEET FALL written to ", out_dir)
	get_tree().quit(0)


func _sheet_fall_window(img: Image, origin_s: Vector2) -> Image:
	if img == null:
		return null
	var x0 := int(round(origin_s.x)) - 320
	var y0 := int(round(origin_s.y)) - 240
	var w := 580
	var h := 300
	x0 = clampi(x0, 0, img.get_width() - 2)
	y0 = clampi(y0, 0, img.get_height() - 2)
	w = mini(w, img.get_width() - x0)
	h = mini(h, img.get_height() - y0)
	var region := img.get_region(Rect2i(x0, y0, w, h))
	region.resize(w * 2, h * 2, Image.INTERPOLATE_NEAREST)
	return region


func capture_paper_doll(args: PackedStringArray) -> void:
	var i := args.find("--out")
	if i >= 0 and i + 1 < args.size():
		out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	GameState.use_paper_doll_skinny = true
	await _shot_paper_doll_parts_preview()
	await _shot_paper_doll_walk_strip()
	await _shot_paper_doll_leg_sequence()
	await _shot_paper_doll_crawl_strip()
	await _shot_paper_doll_qa_contact_sheets()
	print("PAPER DOLL SCREENSHOTS written to ", out_dir)
	get_tree().quit(0)


func _pd_night() -> Dictionary:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.use_paper_doll_skinny = true
	GameState.location_id = "residential"
	GameState.night_index = 1
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	return {"night": night}


func _pd_player(night: Node) -> Node:
	for n in night.get_tree().get_nodes_in_group("players"):
		return n
	return null


func _pd_aim_doll(night: Node, z: Node) -> void:
	var doll = z.get("paper_doll") if z else null
	if doll == null or not doll.visible or not doll.has_method("visible_aabb_local"):
		_pd_aim_gameplay_cam(night, z.global_position if z else Vector2.ZERO)
		return
	var aabb: Rect2 = doll.visible_aabb_local()
	if aabb.size.length_squared() < 1.0:
		_pd_aim_gameplay_cam(night, z.global_position)
		return
	_pd_aim_gameplay_cam(night, doll.to_global(aabb.position + aabb.size * 0.5))


func _pd_aim_gameplay_cam(night: Node, world_pt: Vector2) -> void:
	## Gameplay zoom, but slide so a wide crawl cell stays on screen.
	## Camera2D process is off, so force the scroll or the viewport stays put.
	_pd_gameplay_cam(night)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam == null:
		return
	cam.position_smoothing_enabled = false
	cam.limit_left = -100000
	cam.limit_right = 100000
	cam.limit_top = -100000
	cam.limit_bottom = 100000
	cam.global_position = world_pt
	cam.force_update_scroll()
	cam.make_current()


func _pd_sprite_world_center(z: Node) -> Vector2:
	var sprite: AnimatedSprite2D = z.get_node_or_null("Sprite")
	if sprite == null or sprite.sprite_frames == null:
		return z.global_position
	var anim := str(sprite.animation)
	if not sprite.sprite_frames.has_animation(anim):
		return z.global_position
	var tex: Texture2D = sprite.sprite_frames.get_frame_texture(anim, sprite.frame)
	if tex == null:
		return z.global_position
	var img := tex.get_image()
	if img == null:
		return z.global_position
	var sz := img.get_size()
	var min_w := Vector2(99999.0, 99999.0)
	var max_w := Vector2(-99999.0, -99999.0)
	var found := false
	for yy in range(0, img.get_height(), 3):
		for xx in range(0, img.get_width(), 3):
			if img.get_pixel(xx, yy).a < 0.25:
				continue
			var wp: Vector2 = sprite.to_global(Vector2(xx, yy) - sz * 0.5)
			min_w = min_w.min(wp)
			max_w = max_w.max(wp)
			found = true
	if not found:
		return z.global_position
	return (min_w + max_w) * 0.5


func _pd_gameplay_cam(night: Node) -> void:
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam == null:
		return
	cam.set_process(false)
	cam.offset = Vector2.ZERO
	cam.position = BarricadeSystem.CAMERA_CENTER
	cam.zoom = Vector2(ThreatCamera.BASE_ZOOM, ThreatCamera.BASE_ZOOM)
	cam.enabled = true
	cam.make_current()


func _pd_close_cam(night: Node, _target: Node, _zoom: float = 2.35, _y_off: float = -70.0) -> void:
	## Close-ups are crops of the gameplay camera. Never zoom the live cam.
	_pd_gameplay_cam(night)


func _pd_crop_around(img: Image, night: Node, target: Node, half_w: int = 110, half_h: int = 130, y_shift: float = 95.0) -> Image:
	if img == null or target == null:
		return img
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	var world: Vector2 = (target as Node2D).global_position
	var sp := world
	if cam:
		var vp := get_viewport().get_visible_rect().size
		sp = (world - cam.get_screen_center_position()) * cam.zoom + vp * 0.5
	var cx := int(round(sp.x))
	var cy := int(round(sp.y - y_shift))  ## origin is feet; shift up to include the body
	var x0 := clampi(cx - half_w, 0, img.get_width() - 1)
	var y0 := clampi(cy - half_h, 0, img.get_height() - 1)
	var x1 := clampi(cx + half_w, x0 + 1, img.get_width())
	var y1 := clampi(cy + half_h, y0 + 1, img.get_height())
	return img.get_region(Rect2i(x0, y0, x1 - x0, y1 - y0))


func _pd_save_close(night: Node, target: Node, filename: String, half_w: int = 110, half_h: int = 130, y_shift: float = 95.0) -> void:
	_pd_gameplay_cam(night)
	var img := await _pd_grab()
	_pd_save_img(_pd_crop_around(img, night, target, half_w, half_h, y_shift), filename)


func _pd_face_barricade(z: Node) -> void:
	## Zombies approach the porch from the left, so gameplay facing is +X.
	if z and z.get("anim_sm"):
		z.anim_sm.facing_left = false
	if z and z.get("paper_doll"):
		z.paper_doll.set_facing_left(false)


func _pd_pose_fall(z: Node, u: float) -> void:
	if z == null or z.get("paper_doll") == null:
		return
	_pd_face_barricade(z)
	z.paper_doll.pose_at("fall_down", u)
	_pd_freeze_zombie(z)


func _pd_pose_crawl(z: Node, seek_t: float = 0.32) -> void:
	if z == null or z.get("paper_doll") == null:
		return
	var doll = z.paper_doll
	_pd_face_barricade(z)
	doll.pose_at("crawl", clampf(seek_t / 1.28, 0.0, 1.0))
	_pd_freeze_zombie(z)
	var hip: Node2D = doll.get_node_or_null("Hip")
	var arm: Node2D = doll.get_node_or_null("Hip/Torso/ShoulderNear/ArmNear")
	if hip:
		print(
			"CRAWL hip=", hip.position,
			" rot=", hip.rotation,
			" clip=", doll.current_clip(),
			" face_left=", doll._facing_left,
			" scale=", doll.scale,
			" arm=", arm.rotation if arm else -1.0
		)


func _pd_place(n: Node, x: float, y: float) -> void:
	if n == null:
		return
	n.global_position = Vector2(x, y)
	if n.get("velocity") != null:
		n.velocity = Vector2.ZERO
	if n.has_method("_sync_perspective"):
		n.set("_last_persp", -1.0)
		n._sync_perspective()


func _pd_hide_bars(n: Node) -> void:
	if n == null:
		return
	for nm in ["NameLabel", "HpBar", "HpBarBg"]:
		var node: Node = n.get_node_or_null(nm)
		if node:
			node.visible = false


func _pd_grab() -> Image:
	## Do not pump extra process frames here — they let the anim_sm overwrite
	## a posed crawl/idle before the pixels land.
	for n in get_tree().get_nodes_in_group("zombies"):
		_pd_hide_bars(n)
	for n in get_tree().get_nodes_in_group("players"):
		_pd_hide_bars(n)
	RenderingServer.force_draw()
	var tex := get_viewport().get_texture()
	if tex == null:
		return null
	return tex.get_image()


func _pd_save_img(img: Image, filename: String) -> void:
	if img == null:
		return
	var dest := out_dir.path_join(filename)
	img.save_png(dest)
	print("saved ", dest, " ", img.get_width(), "x", img.get_height())


func _pd_save_full(filename: String) -> void:
	for n in get_tree().get_nodes_in_group("zombies"):
		_pd_hide_bars(n)
	for n in get_tree().get_nodes_in_group("players"):
		_pd_hide_bars(n)
	RenderingServer.force_draw()
	var tex := get_viewport().get_texture()
	if tex:
		_pd_save_img(tex.get_image(), filename)


func _pd_stitch(frames: Array, filename: String) -> void:
	var usable: Array = []
	for f in frames:
		if f is Image:
			usable.append(f)
	if usable.is_empty():
		print("PAPER DOLL stitch skipped (no frames) ", filename)
		return
	var w := 0
	var h := 0
	for f in usable:
		var img: Image = f
		w += img.get_width()
		h = maxi(h, img.get_height())
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.04, 0.03, 0.04, 1))
	var x := 0
	for f2 in usable:
		var img2: Image = f2
		out.blit_rect(img2, Rect2i(0, 0, img2.get_width(), img2.get_height()), Vector2i(x, 0))
		x += img2.get_width()
	_pd_save_img(out, filename)


func _shot_paper_doll_parts_preview() -> void:
	var names := [
		"head", "torso", "arm_near", "forearm_near", "arm_far", "forearm_far",
		"thigh_near", "shin_near", "thigh_far", "shin_far", "leg_near", "leg_flat", "stump_hip"
	]
	var col_w := 140
	var out := Image.create(col_w * names.size() + 16, 280, false, Image.FORMAT_RGBA8)
	out.fill(Color(199.0 / 255.0, 19.0 / 255.0, 110.0 / 255.0, 1.0))
	var x := 8
	for n in names:
		var img := Image.new()
		var path := "res://assets/sprites/zombies/paper_doll/%s.png" % n
		if img.load(path) == OK:
			img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_NEAREST)
			var y := 40 + maxi(0, 200 - img.get_height())
			out.blit_rect(img, Rect2i(0, 0, img.get_width(), img.get_height()), Vector2i(x, y))
		x += col_w
	_pd_save_img(out, "paperdoll_parts_preview.png")

	var pack := _pd_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var lane := 3
	var y: float = BarricadeSystem.section_center_y(lane)
	var zx: float = BarricadeSystem.BARRICADE_X - 200.0
	var player: Node = _pd_player(night)
	var z: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	_pd_place(player, BarricadeSystem.DEFENSE_SPAWN_X, y)
	_pd_place(z, zx, y)
	_pd_hide_bars(z)
	_pd_gameplay_cam(night)
	if z.get("paper_doll"):
		_pd_face_barricade(z)
		z.paper_doll.play_clip("idle", true)
		z.paper_doll._force_ground_contact()
	_pd_save_full("paperdoll_idle_gameplay.png")
	await _pd_save_close(night, z, "paperdoll_idle_close.png", 120, 150, 100.0)
	night.queue_free()
	await get_tree().process_frame


func _shot_paper_doll_walk_strip() -> void:
	var pack := _pd_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var lane := 3
	var y: float = BarricadeSystem.section_center_y(lane)
	var zx: float = BarricadeSystem.BARRICADE_X - 200.0
	var player: Node = _pd_player(night)
	var z: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	_pd_place(player, BarricadeSystem.DEFENSE_SPAWN_X, y)
	_pd_place(z, zx, y)
	_pd_hide_bars(z)
	_pd_gameplay_cam(night)
	if z.get("paper_doll"):
		_pd_face_barricade(z)
		z.paper_doll.play_clip("walk", true)
	if z.get("anim_sm"):
		z.anim_sm.set_facing_x(1.0)
		z.anim_sm.set_moving(true)
		z.anim_sm.set_running(false)
	var frames: Array = []
	if z.get("paper_doll") and z.paper_doll.player:
		z.paper_doll.player.pause()
	for i in range(6):
		_pd_place(z, zx, y)
		if z.get("paper_doll") and z.paper_doll.player:
			var walk_len := 1.12
			if z.paper_doll.player.current_animation_length > 0.1:
				walk_len = z.paper_doll.player.current_animation_length
			z.paper_doll.player.seek(float(i) / 6.0 * walk_len, true)
			z.paper_doll._force_ground_contact()
		_pd_gameplay_cam(night)
		_pd_hide_bars(z)
		frames.append(await _pd_grab())
	_pd_stitch(frames, "paperdoll_walk_cycle_strip.png")
	## Close-up is a crop of the gameplay camera (no zoom tricks).
	if z.get("paper_doll") and z.paper_doll.player:
		z.paper_doll.player.seek(0.24, true)
		z.paper_doll._force_ground_contact()
	_pd_place(z, zx, y)
	_pd_hide_bars(z)
	_pd_gameplay_cam(night)
	_pd_save_full("paperdoll_walk_gameplay.png")
	await _pd_save_close(night, z, "paperdoll_walk_close.png", 120, 150, 100.0)
	night.queue_free()
	await get_tree().process_frame


func _shot_paper_doll_leg_sequence() -> void:
	var pack := _pd_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var lane := 3
	var y: float = BarricadeSystem.section_center_y(lane)
	var zx: float = BarricadeSystem.BARRICADE_X - 180.0
	var player: Node = _pd_player(night)
	var z: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	_pd_place(player, BarricadeSystem.DEFENSE_SPAWN_X, y)
	_pd_place(z, zx, y)
	_pd_hide_bars(z)
	_pd_gameplay_cam(night)
	if z.has_method("_update_anim"):
		z._update_anim(0.016)
	_pd_save_full("paperdoll_01_standing.png")

	z.hp = 90.0
	z.take_hit(Catalog.get_weapon("pistol"), "leg", 1)
	## One-leg topple: body falls while the matching jeans gib lands.
	var gibs: Array = get_tree().get_nodes_in_group("zombie_leg_gibs")
	for g in gibs:
		g.set_process(false)
	var spots := [
		Vector2(zx - 40.0, y - 78.0),
		Vector2(zx - 62.0, y - 40.0),
		Vector2(zx - 82.0, y - 14.0),
		Vector2(zx - 98.0, y + 2.0),
	]
	var rots := [-0.35, 0.55, 1.05, 0.0]
	var fall_u := [0.12, 0.38, 0.68, 0.95]
	for land_idx in range(1, 5):
		_pd_pose_fall(z, float(fall_u[land_idx - 1]))
		for g in gibs:
			g.ground_y = y + 2.0
			g.global_position = spots[land_idx - 1]
			g.rotation = rots[land_idx - 1]
			if g.get("_blood_root"):
				g._blood_root.visible = land_idx == 1
			if land_idx == 4 and g.has_method("_rest_on_ground"):
				g._rest_on_ground()
		_pd_place(z, zx, y)
		_pd_gameplay_cam(night)
		_pd_hide_bars(z)
		if land_idx == 1:
			_pd_save_full("paperdoll_02_leg_detaching.png")
			await _pd_save_close(night, z, "paperdoll_02_leg_detaching_close.png", 160, 150, 90.0)
		_pd_save_full("paperdoll_gib_land_%d.png" % land_idx)
		await _pd_save_close(night, z, "paperdoll_gib_land_%d_close.png" % land_idx, 170, 150, 80.0)
	_pd_save_full("paperdoll_03_leg_tumbling.png")
	await _pd_save_close(night, z, "paperdoll_tumbling_close.png", 160, 150, 90.0)
	z.set_process(true)
	z.set_physics_process(true)
	if z.get("paper_doll"):
		z.paper_doll.set_process(true)
		if z.paper_doll.player:
			z.paper_doll.player.speed_scale = 1.0
	for g2 in gibs:
		g2.set_process(true)

	for i in range(90):
		await get_tree().process_frame
		_pd_place(z, zx, y)
		_pd_gameplay_cam(night)
		_pd_hide_bars(z)
		if z.is_crawling():
			var all_down := true
			var any_gib := false
			for g in get_tree().get_nodes_in_group("zombie_leg_gibs"):
				any_gib = true
				if not bool(g.get("grounded")):
					all_down = false
			if any_gib and all_down:
				break
	_pd_place(z, zx, y)
	z.velocity = Vector2.ZERO
	if z.has_method("_update_anim"):
		z._update_anim(0.016)
	_pd_pose_crawl(z, 0.32)
	for g in get_tree().get_nodes_in_group("zombie_leg_gibs"):
		g.ground_y = y + 2.0
		if g.has_method("_rest_on_ground"):
			g._rest_on_ground()
	_pd_hide_bars(z)
	_pd_gameplay_cam(night)
	if z.get("paper_doll"):
		z.paper_doll._force_ground_contact()
		z.paper_doll._apply_clip_visibility()
	_pd_save_full("paperdoll_04_leg_resting_beside_crawler.png")
	await _pd_save_close(night, z, "paperdoll_crawler_close.png", 160, 120, 70.0)
	_pd_gameplay_cam(night)

	z.hp = 1.0
	z.take_hit(Catalog.get_weapon("pistol"), "body", 1)
	_pd_place(z, zx, y)
	for i in range(18):
		await get_tree().process_frame
		_pd_place(z, zx, y)
		if z.get("paper_doll"):
			z.paper_doll._force_ground_contact()
			z.paper_doll._apply_clip_visibility()
		_pd_gameplay_cam(night)
		_pd_hide_bars(z)
	if z.get("paper_doll"):
		z.paper_doll.pose_at("crawl_death", 1.0)
		_pd_freeze_zombie(z)
	_pd_save_full("paperdoll_06_crawl_death.png")
	night.queue_free()
	await get_tree().process_frame


func _shot_paper_doll_crawl_strip() -> void:
	var pack := _pd_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var lane := 3
	var y: float = BarricadeSystem.section_center_y(lane)
	var zx: float = BarricadeSystem.BARRICADE_X - 180.0
	var player: Node = _pd_player(night)
	var z: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	_pd_place(player, BarricadeSystem.DEFENSE_SPAWN_X, y)
	_pd_place(z, zx, y)
	z.hp = 90.0
	z.take_hit(Catalog.get_weapon("pistol"), "leg", 1)
	for i in range(110):
		await get_tree().process_frame
		_pd_place(z, zx, y)
		if z.is_crawling():
			break
	_pd_place(z, zx, y)
	_pd_hide_bars(z)
	_pd_gameplay_cam(night)
	_pd_pose_crawl(z, 0.0)
	var frames: Array = []
	for i in range(6):
		_pd_place(z, zx, y)
		if z.get("paper_doll") and z.paper_doll.player:
			var crawl_len := 1.28
			if z.paper_doll.player.current_animation_length > 0.1:
				crawl_len = z.paper_doll.player.current_animation_length
			z.paper_doll.player.seek(float(i) / 6.0 * crawl_len, true)
			z.paper_doll._apply_clip_visibility()
			z.paper_doll._force_ground_contact()
			z.paper_doll._apply_clip_visibility()
		_pd_gameplay_cam(night)
		_pd_hide_bars(z)
		frames.append(await _pd_grab())
	_pd_stitch(frames, "paperdoll_05_crawl_cycle_strip.png")
	_pd_pose_crawl(z, 0.32)
	_pd_place(z, zx, y)
	_pd_hide_bars(z)
	_pd_gameplay_cam(night)
	_pd_save_full("paperdoll_crawler_gameplay.png")
	await _pd_save_close(night, z, "paperdoll_crawler_cycle_close.png", 160, 120, 70.0)
	night.queue_free()
	await get_tree().process_frame


func _pd_magenta_count(img: Image) -> int:
	if img == null:
		return 0
	var n := 0
	for yy in range(img.get_height()):
		for xx in range(img.get_width()):
			var c := img.get_pixel(xx, yy)
			if c.a < 0.25:
				continue
			if c.r > 0.65 and c.g < 0.28 and c.b > 0.28 and (c.r - c.g) > 0.35:
				n += 1
	return n


func _pd_freeze_zombie(z: Node) -> void:
	if z == null:
		return
	z.set_process(false)
	z.set_physics_process(false)
	if z.get("paper_doll"):
		z.paper_doll.lock_pose(true)


func _pd_world_to_screen(night: Node, world: Vector2) -> Vector2:
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	var vp := get_viewport().get_visible_rect().size
	if cam == null:
		return world
	return (world - cam.get_screen_center_position()) * cam.zoom + vp * 0.5


func _pd_use_sheet(z: Node) -> void:
	if z.get("paper_doll"):
		z.paper_doll.visible = false
	if z.sprite:
		z.sprite.visible = true


func _pd_use_rig(z: Node) -> void:
	if z.sprite:
		z.sprite.visible = false
	if z.get("paper_doll"):
		z.paper_doll.visible = true


func _pd_sprite_screen_aabb(night: Node, z: Node) -> Rect2:
	var sprite: AnimatedSprite2D = z.get_node_or_null("Sprite")
	if sprite == null or sprite.sprite_frames == null:
		return Rect2()
	var anim := str(sprite.animation)
	if not sprite.sprite_frames.has_animation(anim):
		return Rect2()
	var tex: Texture2D = sprite.sprite_frames.get_frame_texture(anim, sprite.frame)
	if tex == null:
		return Rect2()
	var img := tex.get_image()
	if img == null:
		return Rect2()
	var sz := img.get_size()
	var min_w := Vector2(99999.0, 99999.0)
	var max_w := Vector2(-99999.0, -99999.0)
	var found := false
	var step := 2
	for yy in range(0, img.get_height(), step):
		for xx in range(0, img.get_width(), step):
			if img.get_pixel(xx, yy).a < 0.25:
				continue
			var wp: Vector2 = sprite.to_global(Vector2(xx, yy) - sz * 0.5)
			min_w.x = minf(min_w.x, wp.x)
			min_w.y = minf(min_w.y, wp.y)
			max_w.x = maxf(max_w.x, wp.x)
			max_w.y = maxf(max_w.y, wp.y)
			found = true
	if not found:
		return Rect2()
	var origin: Vector2 = z.global_position
	min_w.y = minf(min_w.y, origin.y - 2.0)
	max_w.y = maxf(max_w.y, origin.y + 6.0)
	var min_s := _pd_world_to_screen(night, min_w)
	var max_s := _pd_world_to_screen(night, max_w)
	return Rect2(min_s, max_s - min_s)


func _pd_qa_screen_aabb(night: Node, z: Node) -> Rect2:
	var doll = z.get("paper_doll")
	if doll == null or not doll.visible or not doll.has_method("visible_aabb_local"):
		return _pd_sprite_screen_aabb(night, z)
	var aabb: Rect2 = doll.visible_aabb_local()
	var min_s := Vector2(99999.0, 99999.0)
	var max_s := Vector2(-99999.0, -99999.0)
	for lp in [
		aabb.position,
		aabb.position + Vector2(aabb.size.x, 0.0),
		aabb.position + Vector2(0.0, aabb.size.y),
		aabb.end,
	]:
		var sp: Vector2 = _pd_world_to_screen(night, doll.to_global(lp))
		min_s.x = minf(min_s.x, sp.x)
		min_s.y = minf(min_s.y, sp.y)
		max_s.x = maxf(max_s.x, sp.x)
		max_s.y = maxf(max_s.y, sp.y)
	var origin: Vector2 = _pd_world_to_screen(night, z.global_position)
	min_s.y = minf(min_s.y, origin.y - 4.0)
	max_s.y = maxf(max_s.y, origin.y + 8.0)
	return Rect2(min_s, max_s - min_s)


func _pd_qa_init_scale(night: Node, z: Node) -> void:
	## Lock 2x gameplay scale from the idle figure so later prone frames
	## are not independently stretched to 300px tall.
	_qa_scale = 2.0
	var aabb := _pd_qa_screen_aabb(night, z)
	var origin: Vector2 = _pd_world_to_screen(night, z.global_position)
	_qa_ground_row = maxi(int(round((origin.y - aabb.position.y) * _qa_scale)), 40)
	_qa_frame_h = maxi(int(round(aabb.size.y * _qa_scale)) + 16, _qa_ground_row + 24)
	_qa_frame_h = maxi(_qa_frame_h, 280)
	print("QA scale=", _qa_scale, " frame_h=", _qa_frame_h, " ground_row=", _qa_ground_row)


func _pd_qa_tight_frame(img: Image, night: Node, z: Node) -> Image:
	if img == null or z == null:
		return img
	var aabb := _pd_qa_screen_aabb(night, z)
	var origin: Vector2 = _pd_world_to_screen(night, z.global_position)
	var x0 := clampi(int(floor(aabb.position.x)) - 6, 0, img.get_width() - 2)
	var y0 := clampi(int(floor(aabb.position.y)) - 6, 0, img.get_height() - 2)
	var x1 := clampi(int(ceil(aabb.end.x)) + 6, x0 + 2, img.get_width())
	var y1 := clampi(int(ceil(aabb.end.y)) + 6, y0 + 2, img.get_height())
	var region := img.get_region(Rect2i(x0, y0, x1 - x0, y1 - y0))
	var nw := maxi(int(round(float(region.get_width()) * _qa_scale)), 2)
	var nh := maxi(int(round(float(region.get_height()) * _qa_scale)), 2)
	region.resize(nw, nh, Image.INTERPOLATE_NEAREST)
	var canvas := Image.create(nw, _qa_frame_h, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.04, 0.03, 0.04, 1))
	var origin_in := (origin.y - float(y0)) * _qa_scale
	## Keep the ground line at _qa_ground_row even when the crop is taller
	## than the canvas: clip the sky, never slide the origin.
	var dest_y := _qa_ground_row - int(round(origin_in))
	var src_y := 0
	var blit_h := nh
	if dest_y < 0:
		src_y = -dest_y
		blit_h -= src_y
		dest_y = 0
	if dest_y + blit_h > _qa_frame_h:
		blit_h = _qa_frame_h - dest_y
	if blit_h > 0 and nw > 0:
		canvas.blit_rect(region, Rect2i(0, src_y, nw, blit_h), Vector2i(0, dest_y))
	return canvas


func _pd_qa_crop(night: Node, z: Node, _prone: bool) -> Image:
	## Tight AABB around the posed doll, including the ground line, then
	## nearest-scale so each frame is ~300px tall. Do not re-place — that
	## calls _sync_paper_doll and resets the clip.
	_pd_face_barricade(z)
	_pd_hide_bars(z)
	## Gibs sit at the origin and inflate the crawl/topple crop into a
	## disconnected-jeans read. Hide them for the posed clip sheets.
	for g in get_tree().get_nodes_in_group("zombie_leg_gibs"):
		if g is CanvasItem:
			(g as CanvasItem).visible = false
	var img := await _pd_grab()
	return _pd_qa_tight_frame(img, night, z)


func _pd_pixel_diff(a: Image, b: Image) -> int:
	if a == null or b == null:
		return 1 << 30
	if a.get_width() != b.get_width() or a.get_height() != b.get_height():
		return 1 << 29
	var n := 0
	var step := 2
	for yy in range(0, a.get_height(), step):
		for xx in range(0, a.get_width(), step):
			if a.get_pixel(xx, yy) != b.get_pixel(xx, yy):
				n += 1
	return n


func _pd_qa_sprite_sheet(night: Node, z: Node, anim: String, frames: int, filename: String) -> Dictionary:
	## Hand-drawn sheet clip. Same 2x scale and ground row as the rig sheets.
	_pd_use_sheet(z)
	_pd_freeze_zombie(z)
	var crops: Array = []
	var mag := 0
	var nframes := maxi(frames, 2)
	var count := 1
	if z.sprite and z.sprite.sprite_frames and z.sprite.sprite_frames.has_animation(anim):
		count = maxi(z.sprite.sprite_frames.get_frame_count(anim), 1)
	else:
		push_error("missing sheet anim " + anim)
	for i in range(nframes):
		var frame := i
		if count < nframes:
			frame = int(round(float(i) * float(count - 1) / float(nframes - 1)))
		frame = clampi(frame, 0, count - 1)
		z.sprite.play(anim)
		z.sprite.frame = frame
		z.sprite.pause()
		## Directional rows are already authored facing +X.
		z.sprite.flip_h = false
		await get_tree().process_frame
		_pd_aim_gameplay_cam(night, _pd_sprite_world_center(z))
		var crop := await _pd_qa_crop(night, z, false)
		if crop:
			var base := filename.get_basename()
			crop.save_png(out_dir.path_join("qa_frames/%s_%d.png" % [base, i]))
			print("saved ", out_dir.path_join("qa_frames/%s_%d.png" % [base, i]), " ", crop.get_width(), "x", crop.get_height(), " frame=", frame)
		mag += _pd_magenta_count(crop)
		crops.append(crop)
	_pd_stitch(crops, filename)
	return {
		"clip": anim,
		"file": filename,
		"gap": 0.0,
		"pair": "sheet",
		"magenta": mag,
		"intra": 0,
		"pass": mag == 0,
	}


func _pd_qa_landing_sheet(night: Node, z: Node, filename: String) -> Dictionary:
	## Last third of the rig topple, then the first three #63 crawl frames.
	var crops: Array = []
	var mag := 0
	var doll = z.get("paper_doll")
	var fall_u := [0.55, 0.78, 1.0]
	for i in range(fall_u.size()):
		_pd_use_rig(z)
		if doll:
			doll.pose_at("fall_down", float(fall_u[i]))
			doll._hide_detached_parts()
		_pd_aim_doll(night, z)
		var crop := await _pd_qa_crop(night, z, true)
		if crop:
			crop.save_png(out_dir.path_join("qa_frames/qa_landing_%d.png" % i))
		mag += _pd_magenta_count(crop)
		crops.append(crop)
	_pd_use_sheet(z)
	_pd_freeze_zombie(z)
	for j in range(3):
		if z.sprite and z.sprite.sprite_frames and z.sprite.sprite_frames.has_animation("crawl_right"):
			z.sprite.animation = "crawl_right"
			z.sprite.frame = mini(j, z.sprite.sprite_frames.get_frame_count("crawl_right") - 1)
			z.sprite.pause()
		await get_tree().process_frame
		_pd_aim_gameplay_cam(night, _pd_sprite_world_center(z))
		var crop2 := await _pd_qa_crop(night, z, true)
		if crop2:
			crop2.save_png(out_dir.path_join("qa_frames/qa_landing_%d.png" % (j + 3)))
		mag += _pd_magenta_count(crop2)
		crops.append(crop2)
	_pd_stitch(crops, filename)
	return {
		"clip": "landing",
		"file": filename,
		"gap": 0.0,
		"pair": "handoff",
		"magenta": mag,
		"intra": 0,
		"pass": mag == 0,
	}


func _pd_qa_sheet(night: Node, z: Node, clip: String, frames: int, filename: String, prone: bool) -> Dictionary:
	var doll = z.get("paper_doll")
	var crops: Array = []
	var max_gap := 0.0
	var worst_pair := ""
	var mag := 0
	var nframes := maxi(frames, 2)
	var intra := 0
	_pd_use_rig(z)
	_pd_gameplay_cam(night)
	for i in range(nframes):
		## Looping clips: skip u=1 (same pose as u=0). One-shots include the end.
		## Crawl samples are offset so we hit each plant/pull peak, not the
		## both-arms-hanging midpoint at u=0 and u=0.5.
		var looping := clip in ["idle", "walk", "crawl", "one_leg"]
		var u: float
		if clip == "crawl":
			var crawl_u := [0.10, 0.22, 0.32, 0.58, 0.72, 0.88]
			u = float(crawl_u[mini(i, crawl_u.size() - 1)])
		elif looping:
			u = float(i) / float(nframes)
		else:
			u = float(i) / float(nframes - 1)
		if doll:
			doll.pose_at(clip, u)
			_pd_freeze_zombie(z)
			if doll.has_method("_hide_detached_parts"):
				doll._hide_detached_parts()
			var hip: Node2D = doll.get_node_or_null("Hip")
			if hip and (i == 0 or i == nframes - 1 or clip in ["crawl", "crawl_attack", "fall_down", "one_leg", "death"]):
				print(
					"QA ", clip, " u=", snapped(u, 0.01),
					" hip=", hip.position, " rot=", snapped(hip.rotation, 0.01),
					" near_vis=", doll.get_node_or_null("Hip/ThighNear") != null and (doll.get_node_or_null("Hip/ThighNear") as CanvasItem).visible,
					" far_vis=", doll.get_node_or_null("Hip/ThighFar") != null and (doll.get_node_or_null("Hip/ThighFar") as CanvasItem).visible,
					" stumpN=", doll.get_node_or_null("Hip/StumpNear") != null and (doll.get_node_or_null("Hip/StumpNear") as CanvasItem).visible
				)
			var w: Dictionary = doll.worst_joint_gap()
			var gap := float(w.get("gap", 0.0))
			if gap >= max_gap:
				max_gap = gap
				worst_pair = str(w.get("pair", ""))
		if prone or clip == "fall_down":
			_pd_aim_doll(night, z)
		var crop := await _pd_qa_crop(night, z, prone)
		mag += _pd_magenta_count(crop)
		if i > 0:
			intra = maxi(intra, _pd_pixel_diff(crops[i - 1], crop))
		_pd_save_img(crop, "qa_frames/%s_%d.png" % [filename.get_basename(), i])
		crops.append(crop)
	_pd_stitch(crops, filename)
	return {
		"clip": clip,
		"file": filename,
		"gap": max_gap,
		"pair": worst_pair,
		"magenta": mag,
		"intra": intra,
		"pass": max_gap <= 6.0 and mag == 0,
	}


func _shot_paper_doll_qa_contact_sheets() -> void:
	var pack := _pd_night()
	var night: Node = pack["night"]
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_night_chrome(night)
	var lane := 3
	var y: float = BarricadeSystem.section_center_y(lane)
	var zx: float = BarricadeSystem.BARRICADE_X - 180.0
	var player: Node = _pd_player(night)
	var z: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	_pd_place(player, BarricadeSystem.DEFENSE_SPAWN_X, y)
	if player:
		player.visible = false
	_pd_place(z, zx, y)
	_pd_hide_bars(z)
	_pd_gameplay_cam(night)
	_pd_face_barricade(z)
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("qa_frames"))
	## Scale lock comes from the hand-drawn walk, which is what gameplay shows
	## while the zombie is intact.
	_pd_use_sheet(z)
	_pd_freeze_zombie(z)
	if z.sprite and z.sprite.sprite_frames:
		z.sprite.animation = "walk_right"
		z.sprite.frame = 0
		z.sprite.pause()
	_pd_qa_init_scale(night, z)

	var reports: Array = []
	reports.append(await _pd_qa_sprite_sheet(night, z, "walk_right", 6, "qa_walk.png"))

	## Detach: paper-doll only for the topple. Then the sheet crawl takes over.
	if z.get("paper_doll"):
		var gib_n = z.paper_doll.detach_part("leg_near", Vector2(-90, -30), 2.4, y + 2.0)
		print("DETACH near gib=", gib_n != null, " detached=", z.paper_doll.detached)
		z.paper_doll._hide_detached_parts()
	for g in get_tree().get_nodes_in_group("zombie_leg_gibs"):
		g.set_process(false)
		g.ground_y = y + 2.0
		if g.has_method("_rest_on_ground"):
			g._rest_on_ground()
	reports.append(await _pd_qa_sheet(night, z, "fall_down", 6, "qa_topple_near.png", true))
	reports.append(await _pd_qa_landing_sheet(night, z, "qa_landing.png"))
	reports.append(await _pd_qa_sprite_sheet(night, z, "crawl_right", 6, "qa_crawl.png"))
	reports.append(await _pd_qa_sprite_sheet(night, z, "crawl_attack_right", 6, "qa_crawl_attack.png"))

	z.queue_free()
	for g2 in get_tree().get_nodes_in_group("zombie_leg_gibs"):
		g2.queue_free()
	await get_tree().process_frame

	## Far-leg (away from camera) removed: the other one-leg topple.
	var z2: Node = night.spawn_test_zombie("standard", lane)
	await get_tree().process_frame
	_pd_place(z2, zx, y)
	_pd_hide_bars(z2)
	_pd_face_barricade(z2)
	if z2.get("paper_doll"):
		z2.paper_doll.detach_part("leg_far", Vector2(-90, -30), 2.4, y + 2.0)
		z2.paper_doll._hide_detached_parts()
	for g3 in get_tree().get_nodes_in_group("zombie_leg_gibs"):
		g3.set_process(false)
		g3.ground_y = y + 2.0
		if g3.has_method("_rest_on_ground"):
			g3._rest_on_ground()
	reports.append(await _pd_qa_sheet(night, z2, "one_leg", 6, "qa_one_leg_far.png", false))
	reports.append(await _pd_qa_sheet(night, z2, "fall_down", 6, "qa_topple_far.png", true))

	var lines: PackedStringArray = PackedStringArray()
	lines.append("Paper-doll QA checklist (uniform 2x gameplay crops)")
	lines.append("Joint gap limit: 6px local. Magenta pixels must be 0. Sheets must not be byte-identical.")
	lines.append("")
	var images: Dictionary = {}
	for r in reports:
		var d: Dictionary = r
		var fpath := out_dir.path_join(str(d.get("file", "")))
		var img := Image.new()
		if img.load(fpath) == OK:
			images[str(d.get("file", ""))] = img
		var dup := ""
		for other_name in images.keys():
			if other_name == str(d.get("file", "")):
				continue
			var other: Image = images[other_name]
			if img.get_data() == other.get_data():
				dup = other_name
				break
		var status := "PASS" if bool(d.get("pass", false)) and dup == "" else "FAIL"
		if dup != "":
			status = "FAIL"
		lines.append(
			"%s  %s  gap=%.2f (%s)  magenta=%s  intra=%s  dup=%s  file=%s" % [
				status,
				str(d.get("clip", "")),
				float(d.get("gap", 0.0)),
				str(d.get("pair", "")),
				str(d.get("magenta", 0)),
				str(d.get("intra", 0)),
				dup if dup != "" else "-",
				str(d.get("file", "")),
			]
		)
	var report := "\n".join(lines) + "\n"
	var rf := FileAccess.open(out_dir.path_join("qa_checklist.txt"), FileAccess.WRITE)
	if rf:
		rf.store_string(report)
		rf.close()
	print(report)
	night.queue_free()
	await get_tree().process_frame

