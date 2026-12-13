extends CharacterBody2D

@export var peer_id: int = 1
@export var character_id: String = "convict"

var facing: float = -1.0
var aim_angle: float = PI
var fire_cooldown: float = 0.0
var reload_left: float = 0.0
## Seconds without firing before a partial mag auto-tops itself off.
const IDLE_RELOAD_SECONDS := 1.75
var idle_reload_timer: float = 0.0
var muzzle_flash: float = 0.0
var walk_frame: float = 0.0
var last_sync: float = 0.0
var fire_buffer: float = 0.0
var stamina: float = MovementFeel.STAMINA_MAX
var exhausted: bool = false
var sprinting: bool = false
var recoil_kick: float = 0.0
var burst_heat: float = 0.0
var remote_target: Vector2 = Vector2.ZERO
var has_remote_pose: bool = false
var auto_fire: bool = false
var auto_fire_target: Node2D = null
var shots_fired: int = 0
## Line2D tracers spawned by the most recent ranged shot (hitscan, predicted FX, or remote FX).
var last_shot_tracers: Array = []
## When finite, aim uses this world point instead of the OS mouse (unit tests).
var test_aim_point: Vector2 = Vector2.INF
var anim_sm: SurvivorAnimStateMachine
var last_hp: float = 100.0
var remote_moving: bool = false
var remote_running: bool = false
var remote_anim: String = ""
var remote_category: String = ""
var remote_holding: bool = false
var holding_attack: bool = false
## Unit tests can hold fire without synthesizing InputEvent.
var test_fire_held: bool = false
var buzz_phase: float = 0.0
## Headless tests can pin a grip pose (aim / fire / reload / lowered).
var test_force_pose: String = ""
var test_weapon_lowered: bool = false
var ankle_light: Sprite2D
var ankle_glow: Sprite2D
var ankle_timer: float = 18.0
var ankle_pulse: float = 0.0
var ankle_pulse_count: int = 0
var ground_shadow: Sprite2D

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shoulder_pivot: Node2D = $ShoulderPivot
@onready var arm_sprite: Sprite2D = $ShoulderPivot/Arm
var arm_clip: Polygon2D
@onready var support_shoulder_pivot: Node2D = get_node_or_null("SupportShoulderPivot")
@onready var support_arm_sprite: Sprite2D = get_node_or_null("SupportShoulderPivot/Arm")
var firing_upper: Sprite2D
var firing_forearm: Sprite2D
var firing_hand: Sprite2D
var support_upper: Sprite2D
var support_forearm: Sprite2D
var support_hand: Sprite2D
@onready var muzzle: Marker2D = $Muzzle
@onready var weapon_sprite: Sprite2D = $Muzzle/WeaponSprite
@onready var flash: Sprite2D = $Muzzle/WeaponSprite/Flash
@onready var name_label: Label = $NameLabel
@onready var hp_bar: ColorRect = get_node_or_null("HpBar")
var _weapon_visual_id: String = ""
var _weapon_tucked: bool = false
var last_melee_hits: int = 0
var last_melee_killed: int = 0
var last_pierce_hits: Array = []
var bolt_cycle_left: float = 0.0
var arc_preview: Line2D
var last_thrown_grenade: Node = null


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
	_setup_animation()
	name_label.text = Catalog.get_character(character_id).display_name if Catalog.get_character(character_id) else character_id
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.0
	motion_mode = MOTION_MODE_FLOATING
	add_to_group("players")
	_strip_overhead_hp_bar()
	_ensure_weapon_nodes()
	_ensure_arm_nodes()
	_ensure_ankle_monitor()
	_ensure_ground_shadow()
	if flash:
		flash.visible = false
		flash.texture = SpriteFactory.muzzle_flash_texture()
	refresh_weapon_visual()
	remote_target = global_position


func _exit_tree() -> void:
	set_holding_attack(false)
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


func abort_reload() -> void:
	reload_left = 0.0
	idle_reload_timer = 0.0
	bolt_cycle_left = 0.0
	if anim_sm:
		anim_sm.set_reloading(false)


func is_reloading() -> bool:
	return reload_left > 0.0


func is_weapon_tucked() -> bool:
	return reload_left > 0.0 and SurvivorAnimationLibrary.reload_weapon_hidden(reload_progress())


func is_convict() -> bool:
	return character_id == "convict"


func current_weapon_pose() -> String:
	if test_force_pose != "" and WeaponGrip.is_pose(test_force_pose):
		return test_force_pose
	if reload_left > 0.0:
		return WeaponGrip.POSE_RELOAD
	if bolt_cycle_left > 0.0:
		return WeaponGrip.POSE_BOLT
	if muzzle_flash > 0.0 or holding_attack or recoil_kick > 0.4:
		return WeaponGrip.POSE_FIRE
	if test_weapon_lowered:
		return WeaponGrip.POSE_LOWERED
	return WeaponGrip.POSE_AIM


## True mouse/shot aim plus the decaying visual recoil kick. Arm overlay,
## palm, and muzzle all consume this so they stay a locked unit.
func visual_aim_angle() -> float:
	return ShootingFeel.visual_aim(aim_angle, recoil_kick, facing)


func _reload_frame_index() -> int:
	var from_progress := clampi(int(floor(reload_progress() * 4.0)), 0, 3)
	## Overlay reload plates (pistol mag-swap / slide-rack) follow the ammo
	## clock, not the body clip — otherwise the support hand stays on mag-out
	## while the gun is already racking.
	if SpriteFactory.weapon_has_reload_frames(equipped_weapon_id()):
		return from_progress
	if sprite == null or sprite.sprite_frames == null:
		return from_progress
	var clip := str(sprite.animation)
	if not clip.contains("reload"):
		return from_progress
	var n: int = sprite.sprite_frames.get_frame_count(clip)
	if n <= 1:
		return from_progress
	var from_sprite := clampi(sprite.frame, 0, n - 1)
	## Tests (and a mag that outlasts the 4-frame clip) can be mid-reload
	## while the sprite is still on frame 0. Prefer progress in that case.
	if from_sprite == 0 and from_progress > 0:
		return from_progress
	return from_sprite


func _walk_phase() -> float:
	if anim_sm == null or not anim_sm.moving:
		return 0.0
	if sprite == null or sprite.sprite_frames == null:
		return fposmod(walk_frame, 1.0)
	var clip := str(sprite.animation)
	var n := sprite.sprite_frames.get_frame_count(clip)
	if n <= 0:
		return fposmod(walk_frame, 1.0)
	return float(sprite.frame) / float(n)


func grip_hand_local() -> Vector2:
	var pose := current_weapon_pose()
	var vis := visual_aim_angle()
	var left := ShootingFeel.aiming_left(aim_angle)
	var s := _palm_scale()
	var shoulder := _shoulder_local()
	if is_melee_equipped() and anim_sm and not anim_sm.uses_aim_arms():
		return anim_sm.muzzle_local()
	return _lean_pt(WeaponGrip.hand_local(
		pose,
		left,
		s,
		shoulder,
		vis,
		reload_progress(),
		_reload_frame_index(),
		_walk_phase() if pose == WeaponGrip.POSE_AIM else 0.0,
		equipped_weapon_id()
	))


func weapon_grip_local() -> Vector2:
	if muzzle == null:
		return grip_hand_local()
	return muzzle.position


func grip_alignment_error() -> float:
	return grip_hand_local().distance_to(weapon_grip_local())


func is_weapon_grip_aligned() -> bool:
	if weapon_sprite == null or not weapon_sprite.visible or weapon_sprite.modulate.a < 0.5:
		return false
	return WeaponGrip.aligned(grip_hand_local(), weapon_grip_local())


func uses_support_arm() -> bool:
	return is_convict() and WeaponGrip.uses_support_arm(equipped_weapon_id())


func uses_segmented_arms() -> bool:
	return is_convict() and WeaponGrip.uses_segmented_arms(equipped_weapon_id())


func _far_shoulder_local() -> Vector2:
	if anim_sm == null:
		return _shoulder_local() + Vector2(8.0, 6.0)
	var clip := ""
	var frame := 0
	if sprite:
		clip = str(sprite.animation)
		frame = int(sprite.frame)
	return SurvivorAnimationLibrary.far_shoulder_offset(
		anim_sm.profile_id,
		anim_sm.facing_left,
		_arm_scale(),
		anim_sm.weapon_category,
		clip,
		frame
	)


