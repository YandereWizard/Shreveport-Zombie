extends CharacterBody2D

@export var type_id: String = "standard"
@export var lane: int = 0
@export var target_barricade: String = "front"

var data: ZombieData
var hp: float = 90.0
var helmet_hp: float = 0.0
var attack_cd: float = 0.0
var groan_cd: float = 2.0
var walk_frame: float = 0.0
var attacking_players: bool = false
var alive: bool = true
var target_section: int = 0
var last_plan: Dictionary = {}
var anim_sm: ZombieAnimStateMachine
var sprite_set_id: String = ZombieAnimationLibrary.DEFAULT_SET
var dying: bool = false
var _death_started: bool = false
var _corpse_linger: float = -1.0
const CORPSE_LINGER := 0.45
const HEADSHOT_CORPSE_LINGER := 2.2
@export var starts_running: bool = false
@export var is_sprinter: bool = false
var is_running: bool = false

## Upper head region of skinny_zombie_sheet.png in local space (feet at origin).
## Cell is 146x128, baseline 120; crown sits near local y -94.
const HEAD_LOCAL_RECT := Rect2(-10, -94, 20, 24)

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var head: Area2D = $Head
@onready var body: Area2D = $Body
var last_hit_zone: String = ""
var last_hit_was_headshot: bool = false
var last_headshot_kill: bool = false
var last_hit_dir: Vector2 = Vector2(-1.0, 0.0)


func _ready() -> void:
	add_to_group("zombies")
	data = Catalog.get_zombie(type_id)
	hp = data.max_hp
	helmet_hp = data.helmet_hp if data.has_helmet else 0.0
	collision_layer = 4
	collision_mask = 1 + 8
	motion_mode = MOTION_MODE_FLOATING
	floor_snap_length = 0.0
	target_section = posmod(lane + GameState.zombies_spawned_total, BarricadeSystem.SECTION_COUNT)
	if head:
		head.set_meta("hit_zone", "head")
		head.collision_layer = 16
		head.collision_mask = 0
	if body:
		body.set_meta("hit_zone", "body")
		body.collision_layer = 32
		body.collision_mask = 0
	if starts_running or is_sprinter:
		is_sprinter = true
		starts_running = true
		is_running = true
	_setup_animation()
	if Net.has_peer(self) and not Net.is_server(self):
		set_physics_process(true)
	groan_cd = randf_range(data.groan_interval_min, data.groan_interval_max)


func _exit_tree() -> void:
	set_physics_process(false)


