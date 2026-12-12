extends CharacterBody2D

@export var peer_id: int = 1
@export var character_id: String = "convict"

var facing: float = -1.0
var aim_angle: float = PI
var fire_cooldown: float = 0.0
var reload_left: float = 0.0
var muzzle_flash: float = 0.0
var walk_frame: float = 0.0
var last_sync: float = 0.0
var fire_buffer: float = 0.0
var stamina: float = MovementFeel.STAMINA_MAX
var exhausted: bool = false
var sprinting: bool = false
var recoil_kick: float = 0.0
var remote_target: Vector2 = Vector2.ZERO
var has_remote_pose: bool = false
var auto_fire: bool = false
var auto_fire_target: Node2D = null
var shots_fired: int = 0
## When finite, aim uses this world point instead of the OS mouse (unit tests).
var test_aim_point: Vector2 = Vector2.INF

@onready var sprite: Sprite2D = $Sprite
@onready var muzzle: Marker2D = $Muzzle
@onready var weapon_sprite: Sprite2D = $Muzzle/WeaponSprite
@onready var flash: Sprite2D = $Muzzle/WeaponSprite/Flash
@onready var name_label: Label = $NameLabel
@onready var hp_bar: ColorRect = $HpBar
var _weapon_visual_id: String = ""


func _enter_tree() -> void:
	peer_id = int(str(name))
	if peer_id <= 0:
		peer_id = 1
	if Net.has_peer(self):
		set_multiplayer_authority(peer_id)


func _ready() -> void:
	if Net.players.has(peer_id):
		character_id = str(Net.players[peer_id].get("character", character_id))
	GameState.ensure_player(peer_id, character_id)
	_refresh_sprite()
	name_label.text = Catalog.get_character(character_id).display_name if Catalog.get_character(character_id) else character_id
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.0
	motion_mode = MOTION_MODE_FLOATING
	add_to_group("players")
	_ensure_weapon_nodes()
	if flash:
		flash.visible = false
		flash.texture = SpriteFactory.muzzle_flash_texture()
	refresh_weapon_visual()
	remote_target = global_position


func _exit_tree() -> void:
	set_physics_process(false)
	set_process(false)


func _is_local_authority() -> bool:
	if not is_inside_tree() or not Net.has_peer(self):
		return true
	return is_multiplayer_authority()


func is_auto_fire() -> bool:
	return auto_fire


func set_auto_fire(on: bool) -> void:
	auto_fire = on
	if not on:
		auto_fire_target = null


func toggle_auto_fire() -> bool:
	set_auto_fire(not auto_fire)
	return auto_fire


func request_reload() -> bool:
	return _start_reload()