func support_palm_local() -> Vector2:
	var pose := current_weapon_pose()
	var left := ShootingFeel.aiming_left(aim_angle)
	var ang := WeaponGrip.weapon_angle(
		pose, visual_aim_angle(), left, reload_progress(), _reload_frame_index(), equipped_weapon_id()
	)
	return WeaponGrip.support_palm_local(
		grip_hand_local(),
		equipped_weapon_id(),
		left,
		_arm_scale(),
		ang,
		pose,
		reload_progress(),
		_reload_frame_index()
	)


func support_alignment_error() -> float:
	if uses_segmented_arms() and support_hand != null and support_hand.visible:
		return support_hand.position.distance_to(support_palm_local())
	if support_shoulder_pivot == null or support_arm_sprite == null:
		return 999.0
	var palm_scale := _palm_scale() * (support_arm_sprite.scale.x / maxf(SurvivorAnimationLibrary.ARM_OVERLAY_SCALE, 0.001))
	var rest: Vector2 = (WeaponGrip.ARM_PALM_PX - SurvivorAnimationLibrary.ARM_PIVOT_PX) * palm_scale
	var hand: Vector2 = support_shoulder_pivot.position + rest.rotated(support_shoulder_pivot.rotation)
	return hand.distance_to(support_palm_local())


func is_support_arm_aligned() -> bool:
	if not uses_support_arm():
		return true
	if support_shoulder_pivot == null or not support_shoulder_pivot.visible:
		return false
	return support_alignment_error() <= WeaponGrip.GRIP_TOLERANCE_PX


func is_ankle_light_on() -> bool:
	if ankle_light == null or not ankle_light.visible:
		return false
	return ankle_pulse > 0.02 or ankle_light.modulate.a > 0.35


func ankle_light_energy() -> float:
	if ankle_light == null:
		return 0.0
	return ankle_light.modulate.a


func reload_progress() -> float:
	if reload_left <= 0.0:
		return 0.0
	var rt := GameState.ensure_player(peer_id)
	var w: WeaponData = GameState.effective_weapon(str(rt.get("weapon", "pistol")))
	if w == null or w.reload_seconds <= 0.001:
		return 0.0
	return clampf(1.0 - reload_left / w.reload_seconds, 0.0, 1.0)


func arm_aim_rotation() -> float:
	if shoulder_pivot == null:
		return 0.0
	return shoulder_pivot.rotation


func _unhandled_input(event: InputEvent) -> void:
	if not is_inside_tree() or not _is_local_authority():
		return
	if event.is_action_pressed("fire"):
		if _hud_blocks_shot():
			return
		fire_buffer = ShootingFeel.FIRE_BUFFER
		idle_reload_timer = 0.0
		get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion:
		_aim_from_mouse()


var _last_persp: float = -1.0


func base_world_scale() -> float:
	return SurvivorAnimationLibrary.world_scale_for(SurvivorRoster.resolve_id(character_id))


func world_scale() -> float:
	return PerspectiveScale.combined(base_world_scale(), global_position.y)


func identity_standing_height() -> float:
	return SurvivorAnimationLibrary.standing_height_px(SurvivorRoster.resolve_id(character_id))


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
		rect.size = ModelScale.player_body_size(stand) * map_p
		body.shape = rect
		body.position = ModelScale.player_body_offset(stand) * map_p
	if name_label:
		name_label.z_index = 8
		name_label.offset_top = -(stand + 10.0) * map_p
		name_label.offset_bottom = -(stand - 10.0) * map_p
	if hp_bar:
		hp_bar.visible = false


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	DepthSort.apply(self)
	_sync_perspective()
	_tick_ankle_monitor(delta)
	if _is_local_authority():
		_aim_from_mouse()
		recoil_kick = ShootingFeel.recover_kick(recoil_kick, delta)
		if muzzle_flash > 0.0:
			muzzle_flash = maxf(0.0, muzzle_flash - delta)
		_apply_muzzle()
	else:
		recoil_kick = ShootingFeel.recover_kick(recoil_kick, delta)
		if muzzle_flash > 0.0:
			muzzle_flash = maxf(0.0, muzzle_flash - delta)
		if has_remote_pose:
			var t := 1.0 - exp(-18.0 * delta)
			global_position = global_position.lerp(remote_target, t)
		_update_anim(delta)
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
		_update_anim(delta)
		_maybe_sync_pose()
		return
	var loc: LocationData = Catalog.get_location(GameState.location_id)
	var min_x: float = loc.player_min_x if loc else BarricadeSystem.DEFENSE_MIN_X
	var max_x: float = loc.resolved_player_max_x() if loc else BarricadeSystem.DEFENSE_MAX_X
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
	walk_frame += MovementFeel.walk_frame_delta(velocity.length(), delta)
	_aim_from_mouse()
	_update_anim(delta)
	move_and_slide()
	global_position.x = clampf(global_position.x, min_x, max_x)
	global_position.y = clampf(global_position.y, min_y, max_y)
	_apply_muzzle()
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	if bolt_cycle_left > 0.0:
		bolt_cycle_left = maxf(0.0, bolt_cycle_left - delta)
	rt = GameState.ensure_player(peer_id, character_id)
	var w: WeaponData = GameState.weapon_data(str(rt.get("weapon", "pistol")))
	if w != null and w.is_melee and reload_left > 0.0:
		abort_reload()
	elif reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()
	var automatic := ShootingFeel.is_automatic(w)
	var hud_block := _hud_blocks_shot()
	var just_pressed := (not hud_block) and Input.is_action_just_pressed("fire")
	var holding := (not hud_block) and (Input.is_action_pressed("fire") or test_fire_held)
	var mag_ready := w == null or w.is_melee or int(rt.get("mag", 0)) > 0
	var auto_hold := auto_fire and mag_ready and reload_left <= 0.0 and not is_throwable_equipped()
	var want_buzz := w != null and w.is_continuous_melee() and (holding or auto_hold) and reload_left <= 0.0
	set_holding_attack(want_buzz)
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
	var firing_now := just_pressed or holding or auto_hold or fire_buffer > 0.0
	if firing_now:
		pass
	else:
		burst_heat = ShootingFeel.decay_burst_heat(burst_heat, delta)
	_tick_idle_reload(delta, firing_now)
	_maybe_auto_reload()
	if Input.is_action_just_pressed("weapon_next"):
		cycle_weapon(1)
	if Input.is_action_just_pressed("weapon_prev"):
		cycle_weapon(-1)
	var slots := Catalog.hotkey_weapon_ids().size()
	for i in range(slots):
		if Input.is_action_just_pressed("weapon_%d" % (i + 1)):
			select_loadout_slot(i + 1)
	_update_hp_bar()
	_update_throw_arc()
	_maybe_sync_pose()


func _cursor_world_pos() -> Vector2:
	if test_aim_point.is_finite():
		return test_aim_point
	return get_global_mouse_position()


func _aim_from_mouse() -> void:
	if muzzle == null:
		return
	if test_force_pose != "":
		return
	var desired := ShootingFeel.mouse_aim(muzzle.global_position, _cursor_world_pos())
	var dt := maxf(get_process_delta_time(), 0.008)
	aim_angle = ShootingFeel.track_aim(aim_angle, desired, dt)
	facing = ShootingFeel.aim_facing(aim_angle)


func _try_shoot() -> bool:
	if not is_inside_tree():
		return false
	if reload_left > 0.0:
		return false
	if bolt_cycle_left > 0.0:
		return false
	if muzzle:
		var aim_from := melee_origin_global() if is_melee_equipped() else muzzle.global_position
		aim_angle = ShootingFeel.mouse_aim(aim_from, _cursor_world_pos())
		facing = ShootingFeel.aim_facing(aim_angle)
		_apply_muzzle()
	var live: WeaponData = GameState.weapon_data(equipped_weapon_id())
	if live and live.has_bayonet() and _try_bayonet(live):
		return true
	var res: Dictionary = GameState.try_fire(peer_id)
	if not res.get("ok", false):
		_maybe_auto_reload()
		return false
	var w: WeaponData = GameState.effective_weapon(str(res.weapon))
	if w == null:
		return false
	var pellets := int(res.get("pellets", w.pellet_count))
	fire_cooldown = ShootingFeel.fire_interval(w)
	if w.is_bolt_action():
		bolt_cycle_left = w.bolt_cycle_time()
	var shot_angle := aim_angle
	var heat := burst_heat
	if w.is_melee:
		muzzle_flash = 0.0
		recoil_kick = 0.0
		burst_heat = 0.0
	else:
		muzzle_flash = ShootingFeel.MUZZLE_FLASH
		recoil_kick = ShootingFeel.effective_recoil(w, heat) * 2.2
		aim_angle = ShootingFeel.apply_recoil(aim_angle, ShootingFeel.effective_recoil(w, heat), facing)
		burst_heat += 1.0
	shots_fired += 1
	idle_reload_timer = 0.0
	if flash:
		if w.is_melee or w.is_throwable_weapon():
			flash.visible = false
		else:
			flash.visible = true
			flash.modulate = w.tracer_color
			flash.scale = Vector2(w.muzzle_size, w.muzzle_size * 0.55)
	if w.is_continuous_melee():
		set_holding_attack(true)
	else:
		AudioDirector.play_weapon(w.id)
		if w.is_bolt_action() and AudioDirector.has_method("play_bolt"):
			AudioDirector.play_bolt(w.id)
		if anim_sm:
			anim_sm.notify_attack()
	## Orient after notify_attack so melee bats track the swing arc immediately.
	_orient_weapon()
	var origin := combat_origin_global()
	if Net.is_server(self):
		GameState._sync_players()
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "server_fire", shot_angle, w.id)
		_local_shot_fx(origin, shot_angle, w)
	else:
		_resolve_shots(shot_angle, w, heat)
	if Net.has_peer(self):
		rpc("_rpc_shot_fx", origin, shot_angle, w.id)
	_maybe_auto_reload()
	return true


