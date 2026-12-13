extends CharacterBody2D

@export var type_id: String = "standard"
@export var lane: int = 0
@export var target_barricade: String = "front"

var data: ZombieData
var hp: float = 90.0
var helmet_hp: float = 0.0
var has_helmet: bool = false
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
const HEADSHOT_CORPSE_LINGER := 2.0
const BLAST_CORPSE_LINGER := 2.35
const BLAST_GRAVITY := 1180.0
const BLAST_BOUNCE := 0.42
const BLAST_SKID := 380.0
@export var starts_running: bool = false
@export var is_sprinter: bool = false
var is_running: bool = false

## Upper head region of skinny_zombie_sheet.png in local space (feet at origin).
## Cell is 146x128, baseline 120; crown sits near local y -94.
const HEAD_LOCAL_RECT := Rect2(-10, -94, 20, 24)
## Hips-to-soles. Thighs used to sit in the body zone after world_scale, so
## live shots aimed at the upper leg never crawled.
const LEG_LOCAL_RECT := Rect2(-14, -42, 28, 42)

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var head: Area2D = $Head
@onready var body: Area2D = $Body
@onready var arm: Area2D = get_node_or_null("Arm")
@onready var legs: Area2D = get_node_or_null("Leg")
var last_hit_zone: String = ""
var last_hit_was_headshot: bool = false
var last_headshot_kill: bool = false
var last_headshot_obliterate: bool = false
var last_vest_blocked: bool = false
var last_helmet_broke: bool = false
var _helmet_prop_spawned: bool = false
var last_hit_dir: Vector2 = Vector2(-1.0, 0.0)
var stomach_gore_level: int = 0
var torso_firearm_hits: int = 0
var arm_severed: bool = false
var severed_side: String = "right"
var _arm_gib_spawned: bool = false
var gore_overlay: Sprite2D
var stump_overlay: Sprite2D
var leg_stump_overlay: Sprite2D
var head_wound_overlay: Sprite2D
var hp_bar: ColorRect
var hp_bar_bg: ColorRect
var posture: String = CombatResolver.POSTURE_STANDING
var _leg_gib_spawned: bool = false
var leg_severed: bool = false
var paper_doll: ZombiePaperDoll
## 0..1 across the short detach topple. The sheet takes over again at 1.
var _fall_u: float = 0.0
const FALL_SECS := 0.72
## Legless crawler tips from nearly upright down onto the planted stump.
const SHEET_FALL_SECS := 0.25
const SHEET_NOSE_UP := 1.3265
var _sheet_fall_anim: String = ""
var _sheet_fall_frame: int = 0
var _fall_impact_spawned: bool = false
## Stump/knee offset from the crawl cell center. This point stays on the grass.
var _stump_off: Vector2 = Vector2(0, 54)
var snagged: bool = false
var snag_timer: float = 0.0
var trap_slow_mult: float = 1.0
var trap_slow_timer: float = 0.0
var stagger_timer: float = 0.0
var ground_shadow: Sprite2D
var _spawn_barked: bool = false
var last_blast_kill: bool = false
var blast_ragdolling: bool = false
var blast_staggering: bool = false
var blast_settled: bool = false
var blast_height: float = 0.0
var blast_height_vel: float = 0.0
var blast_spin: float = 0.0
var blast_vel: Vector2 = Vector2.ZERO
var blast_bounces: int = 0
var blast_origin: Vector2 = Vector2.ZERO
var burn_left: float = 0.0
var burn_dps: float = 0.0
var _blast_blood_cool: float = 0.0
var _sprite_rest_y: float = 0.0


func _ready() -> void:
	add_to_group("zombies")
	data = Catalog.get_zombie(type_id)
	hp = data.max_hp
	has_helmet = data.has_helmet
	helmet_hp = data.helmet_hp if has_helmet else 0.0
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
		body.collision_layer = CombatResolver.PHYSICS_LAYER_BODY
		body.collision_mask = 0
	if arm:
		arm.set_meta("hit_zone", "arm")
		arm.collision_layer = CombatResolver.PHYSICS_LAYER_BODY
		arm.collision_mask = 0
	if legs:
		legs.set_meta("hit_zone", CombatResolver.LEG_ZONE)
		legs.collision_layer = CombatResolver.PHYSICS_LAYER_LEG
		legs.collision_mask = 0
	_apply_posture_hitboxes()
	_force_quadruped_sprint()
	if starts_running or is_sprinter:
		is_sprinter = true
		starts_running = true
		is_running = true
	_setup_animation()
	_ensure_hp_bar()
	if Net.has_peer(self) and not Net.is_server(self):
		set_physics_process(true)
	groan_cd = randf_range(data.groan_interval_min, data.groan_interval_max)


func _exit_tree() -> void:
	set_physics_process(false)


func _active_sprite_set() -> String:
	return ZombieAnimationLibrary.set_for_helmet_state(type_id, has_helmet)


## Re-bind catalog data / sprites after MultiplayerSpawner instantiates the
## default zombie.tscn (type_id = "standard") on a join peer. Spawn RPC and
## _sync_z both call this so heavy / fat / riot_police / zombie_dog / hoodie_skinny / armored identities survive.
func apply_replicated_type(p_type_id: String, reset_vitals: bool = false) -> void:
	if p_type_id == "":
		return
	var already := (
		str(type_id) == p_type_id
		and data != null
		and str(data.id) == p_type_id
		and str(sprite_set_id) == _active_sprite_set()
	)
	if already and not reset_vitals:
		return
	type_id = p_type_id
	data = Catalog.get_zombie(type_id)
	if data == null:
		return
	if reset_vitals:
		hp = data.max_hp
		has_helmet = data.has_helmet
		helmet_hp = data.helmet_hp if data.has_helmet else 0.0
	if not is_inside_tree():
		return
	_force_quadruped_sprint()
	_setup_animation()
	_ensure_hp_bar()


func apply_network_spawn(
	p_type_id: String,
	p_lane: int,
	p_sprinter: bool,
	p_pos: Vector2,
	p_bid: String,
	p_section: int,
	p_has_helmet: bool = true
) -> void:
	var type_changed := type_id != p_type_id
	type_id = p_type_id
	lane = p_lane
	is_sprinter = p_sprinter
	starts_running = p_sprinter
	if p_sprinter:
		is_running = true
	_force_quadruped_sprint()
	target_barricade = p_bid
	target_section = p_section
	global_position = p_pos
	data = Catalog.get_zombie(type_id)
	if data:
		if type_changed:
			hp = data.max_hp
		has_helmet = p_has_helmet and data.has_helmet
		helmet_hp = data.helmet_hp if has_helmet else 0.0
	else:
		has_helmet = p_has_helmet
		if not has_helmet:
			helmet_hp = 0.0
	_setup_animation()
	_ensure_hp_bar()


func apply_replicated_spawn(
	p_type_id: String,
	p_lane: int,
	p_sprinter: bool,
	p_bid: String,
	p_section: int,
	p_pos: Vector2
) -> void:
	apply_network_spawn(p_type_id, p_lane, p_sprinter, p_pos, p_bid, p_section, true)


func _setup_animation() -> void:
	sprite_set_id = _active_sprite_set()
	if sprite:
		sprite.sprite_frames = SpriteFactory.zombie_sprite_frames(sprite_set_id)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var meta := ZombieAnimationLibrary.sheet_meta(sprite_set_id)
		var sc := world_scale()
		if not meta.is_empty():
			var cell_h := float(meta.get("cell_height", 128.0))
			var baseline := float(meta.get("baseline", cell_h - 8.0))
			sprite.centered = true
			sprite.position = Vector2(0.0, (cell_h * 0.5 - baseline) * sc)
		else:
			sprite.centered = true
			sprite.position = Vector2(0.0, -40.0 * sc)
	if anim_sm == null:
		anim_sm = ZombieAnimStateMachine.new()
	anim_sm.bind(sprite)
	anim_sm.set_facing_x(1.0)
	anim_sm.set_running(is_running)
	if not anim_sm.death_finished.is_connected(_on_death_anim_finished):
		anim_sm.death_finished.connect(_on_death_anim_finished)
	if not anim_sm.knockdown_finished.is_connected(_enter_crawl):
		anim_sm.knockdown_finished.connect(_enter_crawl)
	_ensure_gore_nodes()
	_ensure_ground_shadow()
	_apply_archetype_visual()
	_setup_paper_doll()
	_maybe_spawn_bark()


var _last_persp: float = -1.0


func _sync_perspective() -> void:
	var sc := world_scale()
	if absf(sc - _last_persp) < 0.006:
		return
	_last_persp = sc
	_apply_archetype_visual()


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	DepthSort.apply(self)
	_sync_perspective()
	if blast_ragdolling and not dying:
		_tick_blast_ragdoll(delta)
		if blast_ragdolling:
			return
	if dying or not alive:
		_tick_death(delta)
		return
	if is_falling():
		velocity = Vector2.ZERO
		var dur := SHEET_FALL_SECS if paper_doll == null else FALL_SECS
		_fall_u = minf(1.0, _fall_u + delta / dur)
		move_and_slide()
		_update_anim(delta)
		if paper_doll == null:
			_apply_sheet_fall()
			if _fall_u >= 1.0:
				_finish_sheet_fall()
		elif anim_sm and anim_sm.crawling:
			_enter_crawl()
		if Net.is_server(self):
			_broadcast_sync()
		return
	_tick_trap_status(delta)
	if is_snagged() or is_staggered():
		velocity = Vector2.ZERO
		move_and_slide()
		_update_anim(delta)
		if Net.is_server(self):
			_broadcast_sync()
		return
	walk_frame += delta * 5.0
	groan_cd -= delta
	if groan_cd <= 0.0:
		groan_cd = randf_range(data.groan_interval_min, data.groan_interval_max)
		if is_quadruped():
			_play_bark()
		else:
			var groan_id := "groan_fat" if type_id == "fat" else "groan"
			AudioDirector.play(groan_id if randf() > 0.25 else "scream")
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
	var dir := _approach_dir()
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
				velocity = Vector2(dir * step, 0.0)
			elif absf(dx) > 4.0:
				velocity = Vector2(signf(dx) * step, 0.0)
			else:
				velocity = Vector2(dir * step, 0.0)
			global_position.y = move_toward(global_position.y, ty, step * delta)
			move_and_slide()
			clamp_to_walkable()
			if action == "approach" and (_blocked_by_barricade() or BarricadeSystem.in_melee_range(global_position.x, bx, dir)):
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
			clamp_to_walkable()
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
					if _auto_attack_humans_allowed():
						_attack_player(player)
			else:
				velocity = Vector2.ZERO
			if _auto_attack_humans_allowed():
				_maybe_attack_survivor()
	clamp_to_walkable()
	if _auto_attack_humans_allowed():
		_maybe_melee_survivor()
	_update_anim(delta)
	if Net.is_server(self):
		_broadcast_sync()