func _setup_animation() -> void:
	sprite_set_id = ZombieAnimationLibrary.set_for_type(type_id)
	if sprite:
		sprite.sprite_frames = SpriteFactory.zombie_sprite_frames(sprite_set_id)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var meta := ZombieAnimationLibrary.sheet_meta(sprite_set_id)
		if not meta.is_empty():
			var cell_h := float(meta.get("cell_height", 128.0))
			var baseline := float(meta.get("baseline", cell_h - 8.0))
			sprite.centered = true
			sprite.position = Vector2(0.0, cell_h * 0.5 - baseline)
		else:
			sprite.centered = true
			sprite.position = Vector2(0.0, -40.0)
	anim_sm = ZombieAnimStateMachine.new()
	anim_sm.bind(sprite)
	anim_sm.set_facing_x(1.0)
	anim_sm.set_running(is_running)
	if not anim_sm.death_finished.is_connected(_on_death_anim_finished):
		anim_sm.death_finished.connect(_on_death_anim_finished)
	_apply_archetype_visual()


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	if dying or not alive:
		_tick_death(delta)
		return
	walk_frame += delta * 5.0
	groan_cd -= delta
	if groan_cd <= 0.0:
		groan_cd = randf_range(data.groan_interval_min, data.groan_interval_max)
		AudioDirector.play("groan" if randf() > 0.25 else "scream")
	if Net.has_peer(self) and not Net.is_server(self):
		_update_anim(delta)
		return
	attack_cd = max(0.0, attack_cd - delta)
	var loc: LocationData = Catalog.get_location(GameState.location_id)
	var loc_id: String = loc.id if loc else GameState.location_id
	var line: Dictionary = GameState.barricades.get(target_barricade, {})
	if line.is_empty():
		line = BarricadeSystem.make_line(target_barricade)
	BarricadeSystem.ensure_sections(line)
	var player := _nearest_player()
	var player_pos := player.global_position if player else BarricadeSystem.player_spawn(0)
	var bx := _barricade_x()
	_update_running(bx, player)
	var opts: Dictionary = BarricadeSystem.layout_for(loc_id, target_barricade)
	opts["seed"] = target_section
	last_plan = BarricadeSystem.plan_zombie_move(global_position, line, bx, player_pos, target_section, BarricadeSystem.PLAYABLE_BOTTOM, opts)
	attacking_players = str(last_plan.get("action", "")) in ["enter_gap", "pursue"]
	if bool(last_plan.get("pass_collision", false)):
		collision_mask = 1
	else:
		collision_mask = 1 + 8
	var action := str(last_plan.action)
	var speed: float = current_move_speed()
	match action:
		"approach", "enter_gap":
			var tx: float = float(last_plan.target_x)
			var ty: float = float(last_plan.target_y)
			var step: float = speed * (1.25 if action == "enter_gap" else 1.0)
			var dx: float = tx - global_position.x
			## Always keep closing on the wall during approach. Zeroing X once
			## |dx| <= 4 used to stall ~4px outside melee (stop_x == standoff),
			## while the 128px sprite still overlapped the boxes — so they
			## looked like they were hitting but never called _attack_barricade().
			if action == "approach":
				velocity = Vector2(step, 0.0)
			elif absf(dx) > 4.0:
				velocity = Vector2(signf(dx) * step, 0.0)
			else:
				velocity = Vector2(step, 0.0)
			global_position.y = move_toward(global_position.y, ty, step * delta)
			move_and_slide()
			if action == "approach" and (_blocked_by_barricade() or BarricadeSystem.in_melee_range(global_position.x, bx)):
				last_plan["action"] = "attack"
				var lay_now: Dictionary = BarricadeSystem.layout_for(loc_id, target_barricade)
				last_plan["section"] = BarricadeSystem.melee_section_for(
					global_position, line, int(last_plan.get("section", target_section)),
					float(lay_now.get("top", BarricadeSystem.PLAYABLE_TOP)),
					float(lay_now.get("section_h", BarricadeSystem.SECTION_HEIGHT))
				)
				_face_barricade()
				_attack_barricade()
		"attack":
			var ty: float = float(last_plan.target_y)
			velocity = Vector2.ZERO
			global_position.y = move_toward(global_position.y, ty, 90.0 * delta)
			move_and_slide()
			_face_barricade()
			_attack_barricade()
		"pursue":
			if player:
				var to_p: Vector2 = player.global_position - global_position
				if to_p.length() > 28.0:
					velocity = to_p.normalized() * speed * 1.15
					move_and_slide()
				else:
					velocity = Vector2.ZERO
					_attack_player(player)
			else:
				velocity = Vector2.ZERO
			_maybe_attack_survivor()
	_update_anim(delta)
	if Net.is_server(self):
		rpc("_sync_z", global_position, hp, helmet_hp, alive, velocity.x, is_running)


func _update_anim(delta: float) -> void:
	if anim_sm == null or dying:
		return
	var action := str(last_plan.get("action", ""))
	var face_x := velocity.x
	if action == "attack" and absf(face_x) <= 0.12:
		face_x = 1.0
	elif absf(face_x) <= 0.12:
		var toward := float(last_plan.get("target_x", BarricadeSystem.BARRICADE_X))
		if action == "pursue" and toward < global_position.x - 8.0:
			face_x = -1.0
		else:
			face_x = 1.0
	anim_sm.set_facing_x(face_x)
	anim_sm.set_moving(velocity.length() > 3.0)
	anim_sm.set_running(is_running)
	anim_sm.tick(delta)


