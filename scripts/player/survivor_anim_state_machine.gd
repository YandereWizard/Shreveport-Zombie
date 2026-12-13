class_name SurvivorAnimStateMachine
extends RefCounted

## One state machine for every playable survivor sprite set and weapon
## category. Locomotion, fire/attack, reload, hit, and death are authored
## here once; characters only swap SpriteFrames and categories.

signal death_finished

const IDLE_SPEED := 22.0

var sprite: AnimatedSprite2D
var profile_id: String = SurvivorRoster.DEFAULT_ID
var weapon_category: String = SurvivorAnimationLibrary.LARGE_WEAPON
var weapon_id: String = ""
var facing_left: bool = true
var moving: bool = false
var running: bool = false
var reloading: bool = false
var state: String = SurvivorAnimationLibrary.IDLE
var one_shot: String = ""
var one_shot_left: float = 0.0
var locked: bool = false
var death_done: bool = false
var holding_attack: bool = false
var _locomotion_frame: int = 0


func bind(p_sprite: AnimatedSprite2D, p_profile_id: String = "") -> void:
	if sprite != null and sprite.animation_finished.is_connected(_on_sprite_finished):
		sprite.animation_finished.disconnect(_on_sprite_finished)
	sprite = p_sprite
	if p_profile_id != "":
		profile_id = p_profile_id
	if sprite != null and not sprite.animation_finished.is_connected(_on_sprite_finished):
		sprite.animation_finished.connect(_on_sprite_finished)
	_apply_layout()
	_play(state)


func set_profile(p_profile_id: String) -> void:
	profile_id = p_profile_id
	_apply_layout()


func set_weapon_id(id: String) -> void:
	weapon_id = id


func set_weapon_category(category: String) -> void:
	var resolved := SurvivorAnimationLibrary.resolve_category(category)
	if resolved == weapon_category:
		return
	weapon_category = resolved
	holding_attack = false
	if not SurvivorAnimationLibrary.category_has_reload(weapon_category):
		reloading = false
		if state == SurvivorAnimationLibrary.RELOAD:
			state = SurvivorAnimationLibrary.IDLE
	if locked:
		_apply_layout()
		return
	if one_shot == SurvivorAnimationLibrary.HIT:
		_apply_layout()
		return
	one_shot = ""
	_play(state)


func set_facing_x(dx: float) -> void:
	if dx < -0.12:
		facing_left = true
	elif dx > 0.12:
		facing_left = false
	_apply_layout()


func set_aim_angle(angle: float) -> void:
	set_facing_x(cos(angle))


func set_moving(p_moving: bool) -> void:
	moving = p_moving


func set_running(p_running: bool) -> void:
	running = p_running


func set_reloading(on: bool) -> void:
	if not SurvivorAnimationLibrary.category_has_reload(weapon_category):
		reloading = false
		return
	reloading = on
	if not on and state == SurvivorAnimationLibrary.RELOAD and one_shot == "":
		_resume_locomotion()


func current_state() -> String:
	return state


func current_animation() -> String:
	if holding_attack:
		return _clip(SurvivorAnimationLibrary.IDLE)
	return _clip(state)


func set_holding_attack(on: bool) -> void:
	if locked:
		return
	if on == holding_attack:
		if on:
			state = SurvivorAnimationLibrary.ATTACK
			one_shot = ""
			one_shot_left = 0.0
			_play_hold_pose()
		return
	holding_attack = on
	if on:
		one_shot = ""
		one_shot_left = 0.0
		state = SurvivorAnimationLibrary.ATTACK
		_play_hold_pose()
	else:
		_resume_locomotion()


func _play_hold_pose() -> void:
	## Continuous buzz-saw / thrust: hold melee idle, never the bat swing clip.
	if sprite == null or sprite.sprite_frames == null:
		return
	var play_name := _clip(SurvivorAnimationLibrary.IDLE)
	if play_name == "" or not _clip_has_frames(play_name):
		return
	_apply_layout()
	if sprite.animation != play_name or not sprite.is_playing():
		sprite.play(play_name)


func uses_aim_arms() -> bool:
	if locked:
		return false
	if one_shot == SurvivorAnimationLibrary.HIT:
		return false
	## Melee swing uses the overlay sleeve + bat/chainsaw, same as firearms.
	if holding_attack and weapon_category == SurvivorAnimationLibrary.MELEE_WEAPON:
		return true
	return SurvivorAnimationLibrary.uses_aim_arms(state)


func notify_fire() -> void:
	notify_attack()


func notify_attack() -> void:
	if locked:
		return
	if holding_attack:
		state = SurvivorAnimationLibrary.ATTACK
		one_shot = ""
		_play_hold_pose()
		return
	_start_one_shot(SurvivorAnimationLibrary.ATTACK)


