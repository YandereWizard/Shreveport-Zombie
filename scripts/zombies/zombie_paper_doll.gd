class_name ZombiePaperDoll
extends Node2D

## Cut-out / paper-doll rig for the default skinny zombie.
## Node2D pivot hierarchy (more robust than Skeleton2D for detach) +
## AnimationPlayer clips. Generic detach_part() hides a limb and spawns
## the same textures as a tumbling gib.

const META_PATH := "res://assets/sprites/zombies/paper_doll/paper_doll.json"

## Logical detach ids → child sprite-holder names.
const DETACH_MAP := {
	"leg_near": ["ThighNear", "ShinNear"],
	"leg_far": ["ThighFar", "ShinFar"],
	"leg": ["ThighNear", "ShinNear"],
	"arm_near": ["ArmNear"],
	"arm_far": ["ArmFar"],
	"arm": ["ArmNear"],
	"head": ["Head"],
}

var host: Node = null
var player: AnimationPlayer
var detached: Dictionary = {}
var _meta: Dictionary = {}
var _facing_left: bool = true
var _clip: String = "idle"
var _world_scale: float = 1.0
var _tint: Color = Color.WHITE
var _crawl_legs_hidden: bool = false
var _built: bool = false
var _hip: Node2D = null


static func should_use(type_id: String) -> bool:
	if GameState != null and not bool(GameState.use_paper_doll_skinny):
		return false
	return ZombieAnimationLibrary.set_for_type(type_id) == "skinny"


func _ready() -> void:
	process_priority = 128
	if not _built:
		_build_rig()
		_build_animations()


func _process(_delta: float) -> void:
	_force_ground_contact()
	_apply_clip_visibility()


func _force_ground_contact() -> void:
	## AnimationPlayer Vector2 position tracks are unreliable here; rotation
	## tracks fire, so we plant hip Y from the active clip ourselves.
	## process_priority is high so this runs after AnimationPlayer.
	if _hip == null:
		return
	var u := 0.0
	if player and player.current_animation_length > 0.001:
		u = clampf(player.current_animation_position / player.current_animation_length, 0.0, 1.0)
	match _clip:
		"fall_down":
			_hip.position = Vector2(lerpf(0.0, -4.0, u), lerpf(-44.0, 10.0, u))
		"crawl", "crawl_attack":
			_hip.position.y = 10.0
		"crawl_death":
			_hip.position.y = lerpf(10.0, 12.0, u)
		"death":
			_hip.position = Vector2(lerpf(0.0, 8.0, u), lerpf(-44.0, 10.0, u))
		_:
			if _hip.position.y > -30.0 and not has_any_leg_detached():
				_hip.position.y = -44.0


func _apply_clip_visibility() -> void:
	## Crawl is belly-on-ground with both legs gone. Fall keeps the remaining
	## far leg so the one-legged drop reads. Re-applied every frame because
	## AnimationPlayer / sync can restore CanvasItem.visible.
	var crawl_like := _clip == "crawl" or _clip == "crawl_attack" or _clip == "crawl_death"
	_set_crawl_legs_hidden(crawl_like)
	var stump_n := get_node_or_null("Hip/StumpNear") as CanvasItem
	var stump_f := get_node_or_null("Hip/StumpFar") as CanvasItem
	if stump_n:
		stump_n.visible = is_part_detached("leg_near") and not crawl_like
	if stump_f:
		stump_f.visible = is_part_detached("leg_far") and not crawl_like


func setup(p_host: Node) -> void:
	host = p_host
	if _meta.is_empty():
		_load_meta()
	if not _built:
		_build_rig()
		_build_animations()
	if host:
		var vis: Dictionary = ZombieAnimationLibrary.visual_for_type(str(host.get("type_id")))
		_tint = vis.get("tint", Color.WHITE)
		_apply_tint()
	play_clip("idle", true)


func set_world_scale(sc: float) -> void:
	_world_scale = sc
	var sx := -absf(sc) if not _facing_left else absf(sc)
	scale = Vector2(sx, absf(sc))