func _tick_idle_reload(delta: float, firing: bool) -> void:
	if reload_left > 0.0 or is_melee_equipped():
		idle_reload_timer = 0.0
		return
	if firing:
		idle_reload_timer = 0.0
		return
	idle_reload_timer += delta


func can_auto_reload() -> bool:
	var rt := GameState.ensure_player(peer_id)
	var w: WeaponData = GameState.effective_weapon(str(rt.get("weapon", "pistol")))
	if w == null or w.is_melee:
		return false
	if int(rt.get("mag", 0)) >= w.mag_size:
		return false
	if GameState.INFINITE_RESERVE and not w.uses_finite_reserve():
		return true
	return GameState.ammo_for(w.id) > 0


func _maybe_auto_reload() -> void:
	if reload_left > 0.0:
		return
	if is_melee_equipped():
		idle_reload_timer = 0.0
		return
	if not can_auto_reload():
		return
	var rt := GameState.ensure_player(peer_id)
	var mag := int(rt.get("mag", 0))
	if mag <= 0:
		_start_reload()
		return
	if idle_reload_timer >= IDLE_RELOAD_SECONDS:
		_start_reload()


func _finish_reload() -> void:
	idle_reload_timer = 0.0
	GameState.try_reload(peer_id)
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "server_reload")


func _start_reload() -> bool:
	var rt := GameState.ensure_player(peer_id)
	var w: WeaponData = GameState.effective_weapon(str(rt.weapon))
	if w == null or w.is_melee:
		return false
	if reload_left > 0.0:
		return false
	if int(rt.get("mag", 0)) >= w.mag_size:
		return false
	if (not GameState.INFINITE_RESERVE or w.uses_finite_reserve()) and GameState.ammo_for(w.id) <= 0:
		return false
	reload_left = w.reload_seconds
	idle_reload_timer = 0.0
	burst_heat = 0.0
	AudioDirector.play_reload(w.id)
	if anim_sm:
		anim_sm.notify_reload()
	return true


func _play_reload_sfx(weapon_id: String) -> void:
	## Prefer play_reload(weapon_id) so PR #44's per-weapon recordings fire
	## automatically. Fall back to the generic reload stream on current main.
	if AudioDirector.has_method("play_reload"):
		AudioDirector.play_reload(weapon_id)
	else:
		AudioDirector.play("reload")


func _hud_blocks_shot() -> bool:
	if GameState.selected_trap != "":
		return true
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
	if zombie is Node2D:
		## Mid-torso. High enough to stay in the body zone (hips are legs).
		return (zombie as Node2D).global_position + Vector2(0.0, -52.0)
	return global_position


func equipped_weapon_id() -> String:
	var rt: Dictionary = GameState.player_runtime.get(peer_id, {})
	return str(rt.get("weapon", "pistol"))


func equipped_weapon() -> WeaponData:
	return GameState.effective_weapon(equipped_weapon_id())


func is_melee_equipped() -> bool:
	var w := equipped_weapon()
	return w != null and w.is_melee


func is_throwable_equipped() -> bool:
	var w := equipped_weapon()
	return w != null and w.is_throwable_weapon()


func is_continuous_melee_equipped() -> bool:
	var w := equipped_weapon()
	return w != null and w.is_continuous_melee()


func set_holding_attack(on: bool) -> void:
	var want := on and is_continuous_melee_equipped()
	if holding_attack == want:
		if want and anim_sm:
			anim_sm.set_holding_attack(true)
		return
	holding_attack = want
	if anim_sm:
		anim_sm.set_holding_attack(want)
	if _is_local_authority():
		if want:
			AudioDirector.play_loop("chainsaw_buzz")
		else:
			AudioDirector.stop_loop("chainsaw_buzz")
	_orient_weapon()


func melee_origin_global() -> Vector2:
	## Hands / sheet muzzle — not the overlay grip, which sits behind the
	## hands by the bat's on-screen length so the barrel tip matches the sheet.
	if anim_sm:
		return to_global(anim_sm.muzzle_local())
	return global_position + Vector2(0.0, -36.0)


func would_melee_hit(zombie: Node) -> bool:
	var w := equipped_weapon()
	if w == null or not w.is_melee:
		return false
	var origin := melee_origin_global()
	var dir := Vector2.from_angle(aim_angle)
	var reach := CombatResolver.melee_range_of(w)
	var arc := CombatResolver.melee_arc_degrees(w)
	## Residential actors are ~2.2× tall; keep the swing cone covering
	## chest/legs when the muzzle sits higher on the scaled rig.
	if PerspectiveScale.map_character_scale() > 1.5:
		arc = maxf(arc, 140.0)
	for pt in _melee_target_points(zombie):
		if CombatResolver.in_melee_arc(origin, dir, pt, reach, arc):
			return true
	## Scaled Airline Dr. rigs lift the muzzle; a neighbor at the same
	## foot-Y should still count as in bat/chainsaw reach.
	if zombie is Node2D:
		var zp: Vector2 = (zombie as Node2D).global_position
		if absf(zp.x - global_position.x) <= reach + 24.0 and absf(zp.y - global_position.y) <= 160.0:
			return true
	return false


func _melee_target_points(zombie: Node) -> Array:
	var pts: Array = [_target_aim_point(zombie)]
	if zombie is Node2D:
		var feet: Vector2 = (zombie as Node2D).global_position
		var zs := PerspectiveScale.map_character_scale()
		if zombie.has_method("world_scale"):
			zs = float(zombie.world_scale())
		pts.append(feet + Vector2(0.0, -82.0 * zs))
		pts.append(feet + Vector2(0.0, -58.0 * zs))
		pts.append(feet + Vector2(0.0, -46.0 * zs))
		pts.append(feet + Vector2(0.0, -34.0 * zs))
		pts.append(feet + Vector2(0.0, -16.0 * zs))
		for zone_name in ["Body", "Head", "Leg"]:
			var area := zombie.get_node_or_null(zone_name)
			if area is Node2D:
				var shape: Node = (area as Node2D).get_node_or_null("CollisionShape2D")
				if shape is Node2D:
					pts.append((shape as Node2D).global_position)
	return pts


func melee_swing_rotation() -> float:
	if anim_sm == null:
		return 0.0
	if str(anim_sm.weapon_category) != SurvivorAnimationLibrary.MELEE_WEAPON:
		return 0.0
	if is_continuous_melee_equipped():
		return 0.0
	if str(anim_sm.current_state()) != SurvivorAnimationLibrary.ATTACK:
		return 0.0
	var t := 0.35
	if sprite and sprite.sprite_frames:
		var clip := str(anim_sm.current_animation())
		var n := sprite.sprite_frames.get_frame_count(clip)
		if n > 1:
			t = clampf(float(sprite.frame) / float(n - 1), 0.0, 1.0)
	return lerp(deg_to_rad(-72.0), deg_to_rad(52.0), t)


func is_weapon_aiming_left() -> bool:
	return ShootingFeel.aiming_left(aim_angle)


func barrel_tip_global() -> Vector2:
	if muzzle:
		var wid := equipped_weapon_id()
		return muzzle.to_global(SpriteFactory.weapon_muzzle_local(wid, ShootingFeel.aiming_left(aim_angle), _arm_scale()))
	return global_position


func combat_origin_global() -> Vector2:
	## Hitscan from the overlay palm. The illustrated barrel scales with the
	## actor so a 2.28× Airline Dr. shotgun can extend past a close zombie;
	## starting the ray at the scaled tip would miss enemies already on the gun.
	if is_melee_equipped():
		return melee_origin_global()
	if muzzle:
		return muzzle.global_position
	return barrel_tip_global()


