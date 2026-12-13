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
var _stand_hip_y: float = -50.0
var _crawl_hip_y: float = 8.0
var _knee_y: float = 25.0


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
	var stand := _stand_hip_y
	var crawl := _crawl_hip_y
	match _clip:
		"fall_down":
			_hip.position = Vector2(lerpf(0.0, -4.0, u), lerpf(stand, crawl, u))
		"crawl", "crawl_attack":
			_hip.position.y = crawl
		"crawl_death":
			_hip.position.y = lerpf(crawl, crawl + 2.0, u)
		"death":
			_hip.position = Vector2(lerpf(0.0, 8.0, u), lerpf(stand, crawl, u))
		"walk":
			## Tiny bob; feet stay planted because sole length == -stand.
			_hip.position.y = stand + 1.4 * sin(u * TAU)
		"idle":
			_hip.position.y = stand + 0.6 * sin(u * TAU)
		"attack":
			_hip.position.y = stand
		_:
			_hip.position.y = stand


func _apply_clip_visibility() -> void:
	## Crawl is belly-on-ground with both legs gone. Fall keeps the remaining
	## far leg so the one-legged drop reads. Re-applied every frame because
	## AnimationPlayer / sync can restore CanvasItem.visible.
	var crawl_like := _clip == "crawl" or _clip == "crawl_attack" or _clip == "crawl_death"
	_set_crawl_legs_hidden(crawl_like)
	var stump_n := get_node_or_null("Hip/StumpNear") as CanvasItem
	var stump_f := get_node_or_null("Hip/StumpFar") as CanvasItem
	## Crawl hides both legs, so both bloody stumps trail the hips.
	if stump_n:
		stump_n.visible = crawl_like or is_part_detached("leg_near")
	if stump_f:
		stump_f.visible = crawl_like or is_part_detached("leg_far")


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
	if key.begins_with("leg"):
		## One whole-limb texture (thigh+shin+sneaker + bloody stump) so the
		## gib matches the hidden parts instead of two posed fragments.
		var tex_id := "leg_near" if (key.contains("near") or key == "leg") else "leg_far"
		var tex := _tex(tex_id)
		var pv := _pivot(tex_id)
		for h in holders:
			var spr := _sprite_of(h)
			if spr:
				if not got_root:
					root_xf = spr.global_transform
					got_root = true
				spr.visible = false
			if h is CanvasItem:
				(h as CanvasItem).visible = false
		if tex != null:
			snaps.append({
				"texture": tex,
				"centered": false,
				"offset": Vector2(-pv.x, -pv.y),
				"flip_h": false,
				"flip_v": false,
				"modulate": _tint,
				"z_index": 6,
				"local_xform": Transform2D.IDENTITY,
			})
	else:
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
	var rest: Dictionary = _meta.get("rest_local", {})
	var hip_p: Variant = rest.get("hip", [0.0, -50.0])
	if hip_p is Array and (hip_p as Array).size() >= 2:
		_stand_hip_y = float(hip_p[1])
	_knee_y = float(rest.get("knee", 25.0))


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


func _plant_standing_sole() -> void:
	## Shift hip so the posed sneakers sit on the paper-doll origin (lane Y).
	if _hip == null:
		return
	var lowest := _lowest_local_y()
	if absf(lowest) < 0.01:
		return
	_hip.position.y -= lowest
	_stand_hip_y = _hip.position.y


func _lowest_local_y() -> float:
	var lowest := 0.0
	var any := false
	var inv := global_transform.affine_inverse()
	for spr in _all_sprites():
		if spr == null or spr.texture == null:
			continue
		if spr.name.begins_with("Stump"):
			continue
		var sz := spr.texture.get_size()
		var local := Rect2(spr.offset, sz)
		var xf := spr.global_transform
		for p in [
			local.position,
			local.position + Vector2(sz.x, 0.0),
			local.position + Vector2(0.0, sz.y),
			local.position + sz,
		]:
			var lp: Vector2 = inv * (xf * p)
			if not any or lp.y > lowest:
				lowest = lp.y
				any = true
	return lowest if any else 0.0