func current_move_speed() -> float:
	var base := data.move_speed if data else 40.0
	return ZombiePacing.move_speed(base, is_running)


func _update_running(bx: float, player: Node2D) -> void:
	var player_pos := player.global_position if player else Vector2(INF, INF)
	var dist := ZombiePacing.threat_distance(global_position, bx, player_pos)
	is_running = ZombiePacing.should_run_at_distance(dist, is_running, is_sprinter or starts_running)


func _face_barricade() -> void:
	if anim_sm:
		anim_sm.set_facing_x(1.0)


func _blocked_by_barricade() -> bool:
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		if col == null:
			continue
		var n: Object = col.get_collider()
		var node := n as Node
		while node:
			if node.is_in_group("barricades"):
				return true
			node = node.get_parent()
	return false


func _barricade_x() -> float:
	var nodes := get_tree().get_nodes_in_group("barricades")
	for n in nodes:
		if n.has_meta("barricade_id") and str(n.get_meta("barricade_id")) == target_barricade:
			return n.global_position.x
	var lay := BarricadeSystem.layout_for(GameState.location_id, target_barricade)
	return float(lay.get("x", BarricadeSystem.BARRICADE_X))


func _attack_barricade() -> void:
	if dying or not alive:
		return
	if attack_cd > 0.0:
		return
	attack_cd = data.attack_interval
	AudioDirector.play("bang")
	var idx := int(last_plan.get("section", target_section))
	var line: Dictionary = GameState.barricades.get(target_barricade, {})
	if not line.is_empty():
		var lay := BarricadeSystem.layout_for(GameState.location_id, target_barricade)
		idx = BarricadeSystem.melee_section_for(
			global_position, line, idx if idx >= 0 else target_section,
			float(lay.get("top", BarricadeSystem.PLAYABLE_TOP)),
			float(lay.get("section_h", BarricadeSystem.SECTION_HEIGHT))
		)
		last_plan["section"] = idx
	if idx < 0:
		idx = target_section
	GameState.damage_barricade_section(target_barricade, idx, data.attack_damage)
	_face_barricade()
	if anim_sm:
		anim_sm.notify_attack()
	if Net.is_server(self):
		rpc("_net_attack")


func _nearest_player() -> Node2D:
	var best: Node2D = null
	var best_d := 99999.0
	for n in get_tree().get_nodes_in_group("players"):
		if n is Node2D:
			var pid: int = int(n.get("peer_id")) if "peer_id" in n else int(str(n.name))
			var rt: Dictionary = GameState.player_runtime.get(pid, {})
			if rt.get("downed", false):
				continue
			var d: float = global_position.distance_to(n.global_position)
			if d < best_d:
				best_d = d
				best = n
	return best


func _attack_player(p: Node2D) -> void:
	if dying or not alive:
		return
	if attack_cd > 0.0:
		return
	attack_cd = data.attack_interval
	var pid: int = int(p.get("peer_id")) if "peer_id" in p else int(str(p.name))
	GameState.apply_player_damage(pid, data.player_attack_damage)
	if anim_sm:
		anim_sm.notify_attack()
	if Net.is_server(self):
		rpc("_net_attack")


func _maybe_attack_survivor() -> void:
	if dying or not alive:
		return
	if not data.is_armed:
		return
	if attack_cd > 0.0:
		return
	for s in GameState.survivors:
		if s.get("alive", true) and str(s.get("post", "")) != "":
			GameState.damage_survivor(str(s.id), data.survivor_attack_damage)
			attack_cd = data.attack_interval * 1.4
			AudioDirector.play("gun_pistol")
			if anim_sm:
				anim_sm.notify_attack()
			return


func hit_zone_at(world_point: Vector2) -> String:
	var local := to_local(world_point)
	if HEAD_LOCAL_RECT.has_point(local):
		return "head"
	if head:
		var hs: CollisionShape2D = head.get_node_or_null("CollisionShape2D")
		if hs and hs.shape is RectangleShape2D:
			var rect := (hs.shape as RectangleShape2D)
			var half := rect.size * 0.5
			var r := Rect2(hs.position - half, rect.size)
			if r.has_point(local):
				return "head"
	return "body"