func notify_hurt() -> void:
	notify_hit()


func notify_hit() -> void:
	if locked:
		return
	_start_one_shot(SurvivorAnimationLibrary.HIT)


func notify_reload() -> void:
	if locked:
		return
	if not SurvivorAnimationLibrary.category_has_reload(weapon_category):
		return
	_remember_locomotion_frame()
	reloading = true
	if one_shot == SurvivorAnimationLibrary.HIT:
		return
	state = SurvivorAnimationLibrary.RELOAD
	one_shot = ""
	_play(SurvivorAnimationLibrary.RELOAD)


func notify_death() -> void:
	locked = true
	moving = false
	reloading = false
	holding_attack = false
	one_shot = SurvivorAnimationLibrary.DEATH
	one_shot_left = maxf(SurvivorAnimationLibrary.one_shot_duration(SurvivorAnimationLibrary.DEATH), 0.5)
	state = SurvivorAnimationLibrary.DEATH
	death_done = false
	_restart_clip(SurvivorAnimationLibrary.DEATH)


func apply_remote(anim: String, p_moving: bool, p_running: bool, category: String = "") -> void:
	if category != "":
		set_weapon_category(category)
	moving = p_moving
	running = p_running
	var logical := SurvivorAnimationLibrary.logical_state(anim)
	if logical == "":
		return
	if logical == SurvivorAnimationLibrary.DEATH:
		if not locked:
			notify_death()
		return
	if locked:
		return
	match logical:
		SurvivorAnimationLibrary.HIT:
			if state != SurvivorAnimationLibrary.HIT:
				notify_hit()
		SurvivorAnimationLibrary.RELOAD:
			reloading = true
			if state != SurvivorAnimationLibrary.RELOAD and one_shot != SurvivorAnimationLibrary.HIT:
				state = SurvivorAnimationLibrary.RELOAD
				_play(SurvivorAnimationLibrary.RELOAD)
		SurvivorAnimationLibrary.ATTACK:
			if state != SurvivorAnimationLibrary.ATTACK:
				notify_attack()
		SurvivorAnimationLibrary.IDLE, SurvivorAnimationLibrary.WALK, SurvivorAnimationLibrary.RUN, SurvivorAnimationLibrary.FOLLOWING:
			reloading = false
			one_shot = ""
			if logical == SurvivorAnimationLibrary.FOLLOWING:
				state = _locomotion_state()
				_play(state)
			else:
				var play := SurvivorAnimationLibrary.WALK if logical == SurvivorAnimationLibrary.RUN else logical
				state = play
				_play(play)


func tick(delta: float) -> void:
	if holding_attack and not locked:
		state = SurvivorAnimationLibrary.ATTACK
		one_shot = ""
		_play_hold_pose()
		_apply_layout()
		return
	if locked:
		if not death_done:
			one_shot_left -= delta
			if one_shot_left <= 0.0:
				_finish_death()
			elif sprite != null and not sprite.is_playing():
				var anim := str(sprite.animation)
				if SurvivorAnimationLibrary.logical_state(anim) != SurvivorAnimationLibrary.DEATH:
					_restart_clip(SurvivorAnimationLibrary.DEATH)
		_apply_layout()
		return
	if one_shot != "":
		one_shot_left -= delta
		if one_shot_left <= 0.0:
			one_shot = ""
			if reloading:
				state = SurvivorAnimationLibrary.RELOAD
				_play(SurvivorAnimationLibrary.RELOAD)
			else:
				_resume_locomotion()
		else:
			_apply_layout()
		return
	if reloading:
		if state != SurvivorAnimationLibrary.RELOAD:
			state = SurvivorAnimationLibrary.RELOAD
			_play(SurvivorAnimationLibrary.RELOAD)
		elif sprite != null and not sprite.is_playing():
			_hold_last_frame(SurvivorAnimationLibrary.RELOAD)
		_apply_layout()
		return
	_resume_locomotion()


func muzzle_local() -> Vector2:
	return SurvivorAnimationLibrary.muzzle_offset(profile_id, facing_left, _scale())


func sprite_offset() -> Vector2:
	return SurvivorAnimationLibrary.ground_offset(profile_id, facing_left, _scale())


func _locomotion_state() -> String:
	## Playable survivors only have a walk cycle. Sprint changes move speed,
	## never the clip — run aliases to walk in the library.
	if moving:
		return SurvivorAnimationLibrary.WALK
	return SurvivorAnimationLibrary.IDLE


func _resume_locomotion() -> void:
	var next := _locomotion_state()
	var resume := _locomotion_frame
	var prev := state
	if next != state:
		state = next
		_play(next)
		_restore_locomotion_frame(prev, next, resume)
	elif sprite != null and str(sprite.animation) != _clip(next):
		_play(next)
		_restore_locomotion_frame(prev, next, resume)
	else:
		_apply_layout()
		_remember_locomotion_frame()