func _approach_dir() -> float:
	if last_plan.has("approach_dir"):
		var planned := float(last_plan.approach_dir)
		if absf(planned) >= 0.01:
			return 1.0 if planned >= 0.0 else -1.0
	var dir := BarricadeSystem.approach_dir_for(
		str(GameState.location_id) if GameState else "",
		target_barricade
	)
	return 1.0 if dir >= 0.0 else -1.0


func _update_anim(delta: float) -> void:
	if anim_sm == null or dying:
		return
	var action := str(last_plan.get("action", ""))
	var face_x := velocity.x
	var dir := _approach_dir()
	if action == "attack" and absf(face_x) <= 0.12:
		face_x = dir
	elif absf(face_x) <= 0.12:
		var toward := float(last_plan.get("target_x", BarricadeSystem.BARRICADE_X))
		if action == "pursue":
			face_x = -1.0 if toward < global_position.x - 8.0 else 1.0
		else:
			face_x = dir
	anim_sm.set_facing_x(face_x)
	anim_sm.set_moving(velocity.length() > 3.0)
	anim_sm.set_one_armed(arm_severed)
	anim_sm.set_running(is_running and not is_crawling() and not is_falling())
	if is_crawling():
		anim_sm.set_crawling(true)
	anim_sm.tick(delta)
	_sync_paper_doll()
	_refresh_ground_shadow()
	_sync_gore_overlay_flip()
	if stomach_gore_level > 0 or arm_severed or leg_severed or last_headshot_kill:
		_refresh_wounded_sprite()


func current_move_speed() -> float:
	var base := data.move_speed if data else 40.0
	if is_falling():
		return 0.0
	if is_crawling():
		return ZombiePacing.crawl_speed(base) * trap_slow_mult
	if is_snagged() or is_staggered():
		return 0.0
	return ZombiePacing.move_speed(base, is_running) * ZombieGore.movement_multiplier(stomach_gore_level, arm_severed) * trap_slow_mult


func is_snagged() -> bool:
	return snagged and snag_timer > 0.0


func is_staggered() -> bool:
	return stagger_timer > 0.0


func apply_stagger(seconds: float) -> void:
	if seconds <= 0.0 or not alive or dying:
		return
	stagger_timer = maxf(stagger_timer, seconds)
	velocity = Vector2.ZERO
	if Net.is_server(self):
		_broadcast_sync()


func apply_snag(duration: float, damage: float) -> void:
	snagged = true
	snag_timer = maxf(snag_timer, duration)
	velocity = Vector2.ZERO
	apply_trap_damage(damage)


func apply_slow(mult: float, linger: float) -> void:
	if linger <= 0.0:
		return
	trap_slow_mult = minf(trap_slow_mult, mult)
	trap_slow_timer = maxf(trap_slow_timer, linger)
	if Net.is_server(self):
		_broadcast_sync()


func apply_trap_damage(amount: float) -> void:
	if not alive or dying or amount <= 0.0:
		return
	if Net.has_peer(self) and not Net.is_server(self) and not GameState.test_mode:
		return
	hp = maxf(0.0, hp - amount)
	_update_hp_bar()
	if hp <= 0.0:
		_die()
	elif anim_sm:
		anim_sm.notify_hit("body")
	if Net.is_server(self):
		_broadcast_sync()


func apply_blast(origin: Vector2, amount: float, impulse: Vector2, height_vel: float, spin: float) -> bool:
	if dying or (not alive and not blast_ragdolling):
		return false
	if Net.has_peer(self) and not Net.is_server(self) and not GameState.test_mode:
		return false
	blast_origin = origin
	last_hit_dir = (global_position - origin)
	if last_hit_dir.length_squared() < 0.0001:
		last_hit_dir = Vector2(-1.0, 0.0)
	else:
		last_hit_dir = last_hit_dir.normalized()
	hp = maxf(0.0, hp - amount)
	_update_hp_bar()
	var lethal := hp <= 0.0
	var heavy := data != null and amount >= data.max_hp * BlastSystem.HEAVY_STAGGER_HP_FRAC
	if lethal:
		last_blast_kill = true
		last_headshot_kill = false
		_die()
		_begin_blast_ragdoll(impulse, height_vel, spin, true)
	elif heavy:
		_begin_blast_ragdoll(impulse * 0.55, height_vel * 0.42, spin * 0.45, false)
	else:
		apply_knockback(impulse.normalized() if impulse.length_squared() > 0.001 else last_hit_dir, impulse.length() * 0.18)
		if anim_sm:
			anim_sm.notify_hit("body")
	if Net.is_server(self):
		rpc("_net_blast_ragdoll", impulse.x, impulse.y, height_vel, spin, lethal, impulse.length() >= 260.0)
		_broadcast_sync()
	return lethal


func preview_blast(origin: Vector2, amount: float, impulse: Vector2, height_vel: float, spin: float) -> void:
	## Client-only visual; host already applied HP.
	if Net.is_server(self) and not GameState.test_mode:
		return
	blast_origin = origin
	last_hit_dir = (global_position - origin).normalized() if (global_position - origin).length_squared() > 0.0001 else Vector2(-1, 0)
	var lethal := amount >= hp or not alive or dying
	if lethal or dying or not alive:
		last_blast_kill = true
		if not _death_started:
			alive = false
			_begin_death()
		_begin_blast_ragdoll(impulse, height_vel, spin, true)
	elif amount >= (data.max_hp if data else 90.0) * BlastSystem.HEAVY_STAGGER_HP_FRAC:
		_begin_blast_ragdoll(impulse * 0.55, height_vel * 0.42, spin * 0.45, false)


func is_blast_ragdolling() -> bool:
	return blast_ragdolling


func is_blast_settled() -> bool:
	return blast_settled


func _tick_trap_status(delta: float) -> void:
	if snag_timer > 0.0:
		snag_timer = maxf(0.0, snag_timer - delta)
		if snag_timer <= 0.0:
			snagged = false
	if trap_slow_timer > 0.0:
		trap_slow_timer = maxf(0.0, trap_slow_timer - delta)
		if trap_slow_timer <= 0.0:
			trap_slow_mult = 1.0
	if stagger_timer > 0.0:
		stagger_timer = maxf(0.0, stagger_timer - delta)


func is_quadruped() -> bool:
	return ZombieAnimationLibrary.is_quadruped(type_id)


func _force_quadruped_sprint() -> void:
	if not is_quadruped():
		return
	is_sprinter = true
	starts_running = true
	is_running = true


func _play_bark(play_anim: bool = true) -> void:
	AudioDirector.play("dog_bark")
	if play_anim and anim_sm:
		anim_sm.notify_bark()


func _maybe_spawn_bark() -> void:
	if not is_quadruped() or _spawn_barked:
		return
	_spawn_barked = true
	_play_bark()


func _play_attack_sfx() -> void:
	if is_quadruped():
		_play_bark(false)
	else:
		AudioDirector.play("bang")


func ignite(seconds: float, dps: float) -> void:
	if seconds <= 0.0 or dps <= 0.0 or not alive or dying:
		return
	burn_left = maxf(burn_left, seconds)
	burn_dps = maxf(burn_dps, dps)


func _tick_burn(delta: float) -> void:
	if burn_left <= 0.0 or not alive or dying:
		return
	if Net.has_peer(self) and not Net.is_server(self):
		return
	var step := minf(delta, burn_left)
	burn_left = maxf(0.0, burn_left - step)
	hp = maxf(0.0, hp - burn_dps * step)
	_update_hp_bar()
	if burn_left <= 0.0:
		burn_dps = 0.0
	if hp <= 0.0:
		_die()
		return
	if Net.is_server(self):
		_broadcast_sync()


func is_crawling() -> bool:
	return posture == CombatResolver.POSTURE_CRAWLING


func is_falling() -> bool:
	return posture == CombatResolver.POSTURE_FALLING


func _update_running(bx: float, player: Node2D) -> void:
	if is_crawling() or is_falling():
		is_running = false
		return
	var player_pos := player.global_position if player else Vector2(INF, INF)
	var dist := ZombiePacing.threat_distance(global_position, bx, player_pos)
	is_running = ZombiePacing.should_run_at_distance(dist, is_running, is_sprinter or starts_running)


func _face_barricade() -> void:
	if anim_sm:
		anim_sm.set_facing_x(_approach_dir())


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
	if dying or not alive or is_falling():
		return
	if attack_cd > 0.0:
		return
	attack_cd = data.attack_interval
	_play_attack_sfx()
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


func _auto_attack_humans_allowed() -> bool:
	## Headless smoke keeps the night running; one-hit-kill humans would wipe
	## the session if AI swings during fixture setup. Explicit `_attack_player`
	## / `damage_survivor` calls from tests still go through.
	return not GameState.test_mode


func _attack_player(p: Node2D) -> void:
	if dying or not alive or is_falling():
		return
	if attack_cd > 0.0:
		return
	attack_cd = data.attack_interval
	_play_attack_sfx()
	var pid: int = int(p.get("peer_id")) if "peer_id" in p else int(str(p.name))
	GameState.apply_player_damage(pid, data.player_attack_damage)
	if anim_sm:
		anim_sm.notify_attack()
	if Net.is_server(self):
		rpc("_net_attack")


func _maybe_attack_survivor() -> void:
	if dying or not alive or is_falling():
		return
	if not data.is_armed:
		return
	if attack_cd > 0.0:
		return
	if _strike_nearest_survivor(data.survivor_attack_damage, data.attack_interval * 1.4):
		AudioDirector.play("gun_pistol")


func _maybe_melee_survivor() -> void:
	if dying or not alive or is_falling():
		return
	if attack_cd > 0.0:
		return
	_strike_nearest_survivor(data.survivor_attack_damage if data else 18.0, data.attack_interval if data else 1.2, SurvivorPosts.MELEE_THREAT)


func _strike_nearest_survivor(amount: float, cooldown: float, max_range: float = 220.0) -> bool:
	var npc := _nearest_survivor_npc(max_range)
	if npc == null:
		return false
	var sid := str(npc.get("survivor_id"))
	GameState.damage_survivor(sid, amount)
	attack_cd = cooldown
	_play_attack_sfx()
	if anim_sm:
		anim_sm.notify_attack()
	if Net.is_server(self):
		rpc("_net_attack")
	return true


