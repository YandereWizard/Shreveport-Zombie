class_name ZombieAnimStateMachine
extends RefCounted

## One state machine for every zombie sprite set.
## Locomotion, attack, injury, hit reactions, and death are authored here
## once; skinny/bulky/etc. only swap SpriteFrames.

signal death_finished

var sprite: AnimatedSprite2D
var facing_left: bool = true
var moving: bool = false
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
	one_shot = "death"
	one_shot_left = ZombieAnimationLibrary.one_shot_duration("death")
	state = "death"
	_play("death")


func tick(delta: float) -> void:
	if locked:
		if not death_done:
			one_shot_left -= delta
			if one_shot_left <= 0.0:
				_finish_death()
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
		next = injured if injured != "" else _dir("walk")
	if next != state:
		state = next
		_play(next)
	elif sprite != null and sprite.animation != next:
		_play(next)


func _start_one_shot(anim: String) -> void:
	one_shot = anim
	state = anim
	one_shot_left = ZombieAnimationLibrary.one_shot_duration(anim)
	_play(anim)


func _play(anim: String) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var play_name := anim
	if anim == "death" and not sprite.sprite_frames.has_animation("death") and sprite.sprite_frames.has_animation("fall"):
		play_name = "fall"
	if not sprite.sprite_frames.has_animation(play_name):
		return
	sprite.flip_h = (not facing_left) and ZombieAnimationLibrary.uses_flip(anim)
	if sprite.animation == play_name and sprite.is_playing() and not ZombieAnimationLibrary.is_one_shot(anim):
		return
	sprite.play(play_name)


func _on_sprite_finished() -> void:
	if locked:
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