func is_reloading() -> bool:
	return reload_left > 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not is_inside_tree() or not _is_local_authority():
		return
	if event.is_action_pressed("fire"):
		if _hud_blocks_shot():
			return
		fire_buffer = ShootingFeel.FIRE_BUFFER
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("reload") or _is_reload_key(event):
		if _hud_blocks_shot() and not (event is InputEventKey):
			return
		request_reload()
		get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion:
		_aim_from_mouse()


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	if _is_local_authority():
		_aim_from_mouse()
		recoil_kick = ShootingFeel.recover_kick(recoil_kick, delta)
		if muzzle_flash > 0.0:
			muzzle_flash = maxf(0.0, muzzle_flash - delta)
		_orient_weapon()
	else:
		recoil_kick = ShootingFeel.recover_kick(recoil_kick, delta)
		if muzzle_flash > 0.0:
			muzzle_flash = maxf(0.0, muzzle_flash - delta)
		if has_remote_pose:
			var t := 1.0 - exp(-18.0 * delta)
			global_position = global_position.lerp(remote_target, t)
			if muzzle:
				muzzle.rotation = lerp_angle(muzzle.rotation, aim_angle, 1.0 - exp(-28.0 * delta))
		_refresh_sprite()
		_orient_weapon()
		_update_hp_bar()


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	if not _is_local_authority():
		return
	var rt: Dictionary = GameState.ensure_player(peer_id, character_id)
	if rt.get("downed", false):
		velocity = MovementFeel.apply_planar(velocity, Vector2.ZERO, false, delta)
		move_and_slide()
		_update_hp_bar()
		return
	var loc: LocationData = Catalog.get_location(GameState.location_id)
	var min_x: float = loc.player_min_x if loc else BarricadeSystem.DEFENSE_MIN_X
	var max_x: float = loc.player_max_x if loc else BarricadeSystem.DEFENSE_MAX_X
	var min_y: float = loc.player_min_y if loc else BarricadeSystem.PLAYABLE_TOP + 8.0
	var max_y: float = loc.player_max_y if loc else BarricadeSystem.PLAYABLE_BOTTOM - 16.0
	if GameState.any_barricade_standing() == false:
		min_x = loc.breach_min_x if loc else BarricadeSystem.ZOMBIE_SPAWN_X
		max_x = loc.breach_max_x if loc else BarricadeSystem.DEFENSE_MAX_X
	var wish := Vector2.ZERO
	if Input.is_action_pressed("move_left"):
		wish.x -= 1.0
	if Input.is_action_pressed("move_right"):
		wish.x += 1.0
	if Input.is_action_pressed("move_up"):
		wish.y -= 1.0
	if Input.is_action_pressed("move_down"):
		wish.y += 1.0
	var stam := MovementFeel.tick_stamina(
		stamina,
		Input.is_action_pressed("sprint"),
		wish != Vector2.ZERO,
		exhausted,
		delta
	)
	stamina = float(stam.stamina)
	exhausted = bool(stam.exhausted)
	sprinting = bool(stam.sprinting)
	velocity = MovementFeel.apply_planar(velocity, wish, sprinting, delta)
	if wish.x != 0.0:
		facing = signf(wish.x)
	walk_frame += MovementFeel.walk_frame_delta(velocity.length(), delta)
	_refresh_sprite()
	move_and_slide()
	global_position.x = clampf(global_position.x, min_x, max_x)
	global_position.y = clampf(global_position.y, min_y, max_y)
	if muzzle:
		muzzle.rotation = aim_angle
	_orient_weapon()
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()
	rt = GameState.ensure_player(peer_id, character_id)
	var w: WeaponData = Catalog.get_weapon(str(rt.get("weapon", "pistol")))
	var automatic := ShootingFeel.is_automatic(w)
	var hud_block := _hud_blocks_shot()
	var just_pressed := (not hud_block) and Input.is_action_just_pressed("fire")
	var holding := (not hud_block) and Input.is_action_pressed("fire")
	var mag_ready := w == null or w.is_melee or int(rt.get("mag", 0)) > 0
	var auto_hold := auto_fire and mag_ready and reload_left <= 0.0
	fire_buffer = ShootingFeel.tick_buffer(
		fire_buffer,
		just_pressed,
		holding or auto_hold,
		automatic or auto_hold,
		delta
	)
	if ShootingFeel.wants_shot(fire_buffer, fire_cooldown, reload_left > 0.0, false):
		if _try_shoot():
			fire_buffer = 0.0
	_maybe_auto_reload()
	if Input.is_action_just_pressed("reload"):
		_start_reload()
	if Input.is_action_just_pressed("weapon_next"):
		cycle_weapon(1)
	if Input.is_action_just_pressed("weapon_prev"):
		cycle_weapon(-1)
	for i in range(6):
		if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
			select_loadout_slot(i + 1)
	_update_hp_bar()
	last_sync += delta
	if last_sync >= 0.033:
		last_sync = 0.0
		if Net.has_peer(self):
			rpc("_sync_pose", global_position, facing, aim_angle, walk_frame)


func _cursor_world_pos() -> Vector2:
	if test_aim_point.is_finite():
		return test_aim_point
	return get_global_mouse_position()


func _aim_from_mouse() -> void:
	if muzzle == null:
		return
	var desired := ShootingFeel.mouse_aim(muzzle.global_position, _cursor_world_pos())
	var dt := maxf(get_process_delta_time(), 0.008)
	aim_angle = ShootingFeel.track_aim(aim_angle, desired, dt)
	facing = ShootingFeel.aim_facing(aim_angle)