func _nearest_survivor_npc(max_range: float) -> Node2D:
	if not is_inside_tree():
		return null
	var best: Node2D = null
	var best_d := max_range
	for n in get_tree().get_nodes_in_group("survivor_npcs"):
		if not (n is Node2D):
			continue
		if n.get("dying") != null and bool(n.dying):
			continue
		var rec: Dictionary = {}
		if n.has_method("_record"):
			rec = n._record()
		if rec.is_empty() or not rec.get("alive", true):
			continue
		var d: float = global_position.distance_to((n as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func hit_zone_at(world_point: Vector2) -> String:
	var local := to_local(world_point)
	if _active_head_rect().has_point(local):
		return CombatResolver.HEAD_ZONE
	if _shape_contains(head, local):
		return CombatResolver.HEAD_ZONE
	if _active_leg_rect().has_point(local):
		return CombatResolver.LEG_ZONE
	if _shape_contains(legs, local):
		return CombatResolver.LEG_ZONE
	return CombatResolver.BODY_ZONE


func _shape_contains(area: Area2D, local: Vector2) -> bool:
	if area == null:
		return false
	var hs: CollisionShape2D = area.get_node_or_null("CollisionShape2D")
	if hs == null or not (hs.shape is RectangleShape2D):
		return false
	var rect := (hs.shape as RectangleShape2D)
	var r := Rect2(hs.position - rect.size * 0.5, rect.size)
	return r.has_point(local)


func clamp_to_walkable() -> void:
	if not is_inside_tree():
		return
	## Isolated unit-test instances sit under the test runner, not the night
	## Zombies folder — don't yank them onto the playfield.
	var host := get_parent()
	if host == null or str(host.name) != "Zombies":
		return
	var loc: LocationData = Catalog.get_location(GameState.location_id) if Catalog and GameState else null
	if loc:
		global_position = loc.clamp_movement(global_position)
	else:
		global_position = BarricadeSystem.clamp_walkable(global_position)


func base_world_scale() -> float:
	return ZombieAnimationLibrary.world_scale_for(type_id)


func world_scale() -> float:
	return PerspectiveScale.combined(base_world_scale(), global_position.y)


func head_hitbox_scale() -> float:
	## Head box size stays locked to the standard skinny zombie so headshots
	## remain the same precision target on tanky archetypes. Y-perspective
	## still applies so far/near lanes match the drawn sprite.
	return PerspectiveScale.combined(ZombieAnimationLibrary.world_scale_for("standard"), global_position.y)


func rendered_standing_height() -> float:
	return ZombieAnimationLibrary.standing_height_px(type_id)


func world_standing_height() -> float:
	return rendered_standing_height() * PerspectiveScale.at_y(global_position.y)


func display_standing_height() -> float:
	## On-screen height including map-scoped character_scale (Residential 2.28).
	return world_standing_height() * PerspectiveScale.map_character_scale()


func _quad_h() -> float:
	## Quadruped hitboxes track painted withers in on-screen pixels so a high-res
	## sheet (world_scale << 1) does not collapse the boxes to a few pixels.
	return maxf(display_standing_height(), 8.0)


func _scaled_rect(r: Rect2) -> Rect2:
	var s := world_scale()
	return Rect2(r.position * s, r.size * s)


func _active_head_rect() -> Rect2:
	var hs := head_hitbox_scale()
	var s := world_scale()
	var size := Vector2(20, 24) * hs
	if is_crawling() or is_falling():
		var facing := -1.0 if (anim_sm and anim_sm.facing_left) else 1.0
		if is_quadruped():
			var h := _quad_h()
			var snout := Vector2(0.55 * h * facing, -0.22 * h)
			size = Vector2(0.40 * h, 0.28 * h)
			return Rect2(snout - size * 0.5, size)
		var center_down := Vector2((8.0 * facing - 10.0 + 11.0) * s, (-20.0 + 9.0) * s)
		size = Vector2(22, 18) * hs
		return Rect2(center_down - size * 0.5, size)
	if is_quadruped():
		var facing := -1.0 if (anim_sm and anim_sm.facing_left) else 1.0
		var h := _quad_h()
		var snout := Vector2(0.78 * h * facing, -0.86 * h)
		size = Vector2(0.44 * h, 0.38 * h)
		return Rect2(snout - size * 0.5, size)
	var center := Vector2(0.0, -82.0) * s
	return Rect2(center - size * 0.5, size)


func _active_leg_rect() -> Rect2:
	if is_crawling() or is_falling():
		var facing := -1.0 if (anim_sm and anim_sm.facing_left) else 1.0
		if is_quadruped():
			var h := _quad_h()
			var size := Vector2(0.50 * h, 0.22 * h)
			var center := Vector2(-0.40 * h * facing, -0.12 * h)
			return Rect2(center - size * 0.5, size)
		return _scaled_rect(Rect2(Vector2(-22.0 * facing - 10.0, -14.0), Vector2(22, 16)))
	if is_quadruped():
		var facing := -1.0 if (anim_sm and anim_sm.facing_left) else 1.0
		var h := _quad_h()
		var size := Vector2(1.05 * h, 0.36 * h)
		var center := Vector2(-0.08 * h * facing, -0.22 * h)
		return Rect2(center - size * 0.5, size)
	return _scaled_rect(LEG_LOCAL_RECT)


func head_world_center() -> Vector2:
	return to_global(_active_head_rect().get_center())


func apply_knockback(dir: Vector2, force: float) -> void:
	if not alive or dying or force <= 0.01:
		return
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector2(-1.0, 0.0)
	global_position += d * clampf(force * 0.14, 6.0, 22.0)


func _begin_blast_ragdoll(impulse: Vector2, height_vel: float, spin: float, lethal: bool) -> void:
	blast_ragdolling = true
	blast_staggering = not lethal
	blast_settled = false
	blast_vel = impulse
	blast_height = maxf(blast_height, 8.0)
	blast_height_vel = maxf(height_vel, 140.0)
	blast_spin = spin
	blast_bounces = 0
	_blast_blood_cool = 0.0
	_corpse_linger = -1.0
	if sprite:
		_sprite_rest_y = sprite.position.y
		sprite.pause()
	if lethal:
		last_blast_kill = true
		collision_layer = 0
		collision_mask = 0
		_spawn_blast_gibs(impulse)
	_spawn_blast_impact(true)


func _tick_blast_ragdoll(delta: float) -> void:
	if blast_settled:
		_apply_blast_sprite_pose()
		return
	_blast_blood_cool = maxf(0.0, _blast_blood_cool - delta)
	blast_height_vel -= BLAST_GRAVITY * delta
	blast_height += blast_height_vel * delta
	global_position += blast_vel * delta
	_clamp_blast_to_walkable()
	if blast_height <= 0.0:
		blast_height = 0.0
		if absf(blast_height_vel) > 90.0 and blast_bounces < 3:
			blast_height_vel = -blast_height_vel * BLAST_BOUNCE
			blast_vel *= 0.62
			blast_spin *= 0.55
			blast_bounces += 1
			_spawn_blast_impact(false)
		else:
			blast_height_vel = 0.0
			blast_vel.x = move_toward(blast_vel.x, 0.0, BLAST_SKID * delta)
			blast_vel.y = move_toward(blast_vel.y, 0.0, BLAST_SKID * delta)
			blast_spin = move_toward(blast_spin, 0.0, 10.0 * delta)
			if blast_vel.length() < 18.0 and absf(blast_spin) < 0.4:
				_settle_blast_ragdoll()
	_apply_blast_sprite_pose(delta)
	if ground_shadow:
		ground_shadow.position = Vector2(0.0, 2.0)
		ground_shadow.modulate.a = clampf(0.38 - blast_height / 280.0, 0.12, 0.4)


func _apply_blast_sprite_pose(delta: float = 0.016) -> void:
	if sprite == null:
		return
	sprite.position.y = _sprite_rest_y - blast_height
	if not blast_settled:
		sprite.rotation += blast_spin * delta
		return
	var side := 1.0 if last_hit_dir.x >= 0.0 else -1.0
	sprite.rotation = move_toward(sprite.rotation, side * PI * 0.52, 10.0 * delta)
	sprite.position.y = move_toward(sprite.position.y, 10.0 * world_scale(), 90.0 * delta)


func _settle_blast_ragdoll() -> void:
	blast_vel = Vector2.ZERO
	blast_height = 0.0
	blast_height_vel = 0.0
	if blast_staggering and alive and not dying:
		blast_ragdolling = false
		blast_staggering = false
		blast_settled = false
		if sprite:
			sprite.rotation = 0.0
			sprite.position.y = _sprite_rest_y
			if anim_sm:
				anim_sm.locked = false
				anim_sm.notify_hit("body")
		return
	blast_settled = true
	blast_spin = 0.0
	if anim_sm:
		anim_sm.death_done = true
	_spawn_blast_impact(false)


func _clamp_blast_to_walkable() -> void:
	var loc: LocationData = Catalog.get_location(GameState.location_id)
	if loc == null:
		return
	global_position.x = clampf(global_position.x, loc.walkable_min_x, loc.walkable_max_x)
	global_position.y = clampf(global_position.y, loc.walkable_min_y, loc.walkable_max_y)


func _spawn_blast_gibs(impulse: Vector2) -> void:
	if GameState.test_mode and impulse.length() < 200.0:
		return
	var gy := global_position.y + 2.0
	var sc := world_scale()
	if impulse.length() >= 240.0:
		ZombieArmGib.spawn(self, global_position + Vector2(0.0, -52.0 * sc), impulse.rotated(0.4) * 0.55 + Vector2(0, -80), blast_spin * 1.4, gy, type_id)
		ZombieLegGib.spawn(self, global_position + Vector2(0.0, -18.0 * sc), impulse.rotated(-0.35) * 0.48 + Vector2(0, -40), blast_spin * 0.6, gy, type_id)
	for i in range(3 if GameState.test_mode else 5):
		ZombieGoreChunk.spawn(self, global_position + Vector2(0.0, -40.0 * sc), impulse.rotated(randf_range(-0.7, 0.7)) * randf_range(0.3, 0.7) + Vector2(0, -60), 8.0, "body", gy)


func _spawn_blast_impact(airborne: bool) -> void:
	if not is_inside_tree():
		return
	if _blast_blood_cool > 0.0 and not airborne:
		return
	_blast_blood_cool = 0.12
	var parent: Node = get_parent()
	if parent == null:
		return
	var dust := Sprite2D.new()
	dust.texture = SpriteFactory.blast_dust_texture()
	dust.centered = true
	dust.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	dust.global_position = global_position + Vector2(0.0, 2.0)
	dust.z_index = 22
	dust.modulate = Color(0.52, 0.44, 0.30, 0.8)
	parent.add_child(dust)
	var tw := dust.create_tween()
	tw.tween_property(dust, "modulate:a", 0.0, 0.32)
	tw.parallel().tween_property(dust, "scale", Vector2(2.0, 1.15), 0.32)
	tw.finished.connect(dust.queue_free)
	for i in range(4 if last_blast_kill else 2):
		var b := Sprite2D.new()
		b.texture = SpriteFactory.blast_blood_spray_texture()
		b.centered = true
		b.global_position = global_position + Vector2(randf_range(-10.0, 10.0), randf_range(-18.0, -4.0))
		b.rotation = randf_range(-0.8, 0.8)
		b.z_index = 56
		parent.add_child(b)
		var btw := b.create_tween()
		btw.tween_property(b, "modulate:a", 0.0, 0.4)
		btw.parallel().tween_property(b, "position", b.position + Vector2(randf_range(-16, 16), randf_range(6, 18)), 0.4)
		btw.finished.connect(b.queue_free)


@rpc("authority", "call_remote", "reliable")
func _net_blast_ragdoll(ix: float, iy: float, height_vel: float, spin: float, lethal: bool, dismember: bool) -> void:
	if not is_inside_tree():
		return
	var impulse := Vector2(ix, iy)
	if lethal:
		last_blast_kill = true
		if not _death_started:
			alive = false
			_begin_death()
		_begin_blast_ragdoll(impulse, height_vel, spin, true)
		if not dismember:
			return
	elif not dying:
		_begin_blast_ragdoll(impulse * 0.55, height_vel * 0.42, spin * 0.45, false)


func take_hit(weapon: WeaponData, zone: String, _from_peer: int = 1, hit_dir: Vector2 = Vector2.ZERO, distance: float = 0.0) -> void:
	if not alive or dying:
		return
	if hit_dir.length_squared() > 0.0001:
		last_hit_dir = hit_dir.normalized()
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "server_hit", weapon.id, zone, last_hit_dir.x, last_hit_dir.y, distance)
		return
	_apply_weapon_hit(weapon, zone, distance)


@rpc("any_peer", "call_remote", "reliable")
func server_hit(weapon_id: String, zone: String, dir_x: float = 0.0, dir_y: float = 0.0, distance: float = 0.0) -> void:
	if not Net.is_server(self):
		return
	if absf(dir_x) + absf(dir_y) > 0.001:
		last_hit_dir = Vector2(dir_x, dir_y).normalized()
	_apply_weapon_hit(GameState.resolved_weapon(weapon_id), zone, distance)


func _apply_weapon_hit(weapon: WeaponData, zone: String, distance: float = 0.0) -> void:
	var state := {
		"hp": hp,
		"helmet_hp": helmet_hp,
		"helmet_absorb": data.helmet_absorb if data else 0.85,
		"has_helmet": has_helmet,
		"body_armor": data.body_armor if data else false,
	}
	var res := CombatResolver.apply_hit(state, weapon, zone, distance)
	hp = float(res.hp)
	helmet_hp = float(res.helmet_hp)
	has_helmet = bool(res.get("has_helmet", helmet_hp > 0.0))
	_update_hp_bar()
	if weapon and weapon.is_melee:
		apply_knockback(last_hit_dir, CombatResolver.melee_knockback(weapon))
	var stagger_s := float(res.get("stagger_seconds", 0.0))
	if stagger_s > 0.0 and not bool(res.get("killed", false)):
		apply_stagger(stagger_s)
	last_hit_zone = zone
	last_vest_blocked = bool(res.get("vest_blocked", false))
	last_helmet_broke = bool(res.get("helmet_broke", false))
	last_hit_was_headshot = bool(res.get("headshot", false))
	last_headshot_kill = zone == "head" and hp <= 0.0 and (bool(res.get("headshot", false)) or bool(res.get("instant_kill", false)))
	last_headshot_obliterate = last_headshot_kill and bool(res.get("high_overkill", false))
	if last_vest_blocked:
		AudioDirector.play("vest_ricochet")
		_spawn_vest_spark()
		if anim_sm:
			anim_sm.notify_hit(zone)
		if Net.is_server(self):
			rpc("_net_vest_spark", last_hit_dir.x, last_hit_dir.y)
			_broadcast_sync()
		return
	if last_helmet_broke:
		AudioDirector.play("helmet_break")
		if type_id == "riot_police":
			_knock_helmet_off(true)
			if Net.is_server(self):
				rpc("_net_helmet_knock", last_hit_dir.x, last_hit_dir.y)
		else:
			_apply_archetype_visual()
	elif zone == "head":
		AudioDirector.play("hit_head")
	else:
		AudioDirector.play("hit_body")
	if last_headshot_kill:
		_spawn_headshot_feedback()
		if Net.is_server(self):
			rpc("_net_headshot_fx", last_hit_dir.x, last_hit_dir.y, last_headshot_obliterate)
	var gore_changed := false
	var just_severed := false
	var sever_impulse := Vector2.ZERO
	var sever_spin := 0.0
	if hp > 0.0:
		var applied := _apply_torso_gore_and_sever(weapon, zone)
		gore_changed = bool(applied.get("gore", false))
		just_severed = bool(applied.get("severed", false))
		if applied.has("impulse"):
			sever_impulse = applied["impulse"]
		sever_spin = float(applied.get("spin", 0.0))
		_spawn_zone_gore(zone)
	if hp <= 0.0:
		_spawn_zone_gore(zone)
		_die()
	else:
		if CombatResolver.should_leg_knockdown(zone, posture):
			_begin_knockdown()
		elif anim_sm:
			anim_sm.notify_hit(zone)
		if Net.is_server(self):
			rpc("_net_hit", zone)
			if gore_changed:
				rpc("_net_stomach_gore", stomach_gore_level)
			if just_severed:
				rpc("_net_sever_arm", severed_side, global_position.x, global_position.y, sever_impulse.x, sever_impulse.y, sever_spin)
			_broadcast_sync()


func _die() -> void:
	if not alive:
		return
	alive = false
	GameState.zombies_alive = max(0, GameState.zombies_alive - 1)
	log_event_death()
	_begin_death()
	if Net.is_server(self):
		if last_blast_kill:
			## Blast deaths ride `_net_blast_ragdoll` so the join peer never
			## starts a normal death clip from an earlier `_sync_z`.
			return
		rpc("_net_death", last_headshot_kill, last_headshot_obliterate)
		_broadcast_sync()


func _begin_death() -> void:
	if _death_started:
		return
	_death_started = true
	dying = true
	alive = false
	velocity = Vector2.ZERO
	if type_id == "riot_police" and last_headshot_kill:
		## Headshot deaths (high or low overkill) must never show a helmet on a
		## blown-off / wounded head. Swap to the helmet-off sheet first.
		has_helmet = false
		_apply_helmet_visuals()
	_update_hp_bar()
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
	if arm:
		arm.collision_layer = 0
		arm.monitoring = false
		arm.monitorable = false
	if legs:
		legs.collision_layer = 0
		legs.monitoring = false
		legs.monitorable = false
	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape:
		shape.disabled = true
	set_physics_process(true)
	_refresh_wounded_sprite()
	if anim_sm:
		if last_blast_kill:
			anim_sm.notify_blast_death()
		else:
			anim_sm.notify_death(last_headshot_kill, last_headshot_obliterate)
	else:
		_corpse_linger = HEADSHOT_CORPSE_LINGER if last_headshot_kill else CORPSE_LINGER


func _ensure_ground_shadow() -> void:
	if ground_shadow == null:
		ground_shadow = get_node_or_null("GroundShadow") as Sprite2D
	if ground_shadow == null:
		ground_shadow = Sprite2D.new()
		ground_shadow.name = "GroundShadow"
		ground_shadow.centered = true
		ground_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		ground_shadow.z_index = -2
		add_child(ground_shadow)
	if ground_shadow.texture == null:
		ground_shadow.texture = SpriteFactory.contact_shadow_texture()


func _refresh_ground_shadow() -> void:
	_ensure_ground_shadow()
	if ground_shadow == null:
		return
	var crawl := is_crawling() or is_falling()
	ground_shadow.visible = true
	ground_shadow.position = Vector2(0.0, 2.0)
	var extra := 1.4 if dying else (1.15 if crawl else 1.0)
	if type_id == "heavy" or type_id == "fat":
		extra *= 1.18
	elif is_quadruped():
		extra *= 1.32
	ground_shadow.scale = ModelScale.shadow_scale(
		world_standing_height() * PerspectiveScale.map_character_scale(), extra
	)
	ground_shadow.modulate = Color(0.05, 0.04, 0.03, 0.4 if not dying else 0.22)


func _tick_death(delta: float) -> void:
	if blast_ragdolling:
		_tick_blast_ragdoll(delta)
		_refresh_ground_shadow()
		if blast_settled:
			if _corpse_linger < 0.0:
				_corpse_linger = BLAST_CORPSE_LINGER if last_blast_kill else CORPSE_LINGER
			_corpse_linger -= delta
			if _corpse_linger <= 0.0:
				queue_free()
		return
	if anim_sm:
		anim_sm.tick(delta)
	_sync_paper_doll()
	_refresh_ground_shadow()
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
	var sc := world_scale()
	sprite.scale = Vector2(sc, sc)
	var tint: Color = vis.get("tint", Color.WHITE)
	if type_id == "armored" and helmet_hp <= 0.0:
		tint = tint.lightened(0.12)
	sprite.modulate = tint
	_apply_helmet_visuals(false)
	var meta := ZombieAnimationLibrary.sheet_meta(sprite_set_id)
	if not meta.is_empty():
		var cell_h := float(meta.get("cell_height", 128.0))
		var baseline := float(meta.get("baseline", cell_h - 8.0))
		sprite.centered = true
		sprite.position = Vector2(0.0, (cell_h * 0.5 - baseline) * sc)
	_apply_posture_hitboxes()
	_refresh_wounded_sprite()
	_sync_gore_overlay_flip()
	_update_hp_bar()
	_sync_paper_doll()


func has_stomach_gore() -> bool:
	return stomach_gore_level > 0


func stomach_gore_visible() -> bool:
	if sprite and ZombieWounds.sprite_has_stomach_wound(sprite):
		return true
	return stomach_gore_level > 0


func overlay_gore_hidden() -> bool:
	return (
		(gore_overlay == null or not gore_overlay.visible)
		and (stump_overlay == null or not stump_overlay.visible)
		and (leg_stump_overlay == null or not leg_stump_overlay.visible)
		and (head_wound_overlay == null or not head_wound_overlay.visible)
	)


func shows_one_leg() -> bool:
	if paper_doll and paper_doll.has_any_leg_detached():
		return true
	return ZombieWounds.sprite_shows_one_leg(sprite) if sprite else leg_severed


func is_sprite_headless() -> bool:
	return ZombieWounds.sprite_is_headless(sprite) if sprite else last_headshot_kill


func is_one_armed() -> bool:
	return arm_severed


func _facing_left() -> bool:
	if anim_sm:
		return anim_sm.facing_left
	return velocity.x < 0.0


func _broadcast_sync() -> void:
	rpc(
		"_sync_z",
		global_position,
		hp,
		helmet_hp,
		alive,
		velocity.x,
		is_running,
		posture,
		stomach_gore_level,
		arm_severed,
		torso_firearm_hits,
		snagged,
		snag_timer,
		trap_slow_mult,
		trap_slow_timer,
		leg_severed,
		last_headshot_kill,
		last_headshot_obliterate,
		type_id,
		has_helmet
	)


func _ensure_hp_bar() -> void:
	if hp_bar_bg == null:
		hp_bar_bg = get_node_or_null("HpBarBg") as ColorRect
	if hp_bar_bg == null:
		hp_bar_bg = ColorRect.new()
		hp_bar_bg.name = "HpBarBg"
		add_child(hp_bar_bg)
	if hp_bar == null:
		hp_bar = get_node_or_null("HpBar") as ColorRect
	if hp_bar == null:
		hp_bar = ColorRect.new()
		hp_bar.name = "HpBar"
		add_child(hp_bar)
	_update_hp_bar()


func _update_hp_bar() -> void:
	if hp_bar == null or hp_bar_bg == null:
		return
	var mx := data.max_hp if data else 90.0
	var pct := clampf(hp / maxf(mx, 1.0), 0.0, 1.0)
	var map_s := PerspectiveScale.map_character_scale()
	var vis_h := display_standing_height()
	var width := (40.0 if type_id == "heavy" or type_id == "fat" else (32.0 if is_quadruped() else 28.0)) * map_s
	var bar_h := 4.0 * clampf(map_s, 1.0, 2.4)
	## Sit the bar a few pixels above the crown, not at hip height when the
	## map multiplies actors (Airline Dr. character_scale = 2.28). Quadrupeds
	## sit lower; keep the bar just above head/withers.
	var y := -vis_h - (10.0 if is_quadruped() else 8.0) * map_s
	hp_bar_bg.position = Vector2(-width * 0.5, y)
	hp_bar_bg.size = Vector2(width, bar_h)
	hp_bar_bg.color = Color(0.08, 0.06, 0.06, 0.85)
	hp_bar_bg.z_index = 20
	hp_bar.position = Vector2(-width * 0.5, y)
	hp_bar.size = Vector2(width * pct, bar_h)
	hp_bar.z_index = 21
	if pct > 0.55:
		hp_bar.color = Color(0.62, 0.18, 0.14, 1.0) if type_id == "heavy" or type_id == "fat" else Color(0.42, 0.16, 0.12, 1.0)
	elif pct > 0.28:
		hp_bar.color = Color(0.72, 0.42, 0.12, 1.0)
	else:
		hp_bar.color = Color(0.55, 0.12, 0.10, 1.0)
	var show := alive and not dying and mx > 0.0
	hp_bar.visible = show
	hp_bar_bg.visible = show


func _ensure_gore_nodes() -> void:
	if gore_overlay == null:
		gore_overlay = get_node_or_null("StomachGore") as Sprite2D
	if gore_overlay == null:
		gore_overlay = Sprite2D.new()
		gore_overlay.name = "StomachGore"
		add_child(gore_overlay)
	gore_overlay.centered = true
	gore_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	gore_overlay.position = ZombieGore.anchor_local("torso", world_scale())
	gore_overlay.z_index = 5
	gore_overlay.visible = false
	if stump_overlay == null:
		stump_overlay = get_node_or_null("ArmStump") as Sprite2D
	if stump_overlay == null:
		stump_overlay = Sprite2D.new()
		stump_overlay.name = "ArmStump"
		add_child(stump_overlay)
	stump_overlay.centered = true
	stump_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stump_overlay.texture = SpriteFactory.arm_stump_texture()
	stump_overlay.position = ZombieGore.anchor_local("arm", world_scale())
	stump_overlay.z_index = 6
	stump_overlay.visible = false
	if leg_stump_overlay == null:
		leg_stump_overlay = get_node_or_null("LegStump") as Sprite2D
	if leg_stump_overlay == null:
		leg_stump_overlay = Sprite2D.new()
		leg_stump_overlay.name = "LegStump"
		add_child(leg_stump_overlay)
	leg_stump_overlay.centered = true
	leg_stump_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	leg_stump_overlay.texture = SpriteFactory.leg_stump_texture()
	leg_stump_overlay.z_index = 6
	leg_stump_overlay.visible = false
	if head_wound_overlay == null:
		head_wound_overlay = get_node_or_null("HeadWound") as Sprite2D
	if head_wound_overlay == null:
		head_wound_overlay = Sprite2D.new()
		head_wound_overlay.name = "HeadWound"
		add_child(head_wound_overlay)
	head_wound_overlay.centered = true
	head_wound_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	head_wound_overlay.texture = SpriteFactory.anatomical_gore_texture("head", 1)
	head_wound_overlay.z_index = 7
	head_wound_overlay.visible = false
	_sync_gore_overlay_flip()


func _refresh_wounded_sprite() -> void:
	if sprite == null:
		return
	if not ZombieWounds.needs_wounds(stomach_gore_level, arm_severed, leg_severed, last_headshot_kill):
		return
	var frames: SpriteFrames = ZombieWounds.frames_for(
		sprite_set_id, stomach_gore_level, arm_severed, leg_severed, last_headshot_kill
	)
	if frames == null:
		return
	var anim := str(sprite.animation)
	var frame := sprite.frame
	var playing := sprite.is_playing()
	if sprite.sprite_frames == frames:
		return
	sprite.sprite_frames = frames
	if frames.has_animation(anim):
		sprite.animation = anim
		var n := frames.get_frame_count(anim)
		if n > 0:
			sprite.frame = clampi(frame, 0, n - 1)
		if playing:
			sprite.play(anim)


func _sync_gore_overlay_flip() -> void:
	## Wounds are baked into SpriteFrames. Overlay sprites stay hidden so gore
	## never floats off the body as a second texture.
	if gore_overlay:
		gore_overlay.visible = false
	if stump_overlay:
		stump_overlay.visible = false
	if leg_stump_overlay:
		leg_stump_overlay.visible = false
	if head_wound_overlay:
		head_wound_overlay.visible = false


func _apply_stomach_gore(level: int) -> void:
	stomach_gore_level = clampi(level, 0, ZombieGore.MAX_GORE_LEVEL)
	_ensure_gore_nodes()
	_refresh_wounded_sprite()
	_sync_gore_overlay_flip()


func _apply_torso_gore_and_sever(weapon: WeaponData, zone: String) -> Dictionary:
	var out := {"gore": false, "severed": false, "impulse": Vector2.ZERO, "spin": 0.0}
	if not ZombieGore.is_torso_zone(zone):
		return out
	var prev_hits := torso_firearm_hits
	torso_firearm_hits = ZombieGore.next_torso_hits(weapon, zone, torso_firearm_hits)
	var new_level := ZombieGore.gore_level_for_hits(torso_firearm_hits)
	if new_level != stomach_gore_level:
		_apply_stomach_gore(new_level)
		out["gore"] = true
	elif torso_firearm_hits > prev_hits and stomach_gore_level > 0:
		out["gore"] = true
	if ZombieGore.should_sever_arm(weapon, zone, torso_firearm_hits, arm_severed):
		var impulse := ZombieGore.arm_impulse_deterministic(_facing_left(), last_hit_dir) if GameState.test_mode else ZombieGore.arm_impulse(_facing_left(), last_hit_dir)
		var spin := ZombieGore.arm_spin(_facing_left())
		_apply_arm_severed(severed_side, global_position + ZombieGore.SHOULDER_LOCAL, impulse, spin, true)
		out["severed"] = true
		out["impulse"] = impulse
		out["spin"] = spin
	return out


func _apply_arm_severed(side: String, origin: Vector2, impulse: Vector2, spin: float, spawn_gib: bool) -> void:
	severed_side = side if side != "" else severed_side
	if not arm_severed:
		arm_severed = true
		if anim_sm:
			anim_sm.set_one_armed(true)
			if is_crawling():
				anim_sm.set_crawling(true)
			if not dying and alive:
				anim_sm.tick(0.0)
		_ensure_gore_nodes()
		_refresh_wounded_sprite()
		_sync_gore_overlay_flip()
	if spawn_gib and not _arm_gib_spawned:
		_arm_gib_spawned = true
		ZombieArmGib.spawn(self, origin, impulse, spin, global_position.y + 2.0, type_id)


func _spawn_zone_gore(zone: String) -> void:
	_ensure_gore_nodes()
	var sc := world_scale()
	var downed := is_crawling() or is_falling()
	var origin := to_global(ZombieGore.anchor_local(zone, sc, downed, _facing_left()))
	var dir := ZombieGore.spray_dir(zone, last_hit_dir, _facing_left())
	var n := ZombieGore.chunk_count(zone)
	if GameState.test_mode:
		n = mini(n, 2)
	for i in range(n):
		var impulse := ZombieGore.chunk_impulse(zone, last_hit_dir, _facing_left(), GameState.test_mode)
		ZombieGoreChunk.spawn(self, origin, impulse, 6.0 if _facing_left() else -6.0, zone, global_position.y + 2.0)
	if ZombieGore.canonicalize_zone(zone) == "leg":
		leg_severed = true
	_refresh_wounded_sprite()
	_sync_gore_overlay_flip()


func _begin_knockdown(broadcast: bool = true) -> void:
	if dying or not alive:
		return
	if posture != CombatResolver.POSTURE_STANDING:
		return
	posture = CombatResolver.POSTURE_FALLING
	is_running = false
	velocity = Vector2.ZERO
	_fall_u = 0.0
	_fall_impact_spawned = false
	_remember_sheet_fall_frame()
	leg_severed = true
	_apply_posture_hitboxes()
	_refresh_wounded_sprite()
	if anim_sm:
		anim_sm.notify_leg_knockdown()
	_sync_gore_overlay_flip()
	if not _leg_gib_spawned:
		_leg_gib_spawned = true
		var origin := to_global(ZombieGore.anchor_local("leg", world_scale(), false, _facing_left()))
		var away := -1.0 if _facing_left() else 1.0
		## Sheet gib hops back and tumbles. The rig path keeps the short toss.
		var impulse := Vector2(away * (110.0 if GameState.test_mode else randf_range(90.0, 140.0)), -36.0)
		var spin := 2.4 * away
		if paper_doll == null:
			## Hop back from the hip and tumble. Stay near the body so the
			## crawl-start distance check still sees the leg.
			var back := 1.0 if _facing_left() else -1.0
			impulse = Vector2(back * 120.0, 30.0)
			spin = 7.0 * back
		var gy := global_position.y + 2.0
		if paper_doll:
			paper_doll.detach_part("leg_near", impulse, spin, gy)
		else:
			ZombieLegGib.spawn(self, origin, impulse, spin, gy, type_id)
	if broadcast and Net.is_server(self):
		rpc("_net_knockdown")
		_broadcast_sync()


func _remember_sheet_fall_frame() -> void:
	_sheet_fall_anim = ""
	_sheet_fall_frame = 0
	if sprite == null or sprite.sprite_frames == null:
		return
	var anim := str(sprite.animation)
	var right := not _facing_left()
	if anim.begins_with("walk") or anim.begins_with("run") or anim == "idle":
		_sheet_fall_anim = anim
		_sheet_fall_frame = sprite.frame
	else:
		_sheet_fall_anim = "walk_right" if right else "walk_left"
	if not sprite.sprite_frames.has_animation(_sheet_fall_anim):
		_sheet_fall_anim = "walk_right" if sprite.sprite_frames.has_animation("walk_right") else anim
		_sheet_fall_frame = 0
	var n := sprite.sprite_frames.get_frame_count(_sheet_fall_anim)
	if n > 0:
		_sheet_fall_frame = clampi(_sheet_fall_frame, 0, n - 1)
	var walk_tex: Texture2D = sprite.sprite_frames.get_frame_texture(_sheet_fall_anim, _sheet_fall_frame)
	var crawl_name := "crawl_left" if _facing_left() else "crawl_right"
	var crawl_tex: Texture2D = null
	if sprite.sprite_frames.has_animation(crawl_name):
		crawl_tex = sprite.sprite_frames.get_frame_texture(crawl_name, 0)
	_measure_sheet_fall(walk_tex, crawl_tex)


func _finish_sheet_fall() -> void:
	_clear_sheet_fall_visual()
	if anim_sm and anim_sm.has_method("abort_to_crawl"):
		anim_sm.abort_to_crawl()
	_enter_crawl()


func _clear_sheet_fall_visual() -> void:
	for node_name in ["CrawlFade", "HitBurst", "ImpactMark"]:
		var extra := get_node_or_null(node_name) as CanvasItem
		if extra:
			extra.visible = false
	if sprite == null:
		return
	sprite.rotation = 0.0
	sprite.modulate.a = 1.0
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if sprite.has_meta("crawl_frames_src"):
		sprite.sprite_frames = sprite.get_meta("crawl_frames_src")
	var sc := world_scale()
	sprite.scale = Vector2(sc, sc)
	var meta := ZombieAnimationLibrary.sheet_meta(sprite_set_id)
	if not meta.is_empty():
		var cell_h := float(meta.get("cell_height", 128.0))
		var baseline := float(meta.get("baseline", cell_h - 8.0))
		sprite.centered = true
		sprite.position = Vector2(0.0, (cell_h * 0.5 - baseline) * sc)


func pose_sheet_fall(u: float) -> void:
	## Capture/QA. Holds the legless crawler at a fall phase.
	_fall_u = clampf(u, 0.0, 1.0)
	if _sheet_fall_anim == "":
		_remember_sheet_fall_frame()
	_apply_sheet_fall()


func _strip_crawl_fringe() -> void:
	## Build a crawl-only copy with the bright silhouette rim removed.
	## The shared sheet stays untouched and is restored once the body is flat.
	if sprite == null or sprite.sprite_frames == null:
		return
	if sprite.has_meta("crawl_frames_clean"):
		return
	var src: SpriteFrames = sprite.sprite_frames
	var sf := src.duplicate(true) as SpriteFrames
	if sf == null:
		return
	for anim in ["crawl_right", "crawl_left"]:
		if not sf.has_animation(anim):
			continue
		var count := sf.get_frame_count(anim)
		for i in range(count):
			var tex: Texture2D = sf.get_frame_texture(anim, i)
			var cleaned := _fringe_cleaned_texture(tex)
			if cleaned == null:
				continue
			sf.set_frame(anim, i, cleaned, sf.get_frame_duration(anim, i))
	sprite.set_meta("crawl_frames_src", src)
	sprite.set_meta("crawl_frames_clean", sf)


func _use_crawl_frames(cleaned: bool) -> void:
	if sprite == null:
		return
	_strip_crawl_fringe()
	if not sprite.has_meta("crawl_frames_clean"):
		return
	var want: SpriteFrames = sprite.get_meta("crawl_frames_clean") if cleaned else sprite.get_meta("crawl_frames_src")
	if want == null or sprite.sprite_frames == want:
		return
	var anim := String(sprite.animation)
	var frame := sprite.frame
	sprite.sprite_frames = want
	if want.has_animation(anim):
		sprite.animation = anim
		sprite.frame = mini(frame, want.get_frame_count(anim) - 1)


func _fringe_cleaned_texture(tex: Texture2D) -> Texture2D:
	## The light halo is the tank's outer white rim plus the partial-alpha ring.
	## Drop the ring, recolor the rim that touches empty, and bleed body color
	## into the transparent texels a rotation would otherwise sample.
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return null
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a < 0.98:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	for _pass in range(2):
		var rim: Array[Vector2i] = []
		for y in range(h):
			for x in range(w):
				var c := img.get_pixel(x, y)
				if _is_fringe_light(c) and _pixel_touches_empty(img, x, y):
					rim.append(Vector2i(x, y))
		for p in rim:
			img.set_pixel(p.x, p.y, _nearest_body_color(img, p.x, p.y))
	_drop_light_specks(img)
	var dirs: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	for _bleed in range(2):
		var nxt := img.duplicate()
		for y in range(h):
			for x in range(w):
				if img.get_pixel(x, y).a > 0.2:
					continue
				var sr := 0.0
				var sg := 0.0
				var sb := 0.0
				var n := 0
				for d in dirs:
					var xx: int = x + d.x
					var yy: int = y + d.y
					if xx < 0 or yy < 0 or xx >= w or yy >= h:
						continue
					var s := img.get_pixel(xx, yy)
					if s.a < 0.85:
						continue
					sr += s.r
					sg += s.g
					sb += s.b
					n += 1
				if n > 0:
					nxt.set_pixel(x, y, Color(sr / float(n), sg / float(n), sb / float(n), 0.0))
		img = nxt
	return ImageTexture.create_from_image(img)


func _is_fringe_light(c: Color) -> bool:
	return c.a > 0.78 and c.r > 0.72 and c.g > 0.66 and c.b > 0.60 and absf(c.r - c.b) < 0.22


func _pixel_touches_empty(img: Image, x: int, y: int) -> bool:
	var w := img.get_width()
	var h := img.get_height()
	var dirs: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	for d in dirs:
		var xx: int = x + d.x
		var yy: int = y + d.y
		if xx < 0 or yy < 0 or xx >= w or yy >= h:
			return true
		if img.get_pixel(xx, yy).a < 0.31:
			return true
	return false


func _nearest_body_color(img: Image, x: int, y: int) -> Color:
	var w := img.get_width()
	var h := img.get_height()
	for rad in range(1, 7):
		for yy in range(y - rad, y + rad + 1):
			for xx in range(x - rad, x + rad + 1):
				if xx < 0 or yy < 0 or xx >= w or yy >= h:
					continue
				var c := img.get_pixel(xx, yy)
				if c.a < 0.78 or _is_fringe_light(c):
					continue
				return c
	var keep := img.get_pixel(x, y)
	keep.r *= 0.45
	keep.g *= 0.40
	keep.b *= 0.38
	return keep


func _drop_light_specks(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var seen := {}
	var dirs: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	for y in range(h):
		for x in range(w):
			var start := Vector2i(x, y)
			if seen.has(start) or not _is_fringe_light(img.get_pixel(x, y)):
				continue
			var stack: Array[Vector2i] = [start]
			var comp: Array[Vector2i] = []
			seen[start] = true
			while stack.size() > 0:
				var p: Vector2i = stack.pop_back()
				comp.append(p)
				for d in dirs:
					var q := Vector2i(p.x + d.x, p.y + d.y)
					if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
						continue
					if seen.has(q) or not _is_fringe_light(img.get_pixel(q.x, q.y)):
						continue
					seen[q] = true
					stack.append(q)
			if comp.size() <= 6:
				for speck in comp:
					img.set_pixel(speck.x, speck.y, Color(0, 0, 0, 0))


func _apply_sheet_fall() -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if _sheet_fall_anim == "":
		_remember_sheet_fall_frame()
	_strip_crawl_fringe()
	var u := clampf(_fall_u, 0.0, 1.0)
	## Ease-in around the planted stump: hang, then accelerate onto the chest.
	var ease := u * u
	if u > 0.97:
		ease = 1.0
	var sign := -1.0 if not _facing_left() else 1.0
	var rot := sign * SHEET_NOSE_UP * (1.0 - ease)
	var squash := 0.0
	if u > 0.82 and u < 1.0:
		squash = sin((u - 0.82) / 0.18 * PI) * 0.14
	var sc := world_scale()
	var sy := sc * (1.0 - squash * 0.65)
	var sx := sc * (1.0 + squash)
	var crawl := "crawl_left" if _facing_left() else "crawl_right"
	## Trimmed cells only while the sprite is turned. Flat crawl stays the sheet.
	_use_crawl_frames(absf(rot) > 0.02)
	if sprite.sprite_frames.has_animation(crawl):
		sprite.animation = crawl
		sprite.frame = 0
		sprite.pause()
	sprite.centered = true
	var tint := sprite.modulate
	tint.a = 1.0
	sprite.modulate = tint
	sprite.scale = Vector2(sx, sy)
	sprite.rotation = rot
	## Linear filtering turns the cell's edge texels into a light halo once rotated.
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if absf(rot) > 0.02 else CanvasItem.TEXTURE_FILTER_LINEAR
	var meta := ZombieAnimationLibrary.sheet_meta(sprite_set_id)
	var cell_h := float(meta.get("cell_height", 128.0))
	var baseline := float(meta.get("baseline", cell_h - 8.0))
	var rest := Vector2(0.0, (cell_h * 0.5 - baseline) * sc)
	var stump_s := Vector2(_stump_off.x * sx, _stump_off.y * sy)
	## Rotate around the stump, then drop the whole sprite so the solid
	## bottom — not a one-pixel blood drip — sits on the lane.
	var pivot := rest + stump_s
	sprite.position = pivot - stump_s.rotated(rot)
	var shift := _pin_solid_bottom_to_ground()
	pivot.y += shift
	var ghost := get_node_or_null("CrawlFade") as CanvasItem
	if ghost:
		ghost.visible = false
	var burst := _ensure_hit_burst()
	burst.visible = u < 0.50
	## Cover the cut where the stump meets the grass.
	burst.position = Vector2(pivot.x, 0.0)
	burst.scale = Vector2(sc, sc)
	var mark := _ensure_impact_mark()
	mark.visible = u >= 0.86
	mark.position = Vector2(pivot.x, 0.0)
	mark.scale = Vector2(sc, sc)


func _pin_solid_bottom_to_ground() -> float:
	## Shift the sprite so the lowest wide row of opaque pixels sits on y=0.
	## A one-pixel drip does not count, or the hip hangs in the air above it.
	if sprite == null or sprite.sprite_frames == null:
		return 0.0
	var tex: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return 0.0
	var img := tex.get_image()
	if img == null:
		return 0.0
	var center := Vector2(img.get_width(), img.get_height()) * 0.5
	var rot := sprite.rotation
	var sc := sprite.scale
	var bins: Dictionary = {}
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).a < 0.4:
				continue
			var local := Vector2((float(x) - center.x) * sc.x, (float(y) - center.y) * sc.y)
			var wy: float = sprite.position.y + local.rotated(rot).y
			var key := int(floor(wy / 3.0))
			bins[key] = int(bins.get(key, 0)) + 1
	if bins.is_empty():
		return 0.0
	var keys: Array = bins.keys()
	keys.sort()
	## Largest world y is the bottom of the sprite. Skip thin drip bins.
	var solid := 0.0
	var found := false
	for i in range(keys.size() - 1, -1, -1):
		var k = keys[i]
		if int(bins[k]) >= 6:
			solid = float(k) * 3.0 + 3.0
			found = true
			break
	if not found:
		return 0.0
	sprite.position.y -= solid
	return -solid


func _measure_sheet_fall(_walk_tex: Texture2D, crawl_tex: Texture2D) -> void:
	_stump_off = _extreme_offset(crawl_tex, _facing_left(), true)


func _extreme_offset(tex: Texture2D, facing_left: bool, _stump: bool) -> Vector2:
	## Grass contact: lowest pixels of the back half (stump / planted knee).
	## Not the hip centroid, which sits at walk height and leaves him floating.
	if tex == null:
		return Vector2(-30.0, 54.0)
	var img := tex.get_image()
	if img == null:
		return Vector2(-30.0, 54.0)
	var sz := img.get_size()
	var min_x := sz.x
	var max_x := -1
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a < 0.35:
				continue
			if x < min_x:
				min_x = x
			if x > max_x:
				max_x = x
	if max_x < min_x:
		return Vector2(-30.0, 54.0)
	## Back 30% of the body, not the cell. The hands are the lowest pixels
	## and sit at the front; pivoting there plants the head and floats the hip.
	var span := float(max_x - min_x)
	var back_lo := float(min_x)
	var back_hi := float(min_x) + span * 0.30
	if facing_left:
		back_lo = float(max_x) - span * 0.30
		back_hi = float(max_x)
	var max_y := -1
	var row_n: Array[int] = []
	row_n.resize(img.get_height())
	for y in range(img.get_height()):
		var count := 0
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a < 0.35:
				continue
			if float(x) < back_lo or float(x) > back_hi:
				continue
			count += 1
		row_n[y] = count
		if count > 0 and y > max_y:
			max_y = y
	if max_y < 4:
		return Vector2(-30.0, 54.0)
	## The lowest pixels are a one-pixel blood drip. Step up to the solid stump.
	var solid_y := max_y
	while solid_y > 4 and row_n[solid_y] < 8:
		solid_y -= 1
	var sum := Vector2.ZERO
	var n := 0
	for y in range(maxi(solid_y - 1, 0), solid_y + 1):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a < 0.35:
				continue
			if float(x) < back_lo or float(x) > back_hi:
				continue
			sum += Vector2(float(x), float(y))
			n += 1
	if n < 3:
		return Vector2(-30.0, 54.0)
	return sum / float(n) - sz * 0.5


func _ensure_hit_burst() -> Node2D:
	var burst := get_node_or_null("HitBurst") as Node2D
	if burst:
		return burst
	burst = Node2D.new()
	burst.name = "HitBurst"
	burst.z_index = 8
	burst.visible = false
	add_child(burst)
	## Mist, blurred and faded at the rim so the cut reads as paint, not a red square.
	var mist := Sprite2D.new()
	mist.name = "Mist"
	mist.centered = true
	mist.texture = _soft_burst_texture()
	mist.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mist.scale = Vector2(0.42, 0.36)
	mist.position = Vector2(0, -4)
	burst.add_child(mist)
	var drop_tex := _soft_droplet_texture()
	var spots: Array[Vector2] = [
		Vector2(-16, -12), Vector2(14, -14), Vector2(-10, 8), Vector2(12, 6), Vector2(2, -18),
	]
	for i in range(spots.size()):
		var d := Sprite2D.new()
		d.name = "Drop%d" % i
		d.centered = true
		d.texture = drop_tex
		d.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		d.scale = Vector2(0.32, 0.32)
		d.position = spots[i]
		d.rotation = float(i) * 0.9
		d.modulate = Color(0.55, 0.08, 0.06, 0.95)
		burst.add_child(d)
	return burst


func _soft_burst_texture() -> Texture2D:
	var mist := SpriteFactory.blood_mist_texture()
	if mist == null:
		return mist
	var src := mist.get_image()
	if src == null:
		return mist
	src = src.duplicate()
	if src.is_compressed():
		src.decompress()
	var canvas := Image.create(80, 80, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0, 0, 0, 0))
	var src_rect := Rect2i(0, 0, src.get_width(), src.get_height())
	canvas.blend_rect(src, src_rect, Vector2i(22, 22))
	canvas.blend_rect(src, src_rect, Vector2i(10, 28))
	canvas.blend_rect(src, src_rect, Vector2i(32, 12))
	canvas.resize(160, 160, Image.INTERPOLATE_BILINEAR)
	canvas = _blur_image(canvas, 4)
	var w := canvas.get_width()
	var h := canvas.get_height()
	for y in range(h):
		for x in range(w):
			var c := canvas.get_pixel(x, y)
			var nx := (float(x) + 0.5) / float(w) - 0.5
			var ny := (float(y) + 0.5) / float(h) - 0.5
			var d := sqrt(nx * nx * 2.56 + ny * ny * 4.0)
			var t := clampf((0.48 - d) / 0.34, 0.0, 1.0)
			var fall := t * t * (3.0 - 2.0 * t)
			var grain := 0.90 + 0.10 * float((x * 13 + y * 7) % 5) / 5.0
			var a := minf(0.96, c.a * 1.8 * fall * grain)
			var core := clampf(1.0 - d / 0.16, 0.0, 1.0)
			core *= core
			a = maxf(a, 0.90 * core)
			var r := c.r
			var g := c.g
			var b := c.b
			if core > 0.2:
				r = maxf(r, 0.58 * core)
				g = maxf(g, 0.07 * core)
				b = maxf(b, 0.06 * core)
			canvas.set_pixel(x, y, Color(r, g, b, a))
	return ImageTexture.create_from_image(canvas)