func weapon_on_screen_length() -> float:
	## Identity spec length. Drawn size is spec × actor_scale so Airline Dr.
	## 2.28× bodies don't bury a 19px pistol, but tests stay on the spec band.
	return SpriteFactory.weapon_on_screen_length(equipped_weapon_id())


func select_loadout_slot(slot: int) -> bool:
	var ids := Catalog.hotkey_weapon_ids()
	if slot < 1 or slot > ids.size():
		return false
	abort_reload()
	var ok := GameState.equip_weapon(peer_id, str(ids[slot - 1]))
	if ok:
		refresh_weapon_visual()
	return ok


func cycle_weapon(dir: int) -> String:
	var owned: Array = GameState.unlocked_weapons
	if owned.is_empty():
		return equipped_weapon_id()
	abort_reload()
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
	var w := GameState.weapon_data(wid)
	if w != null and w.is_melee and reload_left > 0.0:
		abort_reload()
	if wid != _weapon_visual_id or w == null or not w.is_bolt_action():
		bolt_cycle_left = 0.0
	_weapon_visual_id = wid
	if not is_continuous_melee_equipped():
		set_holding_attack(false)
	if weapon_sprite:
		if SpriteFactory.weapon_has_reload_frames(wid) and reload_left > 0.0:
			weapon_sprite.texture = SpriteFactory.weapon_texture(wid, false, reload_progress())
		else:
			weapon_sprite.texture = SpriteFactory.weapon_texture(
				SpriteFactory.illustrated_visual_id(wid, current_weapon_pose()),
				holding_attack and wid == "chainsaw"
			)
		weapon_sprite.texture_filter = SpriteFactory.weapon_texture_filter(wid)
	if flash and flash.texture == null:
		flash.texture = SpriteFactory.muzzle_flash_texture()
	_sync_weapon_category()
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
		weapon_sprite.texture_filter = SpriteFactory.weapon_texture_filter(equipped_weapon_id())
		muzzle.add_child(weapon_sprite)
	if flash == null:
		flash = muzzle.get_node_or_null("Flash")
		if flash == null and weapon_sprite:
			flash = weapon_sprite.get_node_or_null("Flash")
	if flash == null:
		flash = Sprite2D.new()
		flash.name = "Flash"
		flash.centered = true
		muzzle.add_child(flash)
	elif flash.get_parent() != muzzle:
		flash.reparent(muzzle)


func _orient_weapon() -> void:
	_ensure_weapon_nodes()
	_ensure_arm_nodes()
	var wid := equipped_weapon_id()
	if wid != _weapon_visual_id:
		_weapon_visual_id = wid
		if weapon_sprite:
			weapon_sprite.texture = SpriteFactory.weapon_texture(wid)
			weapon_sprite.texture_filter = (
				CanvasItem.TEXTURE_FILTER_LINEAR
				if SpriteFactory.weapon_uses_linear(wid)
				else CanvasItem.TEXTURE_FILTER_NEAREST
			)
	var left := ShootingFeel.aiming_left(aim_angle)
	var w := GameState.weapon_data(wid)
	var melee := w != null and w.is_melee
	var progress := reload_progress()
	_weapon_tucked = reload_left > 0.0 and SurvivorAnimationLibrary.reload_weapon_hidden(progress)
	var pose := current_weapon_pose()
	var pose_angle := WeaponGrip.weapon_angle(pose, visual_aim_angle(), left, progress, _reload_frame_index(), wid)
	_apply_aim_arms()
	if muzzle:
		muzzle.rotation = pose_angle
		## Seat the overlay *grip pixel* on the palm in every pose (aim, fire,
		## reload, lowered) so the weapon stays in Caleb's hand.
		muzzle.position = grip_hand_local()
	if weapon_sprite:
		var buzzing := holding_attack and is_continuous_melee_equipped()
		if wid == "chainsaw" or wid == "chainsaw_buzz":
			weapon_sprite.texture = SpriteFactory.weapon_texture("chainsaw", buzzing)
		elif SpriteFactory.weapon_has_reload_frames(wid):
			var rp := progress if reload_left > 0.0 else -1.0
			weapon_sprite.texture = SpriteFactory.weapon_texture(wid, false, rp)
		else:
			weapon_sprite.texture = SpriteFactory.weapon_texture(
				SpriteFactory.illustrated_visual_id(wid, pose), buzzing
			)
		weapon_sprite.texture_filter = SpriteFactory.weapon_texture_filter(wid)
		WeaponGrip.seat_overlay(weapon_sprite, wid, left, melee_swing_rotation() if melee else 0.0, _arm_scale())
		if buzzing:
			buzz_phase += 0.55
			weapon_sprite.position = Vector2(sin(buzz_phase * 9.0) * 0.6, cos(buzz_phase * 13.0) * 0.4)
		weapon_sprite.z_index = 5 if melee else WeaponGrip.weapon_overlay_z(wid)
		## Hurt / death hide the overlay sleeve — the gun must go with it.
		if anim_sm and (anim_sm.locked or not anim_sm.uses_aim_arms()):
			weapon_sprite.visible = false
		else:
			weapon_sprite.visible = true
	if flash:
		## World-pixel offset from the palm. Do not use raw texture pixels —
		## the illustrated Uzi plate is 717px wide and would throw the flash
		## (and any tracer that tracks it) off the gun.
		flash.position = SpriteFactory.weapon_muzzle_local(wid, left, _arm_scale())
		flash.centered = true
		if melee or pose == WeaponGrip.POSE_RELOAD or (w != null and w.is_throwable_weapon()):
			flash.visible = false
		else:
			flash.visible = muzzle_flash > 0.0


@rpc("any_peer", "call_remote", "reliable")
func server_fire(angle: float, weapon_id: String, pellets: int = -1) -> void:
	if not Net.is_server(self):
		return
	var mp := Net.api(self)
	var sender := mp.get_remote_sender_id() if mp else 0
	if sender != 0 and sender != peer_id:
		return
	var w: WeaponData = GameState.effective_weapon(weapon_id)
	if w == null:
		return
	# Host copy of ammo: consume once on the authority so mag stays synced.
	var spent_pellets := pellets
	if sender != 0:
		var fired := GameState.try_fire(peer_id)
		GameState._sync_players()
	_resolve_shots(angle, w, burst_heat)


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


func _resolve_shots(angle: float, w: WeaponData, heat: float = 0.0) -> void:
	last_shot_tracers.clear()
	if w.is_throwable_weapon():
		_throw_grenade(angle, w)
		return
	if w.is_melee:
		_melee(melee_origin_global(), Vector2.from_angle(angle), w)
		return
	var origin := combat_origin_global()
	var pellets := w.pellet_count
	var spread_rad := deg_to_rad(ShootingFeel.effective_spread(w, heat))
	for i in range(pellets):
		var spread := spread_rad * (randf() * 2.0 - 1.0)
		var dir := Vector2.from_angle(angle + spread)
		_hitscan(origin, dir, w)


func _local_shot_fx(origin: Vector2, angle: float, w: WeaponData, pellet_override: int = -1) -> void:
	_spawn_predicted_tracers(origin, angle, w, pellet_override)


func _hitscan(origin: Vector2, dir: Vector2, w: WeaponData) -> void:
	last_pierce_hits.clear()
	var travel := ShootingFeel.tracer_travel(w)
	var dest := origin + dir * travel
	var space := get_world_2d().direct_space_state
	var pierce := CombatResolver.pierce_zombies(w)
	if CombatResolver.is_bolt_weapon(w) or pierce > 1:
		_pierce_bolt(origin, dest, dir, w, pierce)
		return
	var hit := CombatResolver.firearm_intersect(space, origin, dest, [self])
	if hit.is_empty():
		_spawn_tracer(origin, dest, ShootingFeel.tracer_color_for_shot(w, travel), false, w)
		return
	var collider = hit.collider
	var zone := CombatResolver.zone_from_hit(collider, hit.position)
	var dist: float = origin.distance_to(hit.position)
	_spawn_tracer(origin, hit.position, ShootingFeel.tracer_color_for_shot(w, dist), true, w)
	var zombie := CombatResolver.zombie_from_collider(collider)
	if zombie and zombie.has_method("take_hit"):
		zombie.take_hit(w, zone, peer_id, dir, dist)