func set_facing_left(left: bool) -> void:
	_facing_left = left
	set_world_scale(_world_scale if _world_scale != 0.0 else 1.0)


func current_clip() -> String:
	return _clip


func is_part_detached(part_id: String) -> bool:
	var key := _canonical_part(part_id)
	return bool(detached.get(key, false))


func has_any_leg_detached() -> bool:
	return is_part_detached("leg_near") or is_part_detached("leg_far")


func sync_from_state_machine(sm) -> void:
	if sm == null:
		return
	set_facing_left(bool(sm.facing_left))
	var st := str(sm.state)
	var one := str(sm.one_shot)
	var want := st if one == "" else one
	play_clip(want, false)


func play_clip(anim_name: String, restart: bool = false) -> void:
	var mapped := _map_clip(anim_name)
	if player == null:
		return
	if not player.has_animation(mapped):
		mapped = "idle"
	if _clip == mapped and player.is_playing() and not restart:
		return
	_clip = mapped
	player.play(mapped)
	_apply_clip_visibility()


func detach_part(part_id: String, impulse: Vector2, spin: float, ground_y: float) -> ZombiePartGib:
	var key := _canonical_part(part_id)
	if bool(detached.get(key, false)):
		return null
	var holders := _holders_for(key)
	if holders.is_empty():
		return null
	var snaps: Array = []
	var root_xf := Transform2D.IDENTITY
	var got_root := false
	for h in holders:
		var spr := _sprite_of(h)
		if spr == null or spr.texture == null:
			continue
		if not got_root:
			root_xf = spr.global_transform
			got_root = true
		var local := root_xf.affine_inverse() * spr.global_transform
		snaps.append({
			"texture": spr.texture,
			"centered": spr.centered,
			"offset": spr.offset,
			"flip_h": spr.flip_h,
			"flip_v": spr.flip_v,
			"modulate": spr.modulate,
			"z_index": spr.z_index,
			"local_xform": local,
		})
		spr.visible = false
	detached[key] = true
	_show_stump(key, true)
	if not got_root:
		return null
	var type_id := "standard"
	if host:
		type_id = str(host.get("type_id"))
	return ZombiePartGib.spawn(host if host else self, root_xf, snaps, impulse, spin, ground_y, key, type_id)


func _canonical_part(part_id: String) -> String:
	match part_id:
		"leg", "thigh", "knee", "shin":
			return "leg_near"
		"arm", "shoulder", "elbow":
			return "arm_near"
		_:
			return part_id


func _holders_for(part_id: String) -> Array:
	var names: Array = DETACH_MAP.get(part_id, [])
	var out: Array = []
	for n in names:
		var node := get_node_or_null("Hip/%s" % n)
		if node == null and n.begins_with("Shin"):
			var side := "Near" if n.contains("Near") else "Far"
			node = get_node_or_null("Hip/Thigh%s/Knee%s/Shin%s" % [side, side, side])
		if node == null and n.begins_with("Arm"):
			var side2 := "Near" if n.contains("Near") else "Far"
			node = get_node_or_null("Hip/Torso/Shoulder%s/Arm%s" % [side2, side2])
		if node == null and n == "Head":
			node = get_node_or_null("Hip/Torso/Neck/Head")
		if node:
			out.append(node)
	return out


func _sprite_of(holder: Node) -> Sprite2D:
	if holder is Sprite2D:
		return holder as Sprite2D
	return holder.get_node_or_null("Sprite") as Sprite2D


func _show_stump(part_id: String, on: bool) -> void:
	var stump_name := ""
	if part_id.begins_with("leg"):
		stump_name = "StumpNear" if part_id.contains("near") or part_id == "leg" else "StumpFar"
	if stump_name == "":
		return
	var s := get_node_or_null("Hip/%s" % stump_name) as CanvasItem
	if s:
		s.visible = on