func _soft_droplet_texture() -> Texture2D:
	var drop := SpriteFactory.blood_droplet_texture()
	if drop == null:
		return drop
	var img := drop.get_image()
	if img == null:
		return drop
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_BILINEAR)
	img = _blur_image(img, 1)
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			var nx := (float(x) + 0.5) / float(w) - 0.5
			var ny := (float(y) + 0.5) / float(h) - 0.5
			var d := sqrt(nx * nx * 4.0 + ny * ny * 1.96)
			var t := clampf((1.0 - d) / 0.6, 0.0, 1.0)
			var fall := t * t * (3.0 - 2.0 * t)
			img.set_pixel(x, y, Color(c.r * 0.75, c.g * 0.6, c.b * 0.6, minf(1.0, c.a * fall * 1.2)))
	return ImageTexture.create_from_image(img)


func _blur_image(img: Image, radius: int) -> Image:
	## Separable box blur on premultiplied color so the mist edge fades instead of stepping.
	var current := img
	for _axis in range(2):
		var horizontal := _axis == 0
		var w := current.get_width()
		var h := current.get_height()
		var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in range(h):
			for x in range(w):
				var sr := 0.0
				var sg := 0.0
				var sb := 0.0
				var sa := 0.0
				var n := 0
				for k in range(-radius, radius + 1):
					var xx: int = x + (k if horizontal else 0)
					var yy: int = y + (0 if horizontal else k)
					xx = clampi(xx, 0, w - 1)
					yy = clampi(yy, 0, h - 1)
					var c := current.get_pixel(xx, yy)
					sr += c.r * c.a
					sg += c.g * c.a
					sb += c.b * c.a
					sa += c.a
					n += 1
				var a := sa / float(n)
				if a < 0.004:
					out.set_pixel(x, y, Color(0, 0, 0, 0))
				else:
					out.set_pixel(x, y, Color(sr / sa, sg / sa, sb / sa, a))
		current = out
	return current