func _try_shoot() -> bool:
	if not is_inside_tree():
		return false
	if muzzle:
		aim_angle = ShootingFeel.mouse_aim(muzzle.global_position, _cursor_world_pos())
		facing = ShootingFeel.aim_facing(aim_angle)
		muzzle.rotation = aim_angle
	var res: Dictionary = GameState.try_fire(peer_id)
	if not res.get("ok", false):
		_maybe_auto_reload()
		return false
	var w: WeaponData = Catalog.get_weapon(str(res.weapon))
	if w == null:
		return false
	fire_cooldown = ShootingFeel.fire_interval(w)
	muzzle_flash = ShootingFeel.MUZZLE_FLASH
	recoil_kick = ShootingFeel.kick_pixels(w)
	aim_angle = ShootingFeel.apply_recoil(aim_angle, ShootingFeel.recoil_degrees(w), facing)
	shots_fired += 1
	_orient_weapon()
	if flash:
		flash.visible = true
		flash.modulate = w.tracer_color
		flash.scale = Vector2(w.muzzle_size, w.muzzle_size * 0.55)
	AudioDirector.play_weapon(w.id)
	var origin := barrel_tip_global()
	if Net.is_server(self):
		GameState._sync_players()
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "server_fire", aim_angle, w.id)
		_local_shot_fx(origin, aim_angle, w)
	else:
		_resolve_shots(aim_angle, w)
	if Net.has_peer(self):
		rpc("_rpc_shot_fx", origin, aim_angle, w.id)
	_maybe_auto_reload()
	return true


func _maybe_auto_reload() -> void:
	if reload_left > 0.0:
		return
	var rt := GameState.ensure_player(peer_id)
	var w: WeaponData = Catalog.get_weapon(str(rt.get("weapon", "pistol")))
	if w == null or w.is_melee:
		return
	if int(rt.get("mag", 0)) > 0:
		return
	_start_reload()


func _finish_reload() -> void:
	GameState.try_reload(peer_id)
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "server_reload")


func _start_reload() -> bool:
	var rt := GameState.ensure_player(peer_id)
	var w: WeaponData = Catalog.get_weapon(rt.weapon)
	if w == null or w.is_melee:
		return false
	if reload_left > 0.0:
		return false
	if int(rt.get("mag", 0)) >= w.mag_size:
		return false
	reload_left = w.reload_seconds
	AudioDirector.play("reload")
	return true


func _is_reload_key(event: InputEvent) -> bool:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return false
	var k: InputEventKey = event
	return k.physical_keycode == KEY_R or k.keycode == KEY_R


func _hud_blocks_shot() -> bool:
	var hovered := get_viewport().gui_get_hovered_control() if get_viewport() else null
	var n: Node = hovered
	while n:
		if n is BaseButton:
			return true
		n = n.get_parent()
	return false


func _target_aim_point(zombie: Node) -> Vector2:
	if zombie == null or not is_instance_valid(zombie):
		return global_position
	var body_n := zombie.get_node_or_null("Body")
	if body_n is Node2D:
		return (body_n as Node2D).global_position
	if zombie is Node2D:
		return (zombie as Node2D).global_position + Vector2(0, -40.0)
	return global_position


func equipped_weapon_id() -> String:
	var rt: Dictionary = GameState.player_runtime.get(peer_id, {})
	return str(rt.get("weapon", "pistol"))


func is_weapon_aiming_left() -> bool:
	return ShootingFeel.aiming_left(aim_angle)


func barrel_tip_global() -> Vector2:
	if flash and is_instance_valid(flash):
		return flash.global_position
	if muzzle:
		return muzzle.global_position + Vector2.from_angle(aim_angle) * SpriteFactory.weapon_barrel_length(equipped_weapon_id())
	return global_position


func select_loadout_slot(slot: int) -> bool:
	var ids := Catalog.hotkey_weapon_ids()
	if slot < 1 or slot > ids.size():
		return false
	var ok := GameState.equip_weapon(peer_id, str(ids[slot - 1]))
	if ok:
		refresh_weapon_visual()
	return ok


func cycle_weapon(dir: int) -> String:
	var owned: Array = GameState.unlocked_weapons
	if owned.is_empty():
		return equipped_weapon_id()
	var rt := GameState.ensure_player(peer_id)
	var idx := owned.find(rt.weapon)
	idx = (idx + dir + owned.size()) % owned.size()
	GameState.equip_weapon(peer_id, str(owned[idx]))
	refresh_weapon_visual()
	return equipped_weapon_id()