func _rest_xy(key: String, fallback: Vector2) -> Vector2:
	var rest: Dictionary = _meta.get("rest_local", {})
	var v: Variant = rest.get(key, [fallback.x, fallback.y])
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return fallback


func _make_sprite(id: String, z: int, flip_h: bool = false) -> Sprite2D:
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = _tex(id)
	spr.centered = false
	var pv := _pivot(id)
	spr.offset = Vector2(-pv.x, -pv.y)
	spr.flip_h = flip_h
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
	_hip = Node2D.new()
	_hip.name = "Hip"
	_hip.position = _rest_xy("hip", Vector2(0.0, _stand_hip_y))
	add_child(_hip)

	var thigh_far := Node2D.new()
	thigh_far.name = "ThighFar"
	thigh_far.position = _rest_xy("thigh_far", Vector2(-3.5, 0.0))
	thigh_far.rotation = 0.10
	thigh_far.add_child(_make_sprite("thigh_far", 0))
	var knee_far := Node2D.new()
	knee_far.name = "KneeFar"
	knee_far.position = Vector2(0.4, _knee_y)
	var shin_far := Node2D.new()
	shin_far.name = "ShinFar"
	shin_far.rotation = 0.08
	shin_far.add_child(_make_sprite("shin_far", 1))
	knee_far.add_child(shin_far)
	thigh_far.add_child(knee_far)
	_hip.add_child(thigh_far)

	var torso := Node2D.new()
	torso.name = "Torso"
	torso.rotation = 0.06
	torso.add_child(_make_sprite("torso", 3))
	_hip.add_child(torso)

	var neck := Node2D.new()
	neck.name = "Neck"
	neck.position = _rest_xy("neck", Vector2(1.0, -31.0))
	var head := Node2D.new()
	head.name = "Head"
	head.add_child(_make_sprite("head", 4))
	neck.add_child(head)
	torso.add_child(neck)

	var sh_far := Node2D.new()
	sh_far.name = "ShoulderFar"
	sh_far.position = Vector2(-8.5, -25.0)
	var arm_far := Node2D.new()
	arm_far.name = "ArmFar"
	arm_far.rotation = 0.28
	arm_far.scale = Vector2(0.84, 1.0)
	arm_far.add_child(_make_sprite("arm_far", 2, true))
	sh_far.add_child(arm_far)
	torso.add_child(sh_far)

	var sh_near := Node2D.new()
	sh_near.name = "ShoulderNear"
	sh_near.position = Vector2(9.5, -23.0)
	var arm_near := Node2D.new()
	arm_near.name = "ArmNear"
	arm_near.rotation = 0.18
	arm_near.scale = Vector2(0.84, 1.0)
	arm_near.add_child(_make_sprite("arm_near", 7))
	sh_near.add_child(arm_near)
	torso.add_child(sh_near)

	var thigh_near := Node2D.new()
	thigh_near.name = "ThighNear"
	thigh_near.position = _rest_xy("thigh_near", Vector2(3.5, 0.0))
	thigh_near.rotation = -0.08
	thigh_near.add_child(_make_sprite("thigh_near", 5))
	var knee_near := Node2D.new()
	knee_near.name = "KneeNear"
	knee_near.position = Vector2(-0.4, _knee_y)
	var shin_near := Node2D.new()
	shin_near.name = "ShinNear"
	shin_near.rotation = 0.16
	shin_near.add_child(_make_sprite("shin_near", 6))
	knee_near.add_child(shin_near)
	thigh_near.add_child(knee_near)
	_hip.add_child(thigh_near)

	var stump_n := _make_sprite("stump_hip", 2)
	stump_n.name = "StumpNear"
	stump_n.position = Vector2(3.5, 2.0)
	stump_n.scale = Vector2(0.48, 0.48)
	stump_n.visible = false
	_hip.add_child(stump_n)
	var stump_f := _make_sprite("stump_hip", 1)
	stump_f.name = "StumpFar"
	stump_f.position = Vector2(-3.5, 2.0)
	stump_f.scale = Vector2(0.48, 0.48)
	stump_f.visible = false
	_hip.add_child(stump_f)

	_plant_standing_sole()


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
	var y := _stand_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(0, y + 0.6), Vector2(0, y)])
	_keys(a, "Hip:rotation", t, [0.05, 0.07, 0.05])
	_keys(a, "Hip/Torso:rotation", t, [0.08, 0.05, 0.08])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.04, -0.03, 0.04])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.08, -0.05, -0.08])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.16, 0.12, 0.16])
	_keys(a, "Hip/ThighFar:rotation", t, [0.10, 0.07, 0.10])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.08, 0.12, 0.08])
	## Limp arms hanging beside the tank, slight sway.
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [0.18, 0.24, 0.18])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.28, 0.22, 0.28])
	return a