func _ensure_impact_mark() -> Node2D:
	var mark := get_node_or_null("ImpactMark") as Node2D
	if mark:
		return mark
	mark = Node2D.new()
	mark.name = "ImpactMark"
	mark.z_index = 6
	mark.visible = false
	add_child(mark)
	var dust := Sprite2D.new()
	dust.centered = true
	dust.texture = SpriteFactory.blast_dust_texture()
	dust.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dust.scale = Vector2(1.2, 0.75)
	dust.position = Vector2(6, -1)
	mark.add_child(dust)
	var decal := Sprite2D.new()
	decal.centered = true
	decal.texture = SpriteFactory.blood_ground_decal_texture()
	decal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	decal.scale = Vector2(0.85, 0.5)
	mark.add_child(decal)
	return mark


func _enter_crawl() -> void:
	if dying or not alive:
		return
	if posture == CombatResolver.POSTURE_CRAWLING:
		return
	_clear_sheet_fall_visual()
	posture = CombatResolver.POSTURE_CRAWLING
	is_running = false
	if anim_sm:
		if arm_severed:
			anim_sm.set_one_armed(true)
		anim_sm.set_crawling(true)
	_apply_posture_hitboxes()
	_refresh_wounded_sprite()
	_sync_gore_overlay_flip()
	_sync_paper_doll()
	if Net.is_server(self):
		_broadcast_sync()