func _pierce_bolt(origin: Vector2, dest: Vector2, dir: Vector2, w: WeaponData, max_zombies: int) -> void:
	var space := get_world_2d().direct_space_state
	var hits: Array = CombatResolver.firearm_pierce_hits(space, origin, dest, [self], max_zombies)
	last_pierce_hits = hits
	var end: Vector2 = dest
	if hits.size() >= max_zombies:
		end = hits[hits.size() - 1].position
	_spawn_tracer(origin, end, ShootingFeel.tracer_color_for_shot(w), not hits.is_empty(), w)
	var hit_nodes: Array = []
	for h in hits:
		var zombie = h.get("zombie")
		if zombie and zombie.has_method("take_hit"):
			var zone := str(h.get("zone", CombatResolver.BODY_ZONE))
			var dist: float = float(h.get("distance", origin.distance_to(h.position)))
			zombie.take_hit(w, zone, peer_id, dir, dist)
			hit_nodes.append(zombie)
	if CombatResolver.splash_radius_of(w) > 0.01 and hits.size() > 0 and is_inside_tree():
		CombatResolver.apply_bolt_splash(get_tree(), hits[0].position, w, peer_id, dir, hit_nodes)


func _melee(origin: Vector2, dir: Vector2, w: WeaponData) -> void:
	last_melee_hits = 0
	last_melee_killed = 0
	var reach := CombatResolver.melee_range_of(w)
	var arc := CombatResolver.melee_arc_degrees(w)
	if PerspectiveScale.map_character_scale() > 1.5:
		arc = maxf(arc, 140.0)
	if not is_inside_tree():
		return
	for n in get_tree().get_nodes_in_group("zombies"):
		if n == null or not is_instance_valid(n):
			continue
		if "alive" in n and not bool(n.alive):
			continue
		if "dying" in n and bool(n.dying):
			continue
		var aim_pt := _cursor_world_pos() if test_aim_point.is_finite() else _target_aim_point(n)
		var target := _target_aim_point(n)
		var connected := false
		var best_d := INF
		for pt in _melee_target_points(n):
			if CombatResolver.in_melee_arc(origin, dir, pt, reach, arc):
				connected = true
				var d: float = pt.distance_squared_to(aim_pt)
				if d < best_d:
					best_d = d
					target = pt
		if not connected:
			continue
		var hp_before := float(n.get("hp")) if "hp" in n else 0.0
		var zone := CombatResolver.BODY_ZONE
		if n.has_method("hit_zone_at"):
			zone = str(n.hit_zone_at(target))
		if n.has_method("take_hit"):
			n.take_hit(w, zone, peer_id, dir)
		last_melee_hits += 1
		if CombatResolver.is_continuous_melee(w):
			_spawn_buzz_gore(target, dir)
		if "hp" in n and float(n.hp) < hp_before and float(n.hp) <= 0.0:
			last_melee_killed += 1
		elif "alive" in n and not bool(n.alive):
			last_melee_killed += 1


func _spawn_buzz_gore(at: Vector2, dir: Vector2) -> void:
	if not is_inside_tree() or get_tree().current_scene == null:
		return
	var burst := Sprite2D.new()
	burst.texture = SpriteFactory.blood_burst_texture()
	burst.centered = true
	burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	burst.z_index = 52
	burst.global_position = at
	burst.rotation = dir.angle()
	burst.scale = Vector2(1.15, 0.85)
	get_tree().current_scene.add_child(burst)
	var spark := Sprite2D.new()
	spark.texture = SpriteFactory.blood_droplet_texture()
	spark.centered = true
	spark.z_index = 53
	spark.global_position = at + dir.normalized() * 10.0 + Vector2(0, -6)
	spark.modulate = Color(1.0, 0.82, 0.35, 0.95)
	get_tree().current_scene.add_child(spark)
	var tree := get_tree()
	var t := tree.create_timer(0.12)
	t.timeout.connect(burst.queue_free)
	var t2 := tree.create_timer(0.16)
	t2.timeout.connect(spark.queue_free)


func _spawn_predicted_tracers(origin: Vector2, angle: float, w: WeaponData, pellet_override: int = -1) -> void:
	last_shot_tracers.clear()
	if w == null or w.is_melee:
		return
	for line in ShootingFeel.spawn_predicted_tracers(self, origin, angle, w, burst_heat):
		last_shot_tracers.append(line)


func _spawn_tracer(from: Vector2, to: Vector2, color: Color, _hit: bool, weapon: WeaponData = null) -> Line2D:
	var w: WeaponData = weapon if weapon else equipped_weapon()
	var line := ShootingFeel.spawn_shot_tracer(self, from, to, color, _hit, w)
	if line:
		last_shot_tracers.append(line)
	return line


@rpc("unreliable", "any_peer", "call_remote")
func _rpc_shot_fx(origin: Vector2, angle: float, weapon_id: String, pellets: int = -1) -> void:
	if not is_inside_tree() or _is_local_authority():
		return
	var w: WeaponData = GameState.effective_weapon(weapon_id)
	var color := ShootingFeel.tracer_color_for_shot(w)
	aim_angle = angle
	if w and (w.is_melee or w.is_throwable_weapon()):
		muzzle_flash = 0.0
		recoil_kick = 0.0
	else:
		muzzle_flash = ShootingFeel.MUZZLE_FLASH
		recoil_kick = ShootingFeel.kick_pixels(w) if w else recoil_kick
	refresh_weapon_visual()
	if flash:
		if w and (w.is_melee or w.is_throwable_weapon()):
			flash.visible = false
		else:
			flash.visible = true
			flash.modulate = color
			if w:
				flash.scale = Vector2(w.muzzle_size, w.muzzle_size * 0.55)
	## Host already drew accurate hitscan tracers in `_resolve_shots`. Remotes
	## (and unit tests calling this RPC directly) still need a tracer per pellet.
	if w and not w.is_melee and not Net.is_server(self):
		_spawn_predicted_tracers(origin, angle, w, pellets)
	if w:
		if w.is_continuous_melee():
			set_holding_attack(true)
		else:
			AudioDirector.play_weapon(w.id)
			if w.is_bolt_action() and AudioDirector.has_method("play_bolt"):
				AudioDirector.play_bolt(w.id)
	if anim_sm:
		anim_sm.set_weapon_category(SurvivorAnimationLibrary.category_for_weapon(w))
		if w and w.is_continuous_melee():
			anim_sm.set_holding_attack(true)
		else:
			anim_sm.notify_attack()


@rpc("unreliable", "any_peer", "call_remote")
func _sync_pose(
	pos: Vector2,
	face: float,
	aim: float,
	frame: float,
	anim: String = "",
	moving: bool = false,
	running: bool = false,
	category: String = "",
	holding: bool = false
) -> void:
	if not is_inside_tree():
		return
	if Net.has_peer(self) and is_multiplayer_authority():
		return
	remote_target = pos
	has_remote_pose = true
	facing = face
	aim_angle = aim
	walk_frame = frame
	remote_anim = anim
	remote_moving = moving
	remote_running = running
	remote_category = category
	remote_holding = holding
	if anim_sm:
		anim_sm.set_facing_x(face)
		if category != "":
			anim_sm.set_weapon_category(category)
		set_holding_attack(holding)
		if anim != "" and not holding:
			anim_sm.apply_remote(anim, moving, running, category)
	_apply_muzzle()
	if global_position.distance_to(pos) > 80.0:
		global_position = pos


func _setup_animation() -> void:
	var profile_id := SurvivorRoster.resolve_id(character_id)
	if sprite:
		sprite.sprite_frames = SpriteFactory.survivor_sprite_frames(profile_id)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.centered = true
		sprite.z_index = 0
		var sc := world_scale()
		sprite.scale = Vector2(sc, sc)
		var profile := SurvivorAnimationLibrary.profile_for(profile_id)
		var tint: Variant = profile.get("tint", Color.WHITE)
		if typeof(tint) == TYPE_COLOR:
			sprite.modulate = tint
	anim_sm = SurvivorAnimStateMachine.new()
	anim_sm.bind(sprite, profile_id)
	var rt: Dictionary = GameState.ensure_player(peer_id, character_id)
	last_hp = float(rt.get("hp", 100.0))
	_sync_weapon_category()
	refresh_weapon_visual()
	_update_anim(0.0)