func head_world_center() -> Vector2:
	return to_global(HEAD_LOCAL_RECT.get_center())


func apply_knockback(dir: Vector2, force: float) -> void:
	if not alive or dying or force <= 0.01:
		return
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2(-1.0, 0.0)
	global_position += d * clampf(force * 0.14, 6.0, 22.0)


func take_hit(weapon: WeaponData, zone: String, _from_peer: int = 1, hit_dir: Vector2 = Vector2.ZERO) -> void:
	if not alive or dying:
		return
	if hit_dir.length_squared() > 0.0001:
		last_hit_dir = hit_dir.normalized()
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "server_hit", weapon.id, zone, last_hit_dir.x, last_hit_dir.y)
		return
	_apply_weapon_hit(weapon, zone)


@rpc("any_peer", "call_remote", "reliable")
func server_hit(weapon_id: String, zone: String, dir_x: float = 0.0, dir_y: float = 0.0) -> void:
	if not Net.is_server(self):
		return
	if absf(dir_x) + absf(dir_y) > 0.001:
		last_hit_dir = Vector2(dir_x, dir_y).normalized()
	_apply_weapon_hit(Catalog.get_weapon(weapon_id), zone)


func _apply_weapon_hit(weapon: WeaponData, zone: String) -> void:
	var state := {"hp": hp, "helmet_hp": helmet_hp, "helmet_absorb": data.helmet_absorb if data else 0.85}
	var res := CombatResolver.apply_hit(state, weapon, zone)
	hp = float(res.hp)
	helmet_hp = float(res.helmet_hp)
	if weapon and weapon.is_melee:
		apply_knockback(last_hit_dir, CombatResolver.melee_knockback(weapon))
	last_hit_zone = zone
	last_hit_was_headshot = bool(res.get("headshot", false))
	last_headshot_kill = zone == "head" and hp <= 0.0 and (bool(res.get("headshot", false)) or bool(res.get("instant_kill", false)))
	AudioDirector.play("hit_head" if zone == "head" else "hit_body")
	if last_headshot_kill:
		_spawn_headshot_feedback()
		if Net.is_server(self):
			rpc("_net_headshot_fx", last_hit_dir.x, last_hit_dir.y)
	if res.get("helmet_broke", false):
		AudioDirector.play("helmet_break")
		_apply_archetype_visual()
	if hp <= 0.0:
		_die()
	else:
		if anim_sm:
			anim_sm.notify_hit(zone)
		if Net.is_server(self):
			rpc("_net_hit", zone)
			rpc("_sync_z", global_position, hp, helmet_hp, alive, velocity.x, is_running)


func _die() -> void:
	if not alive:
		return
	alive = false
	GameState.zombies_alive = max(0, GameState.zombies_alive - 1)
	log_event_death()
	_begin_death()
	if Net.is_server(self):
		rpc("_net_death")
		rpc("_sync_z", global_position, hp, helmet_hp, false, 0.0, false)


func _begin_death() -> void:
	if _death_started:
		return
	_death_started = true
	dying = true
	alive = false
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	if head:
		head.collision_layer = 0
		head.monitoring = false
		head.monitorable = false
	if body:
		body.collision_layer = 0
		body.monitoring = false
		body.monitorable = false
	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape:
		shape.disabled = true
	set_physics_process(true)
	if anim_sm:
		anim_sm.notify_death()
	else:
		_corpse_linger = HEADSHOT_CORPSE_LINGER if last_headshot_kill else CORPSE_LINGER


func _tick_death(delta: float) -> void:
	if anim_sm:
		anim_sm.tick(delta)
	if _corpse_linger >= 0.0:
		_corpse_linger -= delta
		if _corpse_linger <= 0.0:
			queue_free()
		return
	if anim_sm == null or anim_sm.death_done:
		_corpse_linger = HEADSHOT_CORPSE_LINGER if last_headshot_kill else CORPSE_LINGER