func _apply_remote_posture(p_posture: String) -> void:
	if p_posture == CombatResolver.POSTURE_CRAWLING:
		_enter_crawl()
	elif p_posture == CombatResolver.POSTURE_FALLING and posture == CombatResolver.POSTURE_STANDING:
		_begin_knockdown(false)


func _apply_posture_hitboxes() -> void:
	var facing := -1.0 if (anim_sm and anim_sm.facing_left) else 1.0
	var s := world_scale()
	var hs := head_hitbox_scale()
	var tank := type_id == "heavy" or type_id == "fat"
	var dog := is_quadruped()
	var phys := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if is_crawling() or is_falling():
		if dog:
			var h := _quad_h()
			_set_rect(head, Vector2(0.55 * h * facing, -0.22 * h), Vector2(0.40 * h, 0.28 * h))
			_set_rect(body, Vector2(0.04 * h * facing, -0.16 * h), Vector2(1.20 * h, 0.28 * h))
			_set_rect(arm, Vector2(0.30 * h * facing, -0.20 * h), Vector2(0.32 * h, 0.22 * h))
			_set_rect(legs, Vector2(-0.40 * h * facing, -0.12 * h), Vector2(0.50 * h, 0.22 * h))
			_set_rect_node(phys, Vector2(0.0, -0.14 * h), Vector2(1.30 * h, 0.28 * h))
		else:
			_set_rect(head, Vector2(18.0 * facing, -12.0) * s, Vector2(16, 14) * hs)
			_set_rect(body, Vector2(2.0 * facing, -8.0) * s, Vector2(32 if tank else 28, 14) * s)
			_set_rect(arm, Vector2(10.0 * facing, -10.0) * s, Vector2(14, 12) * s)
			_set_rect(legs, Vector2(-16.0 * facing, -6.0) * s, Vector2(20, 12) * s)
			_set_rect_node(phys, Vector2(0.0, -8.0) * s, Vector2(44 if tank else 40, 16) * s)
	elif dog:
		var h := _quad_h()
		_set_rect(head, Vector2(0.78 * h * facing, -0.86 * h), Vector2(0.44 * h, 0.38 * h))
		_set_rect(body, Vector2(0.04 * h * facing, -0.50 * h), Vector2(1.18 * h, 0.48 * h))
		_set_rect(arm, Vector2(0.38 * h * facing, -0.62 * h), Vector2(0.36 * h, 0.32 * h))
		_set_rect(legs, Vector2(-0.08 * h * facing, -0.22 * h), Vector2(1.05 * h, 0.36 * h))
		_set_rect_node(phys, Vector2(0.0, -0.40 * h), Vector2(1.28 * h, 0.64 * h))
	else:
		_set_rect(head, Vector2(0.0, -82.0) * s, Vector2(20, 24) * hs)
		_set_rect(body, Vector2(0.0, -52.0 if tank else -58.0) * s, Vector2(32 if tank else 24, 34 if tank else 28) * s)
		_set_rect(arm, Vector2(8.0, -52.0) * s, Vector2(16, 22) * s)
		_set_rect(legs, Vector2(0.0, -21.0) * s, Vector2(32 if tank else 28, 42) * s)
		_set_rect_node(phys, Vector2(0.0, -34.0) * s, Vector2(30 if tank else 24, 64) * s)