func _update_anim(delta: float) -> void:
	if anim_sm == null:
		return
	if equipped_weapon_id() != _weapon_visual_id:
		refresh_weapon_visual()
	_sync_weapon_category()
	var rt: Dictionary = GameState.player_runtime.get(peer_id, {})
	var downed := bool(rt.get("downed", false))
	var hp := float(rt.get("hp", last_hp))
	if downed:
		if not anim_sm.locked:
			anim_sm.notify_death()
		anim_sm.tick(delta)
		_apply_muzzle()
		last_hp = hp
		return
	if hp < last_hp - 0.05:
		anim_sm.notify_hit()
	last_hp = hp
	if not _is_local_authority():
		if remote_holding:
			set_holding_attack(true)
		if remote_anim != "" and not remote_holding:
			anim_sm.apply_remote(remote_anim, remote_moving, remote_running, remote_category)
		anim_sm.set_facing_x(facing)
		anim_sm.tick(delta)
		anim_sm.apply_locomotion_speed(velocity.length())
		_apply_muzzle()
		_refresh_ground_shadow()
		return
	anim_sm.set_aim_angle(aim_angle)
	anim_sm.set_moving(velocity.length() > SurvivorAnimStateMachine.IDLE_SPEED)
	anim_sm.set_running(sprinting)
	anim_sm.set_reloading(reload_left > 0.0)
	anim_sm.tick(delta)
	anim_sm.apply_locomotion_speed(velocity.length())
	facing = -1.0 if anim_sm.facing_left else 1.0
	_apply_muzzle()
	_refresh_ground_shadow()


func _sync_weapon_category() -> void:
	if anim_sm == null:
		return
	var rt: Dictionary = GameState.player_runtime.get(peer_id, {})
	var w: WeaponData = GameState.weapon_data(str(rt.get("weapon", "pistol")))
	anim_sm.set_weapon_category(SurvivorAnimationLibrary.category_for_weapon(w))
	if anim_sm.has_method("set_weapon_id"):
		anim_sm.set_weapon_id(str(rt.get("weapon", "pistol")))


func _apply_muzzle() -> void:
	_orient_weapon()


func _ensure_arm_clip() -> void:
	if uses_segmented_arms():
		if arm_clip:
			arm_clip.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
			arm_clip.visible = false
		if shoulder_pivot and shoulder_pivot.get_parent() != self:
			shoulder_pivot.reparent(self)
		return
	if arm_clip == null:
		arm_clip = get_node_or_null("ArmClip") as Polygon2D
	if arm_clip == null:
		arm_clip = Polygon2D.new()
		arm_clip.name = "ArmClip"
		arm_clip.z_as_relative = true
		arm_clip.position = Vector2.ZERO
		arm_clip.scale = Vector2.ONE
		add_child(arm_clip)
	arm_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	arm_clip.color = Color(1, 1, 1, 1)
	arm_clip.visible = true
	if shoulder_pivot and shoulder_pivot.get_parent() != arm_clip:
		shoulder_pivot.reparent(arm_clip)


func _update_arm_clip(facing_left: bool) -> void:
	if arm_clip == null:
		return
	## Identity transform so child arm positions stay player-local. The
	## polygon cuts the tucked sleeve before it paints out the back.
	arm_clip.position = Vector2.ZERO
	arm_clip.scale = Vector2.ONE
	var back := 14.0
	if facing_left:
		arm_clip.polygon = PackedVector2Array([
			Vector2(-280.0, -260.0),
			Vector2(back, -260.0),
			Vector2(back, 50.0),
			Vector2(-280.0, 50.0),
		])
	else:
		arm_clip.polygon = PackedVector2Array([
			Vector2(-back, -260.0),
			Vector2(280.0, -260.0),
			Vector2(280.0, 50.0),
			Vector2(-back, 50.0),
		])


func _ensure_arm_nodes() -> void:
	if shoulder_pivot == null:
		shoulder_pivot = get_node_or_null("ShoulderPivot")
		if shoulder_pivot == null and arm_clip:
			shoulder_pivot = arm_clip.get_node_or_null("ShoulderPivot")
	if shoulder_pivot == null:
		shoulder_pivot = Node2D.new()
		shoulder_pivot.name = "ShoulderPivot"
		shoulder_pivot.z_index = WeaponGrip.FIRING_ARM_Z
		shoulder_pivot.z_as_relative = true
		add_child(shoulder_pivot)
	_ensure_arm_clip()
	if arm_sprite == null:
		arm_sprite = shoulder_pivot.get_node_or_null("Arm")
	if arm_sprite == null:
		arm_sprite = Sprite2D.new()
		arm_sprite.name = "Arm"
		arm_sprite.centered = true
		arm_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		shoulder_pivot.add_child(arm_sprite)
	if support_shoulder_pivot == null:
		support_shoulder_pivot = get_node_or_null("SupportShoulderPivot")
	if support_shoulder_pivot == null:
		support_shoulder_pivot = Node2D.new()
		support_shoulder_pivot.name = "SupportShoulderPivot"
		support_shoulder_pivot.z_index = WeaponGrip.SUPPORT_ARM_Z
		support_shoulder_pivot.z_as_relative = true
		add_child(support_shoulder_pivot)
		move_child(support_shoulder_pivot, 0)
	if support_arm_sprite == null:
		support_arm_sprite = support_shoulder_pivot.get_node_or_null("Arm")
	if support_arm_sprite == null:
		support_arm_sprite = Sprite2D.new()
		support_arm_sprite.name = "Arm"
		support_arm_sprite.centered = true
		support_arm_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		support_shoulder_pivot.add_child(support_arm_sprite)


func _arm_scale() -> float:
	if sprite:
		return sprite.scale.y
	if anim_sm:
		return SurvivorAnimationLibrary.world_scale_for(anim_sm.profile_id)
	return SurvivorAnimationLibrary.world_scale_for(character_id)


func _palm_scale() -> float:
	return SurvivorAnimationLibrary.overlay_arm_scale(_arm_scale())


func _shoulder_local() -> Vector2:
	if anim_sm == null:
		return Vector2(0.0, -52.0)
	var clip := ""
	var frame := 0
	if sprite:
		clip = str(sprite.animation)
		frame = int(sprite.frame)
	return SurvivorAnimationLibrary.shoulder_offset(
		anim_sm.profile_id,
		anim_sm.facing_left,
		_arm_scale(),
		anim_sm.weapon_category,
		clip,
		frame
	)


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
	var downed := anim_sm != null and anim_sm.locked
	ground_shadow.visible = true
	ground_shadow.position = Vector2(0.0, 2.0)
	var extra := 1.35 if downed else 1.0
	ground_shadow.scale = ModelScale.shadow_scale(
		rendered_standing_height() * PerspectiveScale.map_character_scale(), extra
	)
	ground_shadow.modulate = Color(0.05, 0.04, 0.03, 0.45 if not downed else 0.28)


func _ensure_ankle_monitor() -> void:
	if ankle_light == null:
		ankle_light = get_node_or_null("AnkleMonitor") as Sprite2D
	if ankle_light == null:
		ankle_light = Sprite2D.new()
		ankle_light.name = "AnkleMonitor"
		ankle_light.centered = true
		ankle_light.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ankle_light.z_index = 8
		add_child(ankle_light)
	ankle_light.texture = SpriteFactory.ankle_monitor_texture()
	if ankle_glow == null:
		ankle_glow = get_node_or_null("AnkleMonitorGlow") as Sprite2D
	if ankle_glow == null:
		ankle_glow = Sprite2D.new()
		ankle_glow.name = "AnkleMonitorGlow"
		ankle_glow.centered = true
		ankle_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		ankle_glow.z_index = 7
		add_child(ankle_glow)
	ankle_glow.texture = SpriteFactory.ankle_monitor_glow_texture()
	_refresh_ankle_visual()


func _ankle_local() -> Vector2:
	var left := facing < 0.0
	if anim_sm:
		left = anim_sm.facing_left
	var s := _arm_scale()
	return Vector2(-7.0 * s if left else 7.0 * s, -8.0 * s)


func _tick_ankle_monitor(delta: float) -> void:
	_ensure_ankle_monitor()
	if not is_convict():
		if ankle_light:
			ankle_light.visible = false
		if ankle_glow:
			ankle_glow.visible = false
		return
	if _is_local_authority() and (GameState.phase == GameState.Phase.NIGHT or GameState.phase == GameState.Phase.PREP):
		ankle_timer -= delta
		if ankle_timer <= 0.0:
			ankle_timer = randf_range(16.0, 38.0)
			pulse_ankle_monitor()
	if ankle_pulse > 0.0:
		ankle_pulse = maxf(0.0, ankle_pulse - delta * 3.4)
	_refresh_ankle_visual()


func pulse_ankle_monitor(broadcast: bool = true) -> void:
	_ensure_ankle_monitor()
	ankle_pulse = 3.0
	ankle_pulse_count += 1
	_refresh_ankle_visual()
	if broadcast and _is_local_authority() and Net.has_peer(self):
		rpc("_rpc_ankle_pulse")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ankle_pulse() -> void:
	pulse_ankle_monitor(false)


