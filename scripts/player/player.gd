extends CharacterBody2D

const SPEED := 165.0
const GRAVITY := 980.0

@export var peer_id: int = 1
@export var character_id: String = "convict"

var facing: float = 1.0
var aim_angle: float = 0.0
var fire_cooldown: float = 0.0
var reload_left: float = 0.0
var muzzle_flash: float = 0.0
var walk_frame: float = 0.0
var last_sync: float = 0.0

@onready var sprite: Sprite2D = $Sprite
@onready var muzzle: Marker2D = $Muzzle
@onready var flash: Sprite2D = $Muzzle/Flash
@onready var name_label: Label = $NameLabel
@onready var hp_bar: ColorRect = $HpBar


func _enter_tree() -> void:
	peer_id = int(str(name))
	if peer_id <= 0:
		peer_id = 1
	if multiplayer.has_multiplayer_peer():
		set_multiplayer_authority(peer_id)


func _ready() -> void:
	if Net.players.has(peer_id):
		character_id = str(Net.players[peer_id].get("character", character_id))
	GameState.ensure_player(peer_id, character_id)
	_refresh_sprite()
	name_label.text = Catalog.get_character(character_id).display_name if Catalog.get_character(character_id) else character_id
	if character_id == "big_mike":
		name_label.add_theme_color_override("font_color", Color(0.78, 0.22, 0.18))
	else:
		name_label.add_theme_color_override("font_color", Color(0.82, 0.55, 0.32))
	collision_layer = 2
	collision_mask = 1
	add_to_group("players")
	if flash:
		flash.visible = false
		if flash.texture == null:
			flash.texture = SpriteFactory.muzzle_texture()
		flash.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _is_local_authority() -> bool:
	if not multiplayer.has_multiplayer_peer():
		return true
	return is_multiplayer_authority()


func _physics_process(delta: float) -> void:
	if not _is_local_authority():
		_update_hp_bar()
		_refresh_sprite()
		return
	var rt: Dictionary = GameState.ensure_player(peer_id, character_id)
	if rt.get("downed", false):
		velocity.x = 0
		move_and_slide()
		_update_hp_bar()
		_refresh_sprite()
		return
	var loc: LocationData = Catalog.get_location(GameState.location_id)
	var min_x: float = loc.player_min_x if loc else 70.0
	var max_x: float = loc.player_max_x if loc else 500.0
	if GameState.any_barricade_standing() == false:
		max_x = loc.breach_max_x if loc else 1180.0
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	var dir := 0.0
	if Input.is_action_pressed("move_left"):
		dir -= 1.0
	if Input.is_action_pressed("move_right"):
		dir += 1.0
	velocity.x = dir * SPEED
	if dir != 0.0:
		facing = sign(dir)
		walk_frame += delta * 8.0
		_refresh_sprite()
	move_and_slide()
	global_position.x = clampf(global_position.x, min_x, max_x)
	var mouse := get_global_mouse_position()
	aim_angle = (mouse - muzzle.global_position).angle()
	muzzle.rotation = aim_angle
	fire_cooldown = max(0.0, fire_cooldown - delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			GameState.try_reload(peer_id)
	if Input.is_action_pressed("fire") and fire_cooldown <= 0.0 and reload_left <= 0.0:
		_try_shoot()
	if Input.is_action_just_pressed("reload"):
		_start_reload()
	if Input.is_action_just_pressed("weapon_next"):
		_cycle_weapon(1)
	if Input.is_action_just_pressed("weapon_prev"):
		_cycle_weapon(-1)
	for i in range(6):
		if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
			var ids := ["pistol", "revolver", "hunting_rifle", "shotgun", "assault_rifle", "baseball_bat"]
			GameState.equip_weapon(peer_id, ids[i])
	if muzzle_flash > 0.0:
		muzzle_flash -= delta
		if flash:
			flash.visible = muzzle_flash > 0.0
	_update_hp_bar()
	_refresh_sprite()
	last_sync += delta
	if last_sync >= 0.05:
		last_sync = 0.0
		if multiplayer.has_multiplayer_peer():
			rpc("_sync_pose", global_position, facing, aim_angle, walk_frame)


func _try_shoot() -> void:
	var res: Dictionary = GameState.try_fire(peer_id)
	if not res.get("ok", false):
		if str(res.get("reason", "")) == "empty":
			_start_reload()
		return
	var w: WeaponData = Catalog.get_weapon(str(res.weapon))
	fire_cooldown = w.fire_interval()
	muzzle_flash = 0.08
	if flash:
		flash.visible = true
		flash.modulate = w.tracer_color
	AudioDirector.play_weapon(w.id)
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "server_fire", aim_angle, w.id)
	else:
		_resolve_shots(aim_angle, w)


