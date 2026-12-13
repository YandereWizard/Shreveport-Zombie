class_name ZombieAnimStateMachine
extends RefCounted

## One state machine for every zombie sprite set.
## Locomotion, attack, injury, hit reactions, knockdown, crawl, and death
## are authored here once; skinny/bulky/etc. only swap SpriteFrames.

signal death_finished
signal knockdown_finished

var sprite: AnimatedSprite2D
var facing_left: bool = true
var moving: bool = false
var running: bool = false
var wound: String = "" ## "", "torso", "arm", "leg" — torso no longer drives locomotion
var one_armed: bool = false
var state: String = "idle"
var one_shot: String = ""
var one_shot_left: float = 0.0
var locked: bool = false
var death_done: bool = false
var falling: bool = false
var crawling: bool = false
var _death_clip: String = "death"
var _locomotion_frame: int = 0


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
	_apply_flip()


func set_moving(p_moving: bool) -> void:
	moving = p_moving


func set_running(p_running: bool) -> void:
	running = p_running and not crawling and not falling


func set_crawling(p_crawling: bool) -> void:
	crawling = p_crawling
	if crawling:
		falling = false
		running = false
		wound = "leg"


func abort_to_crawl() -> void:
	## Sheet fall finishes in ~0.35s. Drop the stun/fall one-shot so it cannot
	## start the drawn fall row after the crawl handoff.
	falling = false
	crawling = true
	running = false
	wound = "leg"
	one_shot = ""
	one_shot_left = 0.0
	_resume_locomotion()


func set_wound(zone: String) -> void:
	wound = zone


func set_one_armed(p_one_armed: bool) -> void:
	one_armed = p_one_armed
	if p_one_armed:
		wound = "arm"


func current_animation() -> String:
	return state


func is_downed() -> bool:
	return falling or crawling


func notify_hit(zone: String) -> void:
	if locked:
		return
	if falling:
		return
	if crawling:
		if zone == "head":
			_start_one_shot(_dir("hit_head"))
		else:
			_start_one_shot("hit_recoil")
		return
	match zone:
		"head":
			_start_one_shot(_dir("hit_head"))
		"body", "torso", "stomach", "gut":
			## Stomach-grab stumble removed: no hit_body one-shot, no injured_torso.
			return
		"arm":
			## Arm hits accumulate toward severance on the zombie; no hunch clip.
			return
		"leg":
			notify_leg_knockdown()
		_:
			_start_one_shot("hit_recoil")


func notify_leg_knockdown() -> void:
	if locked or falling or crawling:
		return
	falling = true
	running = false
	wound = "leg"
	_start_one_shot("leg_stun")


func notify_attack() -> void:
	if locked:
		return
	if falling:
		return
	if one_shot.begins_with("hit") or one_shot == "leg_stun" or one_shot == "fall_down":
		return
	if crawling:
		_start_one_shot(_dir("crawl_attack"))
		return
	if one_armed:
		_start_one_shot(_dir("attack_one_arm"))
		return
	_start_one_shot(_dir("attack"))


func notify_blast_death() -> void:
	locked = true
	moving = false
	running = false
	falling = false
	death_done = false
	one_shot_left = 8.0
	state = "blast_ragdoll"
	_death_clip = "blast_ragdoll"
	one_shot = ""
	if sprite:
		sprite.pause()


func notify_bark() -> void:
	if locked or falling:
		return
	if one_shot.begins_with("hit") or one_shot.begins_with("attack") or one_shot.begins_with("crawl"):
		return
	if one_shot == "leg_stun" or one_shot == "fall_down":
		return
	if crawling:
		return
	var clip := _dir("bark")
	if not _clip_has_frames(clip):
		return
	_start_one_shot(clip)


func notify_death(headshot: bool = false, high_overkill: bool = false) -> void:
	var clip := "death"
	if crawling or falling:
		clip = "crawl_death"
	elif headshot:
		clip = ZombieAnimationLibrary.headshot_death_clip(high_overkill)
	if locked and state == clip and one_shot == clip:
		return
	locked = true
	moving = false
	running = false
	falling = false
	_death_clip = clip
	one_shot = clip
	one_shot_left = maxf(ZombieAnimationLibrary.one_shot_duration(clip), 0.5)
	state = clip
	death_done = false
	_restart_clip(clip)


func tick(delta: float) -> void:
	if locked:
		_apply_flip()
		if not death_done:
			one_shot_left -= delta
			if one_shot_left <= 0.0:
				_finish_death()
			elif sprite != null and not sprite.is_playing():
				var anim := str(sprite.animation)
				if not ZombieAnimationLibrary.is_death_clip(anim):
					_restart_clip(_active_death_clip())
		return
	if one_shot != "":
		_apply_flip()
		one_shot_left -= delta
		if one_shot_left <= 0.0:
			var finished := one_shot
			one_shot = ""
			_after_one_shot(finished)
		return
	_resume_locomotion()


func _dir(base: String) -> String:
	return "%s_%s" % [base, "left" if facing_left else "right"]


func _injured_anim() -> String:
	## Torso / arm wounds no longer swap in the stomach-grab or hunched clips.
	if one_armed:
		return ""
	match wound:
		"leg":
			return "injured_leg"
		_:
			return ""


func _one_arm_locomotion() -> String:
	if moving:
		if running:
			return _first_clip([_dir("run_one_arm"), "run_one_arm", "walk_one_arm", "injured_arm", _dir("run")])
		return _first_clip(["walk_one_arm", "injured_arm", _dir("walk")])
	return _first_clip(["idle_one_arm", "walk_one_arm", "injured_arm", "idle"])