func _on_death_anim_finished() -> void:
	if _corpse_linger < 0.0:
		_corpse_linger = HEADSHOT_CORPSE_LINGER if last_headshot_kill else CORPSE_LINGER


func log_event_death() -> void:
	GameState.log_event("zombie_killed", {"type": type_id, "lane": lane})


func _refresh_sprite() -> void:
	_apply_archetype_visual()


func _apply_archetype_visual() -> void:
	if sprite == null:
		return
	var vis: Dictionary = ZombieAnimationLibrary.visual_for_type(type_id)
	var sc := float(vis.get("scale", 1.0))
	sprite.scale = Vector2(sc, sc)
	var tint: Color = vis.get("tint", Color.WHITE)
	if type_id == "armored" and helmet_hp <= 0.0:
		tint = tint.lightened(0.12)
	sprite.modulate = tint


@rpc("unreliable", "authority", "call_remote")
func _sync_z(pos: Vector2, p_hp: float, p_helm: float, p_alive: bool, vx: float = 0.0, p_running: bool = false) -> void:
	if not is_inside_tree() or dying or _death_started:
		return
	global_position = pos
	hp = p_hp
	helmet_hp = p_helm
	velocity.x = vx
	is_running = p_running or is_sprinter or starts_running
	if not p_alive:
		alive = false
		_begin_death()
		return
	alive = p_alive
	if anim_sm:
		anim_sm.set_facing_x(vx if absf(vx) > 0.12 else 1.0)
		anim_sm.set_moving(absf(vx) > 3.0)
		anim_sm.set_running(is_running)
	_apply_archetype_visual()


@rpc("authority", "call_remote", "reliable")
func _net_death() -> void:
	if not is_inside_tree() or _death_started:
		return
	alive = false
	_begin_death()


@rpc("unreliable", "authority", "call_remote")
func _net_hit(zone: String) -> void:
	if not is_inside_tree():
		return
	if anim_sm and alive and not dying:
		anim_sm.notify_hit(zone)


@rpc("authority", "call_remote", "reliable")
func _net_headshot_fx(dir_x: float = -1.0, dir_y: float = 0.0) -> void:
	if not is_inside_tree():
		return
	last_hit_was_headshot = true
	last_headshot_kill = true
	if absf(dir_x) + absf(dir_y) > 0.001:
		last_hit_dir = Vector2(dir_x, dir_y).normalized()
	_spawn_headshot_feedback()


func _spawn_headshot_feedback() -> void:
	AudioDirector.play("headshot")
	if not is_inside_tree():
		return
	if dying or _death_started:
		if _corpse_linger >= 0.0:
			_corpse_linger = maxf(_corpse_linger, HEADSHOT_CORPSE_LINGER)
	var tip := HEAD_LOCAL_RECT.get_center()
	var popup := get_node_or_null("HeadshotPopup")
	if popup == null:
		popup = Label.new()
		popup.name = "HeadshotPopup"
		add_child(popup)
	popup.text = "HEADSHOT!"
	popup.position = Vector2(-42, tip.y - 22.0)
	popup.z_index = 60
	popup.visible = true
	popup.modulate = Color(1.0, 0.86, 0.28, 1.0)
	popup.add_theme_font_size_override("font_size", 14)
	popup.add_theme_color_override("font_color", Color(1.0, 0.84, 0.22))
	popup.add_theme_color_override("font_outline_color", Color(0.12, 0.04, 0.02))
	popup.add_theme_constant_override("outline_size", 4)
	HeadshotSplatter.spawn_on(self, tip, last_hit_dir)
	if is_inside_tree() and get_tree():
		var t := get_tree().create_timer(0.85)
		t.timeout.connect(_hide_headshot_feedback)


func _hide_headshot_feedback() -> void:
	if not is_inside_tree():
		return
	var popup := get_node_or_null("HeadshotPopup")
	if popup:
		popup.visible = false


@rpc("unreliable", "authority", "call_remote")
func _net_attack() -> void:
	if not is_inside_tree():
		return
	if anim_sm and alive and not dying:
		anim_sm.notify_attack()