func _anim_walk() -> Animation:
	## Shambling loop matching the sheet: slight hunch, limp arms, small stride.
	## Keys at 0 and length are identical so the knee never pops.
	var a := Animation.new()
	a.length = 0.96
	a.loop_mode = Animation.LOOP_LINEAR
	var t := [0.0, 0.24, 0.48, 0.72, 0.96]
	var y := _stand_hip_y
	_keys(a, "Hip:position", t, [
		Vector2(0, y), Vector2(0, y + 1.4), Vector2(0, y), Vector2(0, y + 1.4), Vector2(0, y)
	])
	_keys(a, "Hip:rotation", t, [0.10, 0.14, 0.10, 0.06, 0.10])
	_keys(a, "Hip/Torso:rotation", t, [0.14, 0.10, 0.14, 0.18, 0.14])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.06, 0.10, 0.06, 0.02, 0.06])
	## Modest stride (sheet is a shuffle, not a march). Shins stay slightly bent.
	_keys(a, "Hip/ThighNear:rotation", t, [-0.18, -0.32, 0.16, 0.28, -0.18])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.22, 0.38, 0.14, 0.10, 0.22])
	_keys(a, "Hip/ThighFar:rotation", t, [0.16, 0.28, -0.18, -0.32, 0.16])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.14, 0.10, 0.22, 0.38, 0.14])
	## Arms limp at the sides, opposite the legs, never a T-pose.
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [0.38, 0.16, 0.32, 0.52, 0.38])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.22, 0.48, 0.30, 0.10, 0.22])
	return a


func _anim_attack() -> Animation:
	var a := Animation.new()
	a.length = 0.42
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.10, 0.22, 0.42]
	var y := _stand_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(-2, y), Vector2(-4, y + 1.0), Vector2(0, y)])
	_keys(a, "Hip:rotation", t, [0.05, -0.02, -0.08, 0.05])
	_keys(a, "Hip/Torso:rotation", t, [0.08, -0.04, -0.10, 0.08])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [0.10, -0.95, -1.25, 0.10])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.22, 0.50, 0.28, 0.22])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.04, -0.12, -0.04, 0.04])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.08, -0.16, -0.10, -0.08])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.16, 0.24, 0.16, 0.16])
	_keys(a, "Hip/ThighFar:rotation", t, [0.10, 0.16, 0.10, 0.10])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.08, 0.14, 0.08, 0.08])
	return a


func _anim_fall_down() -> Animation:
	var a := Animation.new()
	a.length = 0.62
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.18, 0.38, 0.62]
	var y := _stand_hip_y
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(-4, lerpf(y, c, 0.45)), Vector2(-6, lerpf(y, c, 0.82)), Vector2(-4, c)])
	_keys(a, "Hip:rotation", t, [0.10, -0.55, -1.20, -1.56])
	_keys(a, "Hip/Torso:rotation", t, [0.08, 0.04, 0.02, 0.00])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.04, -0.35, -0.70, -0.85])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.08, 0.3, 0.6, 0.2])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.16, 0.4, 0.5, 0.2])
	_keys(a, "Hip/ThighFar:rotation", t, [0.10, 0.35, 0.65, 0.25])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.08, 0.3, 0.45, 0.18])
	## Arms swing forward into the crawl reach (π from hang ≈ point toward head).
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [0.18, 1.1, 2.1, 2.95])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.28, 1.2, 2.2, 3.22])
	return a