func _refresh_ankle_visual() -> void:
	if ankle_light == null:
		return
	var show := is_convict()
	var pos := _ankle_local()
	ankle_light.position = pos
	ankle_light.visible = show
	var blink_on := false
	if ankle_pulse > 0.02:
		blink_on = fmod(ankle_pulse, 1.0) < 0.55
	var a := 1.0 if blink_on else 0.22
	ankle_light.modulate = Color(1.0, 0.22, 0.12, a if show else 0.0)
	ankle_light.scale = Vector2(1.15, 1.15) if blink_on else Vector2(0.85, 0.85)
	if ankle_glow:
		ankle_glow.position = pos
		ankle_glow.visible = show
		ankle_glow.modulate = Color(1.0, 0.18, 0.08, (0.85 if blink_on else 0.12) if show else 0.0)
		ankle_glow.scale = Vector2(1.6, 1.6) if blink_on else Vector2(1.0, 1.0)


func _ensure_segment_sprite(existing: Sprite2D, node_name: String, z: int) -> Sprite2D:
	var spr := existing
	if spr == null:
		spr = get_node_or_null(node_name) as Sprite2D
	if spr == null:
		spr = Sprite2D.new()
		spr.name = node_name
		spr.centered = true
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.z_as_relative = true
		add_child(spr)
	spr.z_index = z
	return spr


func _ensure_segment_nodes() -> void:
	firing_upper = _ensure_segment_sprite(firing_upper, "FiringUpper", WeaponGrip.SEG_UPPER_Z)
	firing_forearm = _ensure_segment_sprite(firing_forearm, "FiringForearm", WeaponGrip.SEG_FOREARM_Z)
	firing_hand = _ensure_segment_sprite(firing_hand, "FiringHand", WeaponGrip.FIRING_ARM_FOREND_Z)
	support_upper = _ensure_segment_sprite(support_upper, "SupportUpper", WeaponGrip.SEG_UPPER_Z)
	support_forearm = _ensure_segment_sprite(support_forearm, "SupportForearm", WeaponGrip.SEG_FOREARM_Z)
	support_hand = _ensure_segment_sprite(support_hand, "SupportHand", WeaponGrip.SUPPORT_FOREND_Z)


func _set_segment_visible(show: bool) -> void:
	for spr in [firing_upper, firing_forearm, firing_hand, support_upper, support_forearm, support_hand]:
		if spr:
			spr.visible = show


func _seat_arm_bone(
	spr: Sprite2D,
	tex: Texture2D,
	pivot_world: Vector2,
	tip_world: Vector2,
	pivot_px: Vector2,
	z: int,
	rest_bone_px: float = 0.0,
	uniform: bool = false
) -> void:
	if spr == null or tex == null:
		return
	spr.texture = tex
	spr.centered = true
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.visible = true
	spr.z_index = z
	spr.flip_h = false
	spr.flip_v = false
	var sz := tex.get_size()
	spr.offset = sz * 0.5 - pivot_px
	spr.position = pivot_world
	var delta := tip_world - pivot_world
	if delta.length_squared() > 0.01:
		spr.rotation = delta.angle() - PI
	else:
		spr.rotation = 0.0
	var sc := _palm_scale()
	if uniform or rest_bone_px <= 0.001:
		spr.scale = Vector2(sc, sc)
	else:
		spr.scale = Vector2(delta.length() / rest_bone_px, sc)


func _rifle_lean() -> float:
	## Head tilts onto the stock. Negative leans a left-facing cheek forward.
	if not uses_segmented_arms() or anim_sm == null or not anim_sm.uses_aim_arms():
		return 0.0
	return 0.0


func _lean_pt(p: Vector2) -> Vector2:
	var lean := _rifle_lean()
	if absf(lean) < 0.001:
		return p
	return p.rotated(lean)


func _apply_cheek_lean() -> void:
	if sprite == null or anim_sm == null:
		return
	var lean := _rifle_lean()
	var base := anim_sm.sprite_offset()
	if absf(lean) < 0.001:
		sprite.rotation = 0.0
		sprite.position = base
		return
	sprite.rotation = lean
	sprite.position = base.rotated(lean)


func _apply_segmented_arms(aim_ang: float, show: bool) -> void:
	_ensure_segment_nodes()
	if not show or not uses_segmented_arms():
		_set_segment_visible(false)
		return
	var palm_s := _palm_scale()
	var fire_shoulder := _lean_pt(_shoulder_local())
	var fire_palm := grip_hand_local()
	var fire_elbow := WeaponGrip.rifle_firing_elbow(fire_shoulder, aim_ang, palm_s)
	var support_shoulder := _lean_pt(_far_shoulder_local())
	var support_palm := support_palm_local()
	var reloading := current_weapon_pose() == WeaponGrip.POSE_RELOAD
	var support_elbow := WeaponGrip.rifle_support_elbow(
		support_shoulder, support_palm, aim_ang, 8.0 * _arm_scale(), not reloading
	)
	var muzzle_tip := fire_palm + Vector2.from_angle(aim_ang) * 12.0
	var upper_tex := SurvivorAnimationLibrary.arm_segment_texture("upper")
	var forearm_tex := SurvivorAnimationLibrary.arm_segment_texture("forearm")
	var trigger_tex := load(WeaponGrip.HAND_TRIGGER_PATH) as Texture2D
	var support_tex := load(WeaponGrip.HAND_SUPPORT_PATH) as Texture2D
	var fire_wrist := fire_elbow.lerp(fire_palm, 0.92)
	var support_wrist := support_elbow.lerp(support_palm, 0.90)
	_seat_arm_bone(firing_upper, upper_tex, fire_shoulder, fire_elbow, WeaponGrip.SEG_UPPER_PIVOT, WeaponGrip.SEG_UPPER_Z, WeaponGrip.SEG_UPPER_PX)
	_seat_arm_bone(firing_forearm, forearm_tex, fire_elbow, fire_wrist, WeaponGrip.SEG_FOREARM_PIVOT, WeaponGrip.SEG_FOREARM_Z, WeaponGrip.SEG_FOREARM_PX)
	## Fist sits on the pistol grip, in front of the gun, just behind the trigger guard.
	_seat_arm_bone(firing_hand, trigger_tex, fire_palm, muzzle_tip, WeaponGrip.HAND_TRIGGER_PIVOT, WeaponGrip.FIRING_ARM_FOREND_Z, 0.0, true)
	## Off upper arm stays behind the torso. Reload reaches the mag well in front.
	_seat_arm_bone(support_upper, upper_tex, support_shoulder, support_elbow, WeaponGrip.SEG_UPPER_PIVOT, WeaponGrip.SEG_UPPER_Z if reloading else -1, WeaponGrip.SEG_UPPER_PX)
	_seat_arm_bone(support_forearm, forearm_tex, support_elbow, support_wrist, WeaponGrip.SEG_FOREARM_PIVOT, WeaponGrip.SEG_FOREARM_Z, WeaponGrip.SEG_FOREARM_PX)
	## Fingers curl up onto the handguard. Reload keeps the mag-well grip.
	var up := Vector2.from_angle(aim_ang).rotated(-PI * 0.5)
	if up.y > 0.0:
		up = -up
	var support_tip := muzzle_tip if reloading else support_palm + up * 14.0 + Vector2.from_angle(aim_ang) * 3.0
	_seat_arm_bone(support_hand, support_tex, support_palm, support_tip, WeaponGrip.HAND_SUPPORT_PIVOT, WeaponGrip.SUPPORT_FOREND_Z, 0.0, true)


func _apply_aim_arms() -> void:
	_ensure_arm_nodes()
	if shoulder_pivot == null or arm_sprite == null:
		return
	var show := anim_sm != null and anim_sm.uses_aim_arms()
	var segmented := uses_segmented_arms()
	_apply_cheek_lean()
	var pose := current_weapon_pose()
	var left := ShootingFeel.aiming_left(aim_angle)
	var ang := WeaponGrip.weapon_angle(pose, visual_aim_angle(), left, reload_progress(), _reload_frame_index(), equipped_weapon_id())
	_ensure_arm_clip()
	_update_arm_clip(left)
	if arm_clip:
		arm_clip.z_index = WeaponGrip.firing_arm_z(equipped_weapon_id())
		if segmented:
			arm_clip.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
			arm_clip.visible = false
	var cat := anim_sm.weapon_category if anim_sm else ""
	var tex := SurvivorAnimationLibrary.arm_texture(cat, anim_sm.profile_id if anim_sm else character_id)
	if tex:
		arm_sprite.texture = tex
	arm_sprite.offset = SurvivorAnimationLibrary.arm_sprite_offset()
	arm_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var s := _arm_scale()
	## Ghost pivot always tracks the gun so recoil/reload tests stay valid.
	## Segmented long guns hide the straight overlay and draw bones instead.
	shoulder_pivot.visible = show
	shoulder_pivot.position = _shoulder_local() + (
		Vector2.ZERO if segmented else WeaponGrip.firing_arm_pivot_nudge(ang, _palm_scale(), equipped_weapon_id())
	)
	shoulder_pivot.rotation = SurvivorAnimationLibrary.arm_rotation_for_aim(ang)
	shoulder_pivot.scale = Vector2(s, s)
	shoulder_pivot.z_index = 0
	arm_sprite.scale = WeaponGrip.firing_arm_overlay_scale(equipped_weapon_id())
	arm_sprite.flip_h = false
	arm_sprite.flip_v = false
	arm_sprite.visible = show and not segmented
	if segmented:
		_apply_segmented_arms(ang, show)
		_apply_support_arm()
		return
	_apply_segmented_arms(ang, false)
	if not show:
		_apply_support_arm()
		return
	_apply_support_arm()