func _set_rect(area: Area2D, pos: Vector2, size: Vector2) -> void:
	if area == null:
		return
	_set_rect_node(area.get_node_or_null("CollisionShape2D") as CollisionShape2D, pos, size)


func _set_rect_node(shape_node: CollisionShape2D, pos: Vector2, size: Vector2) -> void:
	if shape_node == null:
		return
	shape_node.position = pos
	if shape_node.shape is RectangleShape2D:
		var rect := (shape_node.shape as RectangleShape2D).duplicate() as RectangleShape2D
		rect.size = size
		shape_node.shape = rect


@rpc("unreliable", "authority", "call_remote")
func _sync_z(
	pos: Vector2,
	p_hp: float,
	p_helm: float,
	p_alive: bool,
	vx: float = 0.0,
	p_running: bool = false,
	p_posture: String = "standing",
	p_gore: int = 0,
	p_arm_severed: bool = false,
	p_torso_hits: int = 0,
	p_snagged: bool = false,
	p_snag_timer: float = 0.0,
	p_slow: float = 1.0,
	p_slow_timer: float = 0.0,
	p_leg_severed: bool = false,
	p_headless: bool = false,
	p_high_overkill: bool = false,
	p_type_id: String = "",
	p_has_helmet: bool = true
) -> void:
	if not is_inside_tree():
		return
	if p_type_id != "":
		apply_replicated_type(p_type_id, false)
	if p_headless:
		last_headshot_kill = true
		last_hit_was_headshot = true
		last_headshot_obliterate = p_high_overkill
	if dying or _death_started or blast_ragdolling:
		if p_headless and anim_sm:
			_retarget_headshot_death(p_high_overkill)
		return
	var type_changed := p_type_id != "" and p_type_id != type_id
	if type_changed:
		type_id = p_type_id
		data = Catalog.get_zombie(type_id)
	global_position = pos
	hp = p_hp
	helmet_hp = p_helm
	var helmet_was := has_helmet
	has_helmet = bool(p_has_helmet) and helmet_hp > 0.0
	_update_hp_bar()
	if type_changed:
		_setup_animation()
	if helmet_was and not has_helmet and type_id == "riot_police":
		_knock_helmet_off(not _helmet_prop_spawned)
	velocity.x = vx
	snagged = p_snagged
	snag_timer = p_snag_timer
	trap_slow_mult = p_slow
	trap_slow_timer = p_slow_timer
	is_running = (p_running or is_sprinter or starts_running) and p_posture == CombatResolver.POSTURE_STANDING
	_apply_remote_posture(p_posture)
	torso_firearm_hits = maxi(torso_firearm_hits, p_torso_hits)
	if p_gore > stomach_gore_level:
		_apply_stomach_gore(p_gore)
	if p_arm_severed and not arm_severed:
		_apply_arm_severed(severed_side, global_position + ZombieGore.SHOULDER_LOCAL, Vector2.ZERO, 0.0, false)
	if p_leg_severed:
		leg_severed = true
	if not p_alive:
		alive = false
		_begin_death()
		return
	alive = p_alive
	if anim_sm:
		anim_sm.set_facing_x(vx if absf(vx) > 0.12 else 1.0)
		anim_sm.set_moving(absf(vx) > 3.0)
		anim_sm.set_one_armed(arm_severed)
		anim_sm.set_running(is_running)
		if is_crawling():
			anim_sm.set_crawling(true)
	_apply_archetype_visual()
	_refresh_wounded_sprite()
	_sync_gore_overlay_flip()