func _set_crawl_legs_hidden(hide: bool) -> void:
	_crawl_legs_hidden = hide
	for n in ["ThighNear", "ThighFar"]:
		var node := get_node_or_null("Hip/%s" % n)
		if node:
			## Detached parts stay hidden; remaining legs tuck for crawl.
			if hide or bool(detached.get("leg_near" if n.ends_with("Near") else "leg_far", false)):
				_set_holder_visible(node, false)
			else:
				_set_holder_visible(node, true)


func _set_holder_visible(node: Node, vis: bool) -> void:
	if node is CanvasItem:
		(node as CanvasItem).visible = vis
	var spr := _sprite_of(node)
	if spr:
		spr.visible = vis
	for c in node.get_children():
		_set_holder_visible(c, vis)


func _map_clip(name: String) -> String:
	var base := name.trim_suffix("_left").trim_suffix("_right")
	match base:
		"walk", "run", "walk_one_arm", "run_one_arm", "injured_leg", "injured_torso":
			return "walk"
		"idle", "idle_one_arm":
			return "idle"
		"attack", "attack_one_arm":
			return "attack"
		"death", "fall", "headshot_death", "headshot_death_partial":
			return "death"
		"leg_stun", "fall_down", "hit_recoil", "hit_body", "hit_head":
			return "fall_down" if base == "leg_stun" or base == "fall_down" else "idle"
		"crawl":
			return "crawl"
		"crawl_attack":
			return "crawl_attack"
		"crawl_death":
			return "crawl_death"
		_:
			if name.begins_with("crawl_attack"):
				return "crawl_attack"
			if name.begins_with("crawl"):
				return "crawl"
			if name.begins_with("attack"):
				return "attack"
			if name.begins_with("walk") or name.begins_with("run"):
				return "walk"
			return "idle"


func _load_meta() -> void:
	if FileAccess.file_exists(META_PATH):
		var f := FileAccess.open(META_PATH, FileAccess.READ)
		if f:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_meta = parsed


func _part_spec(id: String) -> Dictionary:
	var parts: Dictionary = _meta.get("parts", {})
	return parts.get(id, {})