func _cycle_weapon(dir: int) -> void:
	cycle_weapon(dir)


func refresh_weapon_visual() -> void:
	_ensure_weapon_nodes()
	var wid := equipped_weapon_id()
	_weapon_visual_id = wid
	if weapon_sprite:
		weapon_sprite.texture = SpriteFactory.weapon_texture(wid)
		weapon_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if flash and flash.texture == null:
		flash.texture = SpriteFactory.muzzle_flash_texture()
	_orient_weapon()


func _ensure_weapon_nodes() -> void:
	if muzzle == null:
		muzzle = get_node_or_null("Muzzle")
	if muzzle == null:
		return
	if weapon_sprite == null:
		weapon_sprite = muzzle.get_node_or_null("WeaponSprite")
	if weapon_sprite == null:
		weapon_sprite = Sprite2D.new()
		weapon_sprite.name = "WeaponSprite"
		weapon_sprite.centered = true
		weapon_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		muzzle.add_child(weapon_sprite)
	if flash == null:
		flash = weapon_sprite.get_node_or_null("Flash")
		if flash == null:
			flash = muzzle.get_node_or_null("Flash")
	if flash == null:
		flash = Sprite2D.new()
		flash.name = "Flash"
		flash.centered = true
		weapon_sprite.add_child(flash)
	elif flash.get_parent() != weapon_sprite:
		flash.reparent(weapon_sprite)


func _orient_weapon() -> void:
	_ensure_weapon_nodes()
	var wid := equipped_weapon_id()
	if wid != _weapon_visual_id:
		_weapon_visual_id = wid
		if weapon_sprite:
			weapon_sprite.texture = SpriteFactory.weapon_texture(wid)
	var spec := SpriteFactory.weapon_spec(wid)
	var grip: Vector2 = spec["grip"]
	var tip: Vector2 = spec["barrel_tip"]
	var sz: Vector2i = spec["size"]
	var left := ShootingFeel.aiming_left(aim_angle)
	var aim_face := ShootingFeel.aim_facing(aim_angle)
	if muzzle:
		muzzle.rotation = aim_angle
		muzzle.position = Vector2(aim_face * 18.0, -38.0)
	if weapon_sprite:
		weapon_sprite.centered = true
		weapon_sprite.offset = Vector2(float(sz.x) * 0.5, float(sz.y) * 0.5) - grip
		weapon_sprite.position = Vector2(-recoil_kick, 0.0)
		weapon_sprite.scale = Vector2(1.0, -1.0 if left else 1.0)
		weapon_sprite.flip_h = false
		weapon_sprite.flip_v = false
	if flash:
		flash.position = tip - grip
		flash.visible = muzzle_flash > 0.0
		flash.centered = true


@rpc("any_peer", "call_remote", "reliable")
func server_fire(angle: float, weapon_id: String) -> void:
	if not Net.is_server(self):
		return
	var mp := Net.api(self)
	var sender := mp.get_remote_sender_id() if mp else 0
	if sender != 0 and sender != peer_id:
		return
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	if w == null:
		return
	# Host copy of ammo: consume once on the authority so mag stays synced.
	if sender != 0:
		GameState.try_fire(peer_id)
		GameState._sync_players()
	_resolve_shots(angle, w)


@rpc("any_peer", "call_remote", "reliable")
func server_reload() -> void:
	if not Net.is_server(self):
		return
	var mp := Net.api(self)
	var sender := mp.get_remote_sender_id() if mp else 0
	if sender != 0 and sender != peer_id:
		return
	GameState.try_reload(peer_id)
	GameState._sync_players()


func _resolve_shots(angle: float, w: WeaponData) -> void:
	var origin := barrel_tip_global()
	var pellets := w.pellet_count
	for i in range(pellets):
		var spread := deg_to_rad(w.spread_degrees) * (randf() * 2.0 - 1.0)
		var dir := Vector2.from_angle(angle + spread)
		if w.is_melee:
			_melee(origin, dir, w)
		else:
			_hitscan(origin, dir, w)


func _local_shot_fx(origin: Vector2, angle: float, w: WeaponData) -> void:
	if w.is_melee:
		return
	var dir := Vector2.from_angle(angle)
	_spawn_tracer(origin, origin + dir * minf(w.max_range, 420.0), w.tracer_color, false)