func _anim_crawl() -> Animation:
	## Belly on the ground, head lifted, both arms alternating reach-and-pull.
	## Hip ≈ -90° so local up (head) points toward facing (-X). Arm rest-hang
	## then points at the feet; π minus a plant angle puts the hand on the grass.
	var a := Animation.new()
	a.length = 1.20
	a.loop_mode = Animation.LOOP_LINEAR
	var t := [0.0, 0.30, 0.60, 0.90, 1.20]
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [
		Vector2(-6, c), Vector2(-1, c + 1.0), Vector2(-6, c), Vector2(-11, c + 1.0), Vector2(-6, c)
	])
	_keys(a, "Hip:rotation", t, [-1.56, -1.52, -1.56, -1.60, -1.56])
	_keys(a, "Hip/Torso:rotation", t, [0.00, -0.04, 0.00, 0.04, 0.00])
	## Negative head rot lifts the face off the dirt (sheet crawl 3/4).
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [-1.12, -0.98, -1.12, -1.22, -1.12])
	## ~π from hang points along the torso toward the head (elongated crawl).
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [2.95, 2.72, 3.22, 3.38, 2.95])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [3.22, 3.38, 2.95, 2.72, 3.22])
	_keys(a, "Hip/ThighNear:rotation", t, [0.15, 0.15, 0.15, 0.15, 0.15])
	_keys(a, "Hip/ThighFar:rotation", t, [0.20, 0.20, 0.20, 0.20, 0.20])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.1, 0.1, 0.1, 0.1, 0.1])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.1, 0.1, 0.1, 0.1, 0.1])
	return a


func _anim_crawl_attack() -> Animation:
	var a := Animation.new()
	a.length = 0.50
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.16, 0.32, 0.50]
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [Vector2(-6, c), Vector2(-12, c + 1.0), Vector2(-16, c), Vector2(-6, c)])
	_keys(a, "Hip:rotation", t, [-1.56, -1.44, -1.38, -1.56])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [2.95, 3.35, 3.50, 2.95])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [3.10, 3.28, 3.42, 3.10])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [-1.12, -0.80, -0.95, -1.12])
	_keys(a, "Hip/Torso:rotation", t, [0.04, -0.04, 0.00, 0.04])
	return a


func _anim_death() -> Animation:
	var a := Animation.new()
	a.length = 0.78
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.22, 0.48, 0.78]
	var y := _stand_hip_y
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(6, lerpf(y, c, 0.4)), Vector2(10, lerpf(y, c, 0.75)), Vector2(12, c)])
	_keys(a, "Hip:rotation", t, [0.10, 0.55, 1.15, 1.48])
	_keys(a, "Hip/Torso:rotation", t, [0.08, 0.12, 0.16, 0.08])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.04, 0.25, 0.40, 0.55])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [0.10, 0.5, 0.95, 1.25])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.22, 0.65, 1.05, 1.35])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.08, 0.18, 0.32, 0.45])
	_keys(a, "Hip/ThighFar:rotation", t, [0.10, 0.28, 0.40, 0.50])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.16, 0.28, 0.22, 0.14])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.08, 0.20, 0.16, 0.10])
	return a


func _anim_crawl_death() -> Animation:
	## Collapse from the crawl: face into the dirt, arms splayed, body flat.
	var a := Animation.new()
	a.length = 0.75
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.28, 0.75]
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [Vector2(-6, c), Vector2(-2, c + 1.5), Vector2(2, c + 3.0)])
	_keys(a, "Hip:rotation", t, [-1.56, -1.62, -1.66])
	_keys(a, "Hip/Torso:rotation", t, [0.00, 0.04, 0.08])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [-1.12, -0.15, 0.55])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [2.95, 2.20, 1.35])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [3.22, 3.70, 4.15])
	return a
