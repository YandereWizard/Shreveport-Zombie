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

@onready var sprite: Sprite2D = $Sprite
@onready var head: Area2D = $Head
@onready var body: Area2D = $Body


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
	_refresh_sprite()
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		set_physics_process(true)
	groan_cd = randf_range(data.groan_interval_min, data.groan_interval_max)


func _physics_process(delta: float) -> void:
	if not alive:
		return
	walk_frame += delta * 5.0
	if int(walk_frame) % 4 == 0:
		_refresh_sprite()
	groan_cd -= delta
	if groan_cd <= 0.0:
		groan_cd = randf_range(data.groan_interval_min, data.groan_interval_max)
		AudioDirector.play("groan" if randf() > 0.25 else "scream")
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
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
	var opts: Dictionary = BarricadeSystem.layout_for(loc_id, target_barricade)
	opts["seed"] = target_section
	last_plan = BarricadeSystem.plan_zombie_move(global_position, line, bx, player_pos, target_section, BarricadeSystem.PLAYABLE_BOTTOM, opts)
	attacking_players = str(last_plan.get("action", "")) in ["enter_gap", "pursue"]
	if bool(last_plan.get("pass_collision", false)):
		collision_mask = 1
	else:
		collision_mask = 1 + 8
	var action := str(last_plan.action)
	var speed: float = data.move_speed
	match action:
		"approach", "enter_gap":
			var dest := Vector2(float(last_plan.target_x), float(last_plan.target_y))
			var to: Vector2 = dest - global_position
			var step: float = speed * (1.25 if action == "enter_gap" else 1.0)
			if to.length() > 4.0:
				velocity = to.normalized() * step
			else:
				velocity = Vector2(step, 0.0) if action == "enter_gap" else Vector2.ZERO
			move_and_slide()
		"attack":
			var ty: float = float(last_plan.target_y)
			velocity = Vector2.ZERO
			global_position.y = move_toward(global_position.y, ty, 90.0 * delta)
			move_and_slide()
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
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_sync_z", global_position, hp, helmet_hp, alive)


func _barricade_x() -> float:
	var nodes := get_tree().get_nodes_in_group("barricades")
	for n in nodes:
		if n.has_meta("barricade_id") and str(n.get_meta("barricade_id")) == target_barricade:
			return n.global_position.x
	var lay := BarricadeSystem.layout_for(GameState.location_id, target_barricade)
	return float(lay.get("x", BarricadeSystem.BARRICADE_X))


func _attack_barricade() -> void:
	if attack_cd > 0.0:
		return
	attack_cd = data.attack_interval
	AudioDirector.play("bang")
	var idx := int(last_plan.get("section", target_section))
	if idx < 0:
		idx = target_section
	GameState.damage_barricade_section(target_barricade, idx, data.attack_damage)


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
	if attack_cd > 0.0:
		return
	attack_cd = data.attack_interval
	var pid: int = int(p.get("peer_id")) if "peer_id" in p else int(str(p.name))
	GameState.apply_player_damage(pid, data.player_attack_damage)


func _maybe_attack_survivor() -> void:
	if not data.is_armed:
		return
	if attack_cd > 0.0:
		return
	for s in GameState.survivors:
		if s.get("alive", true) and str(s.get("post", "")) != "":
			GameState.damage_survivor(str(s.id), data.survivor_attack_damage)
			attack_cd = data.attack_interval * 1.4
			AudioDirector.play("gun_pistol")
			return


func take_hit(weapon: WeaponData, zone: String, _from_peer: int = 1) -> void:
	if not alive:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "server_hit", weapon.id, zone)
		return
	_apply_weapon_hit(weapon, zone)


@rpc("any_peer", "call_remote", "reliable")
func server_hit(weapon_id: String, zone: String) -> void:
	if not multiplayer.is_server():
		return
	_apply_weapon_hit(Catalog.get_weapon(weapon_id), zone)


func _apply_weapon_hit(weapon: WeaponData, zone: String) -> void:
	var state := {"hp": hp, "helmet_hp": helmet_hp, "helmet_absorb": data.helmet_absorb}
	var res := CombatResolver.apply_hit(state, weapon, zone)
	hp = float(res.hp)
	helmet_hp = float(res.helmet_hp)
	AudioDirector.play("hit_head" if zone == "head" else "hit_body")
	if res.get("helmet_broke", false):
		AudioDirector.play("helmet_break")
		_refresh_sprite()
	if hp <= 0.0:
		_die()
	elif multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_sync_z", global_position, hp, helmet_hp, alive)


func _die() -> void:
	alive = false
	GameState.zombies_alive = max(0, GameState.zombies_alive - 1)
	log_event_death()
	queue_free()


func log_event_death() -> void:
	GameState.log_event("zombie_killed", {"type": type_id, "lane": lane})


func _refresh_sprite() -> void:
	if sprite == null:
		return
	var kind := type_id
	if type_id == "armored" and helmet_hp <= 0.0:
		kind = "standard"
	sprite.texture = SpriteFactory.zombie_texture(kind, int(walk_frame) % 4)
	sprite.flip_h = true


@rpc("unreliable", "authority", "call_remote")
func _sync_z(pos: Vector2, p_hp: float, p_helm: float, p_alive: bool) -> void:
	global_position = pos
	hp = p_hp
	helmet_hp = p_helm
	alive = p_alive
	_refresh_sprite()
	if not alive:
		queue_free()
