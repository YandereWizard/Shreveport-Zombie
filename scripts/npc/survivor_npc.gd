extends CharacterBody2D

@export var survivor_id: String = "dee"
@export var post_id: String = ""
@export var facing: float = -1.0
@export var follow_index: int = 0

var data: SurvivorData
var anim_sm: SurvivorAnimStateMachine
var profile_id: String = "rescued_dee"
var fire_cd: float = 0.4
var reload_left: float = 0.0
var shots_in_mag: int = 0
var mag_size: int = 12
var behavior: String = "following"
var cornered: bool = false
var last_shot_hit: bool = false
var last_target_id: int = 0
var shots_fired: int = 0
var remote_target: Vector2 = Vector2.ZERO
var has_remote_pose: bool = false
var last_sync: float = 0.0
var sync_grace: float = 0.25
var last_hp: float = 50.0
var home_pos: Vector2 = Vector2.ZERO
var dying: bool = false
var _weapon_visual_id: String = ""
var aim_angle: float = PI
var recoil_kick: float = 0.0
var muzzle_flash: float = 0.0
## Headless tests can pin a grip pose (aim / fire / reload / lowered).
var test_force_pose: String = ""
var test_weapon_lowered: bool = false

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shoulder_pivot: Node2D = get_node_or_null("ShoulderPivot")
@onready var arm_sprite: Sprite2D = get_node_or_null("ShoulderPivot/Arm")
@onready var muzzle: Marker2D = $Muzzle
@onready var weapon_sprite: Sprite2D = $Muzzle/WeaponSprite
@onready var hp_bar: ColorRect = get_node_or_null("HpBar")
@onready var name_label: Label = $NameLabel
var ground_shadow: Sprite2D


func _enter_tree() -> void:
	if Net.has_peer(self):
		set_multiplayer_authority(1)


func _ready() -> void:
	add_to_group("survivor_npcs")
	_strip_overhead_hp_bar()
	collision_layer = CombatResolver.PHYSICS_LAYER_SURVIVOR
	collision_mask = 0
	motion_mode = MOTION_MODE_FLOATING
	floor_snap_length = 0.0
	data = Catalog.survivors.get(survivor_id)
	profile_id = SurvivorRoster.variant_for(survivor_id)
	_setup_animation()
	_apply_record()
	if name_label:
		name_label.text = str(_record().get("name", survivor_id)).capitalize()
	_ensure_arm_nodes()
	_ensure_ground_shadow()
	home_pos = global_position
	if post_id != "":
		var slot := SurvivorPosts.slot_by_id(post_id)
		if not slot.is_empty():
			home_pos = slot.pos
			global_position = home_pos
			facing = float(slot.get("facing", -1.0))
	remote_target = global_position
	aim_angle = PI if facing < 0.0 else 0.0
	_ensure_arm_nodes()
	_refresh_weapon_visual()


func _is_authority() -> bool:
	if not is_inside_tree() or not Net.has_peer(self):
		return true
	return is_multiplayer_authority()


func _record() -> Dictionary:
	for s in GameState.survivors:
		if str(s.get("id")) == survivor_id:
			return s
	return {}


func _apply_record() -> void:
	var rec := _record()
	if rec.is_empty():
		return
	post_id = str(rec.get("post", post_id))
	var wid := equipped_weapon_id()
	var w: WeaponData = Catalog.get_weapon(wid)
	mag_size = w.mag_size if w and not w.is_melee else 1
	if shots_in_mag <= 0:
		shots_in_mag = mag_size
	last_hp = float(rec.get("hp", last_hp))
	if post_id == "":
		if not dying:
			behavior = "following"


func equipped_weapon_id() -> String:
	var rec := _record()
	var wid := str(rec.get("weapon", ""))
	if wid == "" and data:
		wid = data.weapon_id
	if wid == "" or not GameState.has_weapon(wid):
		if GameState.unlocked_weapons.size() > 0:
			wid = str(GameState.unlocked_weapons[0])
		else:
			wid = "pistol"
	return wid