func _tex(id: String) -> Texture2D:
	var spec := _part_spec(id)
	var path := str(spec.get("path", ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _pivot(id: String) -> Vector2:
	var spec := _part_spec(id)
	var p: Variant = spec.get("pivot", [0, 0])
	if p is Array and (p as Array).size() >= 2:
		return Vector2(float(p[0]), float(p[1]))
	return Vector2.ZERO


func _make_sprite(id: String, z: int) -> Sprite2D:
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = _tex(id)
	spr.centered = false
	var pv := _pivot(id)
	spr.offset = Vector2(-pv.x, -pv.y)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spr.z_index = z
	spr.modulate = _tint
	return spr


func _build_rig() -> void:
	if _built:
		return
	_built = true
	process_priority = 128
	_load_meta()
	var rest: Dictionary = _meta.get("rest_local", {})
	var hip_p: Variant = rest.get("hip", [0.0, -44.0])
	_hip = Node2D.new()
	_hip.name = "Hip"
	_hip.position = Vector2(float(hip_p[0]), float(hip_p[1]))
	add_child(_hip)

	var thigh_far := Node2D.new()
	thigh_far.name = "ThighFar"
	thigh_far.position = Vector2(-3.5, 0.0)
	thigh_far.rotation = 0.12
	thigh_far.add_child(_make_sprite("thigh_far", 0))
	var knee_far := Node2D.new()
	knee_far.name = "KneeFar"
	knee_far.position = Vector2(0.5, 17.0)
	var shin_far := Node2D.new()
	shin_far.name = "ShinFar"
	shin_far.rotation = 0.10
	shin_far.add_child(_make_sprite("shin_far", 1))
	knee_far.add_child(shin_far)
	thigh_far.add_child(knee_far)
	_hip.add_child(thigh_far)

	var torso := Node2D.new()
	torso.name = "Torso"
	torso.add_child(_make_sprite("torso", 3))
	_hip.add_child(torso)

	var neck := Node2D.new()
	neck.name = "Neck"
	neck.position = Vector2(1.0, -32.0)
	var head := Node2D.new()
	head.name = "Head"
	head.add_child(_make_sprite("head", 4))
	neck.add_child(head)
	torso.add_child(neck)

	var sh_far := Node2D.new()
	sh_far.name = "ShoulderFar"
	sh_far.position = Vector2(-6.0, -26.0)
	var arm_far := Node2D.new()
	arm_far.name = "ArmFar"
	arm_far.rotation = 0.18
	arm_far.add_child(_make_sprite("arm_far", 2))
	sh_far.add_child(arm_far)
	torso.add_child(sh_far)

	var sh_near := Node2D.new()
	sh_near.name = "ShoulderNear"
	sh_near.position = Vector2(7.0, -24.0)
	var arm_near := Node2D.new()
	arm_near.name = "ArmNear"
	arm_near.rotation = -0.12
	arm_near.add_child(_make_sprite("arm_near", 7))
	sh_near.add_child(arm_near)
	torso.add_child(sh_near)

	var thigh_near := Node2D.new()
	thigh_near.name = "ThighNear"
	thigh_near.position = Vector2(3.5, 0.0)
	thigh_near.rotation = -0.10
	thigh_near.add_child(_make_sprite("thigh_near", 5))
	var knee_near := Node2D.new()
	knee_near.name = "KneeNear"
	knee_near.position = Vector2(-0.5, 17.0)
	var shin_near := Node2D.new()
	shin_near.name = "ShinNear"
	shin_near.rotation = 0.22
	shin_near.add_child(_make_sprite("shin_near", 6))
	knee_near.add_child(shin_near)
	thigh_near.add_child(knee_near)
	_hip.add_child(thigh_near)

	var stump_n := _make_sprite("stump_hip", 5)
	stump_n.name = "StumpNear"
	stump_n.position = Vector2(3.5, 1.0)
	stump_n.scale = Vector2(0.42, 0.42)
	stump_n.visible = false
	_hip.add_child(stump_n)
	var stump_f := _make_sprite("stump_hip", 1)
	stump_f.name = "StumpFar"
	stump_f.position = Vector2(-3.5, 1.0)
	stump_f.scale = Vector2(0.42, 0.42)
	stump_f.visible = false
	_hip.add_child(stump_f)


func _apply_tint() -> void:
	for spr in _all_sprites():
		if spr.name != "StumpNear" and spr.name != "StumpFar":
			spr.modulate = _tint


func _all_sprites() -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	_collect_sprites(self, out)
	return out


func _collect_sprites(n: Node, out: Array[Sprite2D]) -> void:
	if n is Sprite2D:
		out.append(n as Sprite2D)
	for c in n.get_children():
		_collect_sprites(c, out)


func _build_animations() -> void:
	if player != null:
		return
	process_priority = 128
	player = AnimationPlayer.new()
	player.name = "Anim"
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	add_child(player)
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _anim_idle())
	lib.add_animation("walk", _anim_walk())
	lib.add_animation("attack", _anim_attack())
	lib.add_animation("death", _anim_death())
	lib.add_animation("fall_down", _anim_fall_down())
	lib.add_animation("crawl", _anim_crawl())
	lib.add_animation("crawl_attack", _anim_crawl_attack())
	lib.add_animation("crawl_death", _anim_crawl_death())
	player.add_animation_library("", lib)


func _track(anim: Animation, path: String) -> int:
	var idx := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(idx, NodePath(path))
	anim.track_set_interpolation_type(idx, Animation.INTERPOLATION_CUBIC)
	anim.value_track_set_update_mode(idx, Animation.UPDATE_CONTINUOUS)
	return idx


func _keys(anim: Animation, path: String, times: Array, values: Array) -> void:
	if values.size() > 0 and values[0] is Vector2:
		var xs: Array = []
		var ys: Array = []
		for v in values:
			var p: Vector2 = v
			xs.append(p.x)
			ys.append(p.y)
		_keys_scalar(anim, path + ":x", times, xs)
		_keys_scalar(anim, path + ":y", times, ys)
		return
	_keys_scalar(anim, path, times, values)


func _keys_scalar(anim: Animation, path: String, times: Array, values: Array) -> void:
	var idx := _track(anim, path)
	for i in range(mini(times.size(), values.size())):
		anim.track_insert_key(idx, float(times[i]), values[i])


func _anim_idle() -> Animation:
	var a := Animation.new()
	a.length = 1.6
	a.loop_mode = Animation.LOOP_LINEAR
	var t := [0.0, 0.8, 1.6]
	_keys(a, "Hip:position", t, [Vector2(0, -44), Vector2(0, -43.2), Vector2(0, -44)])
	_keys(a, "Hip:rotation", t, [0.0, 0.02, 0.0])
	_keys(a, "Hip/Torso:rotation", t, [0.0, -0.03, 0.0])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.02, -0.04, 0.02])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.10, -0.07, -0.10])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.22, 0.18, 0.22])
	_keys(a, "Hip/ThighFar:rotation", t, [0.12, 0.09, 0.12])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.10, 0.14, 0.10])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.12, -0.20, -0.12])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.18, 0.10, 0.18])
	return a