@rpc("authority", "call_remote", "reliable")
func _net_stomach_gore(level: int) -> void:
	if not is_inside_tree():
		return
	_apply_stomach_gore(level)


@rpc("authority", "call_remote", "reliable")
func _net_sever_arm(side: String, ox: float, oy: float, ix: float, iy: float, spin: float) -> void:
	if not is_inside_tree():
		return
	_apply_arm_severed(side, Vector2(ox, oy) + ZombieGore.SHOULDER_LOCAL, Vector2(ix, iy), spin, true)


@rpc("authority", "call_remote", "reliable")
func _net_death(p_headshot: bool = false, p_high_overkill: bool = false) -> void:
	if not is_inside_tree():
		return
	if p_headshot:
		last_headshot_kill = true
		last_hit_was_headshot = true
		last_headshot_obliterate = p_high_overkill
	if _death_started:
		if p_headshot and anim_sm:
			_retarget_headshot_death(p_high_overkill)
		return
	alive = false
	_begin_death()


@rpc("unreliable", "authority", "call_remote")
func _net_hit(zone: String) -> void:
	if not is_inside_tree():
		return
	if not alive or dying:
		return
	if CombatResolver.should_leg_knockdown(zone, posture):
		_begin_knockdown(false)
		return
	if anim_sm:
		anim_sm.notify_hit(zone)


@rpc("authority", "call_remote", "reliable")
func _net_knockdown() -> void:
	if not is_inside_tree() or dying or not alive:
		return
	_begin_knockdown(false)


@rpc("authority", "call_remote", "reliable")
func _net_headshot_fx(dir_x: float = -1.0, dir_y: float = 0.0, p_high_overkill: bool = false) -> void:
	if not is_inside_tree():
		return
	last_hit_was_headshot = true
	last_headshot_kill = true
	last_headshot_obliterate = p_high_overkill
	if absf(dir_x) + absf(dir_y) > 0.001:
		last_hit_dir = Vector2(dir_x, dir_y).normalized()
	if (_death_started or dying) and anim_sm:
		_retarget_headshot_death(p_high_overkill)
	_spawn_headshot_feedback()


func _retarget_headshot_death(high_overkill: bool) -> void:
	if anim_sm == null:
		return
	var cur := str(anim_sm.current_animation())
	if cur == "crawl_death":
		return
	var want := ZombieAnimationLibrary.headshot_death_clip(high_overkill)
	if cur == want:
		return
	last_headshot_obliterate = high_overkill
	anim_sm.notify_death(true, high_overkill)
	_refresh_wounded_sprite()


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
	if is_quadruped():
		AudioDirector.play("dog_bark")
	if anim_sm and alive and not dying:
		anim_sm.notify_attack()


func _apply_helmet_visuals(_spawn_prop: bool = false) -> void:
	if sprite == null:
		return
	var want := _active_sprite_set()
	if sprite_set_id == want and sprite.sprite_frames != null:
		return
	var anim := str(sprite.animation)
	var frame := sprite.frame
	var playing := sprite.is_playing()
	sprite_set_id = want
	sprite.sprite_frames = SpriteFactory.zombie_sprite_frames(want)
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim):
		sprite.animation = anim
		var n := sprite.sprite_frames.get_frame_count(anim)
		if n > 0:
			sprite.frame = clampi(frame, 0, n - 1)
		if playing:
			sprite.play(anim)
	if anim_sm:
		anim_sm.bind(sprite)
	_refresh_wounded_sprite()


func _setup_paper_doll() -> void:
	if not ZombiePaperDoll.should_use(type_id):
		if paper_doll and is_instance_valid(paper_doll):
			paper_doll.queue_free()
		paper_doll = null
		if sprite:
			sprite.visible = true
		return
	if paper_doll == null or not is_instance_valid(paper_doll):
		paper_doll = ZombiePaperDoll.new()
		paper_doll.name = "PaperDoll"
		add_child(paper_doll)
	paper_doll.setup(self)
	paper_doll.set_world_scale(world_scale())
	_sync_paper_doll()


func _sync_paper_doll() -> void:
	## Sheet sprites while the body is intact or crawling. The cut-out rig
	## is only the short detach/topple, then the #63 crawl sheet takes over.
	if paper_doll == null or not is_instance_valid(paper_doll):
		if sprite:
			sprite.visible = true
		return
	var face_left := anim_sm.facing_left if anim_sm else false
	paper_doll.set_facing_left(face_left)
	paper_doll.set_world_scale(world_scale())
	var rig := is_falling() and paper_doll.has_any_leg_detached()
	paper_doll.visible = rig
	if sprite:
		sprite.visible = not rig
	if not rig:
		return
	paper_doll.pose_at("fall_down", clampf(_fall_u, 0.0, 1.0))


func _knock_helmet_off(spawn_prop: bool) -> void:
	has_helmet = false
	helmet_hp = 0.0
	_apply_helmet_visuals()
	if spawn_prop:
		_spawn_helmet_prop()


func _spawn_helmet_prop() -> void:
	if _helmet_prop_spawned or type_id != "riot_police":
		return
	_helmet_prop_spawned = true
	if not is_inside_tree():
		return
	var origin := head_world_center()
	var away := -1.0 if _facing_left() else 1.0
	if last_hit_dir.length_squared() > 0.0001:
		away = signf(last_hit_dir.x) if absf(last_hit_dir.x) > 0.05 else away
	var impulse := Vector2(away * (118.0 if GameState.test_mode else randf_range(90.0, 150.0)), -92.0 if GameState.test_mode else randf_range(-120.0, -70.0))
	var spin := (4.8 if GameState.test_mode else randf_range(3.2, 7.5)) * away
	var tex: Texture2D = SpriteFactory.riot_helmet_texture()
	var tex_h := float(tex.get_height()) if tex else 40.0
	## Visor helmet is slightly larger than the 24px local head box, not a torso-sized prop.
	var want_h := 22.0 * world_scale()
	var vis := want_h / maxf(tex_h, 1.0)
	RiotHelmetProp.spawn(self, origin, impulse, spin, global_position.y + 2.0, vis)


func _spawn_vest_spark() -> void:
	if not is_inside_tree():
		return
	var origin := ZombieGore.anchor_local("torso", world_scale(), is_crawling() or is_falling(), _facing_left())
	VestSpark.spawn_on(self, origin, last_hit_dir)


@rpc("authority", "call_remote", "reliable")
func _net_helmet_knock(dir_x: float = -1.0, dir_y: float = 0.0) -> void:
	if not is_inside_tree():
		return
	if absf(dir_x) + absf(dir_y) > 0.001:
		last_hit_dir = Vector2(dir_x, dir_y).normalized()
	last_helmet_broke = true
	AudioDirector.play("helmet_break")
	_knock_helmet_off(true)


@rpc("authority", "call_remote", "reliable")
func _net_vest_spark(dir_x: float = -1.0, dir_y: float = 0.0) -> void:
	if not is_inside_tree():
		return
	if absf(dir_x) + absf(dir_y) > 0.001:
		last_hit_dir = Vector2(dir_x, dir_y).normalized()
	last_vest_blocked = true
	AudioDirector.play("vest_ricochet")
	_spawn_vest_spark()
	if anim_sm and alive and not dying:
		anim_sm.notify_hit(CombatResolver.BODY_ZONE)