func _hitscan(origin: Vector2, dir: Vector2, w: WeaponData) -> void:
	var space := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(origin, origin + dir * w.max_range)
	query.collision_mask = 32 + 16 + 8 + 4
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.exclude = [self]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_spawn_tracer(origin, origin + dir * minf(w.max_range, 420.0), w.tracer_color, false)
		return
	var collider = hit.collider
	var zone := "body"
	if collider and collider.has_meta("hit_zone"):
		zone = str(collider.get_meta("hit_zone"))
	elif collider and str(collider.name).to_lower().contains("head"):
		zone = "head"
	_spawn_tracer(origin, hit.position, w.tracer_color, true)
	var zombie = collider
	while zombie and not zombie.is_in_group("zombies"):
		zombie = zombie.get_parent()
	if zombie and zombie.has_method("hit_zone_at") and str(zombie.hit_zone_at(hit.position)) == "head":
		zone = "head"
	if zombie and zombie.has_method("take_hit"):
		zombie.take_hit(w, zone, peer_id, dir)


func _melee(origin: Vector2, dir: Vector2, w: WeaponData) -> void:
	var space := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(origin, origin + dir * w.melee_range)
	query.collision_mask = 4 + 16 + 32
	query.exclude = [self]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var zombie = hit.collider
	while zombie and not zombie.is_in_group("zombies"):
		zombie = zombie.get_parent()
	if zombie and zombie.has_method("take_hit"):
		zombie.take_hit(w, "body", peer_id)


func _spawn_tracer(from: Vector2, to: Vector2, color: Color, _hit: bool) -> void:
	var line := Line2D.new()
	line.width = 2.1 if _hit else 1.6
	line.default_color = color
	line.add_point(from)
	line.add_point(to)
	line.z_index = 40
	get_tree().current_scene.add_child(line)
	var t := get_tree().create_timer(ShootingFeel.TRACER_LIFE)
	t.timeout.connect(line.queue_free)


@rpc("unreliable", "any_peer", "call_remote")
func _rpc_shot_fx(origin: Vector2, angle: float, weapon_id: String) -> void:
	if not is_inside_tree() or _is_local_authority():
		return
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	var color := w.tracer_color if w else Color(1.0, 0.82, 0.35, 0.85)
	muzzle_flash = ShootingFeel.MUZZLE_FLASH
	recoil_kick = ShootingFeel.kick_pixels(w) if w else recoil_kick
	aim_angle = angle
	refresh_weapon_visual()
	if flash:
		flash.visible = true
		flash.modulate = color
		if w:
			flash.scale = Vector2(w.muzzle_size, w.muzzle_size * 0.55)
	if w and not w.is_melee:
		var reach := minf(w.max_range, 420.0)
		if "projectile_speed" in w:
			reach = minf(w.max_range, maxf(360.0, float(w.projectile_speed) * 0.22))
		_spawn_tracer(origin, origin + Vector2.from_angle(angle) * reach, color, false)
	if w:
		AudioDirector.play_weapon(w.id)


@rpc("unreliable", "any_peer", "call_remote")
func _sync_pose(pos: Vector2, face: float, aim: float, frame: float) -> void:
	if not is_inside_tree():
		return
	if Net.has_peer(self) and is_multiplayer_authority():
		return
	remote_target = pos
	has_remote_pose = true
	facing = face
	aim_angle = aim
	walk_frame = frame
	_refresh_sprite()
	_orient_weapon()
	if global_position.distance_to(pos) > 80.0:
		global_position = pos


func _refresh_sprite() -> void:
	if sprite:
		sprite.texture = SpriteFactory.character_texture(character_id, int(walk_frame) % 4)
		sprite.flip_h = facing < 0.0
	refresh_weapon_visual()


func _update_hp_bar() -> void:
	var p: Dictionary = GameState.player_runtime.get(peer_id, {})
	var hp: float = float(p.get("hp", 100.0))
	hp_bar.size.x = 32.0 * hp / 100.0
	hp_bar.color = Color(0.55, 0.12, 0.1) if hp < 35.0 else Color(0.28, 0.55, 0.22)
	modulate = Color(0.5, 0.5, 0.55, 0.7) if p.get("downed", false) else Color.WHITE