func _anim_walk() -> Animation:
	## Smooth loop: keys at 0 and length are identical so the knee never pops.
	var a := Animation.new()
	a.length = 0.96
	a.loop_mode = Animation.LOOP_LINEAR
	var t := [0.0, 0.24, 0.48, 0.72, 0.96]
	_keys(a, "Hip:position", t, [
		Vector2(0, -44), Vector2(0, -42.4), Vector2(0, -44), Vector2(0, -42.4), Vector2(0, -44)
	])
	_keys(a, "Hip:rotation", t, [0.0, 0.04, 0.0, -0.04, 0.0])
	_keys(a, "Hip/Torso:rotation", t, [0.04, -0.05, 0.04, -0.05, 0.04])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [-0.04, 0.05, -0.04, 0.05, -0.04])
	## Near thigh forward (neg) / back (pos). Shins stay bent (>= 0.08) at every key.
	_keys(a, "Hip/ThighNear:rotation", t, [-0.22, -0.62, 0.28, 0.52, -0.22])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.32, 0.72, 0.18, 0.12, 0.32])
	_keys(a, "Hip/ThighFar:rotation", t, [0.28, 0.52, -0.22, -0.62, 0.28])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.18, 0.12, 0.32, 0.72, 0.18])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [0.28, -0.48, -0.22, 0.50, 0.28])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [-0.22, 0.50, 0.28, -0.48, -0.22])
	return a


func _anim_attack() -> Animation:
	var a := Animation.new()
	a.length = 0.42
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.10, 0.22, 0.42]
	_keys(a, "Hip:position", t, [Vector2(0, -44), Vector2(-2, -44), Vector2(-4, -43), Vector2(0, -44)])
	_keys(a, "Hip:rotation", t, [0.0, -0.06, -0.10, 0.0])
	_keys(a, "Hip/Torso:rotation", t, [0.0, -0.12, -0.18, 0.0])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.12, -1.05, -1.35, -0.12])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.18, 0.45, 0.20, 0.18])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.0, -0.15, -0.08, 0.0])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.10, -0.18, -0.12, -0.10])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.22, 0.30, 0.22, 0.22])
	_keys(a, "Hip/ThighFar:rotation", t, [0.12, 0.18, 0.12, 0.12])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.10, 0.16, 0.10, 0.10])
	return a