func _first_clip(names: Array) -> String:
	for n in names:
		if _clip_has_frames(str(n)):
			return str(n)
	if names.is_empty():
		return "idle"
	return str(names[0])


func _after_one_shot(finished: String) -> void:
	if falling:
		if finished == "leg_stun":
			_start_one_shot("fall_down")
			return
		if finished == "fall_down":
			_finish_knockdown()
			return
	_resume_locomotion()


func _finish_knockdown() -> void:
	falling = false
	crawling = true
	running = false
	wound = "leg"
	knockdown_finished.emit()
	_resume_locomotion()


func _resume_locomotion() -> void:
	var next := "idle"
	if crawling:
		next = _dir("crawl")
	elif one_armed:
		next = _one_arm_locomotion()
	elif moving:
		var injured := _injured_anim()
		if injured != "":
			next = injured
		elif running:
			next = _dir("run")
			if sprite != null and sprite.sprite_frames != null and not _clip_has_frames(next):
				next = _dir("walk")
		else:
			next = _dir("walk")
	var resume_frame := _locomotion_frame
	var was := state
	if next != state:
		state = next
		_play(next)
		_restore_locomotion_frame(was, next, resume_frame)
	elif sprite != null and sprite.animation != next:
		_play(next)
		_restore_locomotion_frame(was, next, resume_frame)
	else:
		_apply_flip()
		_apply_speed_scale()
		_remember_locomotion_frame()


func _start_one_shot(anim: String) -> void:
	_remember_locomotion_frame()
	one_shot = anim
	state = anim
	one_shot_left = ZombieAnimationLibrary.one_shot_duration(anim)
	_play(anim)


func locomotion_speed_scale() -> float:
	if locked or one_shot != "":
		return 1.0
	if crawling:
		return ZombieAnimationLibrary.CRAWL_SPEED_SCALE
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
	_apply_flip()
	_apply_speed_scale()
	if sprite.animation == play_name and sprite.is_playing() and not ZombieAnimationLibrary.is_one_shot(anim):
		_remember_locomotion_frame()
		return
	sprite.play(play_name)
	if not ZombieAnimationLibrary.is_one_shot(anim):
		_remember_locomotion_frame()


func _active_death_clip() -> String:
	if _death_clip != "" and _clip_has_frames(_death_clip):
		return _death_clip
	if crawling and _clip_has_frames("crawl_death"):
		return "crawl_death"
	if ZombieAnimationLibrary.is_standing_headshot_clip(_death_clip) and _clip_has_frames(_death_clip):
		return _death_clip
	return "death"


func _resolve_clip(anim: String) -> String:
	if sprite == null or sprite.sprite_frames == null:
		return ""
	var play_name := anim
	if anim == "death" and not _clip_has_frames("death") and _clip_has_frames("fall"):
		play_name = "fall"
	if anim == "headshot_death" and not _clip_has_frames("headshot_death") and _clip_has_frames("death"):
		play_name = "death"
	if anim == "headshot_death_partial" and not _clip_has_frames("headshot_death_partial"):
		if _clip_has_frames("headshot_death"):
			play_name = "headshot_death"
		elif _clip_has_frames("death"):
			play_name = "death"
	if anim == "crawl_death" and not _clip_has_frames("crawl_death") and _clip_has_frames("death"):
		play_name = "death"
	if not _clip_has_frames(play_name):
		if anim.begins_with("walk_one_arm") or anim.begins_with("run_one_arm") or anim == "idle_one_arm" or anim.begins_with("attack_one_arm"):
			if _clip_has_frames("injured_arm"):
				return "injured_arm"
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
	_apply_flip()
	sprite.speed_scale = 1.0
	sprite.stop()
	sprite.animation = play_name
	sprite.frame = 0
	sprite.play(play_name)


func _apply_flip() -> void:
	if sprite == null:
		return
	var anim := str(sprite.animation) if str(sprite.animation) != "" else state
	sprite.flip_h = (not facing_left) and ZombieAnimationLibrary.uses_flip(anim)


func _remember_locomotion_frame() -> void:
	if sprite == null or ZombieAnimationLibrary.is_one_shot(state):
		return
	_locomotion_frame = sprite.frame


func _restore_locomotion_frame(previous: String, next: String, frame: int) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if ZombieAnimationLibrary.is_one_shot(next):
		return
	var prev_base := previous.trim_suffix("_left").trim_suffix("_right")
	var next_base := next.trim_suffix("_left").trim_suffix("_right")
	var related := prev_base == next_base or (prev_base in ["walk", "run"] and next_base in ["walk", "run"])
	if not related:
		_locomotion_frame = 0
		return
	var n := sprite.sprite_frames.get_frame_count(str(sprite.animation))
	if n <= 0:
		return
	sprite.frame = clampi(frame, 0, n - 1)
	_locomotion_frame = sprite.frame


func _on_sprite_finished() -> void:
	if locked:
		## Ignore a stale finished signal from the clip we interrupted
		## (hit/attack). Instant animation_finished on play() would otherwise
		## queue_free the zombie before any collapse frames show.
		if sprite != null:
			var anim := str(sprite.animation)
			if not ZombieAnimationLibrary.is_death_clip(anim):
				_restart_clip(_active_death_clip())
				return
		if one_shot_left > 0.12:
			return
		_finish_death()
		return
	if one_shot != "":
		var finished := one_shot
		one_shot = ""
		_after_one_shot(finished)


func _finish_death() -> void:
	if death_done:
		return
	death_done = true
	death_finished.emit()