func _start_reload() -> void:
	var rt := GameState.ensure_player(peer_id)
	var w: WeaponData = Catalog.get_weapon(rt.weapon)
	if w == null or w.is_melee:
		return
	reload_left = w.reload_seconds
	AudioDirector.play("reload")


func _cycle_weapon(dir: int) -> void:
	var owned: Array = GameState.unlocked_weapons
	if owned.is_empty():
		return
	var rt := GameState.ensure_player(peer_id)
	var idx := owned.find(rt.weapon)
	idx = (idx + dir + owned.size()) % owned.size()
	GameState.equip_weapon(peer_id, str(owned[idx]))


@rpc("any_peer", "call_remote", "reliable")
func server_fire(angle: float, weapon_id: String) -> void:
	if not multiplayer.is_server():
		return
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	if w == null:
		return
	_resolve_shots(angle, w)


func _resolve_shots(angle: float, w: WeaponData) -> void:
	var origin := muzzle.global_position
	var pellets := w.pellet_count
	for i in range(pellets):
		var spread := deg_to_rad(w.spread_degrees) * (randf() * 2.0 - 1.0)
		var dir := Vector2.from_angle(angle + spread)
		if w.is_melee:
			_melee(origin, dir, w)
		else:
			_hitscan(origin, dir, w)


func _hitscan(origin: Vector2, dir: Vector2, w: WeaponData) -> void:
	var space := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(origin, origin + dir * w.max_range)
	query.collision_mask = 32 + 16 + 8 + 4
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.exclude = [self]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_spawn_tracer(origin, origin + dir * 420.0, w.tracer_color, false)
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
	if zombie and zombie.has_method("take_hit"):
		zombie.take_hit(w, zone, peer_id)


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
	line.width = 1.6
	line.default_color = color
	line.add_point(from)
	line.add_point(to)
	line.z_index = 40
	get_tree().current_scene.add_child(line)
	var t := get_tree().create_timer(0.06)
	t.timeout.connect(line.queue_free)


@rpc("unreliable", "any_peer", "call_remote")
func _sync_pose(pos: Vector2, face: float, aim: float, frame: float) -> void:
	if is_multiplayer_authority():
		return
	global_position = pos
	facing = face
	aim_angle = aim
	walk_frame = frame
	_refresh_sprite()


func _refresh_sprite() -> void:
	if sprite:
		var row := 1
		var p: Dictionary = GameState.player_runtime.get(peer_id, {})
		if p.get("downed", false):
			row = 3
		elif _is_local_authority() and absf(velocity.x) < 8.0:
			row = 0
		sprite.texture = SpriteFactory.character_texture(character_id, int(walk_frame) % 4, row)
		sprite.flip_h = facing < 0.0
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var weapon_spr: Sprite2D = get_node_or_null("Muzzle/Weapon") as Sprite2D
	if weapon_spr:
		var rt: Dictionary = GameState.player_runtime.get(peer_id, {})
		weapon_spr.texture = SpriteFactory.weapon_texture(str(rt.get("weapon", "pistol")))
		weapon_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _update_hp_bar() -> void:
	var p: Dictionary = GameState.player_runtime.get(peer_id, {})
	var hp: float = float(p.get("hp", 100.0))
	hp_bar.size.x = 32.0 * hp / 100.0
	hp_bar.color = Color(0.55, 0.12, 0.1) if hp < 35.0 else Color(0.28, 0.55, 0.22)
	modulate = Color(0.5, 0.5, 0.55, 0.7) if p.get("downed", false) else Color.WHITE
