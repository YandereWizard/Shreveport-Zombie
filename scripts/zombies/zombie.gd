extends CharacterBody2D

@export var type_id: String = "standard"
@export var lane: int = 0
@export var target_barricade: String = "front"

const HIT_TIME := 0.28
const DEATH_TIME := 0.72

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
var facing: float = -1.0
var hit_left: float = 0.0
var death_left: float = 0.0
var dying: bool = false
var _sheet_key: String = ""

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var head: Area2D = $Head
@onready var body: Area2D = $Body


func _ready() -> void:
	add_to_group("zombies")
	data = Catalog.get_zombie(type_id)
	hp = data.max_hp
	helmet_hp = data.helmet_hp if data.has_helmet else 0.0
	collision_layer = 4
	collision_mask = 1 + 8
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
	_play_anim("idle")
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		set_physics_process(true)
	groan_cd = randf_range(data.groan_interval_min, data.groan_interval_max)


func _physics_process(delta: float) -> void:
	if not alive:
		_tick_death(delta)
		return
	walk_frame += delta * 5.0
	if hit_left > 0.0:
		hit_left = maxf(0.0, hit_left - delta)
	groan_cd -= delta
	if groan_cd <= 0.0:
		groan_cd = randf_range(data.groan_interval_min, data.groan_interval_max)
		AudioDirector.play("groan" if randf() > 0.25 else "scream")
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_tick_live_visual()
		return
	attack_cd = max(0.0, attack_cd - delta)
	var loc: LocationData = Catalog.get_location(GameState.location_id)
	var ground_y: float = loc.ground_y if loc else 560.0
	var line: Dictionary = GameState.barricades.get(target_barricade, {})
	if line.is_empty():
		line = BarricadeSystem.make_line(target_barricade)
	BarricadeSystem.ensure_sections(line)
	var player := _nearest_player()
	var player_pos := player.global_position if player else Vector2(180, ground_y - 40)
	var bx := _barricade_x()
	last_plan = BarricadeSystem.plan_zombie_move(global_position, line, bx, player_pos, target_section, ground_y)
	attacking_players = str(last_plan.get("action", "")) in ["enter_gap", "pursue"]
	if bool(last_plan.get("pass_collision", false)):
		collision_mask = 1
	else:
		collision_mask = 1 + 8
	var action := str(last_plan.action)
	match action:
		"approach", "enter_gap":
			var tx: float = float(last_plan.target_x)
			var ty: float = float(last_plan.target_y)
			velocity.x = signf(tx - global_position.x) * data.move_speed * (1.2 if action == "enter_gap" else 1.0)
			if absf(tx - global_position.x) < 4.0:
				velocity.x = -data.move_speed if action == "enter_gap" else 0.0
			global_position.y = move_toward(global_position.y, ty, data.move_speed * delta)
			move_and_slide()
		"attack":
			velocity.x = 0
			global_position.y = move_toward(global_position.y, ground_y - 40.0, 80.0 * delta)
			move_and_slide()
			_attack_barricade()
		"pursue":
			if player:
				var dx: float = player.global_position.x - global_position.x
				if absf(dx) > 28.0:
					velocity.x = signf(dx) * data.move_speed * 1.15
					move_and_slide()
				else:
					velocity.x = 0
					_attack_player(player)
			global_position.y = move_toward(global_position.y, ground_y - 40.0, 90.0 * delta)
			_maybe_attack_survivor()
	_tick_live_visual()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_sync_z", global_position, hp, helmet_hp, alive, visual_anim())


func _barricade_x() -> float:
	var nodes := get_tree().get_nodes_in_group("barricades")
	for n in nodes:
		if n.has_meta("barricade_id") and str(n.get_meta("barricade_id")) == target_barricade:
			return n.global_position.x
	return 520.0 if target_barricade == "front" else 720.0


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
	else:
		_play_hit()
		if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			rpc("_sync_z", global_position, hp, helmet_hp, alive, visual_anim())


func _die() -> void:
	alive = false
	GameState.zombies_alive = max(0, GameState.zombies_alive - 1)
	log_event_death()
	_begin_death_visual()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_sync_z", global_position, hp, helmet_hp, alive, "death")


func log_event_death() -> void:
	GameState.log_event("zombie_killed", {"type": type_id, "lane": lane})


func sprite_archetype() -> String:
	return SpriteFactory.zombie_archetype(type_id)


func visual_anim() -> String:
	if not alive or dying:
		return "death"
	if hit_left > 0.0:
		return "hit"
	if absf(velocity.x) > 4.0:
		return "walk"
	return "idle"


func _refresh_sprite() -> void:
	if sprite == null:
		return
	var key := SpriteFactory.zombie_sheet_key(type_id, helmet_hp)
	if key == _sheet_key and sprite.sprite_frames != null:
		_apply_flip()
		return
	_sheet_key = key
	var keep := visual_anim()
	sprite.sprite_frames = SpriteFactory.zombie_frames(type_id, helmet_hp)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = true
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(keep):
		sprite.play(keep)
	else:
		sprite.play("idle")
	_apply_flip()


func _play_hit() -> void:
	hit_left = HIT_TIME
	_play_anim("hit")


func _begin_death_visual() -> void:
	if dying:
		return
	dying = true
	death_left = DEATH_TIME
	collision_layer = 0
	collision_mask = 0
	if head:
		head.monitoring = false
		head.collision_layer = 0
	if body:
		body.monitoring = false
		body.collision_layer = 0
	_play_anim("death")


func _tick_death(delta: float) -> void:
	if not dying:
		_begin_death_visual()
	death_left = maxf(0.0, death_left - delta)
	_play_anim("death")
	if death_left <= 0.0:
		queue_free()


func _tick_live_visual() -> void:
	_refresh_sprite()
	if absf(velocity.x) > 2.0:
		facing = signf(velocity.x)
	if hit_left > 0.0:
		_play_anim("hit")
	else:
		_play_anim("walk" if absf(velocity.x) > 4.0 else "idle")
	_apply_flip()


func _play_anim(anim: String) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if not sprite.sprite_frames.has_animation(anim):
		return
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)
	_apply_flip()


func _apply_flip() -> void:
	if sprite:
		sprite.flip_h = facing < 0.0


@rpc("unreliable", "authority", "call_remote")
func _sync_z(pos: Vector2, p_hp: float, p_helm: float, p_alive: bool, p_anim: String = "") -> void:
	if absf(pos.x - global_position.x) > 0.4:
		facing = signf(pos.x - global_position.x)
	global_position = pos
	hp = p_hp
	var helm_was := helmet_hp
	helmet_hp = p_helm
	if not is_equal_approx(helm_was, helmet_hp):
		_sheet_key = ""
		_refresh_sprite()
	if not p_alive:
		alive = false
		_begin_death_visual()
		return
	alive = p_alive
	if p_anim == "hit":
		hit_left = HIT_TIME
	elif p_anim != "":
		hit_left = 0.0
	if p_anim != "":
		_play_anim(p_anim)
	_apply_flip()
