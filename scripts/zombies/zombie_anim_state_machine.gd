class_name ZombieAnimStateMachine
extends RefCounted

## One state machine for every zombie sprite set.
## Locomotion, attack, injury, hit reactions, and death are authored here
## once; skinny/bulky/etc. only swap SpriteFrames.

signal death_finished

var sprite: AnimatedSprite2D
var facing_left: bool = true
var moving: bool = false
var running: bool = false
var wound: String = "" ## "", "torso", "arm", "leg"
var state: String = "idle"
var one_shot: String = ""
var one_shot_left: float = 0.0
var locked: bool = false
var death_done: bool = false


func bind(p_sprite: AnimatedSprite2D) -> void:
	if sprite != null and sprite.animation_finished.is_connected(_on_sprite_finished):
		sprite.animation_finished.disconnect(_on_sprite_finished)
	sprite = p_sprite
	if sprite != null and not sprite.animation_finished.is_connected(_on_sprite_finished):
		sprite.animation_finished.connect(_on_sprite_finished)
	_play(state)


func set_facing_x(dx: float) -> void:
	if dx < -0.12:
		facing_left = true
	elif dx > 0.12:
		facing_left = false


func set_moving(p_moving: bool) -> void:
	moving = p_moving


func set_running(p_running: bool) -> void:
	running = p_running


func set_wound(zone: String) -> void:
	wound = zone


func current_animation() -> String:
	return state


func notify_hit(zone: String) -> void:
	if locked:
		return
	match zone:
		"head":
			_start_one_shot(_dir("hit_head"))
		"body":
			wound = "torso"
			_start_one_shot(_dir("hit_body"))
		"arm":
			wound = "arm"
			_start_one_shot("hit_recoil")
		"leg":
			wound = "leg"
			_start_one_shot("hit_recoil")
		_:
			_start_one_shot("hit_recoil")


func notify_attack() -> void:
	if locked:
		return
	if one_shot.begins_with("hit"):
		return
	_start_one_shot(_dir("attack"))


func notify_death() -> void:
	locked = true
	moving = false
	one_shot = "death"
	one_shot_left = maxf(ZombieAnimationLibrary.one_shot_duration("death"), 0.5)
	state = "death"
	death_done = false
	_restart_clip("death")


func tick(delta: float) -> void:
	if locked:
		if not death_done:
			one_shot_left -= delta
			if one_shot_left <= 0.0:
				_finish_death()
			elif sprite != null and not sprite.is_playing():
				var anim := str(sprite.animation)
				if anim != "death" and anim != "fall":
					_restart_clip("death")
		return
	if one_shot != "":
		one_shot_left -= delta
		if one_shot_left <= 0.0:
			one_shot = ""
			_resume_locomotion()
		return
	_resume_locomotion()


func _dir(base: String) -> String:
	return "%s_%s" % [base, "left" if facing_left else "right"]


func _injured_anim() -> String:
	match wound:
		"torso":
			return "injured_torso"
		"arm":
			return "injured_arm"
		"leg":
			return "injured_leg"
		_:
			return ""


func _resume_locomotion() -> void:
	var next := "idle"
	if moving:
		var injured := _injured_anim()
		if injured != "":
			next = injured
		elif running:
			next = _dir("run")
			if sprite != null and sprite.sprite_frames != null and not _clip_has_frames(next):
				next = _dir("walk")
		else:
			next = _dir("walk")
	if next != state:
		state = next
		_play(next)
	elif sprite != null and sprite.animation != next:
		_play(next)
	else:
		_apply_speed_scale()


func _start_one_shot(anim: String) -> void:
	one_shot = anim
	state = anim
	one_shot_left = ZombieAnimationLibrary.one_shot_duration(anim)
	_play(anim)


func locomotion_speed_scale() -> float:
	if locked or one_shot != "":
		return 1.0
	if running and moving:
		return ZombieAnimationLibrary.RUN_SPEED_SCALE
	return ZombieAnimationLibrary.WALK_SPEED_SCALE


func _apply_speed_scale() -> void:
	if sprite == null:
		return
	sprite.speed_scale = locomotion_speed_scale()


func _play(anim: String) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var play_name := _resolve_clip(anim)
	if play_name == "":
		return
	sprite.flip_h = (not facing_left) and ZombieAnimationLibrary.uses_flip(anim)
	_apply_speed_scale()
	if sprite.animation == play_name and sprite.is_playing() and not ZombieAnimationLibrary.is_one_shot(anim):
		return
	sprite.play(play_name)


func _resolve_clip(anim: String) -> String:
	if sprite == null or sprite.sprite_frames == null:
		return ""
	var play_name := anim
	if anim == "death" and not _clip_has_frames("death") and _clip_has_frames("fall"):
		play_name = "fall"
	if not _clip_has_frames(play_name):
		return ""
	return play_name


func _clip_has_frames(anim: String) -> bool:
	if sprite == null or sprite.sprite_frames == null:
		return false
	if not sprite.sprite_frames.has_animation(anim):
		return false
	return sprite.sprite_frames.get_frame_count(anim) > 0


func _restart_clip(anim: String) -> void:
	state = anim
	one_shot = anim
	var play_name := _resolve_clip(anim)
	if play_name == "":
		_play(anim)
		return
	sprite.flip_h = (not facing_left) and ZombieAnimationLibrary.uses_flip(anim)
	sprite.speed_scale = 1.0
	sprite.stop()
	sprite.animation = play_name
	sprite.frame = 0
	sprite.play(play_name)


func _on_sprite_finished() -> void:
	if locked:
		## Ignore a stale finished signal from the clip we interrupted
		## (hit/attack). Instant animation_finished on play() would otherwise
		## queue_free the zombie before any collapse frames show.
		if sprite != null:
			var anim := str(sprite.animation)
			if anim != "death" and anim != "fall":
				_restart_clip("death")
				return
		if one_shot_left > 0.12:
			return
		_finish_death()
		return
	if one_shot != "":
		one_shot = ""
		_resume_locomotion()


func _finish_death() -> void:
	if death_done:
		return
	death_done = true
	death_finished.emit()