func _start_one_shot(logical: String) -> void:
	_remember_locomotion_frame()
	one_shot = logical
	state = logical
	one_shot_left = SurvivorAnimationLibrary.one_shot_duration(_clip(logical))
	_restart_clip(logical)


func _clip(logical: String) -> String:
	var frames: SpriteFrames = sprite.sprite_frames if sprite else null
	if weapon_id != "":
		var named := SurvivorAnimationLibrary.preferred_clip_for_weapon(weapon_id, weapon_category, logical)
		if frames == null:
			return named
		if frames.has_animation(named) and frames.get_frame_count(named) > 0:
			return named
	return SurvivorAnimationLibrary.resolve_clip(weapon_category, logical, frames)


func _play(logical: String) -> void:
	if sprite == null or sprite.sprite_frames == null:
		state = logical
		_apply_layout()
		return
	var play_name := _clip(logical)
	if play_name == "" or not _clip_has_frames(play_name):
		_apply_layout()
		return
	_apply_layout()
	if sprite.animation == play_name and sprite.is_playing() and not SurvivorAnimationLibrary.is_one_shot(play_name):
		_remember_locomotion_frame()
		return
	sprite.play(play_name)
	if not SurvivorAnimationLibrary.is_one_shot(play_name):
		_remember_locomotion_frame()


func _restart_clip(logical: String) -> void:
	state = logical
	var play_name := _clip(logical)
	if sprite == null or sprite.sprite_frames == null or play_name == "" or not _clip_has_frames(play_name):
		return
	_apply_layout()
	sprite.stop()
	sprite.animation = play_name
	sprite.frame = 0
	sprite.play(play_name)


func _hold_last_frame(logical: String) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var play_name := _clip(logical)
	if not _clip_has_frames(play_name):
		return
	sprite.animation = play_name
	sprite.frame = maxi(sprite.sprite_frames.get_frame_count(play_name) - 1, 0)


func _clip_has_frames(anim: String) -> bool:
	if sprite == null or sprite.sprite_frames == null:
		return false
	if not sprite.sprite_frames.has_animation(anim):
		return false
	return sprite.sprite_frames.get_frame_count(anim) > 0


func _scale() -> float:
	if sprite != null:
		return sprite.scale.y
	return SurvivorAnimationLibrary.world_scale_for(profile_id)


func _remember_locomotion_frame() -> void:
	if sprite == null:
		return
	if SurvivorAnimationLibrary.is_one_shot(state) or state == SurvivorAnimationLibrary.RELOAD:
		return
	_locomotion_frame = sprite.frame


func _restore_locomotion_frame(previous: String, next: String, frame: int) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if SurvivorAnimationLibrary.is_one_shot(next) or next == SurvivorAnimationLibrary.RELOAD:
		return
	var related := previous == next or (previous in [SurvivorAnimationLibrary.WALK, SurvivorAnimationLibrary.RUN] and next in [SurvivorAnimationLibrary.WALK, SurvivorAnimationLibrary.RUN])
	if not related:
		_locomotion_frame = 0
		return
	var clip := str(sprite.animation)
	var n := sprite.sprite_frames.get_frame_count(clip)
	if n <= 0:
		return
	sprite.frame = clampi(frame, 0, n - 1)
	_locomotion_frame = sprite.frame


func locomotion_speed_scale(move_speed: float = 0.0) -> float:
	if locked or one_shot != "":
		return 1.0
	if state == SurvivorAnimationLibrary.WALK or state == SurvivorAnimationLibrary.RUN:
		return MovementFeel.locomotion_anim_scale(move_speed, state == SurvivorAnimationLibrary.RUN)
	return 1.0


func apply_locomotion_speed(move_speed: float) -> void:
	if sprite == null:
		return
	sprite.speed_scale = locomotion_speed_scale(move_speed)


func _apply_layout() -> void:
	if sprite == null:
		return
	sprite.centered = true
	sprite.flip_h = not facing_left
	sprite.position = sprite_offset()


func _on_sprite_finished() -> void:
	if locked:
		if sprite != null:
			var anim := str(sprite.animation)
			if SurvivorAnimationLibrary.logical_state(anim) != SurvivorAnimationLibrary.DEATH:
				_restart_clip(SurvivorAnimationLibrary.DEATH)
				return
		if one_shot_left > 0.12:
			return
		_finish_death()
		return
	if one_shot != "":
		one_shot = ""
		if reloading:
			state = SurvivorAnimationLibrary.RELOAD
			_play(SurvivorAnimationLibrary.RELOAD)
		else:
			_resume_locomotion()


func _finish_death() -> void:
	if death_done:
		return
	death_done = true
	death_finished.emit()