func _apply_support_arm() -> void:
	_ensure_arm_nodes()
	if support_shoulder_pivot == null or support_arm_sprite == null:
		return
	var show := uses_support_arm() and anim_sm != null and anim_sm.uses_aim_arms()
	var segmented := uses_segmented_arms()
	support_shoulder_pivot.visible = show
	if support_arm_sprite:
		support_arm_sprite.visible = show and not segmented
	if not show:
		return
	var actor := _arm_scale()
	var overlay := SurvivorAnimationLibrary.ARM_OVERLAY_SCALE
	var palm_scale := overlay * maxf(actor, 0.01)
	var rest_len := WeaponGrip.ARM_HAND_REACH_PX * palm_scale
	var shoulder := _far_shoulder_local()
	var target := support_palm_local()
	var dist := shoulder.distance_to(target)
	var stretch := clampf(
		dist / maxf(rest_len, 0.001),
		WeaponGrip.SUPPORT_STRETCH_MIN,
		WeaponGrip.SUPPORT_STRETCH_MAX
	)
	support_shoulder_pivot.position = shoulder
	support_shoulder_pivot.rotation = WeaponGrip.arm_rotation_to_palm(shoulder, target, palm_scale * stretch)
	support_shoulder_pivot.scale = Vector2(actor, actor)
	support_shoulder_pivot.z_index = WeaponGrip.support_arm_z(equipped_weapon_id())
	if segmented:
		return
	var cat := anim_sm.weapon_category
	var tex := SurvivorAnimationLibrary.arm_texture(cat, anim_sm.profile_id if anim_sm else character_id)
	if tex:
		support_arm_sprite.texture = tex
	support_arm_sprite.offset = SurvivorAnimationLibrary.arm_sprite_offset()
	support_arm_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	support_arm_sprite.flip_h = false
	support_arm_sprite.flip_v = false
	support_arm_sprite.scale = Vector2(overlay * stretch, overlay * stretch)


func _maybe_sync_pose() -> void:
	last_sync += get_physics_process_delta_time() if Engine.is_in_physics_frame() else 0.033
	if last_sync < 0.033:
		return
	last_sync = 0.0
	if not Net.has_peer(self):
		return
	var anim := anim_sm.current_animation() if anim_sm else "idle"
	var moving := velocity.length() > SurvivorAnimStateMachine.IDLE_SPEED
	var cat := anim_sm.weapon_category if anim_sm else ""
	rpc("_sync_pose", global_position, facing, aim_angle, walk_frame, anim, moving, sprinting, cat, holding_attack)


func _refresh_sprite() -> void:
	_update_anim(0.0)


func _strip_overhead_hp_bar() -> void:
	var n := get_node_or_null("HpBar")
	if n:
		n.visible = false
		n.queue_free()
	hp_bar = null


func _update_hp_bar() -> void:
	if hp_bar:
		hp_bar.visible = false
	var p: Dictionary = GameState.player_runtime.get(peer_id, {})
	if p.get("downed", false) and (anim_sm == null or not anim_sm.locked):
		modulate = Color(0.5, 0.5, 0.55, 0.7)
	else:
		modulate = Color.WHITE


func _grenade_host() -> Node:
	var n: Node = get_parent()
	while n:
		if n.has_method("spawn_test_zombie"):
			return n
		n = n.get_parent()
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		return get_tree().current_scene
	return get_parent() if get_parent() else self


func throw_aim_point() -> Vector2:
	if test_aim_point.is_finite():
		return test_aim_point
	return _cursor_world_pos()


func _try_bayonet(w: WeaponData) -> bool:
	if w == null or not w.has_bayonet():
		return false
	if not is_inside_tree():
		return false
	var target: Node = null
	var origin := melee_origin_global()
	var dir := Vector2.from_angle(aim_angle)
	var best := INF
	for n in get_tree().get_nodes_in_group("zombies"):
		if n == null or not is_instance_valid(n):
			continue
		if "alive" in n and not bool(n.alive):
			continue
		if "dying" in n and bool(n.dying):
			continue
		var pt: Vector2 = _target_aim_point(n)
		if not CombatResolver.in_melee_arc(origin, dir, pt, w.bayonet_range, 70.0):
			if n is Node2D and (n as Node2D).global_position.distance_to(global_position) > w.bayonet_range + 12.0:
				continue
			if not (n is Node2D):
				continue
		var d: float = pt.distance_squared_to(origin)
		if d < best:
			best = d
			target = n
	if target == null:
		return false
	fire_cooldown = minf(ShootingFeel.fire_interval(w), 0.55)
	bolt_cycle_left = 0.0
	muzzle_flash = 0.0
	recoil_kick = 0.0
	shots_fired += 1
	idle_reload_timer = 0.0
	AudioDirector.play("bat_swing")
	if anim_sm:
		anim_sm.notify_attack()
	_orient_weapon()
	var zone := CombatResolver.BODY_ZONE
	if target.has_method("hit_zone_at"):
		zone = str(target.hit_zone_at(_target_aim_point(target)))
	var bay: WeaponData = w.duplicate() as WeaponData
	if bay:
		bay.is_melee = true
		bay.damage = w.bayonet_damage
		bay.melee_range = w.bayonet_range
		if target.has_method("take_hit"):
			target.take_hit(bay, zone, peer_id, dir)
	last_melee_hits = 1
	return true


func _throw_grenade(_angle: float, w: WeaponData) -> void:
	var origin := barrel_tip_global() if muzzle else global_position + Vector2(0.0, -36.0)
	var target := throw_aim_point()
	var host := _grenade_host()
	if Net.has_peer(self) and Net.is_server(self):
		last_thrown_grenade = GameState.host_spawn_grenade(origin, target, w.id, peer_id, host)
	else:
		last_thrown_grenade = GrenadeProjectile.spawn(host, origin, target, w, peer_id, not Net.has_peer(self) or GameState.test_mode)


func _ensure_arc_preview() -> void:
	if arc_preview != null:
		return
	arc_preview = Line2D.new()
	arc_preview.name = "ThrowArc"
	arc_preview.width = 2.0
	arc_preview.default_color = Color(1.0, 0.72, 0.28, 0.72)
	arc_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	arc_preview.z_index = 80
	arc_preview.joint_mode = Line2D.LINE_JOINT_ROUND
	arc_preview.begin_cap_mode = Line2D.LINE_CAP_ROUND
	arc_preview.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(arc_preview)


func _update_throw_arc() -> void:
	_ensure_arc_preview()
	if arc_preview == null:
		return
	if not is_throwable_equipped() or not _is_local_authority():
		arc_preview.visible = false
		return
	var w := equipped_weapon()
	var origin := barrel_tip_global() if muzzle else global_position + Vector2(0.0, -36.0)
	var target := throw_aim_point()
	var stats := BlastSystem.grenade_stats(w)
	var pack := GrenadeProjectile.throw_velocity(origin, target, float(stats.get("throw_speed", 440.0)), float(stats.get("fuse", 1.35)))
	var pos := origin
	var vel: Vector2 = pack["vel"]
	var h := float(pack["height"])
	var hv := float(pack["height_vel"])
	var bounce := float(stats.get("bounce", 0.46))
	arc_preview.clear_points()
	arc_preview.visible = true
	var dt := 0.04
	for i in range(28):
		arc_preview.add_point(to_local(pos + Vector2(0.0, -h)))
		hv -= GrenadeProjectile.GRAVITY * dt
		h += hv * dt
		pos += vel * dt
		if h <= 0.0:
			h = 0.0
			hv = -hv * bounce
			vel *= 0.72
			if absf(hv) < 40.0:
				break
	arc_preview.default_color = Color(1.0, 0.68, 0.22, 0.55 + 0.25 * sin(Time.get_ticks_msec() * 0.012))