func _anim_fall_down() -> Animation:
	var a := Animation.new()
	a.length = 0.62
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.18, 0.38, 0.62]
	_keys(a, "Hip:position", t, [Vector2(0, -44), Vector2(-4, -20), Vector2(-6, -2), Vector2(-4, 10)])
	_keys(a, "Hip:rotation", t, [0.0, -0.55, -1.10, -1.38])
	_keys(a, "Hip/Torso:rotation", t, [0.0, 0.08, 0.12, 0.06])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.0, 0.20, 0.35, 0.18])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.10, 0.4, 0.8, 1.1])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.22, 0.5, 0.7, 0.4])
	_keys(a, "Hip/ThighFar:rotation", t, [0.12, 0.5, 0.9, 1.2])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.10, 0.4, 0.6, 0.35])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.12, -0.8, -1.4, -1.55])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.18, -0.4, -1.1, -1.45])
	return a


func _anim_crawl() -> Animation:
	## Belly on the ground: hip dropped, torso along -X. Arms reach and pull.
	var a := Animation.new()
	a.length = 1.20
	a.loop_mode = Animation.LOOP_LINEAR
	var t := [0.0, 0.30, 0.60, 0.90, 1.20]
	_keys(a, "Hip:position", t, [
		Vector2(-4, 10), Vector2(0, 11), Vector2(-4, 10), Vector2(-8, 11), Vector2(-4, 10)
	])
	_keys(a, "Hip:rotation", t, [-1.38, -1.34, -1.38, -1.42, -1.38])
	_keys(a, "Hip/Torso:rotation", t, [0.08, 0.04, 0.08, 0.12, 0.08])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.22, 0.10, 0.22, 0.30, 0.22])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-1.55, -2.05, -1.55, -1.15, -1.55])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [-1.15, -1.55, -2.05, -1.55, -1.15])
	_keys(a, "Hip/ThighNear:rotation", t, [1.1, 1.1, 1.1, 1.1, 1.1])
	_keys(a, "Hip/ThighFar:rotation", t, [1.2, 1.2, 1.2, 1.2, 1.2])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.4, 0.4, 0.4, 0.4, 0.4])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.35, 0.35, 0.35, 0.35, 0.35])
	return a


func _anim_crawl_attack() -> Animation:
	var a := Animation.new()
	a.length = 0.50
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.16, 0.32, 0.50]
	_keys(a, "Hip:position", t, [Vector2(-4, 10), Vector2(-8, 11), Vector2(-12, 10), Vector2(-4, 10)])
	_keys(a, "Hip:rotation", t, [-1.38, -1.28, -1.22, -1.38])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-1.55, -2.25, -2.40, -1.55])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [-1.45, -1.85, -2.10, -1.45])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.22, -0.05, 0.10, 0.22])
	_keys(a, "Hip/Torso:rotation", t, [0.08, -0.04, 0.02, 0.08])
	return a


func _anim_death() -> Animation:
	var a := Animation.new()
	a.length = 0.78
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.22, 0.48, 0.78]
	_keys(a, "Hip:position", t, [Vector2(0, -44), Vector2(6, -24), Vector2(10, -12), Vector2(12, -8)])
	_keys(a, "Hip:rotation", t, [0.0, 0.55, 1.15, 1.45])
	_keys(a, "Hip/Torso:rotation", t, [0.0, 0.10, 0.16, 0.08])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.0, 0.25, 0.40, 0.55])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.12, 0.4, 0.9, 1.2])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.18, 0.6, 1.0, 1.3])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.10, 0.2, 0.35, 0.50])
	_keys(a, "Hip/ThighFar:rotation", t, [0.12, 0.3, 0.45, 0.55])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.22, 0.35, 0.28, 0.20])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.10, 0.25, 0.20, 0.15])
	return a


func _anim_crawl_death() -> Animation:
	var a := Animation.new()
	a.length = 0.75
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.28, 0.75]
	_keys(a, "Hip:position", t, [Vector2(-4, 10), Vector2(0, 11), Vector2(4, 12)])
	_keys(a, "Hip:rotation", t, [-1.38, -1.50, -1.58])
	_keys(a, "Hip/Torso:rotation", t, [0.08, 0.16, 0.22])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.22, 0.45, 0.70])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-1.55, -0.9, -0.25])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [-1.45, -0.7, -0.10])
	return a