func is_following() -> bool:
	return behavior == "following"


func is_defending() -> bool:
	return behavior == "holding" or behavior == "retreating" or behavior == "cornered"


func is_cornered() -> bool:
	return cornered or behavior == "cornered"


func _setup_animation() -> void:
	if sprite:
		sprite.sprite_frames = SpriteFactory.survivor_sprite_frames(profile_id)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sprite.centered = true
		var sc := world_scale()
		sprite.scale = Vector2(sc, sc)
	anim_sm = SurvivorAnimStateMachine.new()
	anim_sm.bind(sprite, profile_id)
	anim_sm.set_weapon_category(SurvivorAnimationLibrary.category_for_weapon_id(equipped_weapon_id()))
	if not anim_sm.death_finished.is_connected(_on_death_finished):
		anim_sm.death_finished.connect(_on_death_finished)


var _last_persp: float = -1.0


func base_world_scale() -> float:
	return SurvivorAnimationLibrary.world_scale_for(profile_id)


func world_scale() -> float:
	return PerspectiveScale.combined(base_world_scale(), global_position.y) * PerspectiveScale.actor_mul(profile_id)


func identity_standing_height() -> float:
	return SurvivorAnimationLibrary.standing_height_px(profile_id)


func rendered_standing_height() -> float:
	return identity_standing_height() * PerspectiveScale.at_y(global_position.y)


func _sync_perspective() -> void:
	var sc := world_scale()
	if absf(sc - _last_persp) < 0.006:
		return
	_last_persp = sc
	var map_p := sc / maxf(base_world_scale(), 0.001)
	if sprite:
		sprite.scale = Vector2(sc, sc)
	var stand := identity_standing_height()
	var body := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if body:
		var rect := RectangleShape2D.new()
		rect.size = ModelScale.npc_body_size(stand) * map_p
		body.shape = rect
		body.position = ModelScale.npc_body_offset(stand) * map_p
	if name_label:
		name_label.z_index = 8
		var ov := PerspectiveScale.overlay_mul()
		name_label.add_theme_font_size_override("font_size", int(round(12.0 * ov)))
		name_label.offset_top = -(stand + 10.0) * map_p
		name_label.offset_bottom = -(stand - 10.0) * map_p
		name_label.offset_left = -40.0 * ov
		name_label.offset_right = 40.0 * ov
	if hp_bar:
		hp_bar.visible = false


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	DepthSort.apply(self)
	_sync_perspective()
	var rec := _record()
	if rec.is_empty() or not rec.get("alive", true):
		_die(delta)
		return
	if dying:
		_die(delta)
		return
	muzzle_flash = maxf(0.0, muzzle_flash - delta)
	recoil_kick = ShootingFeel.recover_kick(recoil_kick, delta)
	if not _is_authority():
		if has_remote_pose:
			var t := 1.0 - exp(-18.0 * delta)
			global_position = global_position.lerp(remote_target, t)
		_update_hp_bar()
		if anim_sm:
			anim_sm.tick(delta)
		_orient_weapon()
		_refresh_ground_shadow()
		return
	_apply_record()
	fire_cd = maxf(0.0, fire_cd - delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			shots_in_mag = mag_size
			if anim_sm:
				anim_sm.set_reloading(false)
	var hp := float(rec.get("hp", last_hp))
	if hp < last_hp - 0.05 and anim_sm:
		anim_sm.notify_hit()
	last_hp = hp
	_update_hp_bar()
	if post_id == "":
		_tick_follow(delta)
	else:
		_tick_defend(delta)
	_sync_weapon_category()
	if anim_sm:
		anim_sm.set_facing_x(facing)
		anim_sm.tick(delta)
		facing = -1.0 if anim_sm.facing_left else 1.0
	_orient_weapon()
	_refresh_ground_shadow()
	_maybe_sync_pose()


func _tick_follow(delta: float) -> void:
	behavior = "following"
	cornered = false
	var leader := _follow_leader()
	var face := facing
	if leader and "facing" in leader:
		face = float(leader.facing)
	var target := SurvivorPosts.follow_target(leader.global_position if leader else global_position, follow_index, face)
	var delta_p: Vector2 = target - global_position
	var dist := delta_p.length()
	var loco := SurvivorPosts.locomotion_for_distance(dist)
	if anim_sm:
		anim_sm.set_moving(bool(loco.moving))
		anim_sm.set_running(bool(loco.running))
	if dist > 2.0 and bool(loco.moving):
		var spd := SurvivorPosts.follow_speed(bool(loco.running))
		global_position = global_position.move_toward(target, spd * delta)
		if absf(delta_p.x) > 4.0:
			facing = signf(delta_p.x)
	else:
		if leader and "facing" in leader:
			facing = float(leader.facing)


func _tick_defend(delta: float) -> void:
	var slot := SurvivorPosts.slot_by_id(post_id)
	## Crowd spread writes home_pos after spawn. Do not snap back onto the
	## raw lane post or 2.28× bodies stack on the porch.
	if home_pos == Vector2.ZERO and not slot.is_empty():
		home_pos = slot.pos
	var threat := _nearest_zombie()
	var threat_d := 9999.0
	if threat:
		threat_d = global_position.distance_to(threat.global_position)
	var in_threat := _zombie_is_close_threat(threat, threat_d)
	if in_threat:
		## Step away from the approaching zombie, then face it. Campaign maps
		## send zombies from the left, so this still retreats toward the porch.
		var threat_from_right := threat and (threat as Node2D).global_position.x > global_position.x + 8.0
		var dest_x := SurvivorPosts.lane_min_x() + 16.0 if threat_from_right else SurvivorPosts.lane_max_x() - 16.0
		var retreat_face := 1.0 if threat_from_right else -1.0
		var at_dest := absf(global_position.x - dest_x) <= 1.5
		if at_dest:
			cornered = true
			behavior = "cornered"
			global_position.x = dest_x
			if anim_sm:
				anim_sm.set_moving(false)
				anim_sm.set_running(false)
			facing = retreat_face
		else:
			cornered = false
			behavior = "retreating"
			global_position.x = move_toward(global_position.x, dest_x, SurvivorPosts.RETREAT_SPEED * delta)
			if anim_sm:
				anim_sm.set_moving(true)
				anim_sm.set_running(false)
			facing = retreat_face
	else:
		cornered = false
		behavior = "holding"
		var dest: Vector2 = home_pos
		var dhold: float = global_position.distance_to(dest)
		if dhold > 3.0:
			global_position = global_position.move_toward(dest, SurvivorPosts.HOLD_RETURN_SPEED * delta)
			if anim_sm:
				anim_sm.set_moving(true)
				anim_sm.set_running(false)
		else:
			if anim_sm:
				anim_sm.set_moving(false)
				anim_sm.set_running(false)
		facing = float(slot.get("facing", -1.0)) if not slot.is_empty() else -1.0
	if threat and threat_d <= SurvivorPosts.SHOOT_RANGE:
		_try_shoot(threat)


func _try_shoot(target: Node2D) -> void:
	if dying or fire_cd > 0.0 or reload_left > 0.0:
		return
	var wid := equipped_weapon_id()
	var w: WeaponData = Catalog.get_weapon(wid)
	if w == null:
		return
	if w.is_throwable_weapon():
		return
	if not w.is_melee and shots_in_mag <= 0:
		_start_reload(w)
		return
	var origin := _muzzle_global()
	var to: Vector2 = target.global_position + Vector2(0, -36.0) - origin
	if to.length() < 8.0:
		return
	var angle := to.angle()
	facing = -1.0 if cos(angle) < 0.0 else 1.0
	aim_angle = angle
	if anim_sm:
		anim_sm.set_facing_x(facing)
		anim_sm.set_weapon_category(SurvivorAnimationLibrary.category_for_weapon(w))
		anim_sm.notify_attack()
	AudioDirector.play_weapon(w.id)
	fire_cd = maxf(data.fire_interval if data else 0.8, w.fire_interval() if w else 0.8)
	if w.is_melee:
		muzzle_flash = 0.0
		recoil_kick = 0.0
		shots_fired += 1
		last_shot_hit = _melee(origin, to.normalized(), w)
	else:
		muzzle_flash = ShootingFeel.MUZZLE_FLASH
		recoil_kick = ShootingFeel.kick_pixels(w)
		aim_angle = ShootingFeel.apply_recoil(aim_angle, ShootingFeel.recoil_degrees(w), facing)
		shots_in_mag -= 1
		shots_fired += 1
		var spread := deg_to_rad(SurvivorPosts.SPREAD_DEGREES) * (randf() * 2.0 - 1.0)
		var dir := Vector2.from_angle(angle + spread)
		last_shot_hit = _hitscan(origin, dir, w)
		if shots_in_mag <= 0:
			_start_reload(w)
	_orient_weapon()
	if Net.has_peer(self) and _is_authority():
		rpc("_rpc_shot_fx", origin, angle, w.id)


func _start_reload(w: WeaponData) -> void:
	if w == null or w.is_melee:
		shots_in_mag = mag_size
		return
	reload_left = maxf(w.reload_seconds, 0.4)
	AudioDirector.play_reload(w.id)
	if anim_sm:
		anim_sm.notify_reload()


func _hitscan(origin: Vector2, dir: Vector2, w: WeaponData) -> bool:
	var travel := ShootingFeel.tracer_travel(w)
	var dest := origin + dir * travel
	var space := get_world_2d().direct_space_state
	if space == null:
		var connected := _apply_direct_hit(w, dir)
		if connected:
			var z := _nearest_zombie()
			var to := z.global_position if z else dest
			_spawn_tracer(origin, to, ShootingFeel.tracer_color_for_shot(w), true)
		else:
			_spawn_tracer(origin, dest, ShootingFeel.tracer_color_for_shot(w, travel), false)
		return connected
	var pierce := CombatResolver.pierce_zombies(w)
	if CombatResolver.is_bolt_weapon(w) or pierce > 1:
		var hits: Array = CombatResolver.firearm_pierce_hits(space, origin, dest, [self], pierce)
		var end: Vector2 = dest
		if hits.size() >= pierce:
			end = hits[hits.size() - 1].position
		_spawn_tracer(origin, end, ShootingFeel.tracer_color_for_shot(w), not hits.is_empty(), w)
		var any := false
		var hit_nodes: Array = []
		for h in hits:
			var z = h.get("zombie")
			if z and z.has_method("take_hit"):
				z.take_hit(w, str(h.get("zone", CombatResolver.BODY_ZONE)), 0, dir, float(h.get("distance", 0.0)))
				hit_nodes.append(z)
				any = true
		if CombatResolver.splash_radius_of(w) > 0.01 and hits.size() > 0:
			CombatResolver.apply_bolt_splash(get_tree(), hits[0].position, w, 0, dir, hit_nodes)
		return any
	var hit := CombatResolver.firearm_intersect(space, origin, dest, [self])
	if hit.is_empty():
		var connected := _apply_direct_hit(w, dir)
		if connected:
			var z := _nearest_zombie()
			var to := z.global_position if z else dest
			_spawn_tracer(origin, to, ShootingFeel.tracer_color_for_shot(w), true)
		else:
			_spawn_tracer(origin, dest, ShootingFeel.tracer_color_for_shot(w, travel), false)
		return connected
	var zombie := CombatResolver.zombie_from_collider(hit.collider)
	_spawn_tracer(origin, hit.position, ShootingFeel.tracer_color_for_shot(w), true)
	if zombie and zombie.has_method("take_hit"):
		var zone := CombatResolver.zone_from_hit(hit.collider, hit.position)
		zombie.take_hit(w, zone, 0, dir, origin.distance_to(hit.position))
		return true
	return false


func _melee(origin: Vector2, dir: Vector2, w: WeaponData) -> bool:
	var space := get_world_2d().direct_space_state
	if space == null:
		return _apply_direct_hit(w, dir)
	var query := PhysicsRayQueryParameters2D.create(origin, origin + dir * maxf(w.melee_range, 78.0))
	query.collision_mask = CombatResolver.MELEE_RAY_MASK
	query.exclude = [self]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return _apply_direct_hit(w, dir)
	var zombie = hit.collider
	while zombie and not zombie.is_in_group("zombies"):
		zombie = zombie.get_parent()
	if zombie and zombie.has_method("take_hit"):
		var zone := CombatResolver.BODY_ZONE
		if hit.has("position") and zombie.has_method("hit_zone_at"):
			zone = str(zombie.hit_zone_at(hit.position))
		zombie.take_hit(w, zone, 0, dir)
		return true
	return false


func _apply_direct_hit(w: WeaponData, dir: Vector2) -> bool:
	## Headless unit tests often have no physics server hits; still deal
	## damage to the nearest zombie in range so AI coverage is deterministic.
	var z := _nearest_zombie()
	if z == null:
		return false
	var reach := w.melee_range if w.is_melee else minf(w.max_range, SurvivorPosts.SHOOT_RANGE)
	if global_position.distance_to(z.global_position) > reach + 40.0:
		return false
	if z.has_method("take_hit"):
		z.take_hit(w, "body", 0, dir, global_position.distance_to(z.global_position))
		return true
	return false


func _zombie_is_close_threat(z: Node2D, dist: float) -> bool:
	if z == null or dist > SurvivorPosts.THREAT_RANGE:
		return false
	## Ignore horde still chewing the wall; only back up once they are
	## inside the yard / on the defender side of the barricade.
	return z.global_position.x >= BarricadeSystem.BARRICADE_X - 12.0


func _nearest_zombie() -> Node2D:
	if not is_inside_tree():
		return null
	var best: Node2D = null
	var best_d := SurvivorPosts.SHOOT_RANGE
	for z in get_tree().get_nodes_in_group("zombies"):
		if not (z is Node2D):
			continue
		if z.get("alive") != null and not bool(z.alive):
			continue
		if z.get("dying") != null and bool(z.dying):
			continue
		var d: float = global_position.distance_to((z as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = z
	return best


func _follow_leader() -> Node2D:
	if not is_inside_tree():
		return null
	var players := get_tree().get_nodes_in_group("players")
	if players.is_empty():
		return null
	var best: Node2D = null
	var best_d := 99999.0
	for p in players:
		if not (p is Node2D):
			continue
		var pid: int = int(p.get("peer_id")) if "peer_id" in p else int(str(p.name))
		var rt: Dictionary = GameState.player_runtime.get(pid, {})
		if rt.get("downed", false):
			continue
		var d: float = global_position.distance_to((p as Node2D).global_position)
		if d < best_d:
			best_d = d
			best = p
	return best if best else players[0]


func _muzzle_global() -> Vector2:
	if muzzle:
		return muzzle.global_position
	return global_position + Vector2(facing * 18.0, -38.0)


func _sync_weapon_category() -> void:
	if anim_sm == null:
		return
	anim_sm.set_weapon_category(SurvivorAnimationLibrary.category_for_weapon_id(equipped_weapon_id()))


func _refresh_weapon_visual() -> void:
	_orient_weapon()


func visual_aim_angle() -> float:
	return ShootingFeel.visual_aim(aim_angle, recoil_kick, facing)


func current_weapon_pose() -> String:
	if test_force_pose != "" and WeaponGrip.is_pose(test_force_pose):
		return test_force_pose
	if reload_left > 0.0:
		return WeaponGrip.POSE_RELOAD
	if muzzle_flash > 0.0 or recoil_kick > 0.4:
		return WeaponGrip.POSE_FIRE
	if test_weapon_lowered:
		return WeaponGrip.POSE_LOWERED
	return WeaponGrip.POSE_AIM


func reload_progress() -> float:
	if reload_left <= 0.0:
		return 0.0
	var w: WeaponData = Catalog.get_weapon(equipped_weapon_id())
	if w == null or w.reload_seconds <= 0.001:
		return 0.0
	return clampf(1.0 - reload_left / w.reload_seconds, 0.0, 1.0)


func _reload_frame_index() -> int:
	return clampi(int(floor(reload_progress() * 4.0)), 0, 3)


func _arm_scale() -> float:
	if sprite:
		return sprite.scale.y
	return world_scale()


func _palm_scale() -> float:
	return SurvivorAnimationLibrary.overlay_arm_scale(_arm_scale())


func _shoulder_local() -> Vector2:
	var cat := anim_sm.weapon_category if anim_sm else SurvivorAnimationLibrary.SMALL_WEAPON
	var left := ShootingFeel.aiming_left(aim_angle)
	var clip := ""
	var frame := 0
	if sprite:
		clip = str(sprite.animation)
		frame = int(sprite.frame)
	return SurvivorAnimationLibrary.shoulder_offset(profile_id, left, _arm_scale(), cat, clip, frame)


func grip_hand_local() -> Vector2:
	var pose := current_weapon_pose()
	var left := ShootingFeel.aiming_left(aim_angle)
	return WeaponGrip.hand_local(
		pose,
		left,
		_palm_scale(),
		_shoulder_local(),
		visual_aim_angle(),
		reload_progress(),
		_reload_frame_index(),
		0.0,
		equipped_weapon_id()
	)


func grip_alignment_error() -> float:
	if muzzle == null:
		return 0.0
	return grip_hand_local().distance_to(muzzle.position)


func is_weapon_grip_aligned() -> bool:
	if weapon_sprite == null or not weapon_sprite.visible or weapon_sprite.modulate.a < 0.5:
		return false
	return WeaponGrip.aligned(grip_hand_local(), muzzle.position if muzzle else grip_hand_local())


func arm_aim_rotation() -> float:
	if shoulder_pivot == null:
		return 0.0
	return shoulder_pivot.rotation


func _ensure_arm_nodes() -> void:
	if shoulder_pivot == null:
		shoulder_pivot = get_node_or_null("ShoulderPivot")
	if shoulder_pivot == null:
		shoulder_pivot = Node2D.new()
		shoulder_pivot.name = "ShoulderPivot"
		shoulder_pivot.z_index = 2
		add_child(shoulder_pivot)
	if arm_sprite == null:
		arm_sprite = shoulder_pivot.get_node_or_null("Arm")
	if arm_sprite == null:
		arm_sprite = Sprite2D.new()
		arm_sprite.name = "Arm"
		arm_sprite.centered = true
		arm_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		shoulder_pivot.add_child(arm_sprite)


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
	var downed := dying or (anim_sm != null and anim_sm.locked)
	ground_shadow.visible = true
	ground_shadow.position = Vector2(0.0, 2.0)
	var extra := 1.35 if downed else 1.0
	var loc := PerspectiveScale.current_location()
	var stren := loc.shadow_strength if loc and loc.shadow_strength > 0.01 else 1.0
	ground_shadow.scale = ModelScale.shadow_scale(
		rendered_standing_height() * PerspectiveScale.map_character_scale(), extra * stren
	)
	ground_shadow.modulate = Color(0.05, 0.04, 0.03, clampf((0.45 if not downed else 0.28) * stren, 0.12, 0.78))


func _suppress_baked_reload_body() -> void:
	if sprite == null or anim_sm == null or sprite.sprite_frames == null:
		return
	if not anim_sm.uses_aim_arms():
		return
	if reload_left <= 0.0 and anim_sm.current_state() != SurvivorAnimationLibrary.RELOAD:
		return
	var idle := SurvivorAnimationLibrary.resolve_clip(
		anim_sm.weapon_category, SurvivorAnimationLibrary.IDLE, sprite.sprite_frames
	)
	if idle == "" or not sprite.sprite_frames.has_animation(idle):
		return
	if str(sprite.animation) != idle:
		sprite.play(idle)


func _apply_aim_arms() -> void:
	_ensure_arm_nodes()
	if shoulder_pivot == null or arm_sprite == null:
		return
	var show := anim_sm != null and anim_sm.uses_aim_arms() and not dying
	shoulder_pivot.visible = show
	if not show:
		return
	var cat := anim_sm.weapon_category
	var tex := SurvivorAnimationLibrary.arm_texture(cat, profile_id)
	if tex:
		arm_sprite.texture = tex
	arm_sprite.offset = SurvivorAnimationLibrary.arm_sprite_offset()
	arm_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var s := _arm_scale()
	var pose := current_weapon_pose()
	var left := ShootingFeel.aiming_left(aim_angle)
	var ang := WeaponGrip.weapon_angle(pose, visual_aim_angle(), left, reload_progress(), _reload_frame_index(), equipped_weapon_id())
	shoulder_pivot.position = _shoulder_local() + WeaponGrip.firing_arm_pivot_nudge(ang, _palm_scale(), equipped_weapon_id())
	shoulder_pivot.rotation = SurvivorAnimationLibrary.arm_rotation_for_aim(ang)
	shoulder_pivot.scale = Vector2(s, s)
	arm_sprite.scale = WeaponGrip.firing_arm_overlay_scale(equipped_weapon_id())
	arm_sprite.flip_h = false
	arm_sprite.flip_v = false


func _orient_weapon() -> void:
	if muzzle == null:
		return
	_ensure_arm_nodes()
	if is_following() and recoil_kick <= 0.15 and muzzle_flash <= 0.0 and reload_left <= 0.0:
		aim_angle = PI if facing < 0.0 else 0.0
	var wid := equipped_weapon_id()
	if wid != _weapon_visual_id:
		_weapon_visual_id = wid
		if weapon_sprite:
			weapon_sprite.texture = SpriteFactory.weapon_texture(wid)
	var left := ShootingFeel.aiming_left(aim_angle)
	var pose := current_weapon_pose()
	var progress := reload_progress()
	var vis := visual_aim_angle()
	_apply_aim_arms()
	_suppress_baked_reload_body()
	muzzle.rotation = WeaponGrip.weapon_angle(pose, vis, left, progress, _reload_frame_index(), wid)
	muzzle.position = grip_hand_local()
	if weapon_sprite:
		if SpriteFactory.weapon_has_reload_frames(wid) and reload_left > 0.0:
			weapon_sprite.texture = SpriteFactory.weapon_texture(wid, false, progress)
		else:
			weapon_sprite.texture = SpriteFactory.weapon_texture(SpriteFactory.illustrated_visual_id(wid, pose))
		weapon_sprite.texture_filter = SpriteFactory.weapon_filter(wid)
		WeaponGrip.seat_overlay(weapon_sprite, wid, left, 0.0, _arm_scale())
		weapon_sprite.texture_filter = (
			CanvasItem.TEXTURE_FILTER_LINEAR
			if SpriteFactory.weapon_uses_linear(wid)
			else CanvasItem.TEXTURE_FILTER_NEAREST
		)
		weapon_sprite.z_index = 4
		if dying or (anim_sm and (anim_sm.locked or not anim_sm.uses_aim_arms())):
			weapon_sprite.visible = false
		else:
			weapon_sprite.visible = true


func _strip_overhead_hp_bar() -> void:
	var n := get_node_or_null("HpBar")
	if n:
		n.visible = false
		n.queue_free()
	hp_bar = null


func _update_hp_bar() -> void:
	if hp_bar:
		hp_bar.visible = false


func _die(delta: float) -> void:
	if not dying:
		dying = true
		behavior = "dead"
		recoil_kick = 0.0
		muzzle_flash = 0.0
		if anim_sm and not anim_sm.locked:
			anim_sm.notify_death()
	if anim_sm:
		anim_sm.tick(delta)
	_orient_weapon()
	_refresh_ground_shadow()
	_update_hp_bar()


func _on_death_finished() -> void:
	queue_free()


func _maybe_sync_pose() -> void:
	var dt := get_physics_process_delta_time() if Engine.is_in_physics_frame() else 0.033
	if sync_grace > 0.0:
		sync_grace -= dt
		return
	last_sync += dt
	if last_sync < 0.05:
		return
	last_sync = 0.0
	if not Net.has_peer(self) or not _is_authority():
		return
	var anim := anim_sm.current_animation() if anim_sm else "idle"
	var moving := anim_sm.moving if anim_sm else false
	var running := anim_sm.running if anim_sm else false
	var cat := anim_sm.weapon_category if anim_sm else ""
	rpc("_sync_pose", global_position, facing, anim, moving, running, cat, behavior, cornered, aim_angle, recoil_kick)


@rpc("unreliable", "any_peer", "call_remote")
func _sync_pose(
	pos: Vector2,
	face: float,
	anim: String,
	moving: bool,
	running: bool,
	category: String,
	p_behavior: String = "",
	p_cornered: bool = false,
	p_aim: float = PI,
	p_kick: float = 0.0
) -> void:
	if not is_inside_tree() or _is_authority():
		return
	remote_target = pos
	has_remote_pose = true
	facing = face
	behavior = p_behavior if p_behavior != "" else behavior
	cornered = p_cornered
	aim_angle = p_aim
	recoil_kick = p_kick
	if anim_sm:
		anim_sm.set_facing_x(face)
		if category != "":
			anim_sm.set_weapon_category(category)
		if anim != "":
			anim_sm.apply_remote(anim, moving, running, category)
	if global_position.distance_to(pos) > 90.0:
		global_position = pos


func _spawn_tracer(from: Vector2, to: Vector2, color: Color, hit: bool, weapon: WeaponData = null) -> Line2D:
	return ShootingFeel.spawn_shot_tracer(self, from, to, color, hit, weapon)


@rpc("unreliable", "any_peer", "call_remote")
func _rpc_shot_fx(origin: Vector2, angle: float, weapon_id: String) -> void:
	if _is_authority():
		return
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	aim_angle = angle
	facing = -1.0 if cos(angle) < 0.0 else 1.0
	if w and w.is_melee:
		muzzle_flash = 0.0
		recoil_kick = 0.0
	else:
		muzzle_flash = ShootingFeel.MUZZLE_FLASH
		recoil_kick = ShootingFeel.kick_pixels(w) if w else recoil_kick
		aim_angle = ShootingFeel.apply_recoil(aim_angle, ShootingFeel.recoil_degrees(w) if w else 0.0, facing)
	if anim_sm:
		anim_sm.set_facing_x(facing)
		anim_sm.set_weapon_category(SurvivorAnimationLibrary.category_for_weapon(w))
		anim_sm.notify_attack()
	_orient_weapon()
	AudioDirector.play_weapon(weapon_id)
	if w and not w.is_melee and not Net.is_server(self):
		ShootingFeel.spawn_predicted_tracers(self, origin, angle, w)
