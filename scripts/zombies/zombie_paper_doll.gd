class_name ZombiePaperDoll
extends Node2D

## Cut-out / paper-doll rig for the default skinny zombie.
## Node2D pivot hierarchy (more robust than Skeleton2D for detach) +
## AnimationPlayer clips. Generic detach_part() hides a limb and spawns
## the same textures as a tumbling gib.

const META_PATH := "res://assets/sprites/zombies/paper_doll/paper_doll.json"
## Local-pixel gap from each child holder origin to its rest parent joint.
const JOINT_GAP_LIMIT_PX := 6.0

## Logical detach ids → child sprite-holder names.
const DETACH_MAP := {
	"leg_near": ["ThighNear", "ShinNear"],
	"leg_far": ["ThighFar", "ShinFar"],
	"leg": ["ThighNear", "ShinNear"],
	"arm_near": ["ArmNear", "ForearmNear"],
	"arm_far": ["ArmFar", "ForearmFar"],
	"arm": ["ArmNear", "ForearmNear"],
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
var _crawl_hip_y: float = 0.0
var _knee_y: float = 16.0
var _elbow_y: float = 15.0
var _pose_locked: bool = false
## Doll-local X of the planted sole during a one-leg topple / death.
var _pivot_sole_x: float = INF


static func should_use(type_id: String) -> bool:
	if GameState != null and not bool(GameState.use_paper_doll_skinny):
		return false
	return ZombieAnimationLibrary.set_for_type(type_id) == "skinny"


func _ready() -> void:
	process_priority = 128
	if not _built:
		_build_rig()
		_build_animations()


func _process(delta: float) -> void:
	## Manual tick so we plant hip Y *after* the clip, not before a child
	## AnimationPlayer overwrites it.
	if player and player.is_playing() and not is_zero_approx(player.speed_scale):
		player.advance(delta)
	_force_ground_contact()
	_apply_clip_visibility()


func _force_ground_contact() -> void:
	## AnimationPlayer Vector2 position tracks are unreliable here; rotation
	## tracks fire, so we plant hip Y from the active clip ourselves.
	## process_priority is high so this runs after AnimationPlayer.
	if _hip == null:
		return
	_reset_part_overlap()
	var u := 0.0
	if player and player.current_animation_length > 0.001:
		u = clampf(player.current_animation_position / player.current_animation_length, 0.0, 1.0)
	var stand := _stand_hip_y
	var crawl := _crawl_hip_y
	match _clip:
		"fall_down":
			## Pivot over the remaining sole. The knee buckles so this is a
			## collapse, not a rigid plank. End with the chest on the grass.
			_hip.rotation = lerpf(0.04, 1.48, u)
			_pose_fall_body(u)
			_pose_fall_support_leg(u)
			_overlap_fall_joints()
			_plant_pivoted_to_ground(u)
		"crawl":
			## Belly-down: hip stump on the grass, chest propped on elbows.
			## 1.38 rad ≈ 11° off the ground; head is lifted separately.
			var pull := sin(u * TAU)
			_hip.rotation = 1.38 + 0.03 * pull
			_hip.position.x = 9.0 * absf(pull)
			_set_crawl_legs_hidden(true)
			_pose_crawl_arms(u)
			_plant_lowest_on_origin()
		"crawl_attack":
			## One-way lunge (jab = u, not sin) so mid-frames are not mirrors.
			var jab := u
			_hip.rotation = 1.34 - 0.10 * jab
			_hip.position.x = 12.0 * jab
			_set_crawl_legs_hidden(true)
			_pose_crawl_attack_arms(u)
			_plant_lowest_on_origin()
		"crawl_death":
			_hip.rotation = lerpf(1.38, 1.50, u)
			_set_crawl_legs_hidden(true)
			_pose_crawl_death_arms(u)
			_plant_lowest_on_origin()
		"one_leg":
			## Remaining-leg stance: lean and wobble, do not fall.
			_hip.rotation = 0.16 + 0.10 * sin(u * TAU)
			_pose_one_leg_body(u)
			_pose_fall_support_leg(0.0)
			_plant_pivoted_to_ground(0.0)
			_hip.position.x += 2.0 * sin(u * TAU)
		"death":
			## Fall backward over the heels, then the back/hip hits the lane.
			_hip.rotation = lerpf(0.0, -1.48, u)
			_pose_death_body(u)
			_pose_fall_support_leg(0.0)
			_plant_pivoted_to_ground(u)
		"walk":
			## ~10° forward lean (facing +X), small bob, feet stay planted.
			_hip.position.y = stand + 1.2 * sin(u * TAU)
			_hip.rotation = 0.175 + 0.04 * sin(u * TAU)
		"idle":
			_hip.position.y = stand + 0.4 * sin(u * TAU)
		"attack":
			_hip.position.y = stand
		"flinch":
			var kick := sin(u * PI)
			_hip.position.y = stand + 1.0 * kick
			_hip.position.x = -3.0 * kick
			_hip.rotation = -0.08 * kick
		_:
			_hip.position.y = stand


func _apply_clip_visibility() -> void:
	## Crawl is belly-on-ground with both legs gone. Fall / one-leg keep the
	## remaining support leg. Re-applied every frame because AnimationPlayer
	## can restore CanvasItem.visible from RESET.
	var crawl_like := _clip == "crawl" or _clip == "crawl_attack" or _clip == "crawl_death"
	_set_crawl_legs_hidden(crawl_like)
	_hide_detached_parts()
	_set_part_filter(crawl_like or _clip == "fall_down")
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
	## Source parts face +X (right). Facing left mirrors the whole doll.
	var sx := -absf(sc) if _facing_left else absf(sc)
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


func lock_pose(on: bool) -> void:
	## Capture/QA: freeze the posed clip so _sync_paper_doll cannot reset it.
	_pose_locked = on
	if on:
		set_process(false)
		if player:
			player.speed_scale = 0.0
	else:
		set_process(true)
		if player:
			player.speed_scale = 1.0


func sync_from_state_machine(sm) -> void:
	if _pose_locked:
		return
	if sm == null:
		return
	set_facing_left(bool(sm.facing_left))
	var st := str(sm.state)
	var one := str(sm.one_shot)
	var want := st if one == "" else one
	play_clip(want, false)


## Seek a clip to a 0..1 phase and plant joints. Used by capture + QA tests.
func pose_at(clip: String, u: float) -> void:
	_pose_locked = false
	play_clip(clip, true)
	if player:
		var ln: float = player.current_animation_length
		player.seek(clampf(u, 0.0, 1.0) * maxf(ln, 0.01), true)
		player.advance(0.0)
		player.speed_scale = 0.0
	_force_ground_contact()
	_apply_clip_visibility()
	_hide_detached_parts()
	lock_pose(true)


func joint_pair_specs() -> Array:
	return [
		{"name": "torso@hip", "path": "Hip/Torso", "expected": Vector2.ZERO},
		{"name": "neck@torso", "path": "Hip/Torso/Neck", "expected": _rest_xy("neck", Vector2(1.2, -29.0))},
		{"name": "head@neck", "path": "Hip/Torso/Neck/Head", "expected": Vector2.ZERO},
		{"name": "shoulder_near@torso", "path": "Hip/Torso/ShoulderNear", "expected": _rest_xy("shoulder_near", Vector2(-1.76, -25.6))},
		{"name": "arm_near@shoulder", "path": "Hip/Torso/ShoulderNear/ArmNear", "expected": Vector2.ZERO},
		{"name": "elbow_near@arm", "path": "Hip/Torso/ShoulderNear/ArmNear/ElbowNear", "expected": Vector2(0.2, _elbow_y)},
		{"name": "forearm_near@elbow", "path": "Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear", "expected": Vector2.ZERO},
		{"name": "shoulder_far@torso", "path": "Hip/Torso/ShoulderFar", "expected": _rest_xy("shoulder_far", Vector2(1.1, -26.24))},
		{"name": "arm_far@shoulder", "path": "Hip/Torso/ShoulderFar/ArmFar", "expected": Vector2.ZERO},
		{"name": "elbow_far@arm", "path": "Hip/Torso/ShoulderFar/ArmFar/ElbowFar", "expected": Vector2(-0.2, _elbow_y)},
		{"name": "forearm_far@elbow", "path": "Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar", "expected": Vector2.ZERO},
		{"name": "thigh_near@hip", "path": "Hip/ThighNear", "expected": _rest_xy("thigh_near", Vector2(3.0, 0.0))},
		{"name": "knee_near@thigh", "path": "Hip/ThighNear/KneeNear", "expected": Vector2(-0.2, _knee_y)},
		{"name": "shin_near@knee", "path": "Hip/ThighNear/KneeNear/ShinNear", "expected": Vector2.ZERO},
		{"name": "thigh_far@hip", "path": "Hip/ThighFar", "expected": _rest_xy("thigh_far", Vector2(-3.0, 0.0))},
		{"name": "knee_far@thigh", "path": "Hip/ThighFar/KneeFar", "expected": Vector2(0.2, _knee_y)},
		{"name": "shin_far@knee", "path": "Hip/ThighFar/KneeFar/ShinFar", "expected": Vector2.ZERO},
	]


func _holder_visible(n: Node) -> bool:
	var cur: Node = n
	while cur != null and cur != self:
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			return false
		cur = cur.get_parent()
	var spr := _sprite_of(n)
	if spr != null and not spr.visible:
		return false
	return true


## Largest local-pixel gap among currently visible part nodes.
func max_joint_gap() -> float:
	return float(worst_joint_gap().get("gap", 0.0))


func worst_joint_gap() -> Dictionary:
	var worst := {"gap": 0.0, "pair": "", "pos": Vector2.ZERO, "expected": Vector2.ZERO}
	for spec in joint_pair_specs():
		var path := str(spec.get("path", ""))
		var n := get_node_or_null(path) as Node2D
		if n == null:
			continue
		if not _holder_visible(n):
			continue
		var expected: Vector2 = spec.get("expected", Vector2.ZERO)
		var gap := n.position.distance_to(expected)
		if gap >= float(worst.get("gap", 0.0)):
			worst = {
				"gap": gap,
				"pair": str(spec.get("name", path)),
				"pos": n.position,
				"expected": expected,
			}
	return worst


func sample_all_clips_max_joint_gap(steps: int = 8) -> Dictionary:
	var clips := [
		"idle", "walk", "attack", "flinch", "death",
		"fall_down", "one_leg", "crawl", "crawl_attack", "crawl_death",
	]
	var worst := {"gap": 0.0, "clip": "", "pair": "", "u": 0.0, "pos": Vector2.ZERO, "expected": Vector2.ZERO}
	var prev := _clip
	for clip in clips:
		if player == null or not player.has_animation(clip):
			continue
		var nsteps := maxi(steps, 2)
		for i in range(nsteps):
			var u := float(i) / float(nsteps - 1)
			pose_at(clip, u)
			var w := worst_joint_gap()
			var gap := float(w.get("gap", 0.0))
			if gap >= float(worst.get("gap", 0.0)):
				worst = {
					"gap": gap,
					"clip": clip,
					"pair": str(w.get("pair", "")),
					"u": u,
					"pos": w.get("pos", Vector2.ZERO),
					"expected": w.get("expected", Vector2.ZERO),
				}
	pose_at(prev if prev != "" else "idle", 0.0)
	lock_pose(false)
	return worst


func play_clip(anim_name: String, restart: bool = false) -> void:
	if _pose_locked and not restart:
		return
	var mapped := _map_clip(anim_name)
	if player == null:
		return
	if not player.has_animation(mapped):
		mapped = "idle"
	if _clip == mapped and player.is_playing() and not restart:
		return
	if mapped != "fall_down" and mapped != "death":
		_pivot_sole_x = INF
	_clip = mapped
	player.speed_scale = 1.0
	player.play(mapped)
	player.seek(0.0 if restart else player.current_animation_position, true)
	player.advance(0.0)
	_force_ground_contact()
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
		if node == null and n.begins_with("Forearm"):
			var side3 := "Near" if n.contains("Near") else "Far"
			node = get_node_or_null("Hip/Torso/Shoulder%s/Arm%s/Elbow%s/Forearm%s" % [side3, side3, side3, side3])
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


func _hide_detached_parts() -> void:
	## AnimationPlayer / RESET can restore CanvasItem.visible after seek.
	for key in ["leg_near", "leg_far", "arm_near", "arm_far", "head"]:
		if not is_part_detached(key):
			continue
		for h in _holders_for(key):
			_set_holder_visible(h, false)
		_show_stump(key, true)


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
	if hide:
		for path in [
			"Hip/ThighNear/KneeNear/ShinNear",
			"Hip/ThighFar/KneeFar/ShinFar",
		]:
			var shin := get_node_or_null(path)
			if shin:
				_set_holder_visible(shin, false)


func _set_holder_visible(node: Node, vis: bool) -> void:
	if node is CanvasItem:
		(node as CanvasItem).visible = vis
	var spr := _sprite_of(node)
	if spr:
		spr.visible = vis
	for c in node.get_children():
		_set_holder_visible(c, vis)


func _set_part_filter(rotated: bool) -> void:
	## LINEAR on a ~90° spin of an 11px-wide torso is the smear in crawler_close.
	## NEAREST keeps the same pixels as the standing blit. Idle/walk stay LINEAR.
	var filt := CanvasItem.TEXTURE_FILTER_NEAREST if rotated else CanvasItem.TEXTURE_FILTER_LINEAR
	for spr in _all_sprites():
		if spr:
			spr.texture_filter = filt


func _pose_fall_support_leg(u: float) -> void:
	## Remaining knee buckles as the body drops. The sole stays planted
	## because _plant_pivoted_to_ground pins it after this pose.
	var near_gone := is_part_detached("leg_near")
	var far_gone := is_part_detached("leg_far")
	## Buckle early so the mid-fall frames are not still a straight plank.
	var bend := smoothstep(0.04, 0.50, u)
	if near_gone and not far_gone:
		_bend_leg("Far", bend)
	elif far_gone and not near_gone:
		_bend_leg("Near", bend)
	else:
		_bend_leg("Near", bend * 0.35)
		_bend_leg("Far", bend * 0.35)


func _bend_leg(side: String, bend: float) -> void:
	## Positive thigh rotation swings the jeans up with the hip and reads as a
	## rigid plank. Counter the hip so the knee drops, then fold the shin back
	## along the ground toward the planted sole.
	var thigh := get_node_or_null("Hip/Thigh%s" % side) as Node2D
	var shin := get_node_or_null("Hip/Thigh%s/Knee%s/Shin%s" % [side, side, side]) as Node2D
	var hip_r := _hip.rotation if _hip else 0.0
	if thigh:
		## Cancel most of the hip tip so the thigh hangs toward the ground.
		thigh.rotation = -hip_r * 0.95 * bend
	if shin:
		## Fold the shin back along the ground. Kept under ~1.45 rad so the
		## sneaker stays the lowest point and the plant does not lift it.
		shin.rotation = 1.40 * bend


func _zero_leg(side: String) -> void:
	var thigh := get_node_or_null("Hip/Thigh%s" % side) as Node2D
	var shin := get_node_or_null("Hip/Thigh%s/Knee%s/Shin%s" % [side, side, side]) as Node2D
	if thigh:
		thigh.rotation = 0.0
	if shin:
		shin.rotation = 0.0


func _remaining_shin_sprite() -> Sprite2D:
	var near_gone := is_part_detached("leg_near")
	var far_gone := is_part_detached("leg_far")
	var shin: Node = null
	if near_gone and not far_gone:
		shin = get_node_or_null("Hip/ThighFar/KneeFar/ShinFar")
	elif far_gone and not near_gone:
		shin = get_node_or_null("Hip/ThighNear/KneeNear/ShinNear")
	else:
		## Intact death: plant the camera-side heel so the pivot does not jump.
		shin = get_node_or_null("Hip/ThighNear/KneeNear/ShinNear")
		if shin == null:
			shin = get_node_or_null("Hip/ThighFar/KneeFar/ShinFar")
	return _sprite_of(shin)


func _sprite_quad_points_local(spr: Sprite2D) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if spr == null or spr.texture == null:
		return out
	var sz := spr.texture.get_size()
	var local := Rect2(spr.offset, sz)
	if spr.centered:
		local.position = -sz * 0.5
	var xf := spr.global_transform
	var inv := global_transform.affine_inverse()
	for p in [
		local.position,
		local.position + Vector2(sz.x, 0.0),
		local.position + Vector2(0.0, sz.y),
		local.position + sz,
	]:
		out.append(inv * (xf * p))
	return out


func _sprite_lowest_local(spr: Sprite2D) -> Vector2:
	var opaque := _sprite_lowest_opaque_local(spr)
	if opaque.y > -9990.0:
		return opaque
	var best := Vector2(0.0, -9999.0)
	for p in _sprite_quad_points_local(spr):
		if p.y >= best.y:
			best = p
	return best


func _part_image(spr: Sprite2D) -> Image:
	if spr == null or spr.texture == null:
		return null
	var img: Image = spr.texture.get_image()
	if img != null:
		return img
	var path := str(spr.texture.resource_path)
	if path == "" or not FileAccess.file_exists(path):
		return null
	var loaded := Image.new()
	if loaded.load(path) != OK:
		return null
	return loaded


func _sprite_lowest_opaque_local(spr: Sprite2D) -> Vector2:
	## Pin the lowest *visible* texel, not a transparent quad corner.
	var img := _part_image(spr)
	if img == null:
		return Vector2(0.0, -9999.0)
	var xf := spr.global_transform
	var inv := global_transform.affine_inverse()
	var off := spr.offset
	if spr.centered:
		off = -img.get_size() * 0.5
	var best := Vector2(0.0, -9999.0)
	var found := false
	var step := 1
	if img.get_width() * img.get_height() > 2500:
		step = 2
	for y in range(0, img.get_height(), step):
		for x in range(0, img.get_width(), step):
			if img.get_pixel(x, y).a < 0.35:
				continue
			var lp: Vector2 = inv * (xf * (off + Vector2(x, y)))
			if not found or lp.y >= best.y:
				best = lp
				found = true
	return best if found else Vector2(0.0, -9999.0)


func _is_core_ground_sprite(spr: Sprite2D) -> bool:
	## Arms reaching to catch must not lift the rest of the body off the lane.
	var n: Node = spr
	while n != null and n != self:
		var nm := str(n.name)
		if (
			nm.begins_with("Arm")
			or nm.begins_with("Forearm")
			or nm.begins_with("Shoulder")
			or nm.begins_with("Elbow")
		):
			return false
		n = n.get_parent()
	return true


func _lowest_torso_head_y() -> float:
	var lowest := -9999.0
	var any := false
	for path in ["Hip/Torso", "Hip/Torso/Neck/Head"]:
		var spr := _sprite_of(get_node_or_null(path))
		if spr == null or spr.texture == null:
			continue
		if not _sprite_on_screen(spr):
			continue
		var p := _sprite_lowest_local(spr)
		if not any or p.y > lowest:
			lowest = p.y
			any = true
	return lowest if any else -9999.0


func _plant_pivoted_to_ground(u: float) -> void:
	## Orbit the remaining sole: each frame starts from standing hip so the
	## body does not glide. Pin the sneaker to (planted_x, 0). In the last
	## third of the clip, drop the chest/back onto the lane as well.
	if _hip == null:
		return
	_hip.position = Vector2(0.0, _stand_hip_y)
	var sole_spr := _remaining_shin_sprite()
	var sole := _sprite_lowest_local(sole_spr) if sole_spr else Vector2.ZERO
	if is_inf(_pivot_sole_x) or u <= 0.001:
		_pivot_sole_x = sole.x
	_hip.position.x += _pivot_sole_x - sole.x
	_hip.position.y -= sole.y
	if u >= 0.55:
		var hit := _lowest_torso_head_y()
		if hit < -0.2:
			var land := smoothstep(0.55, 1.0, u)
			_hip.position.y -= hit * land


func _pose_fall_body(u: float) -> void:
	## Arms flail forward and down to break the fall. They must not sweep
	## up over the head (that was arm rot ~π while the hip was already tipped).
	var torso := get_node_or_null("Hip/Torso") as Node2D
	var head := get_node_or_null("Hip/Torso/Neck/Head") as Node2D
	var near_arm := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear") as Node2D
	var far_arm := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar") as Node2D
	var near_fore := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear") as Node2D
	var far_fore := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar") as Node2D
	var reach := sin(u * PI)
	if torso:
		torso.rotation = lerpf(0.0, -0.10, u)
	if head:
		head.rotation = lerpf(0.02, -0.40, u)
	if near_arm:
		near_arm.rotation = lerpf(-0.20, -1.15, u) - 0.75 * reach
	if far_arm:
		far_arm.rotation = lerpf(-0.05, -1.05, u) - 0.65 * reach
	if near_fore:
		near_fore.rotation = lerpf(0.10, 1.05, u)
	if far_fore:
		far_fore.rotation = lerpf(0.12, 1.15, u)


func _reset_part_overlap() -> void:
	for spr in _all_sprites():
		if spr:
			spr.position = Vector2.ZERO


func _overlap_fall_joints() -> void:
	## Slide each sprite along its bone so the cut sits under the parent.
	## Joint node positions stay put (the gap test measures those).
	var tuck := {
		"Hip/Torso": Vector2(0.0, 3.0),
		"Hip/ThighNear": Vector2(0.0, -8.0),
		"Hip/ThighFar": Vector2(0.0, -8.0),
		"Hip/ThighNear/KneeNear/ShinNear": Vector2(0.0, -12.0),
		"Hip/ThighFar/KneeFar/ShinFar": Vector2(0.0, -12.0),
		"Hip/Torso/ShoulderNear/ArmNear": Vector2(0.0, -6.0),
		"Hip/Torso/ShoulderFar/ArmFar": Vector2(0.0, -6.0),
		"Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear": Vector2(0.0, -10.0),
		"Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar": Vector2(0.0, -10.0),
	}
	for path in tuck.keys():
		var spr := _sprite_of(get_node_or_null(str(path)))
		if spr:
			spr.position = tuck[path]


func _pose_death_body(u: float) -> void:
	## Arms stay along the torso so hanging hands cannot become the ground
	## contact and lift the back off the lane.
	var torso := get_node_or_null("Hip/Torso") as Node2D
	var head := get_node_or_null("Hip/Torso/Neck/Head") as Node2D
	var near_arm := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear") as Node2D
	var far_arm := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar") as Node2D
	var near_fore := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear") as Node2D
	var far_fore := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar") as Node2D
	if torso:
		torso.rotation = lerpf(0.0, 0.08, u)
	if head:
		head.rotation = lerpf(0.02, 0.28, u)
	if near_arm:
		near_arm.rotation = lerpf(-0.08, 0.45, u)
	if far_arm:
		far_arm.rotation = lerpf(0.06, 0.55, u)
	if near_fore:
		near_fore.rotation = lerpf(0.04, 0.12, u)
	if far_fore:
		far_fore.rotation = lerpf(0.04, 0.16, u)


func _pose_one_leg_body(u: float) -> void:
	var sway := sin(u * TAU)
	var torso := get_node_or_null("Hip/Torso") as Node2D
	var head := get_node_or_null("Hip/Torso/Neck/Head") as Node2D
	var near_arm := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear") as Node2D
	var far_arm := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar") as Node2D
	if torso:
		torso.rotation = -0.04 + 0.04 * sway
	if head:
		head.rotation = 0.06 - 0.08 * sway
	if near_arm:
		near_arm.rotation = -0.18 + 0.22 * sway
	if far_arm:
		far_arm.rotation = 0.12 - 0.20 * sway


func _pose_crawl_arms(u: float) -> void:
	## Commando crawl: chest on elbows, one forearm planted forward along
	## the grass (hand flat), the other bent under the chest pulling back.
	## w=1 plants the near arm; w=0 plants the far arm. Lerp so the six
	## sampled frames actually show the reach/pull, not two copied poses.
	## Arm world +Y = (-sin α, cos α); planted forearm wants α ≈ -π/2.
	const PLANT_ARM := -2.20
	const PLANT_FORE := -0.45
	const PULL_ARM := -0.50
	const PULL_FORE := 0.95
	## Bias toward the plant/pull extremes so sampled mid-frames are not
	## both-arms-hanging (that reads as a crouched runner).
	var s := sin(u * TAU)
	var w := 0.5 + 0.5 * signf(s) * pow(absf(s), 0.25)
	var near_arm := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear") as Node2D
	var far_arm := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar") as Node2D
	var near_fore := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear") as Node2D
	var far_fore := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar") as Node2D
	var head := get_node_or_null("Hip/Torso/Neck/Head") as Node2D
	var torso := get_node_or_null("Hip/Torso") as Node2D
	if torso:
		torso.rotation = lerpf(-0.08, -0.16, w)
	if head:
		head.rotation = lerpf(-0.58, -0.72, w)
	if near_arm:
		near_arm.rotation = lerpf(PULL_ARM, PLANT_ARM, w)
	if near_fore:
		near_fore.rotation = lerpf(PULL_FORE, PLANT_FORE, w)
	if far_arm:
		far_arm.rotation = lerpf(PLANT_ARM, PULL_ARM, w)
	if far_fore:
		far_fore.rotation = lerpf(PLANT_FORE, PULL_FORE, w)


func _pose_crawl_attack_arms(u: float) -> void:
	var jab := u
	var near_arm := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear") as Node2D
	var far_arm := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar") as Node2D
	var near_fore := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear") as Node2D
	var far_fore := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar") as Node2D
	var head := get_node_or_null("Hip/Torso/Neck/Head") as Node2D
	var torso := get_node_or_null("Hip/Torso") as Node2D
	if torso:
		torso.rotation = lerpf(-0.12, -0.22, jab)
	if head:
		head.rotation = lerpf(-0.62, -0.40, jab)
	if near_arm:
		near_arm.rotation = lerpf(-1.85, -2.35, jab)
	if far_arm:
		far_arm.rotation = lerpf(-0.70, -2.05, jab)
	if near_fore:
		near_fore.rotation = lerpf(-0.20, -0.50, jab)
	if far_fore:
		far_fore.rotation = lerpf(0.70, -0.30, jab)


func _pose_crawl_death_arms(u: float) -> void:
	var near_arm := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear") as Node2D
	var far_arm := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar") as Node2D
	var near_fore := get_node_or_null("Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear") as Node2D
	var far_fore := get_node_or_null("Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar") as Node2D
	var head := get_node_or_null("Hip/Torso/Neck/Head") as Node2D
	var torso := get_node_or_null("Hip/Torso") as Node2D
	if torso:
		torso.rotation = lerpf(-0.18, 0.08, u)
	if head:
		head.rotation = lerpf(-0.48, 0.30, u)
	if near_arm:
		near_arm.rotation = lerpf(-1.70, -0.80, u)
	if far_arm:
		far_arm.rotation = lerpf(-0.95, -2.10, u)
	if near_fore:
		near_fore.rotation = lerpf(0.85, 0.25, u)
	if far_fore:
		far_fore.rotation = lerpf(1.20, 0.40, u)


func _sprite_on_screen(spr: Sprite2D) -> bool:
	var n: Node = spr
	while n:
		if n is CanvasItem and not (n as CanvasItem).visible:
			return false
		n = n.get_parent()
	return true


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
		"leg_stun", "fall_down":
			return "fall_down"
		"one_leg":
			return "one_leg"
		"hit_recoil", "hit_body", "hit_head", "flinch":
			return "flinch"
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
	_knee_y = float(rest.get("knee", 16.0))
	_elbow_y = float(rest.get("elbow", 15.0))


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


func _plant_lowest_on_origin() -> void:
	## After a prone rotation, drop the hip so the body lies on the origin
	## (lane Y) instead of floating at standing-hip height. Skip hidden
	## legs so an invisible sneaker cannot shove the torso into the dirt.
	if _hip == null:
		return
	var keep_x := _hip.position.x
	_hip.position.y = _crawl_hip_y
	## Pin the hip stump / torso, not the reaching hands, so the jeans cap
	## sits on the grass while the chest stays propped on the elbows.
	var pin := _lowest_torso_head_y()
	var stump_n := _sprite_of(get_node_or_null("Hip/StumpNear"))
	var stump_f := _sprite_of(get_node_or_null("Hip/StumpFar"))
	for spr in [stump_n, stump_f]:
		if spr and _sprite_on_screen(spr):
			var sy := _sprite_lowest_local(spr).y
			if sy > pin:
				pin = sy
	if pin < -9000.0:
		pin = _lowest_local_y()
	_hip.position.y -= pin
	_hip.position.x = keep_x


func _lowest_local_y() -> float:
	var lowest := 0.0
	var any := false
	for spr in _all_sprites():
		if spr == null or spr.texture == null:
			continue
		if not _sprite_on_screen(spr):
			continue
		if spr.name.begins_with("Stump") and not (
			_clip == "crawl" or _clip == "crawl_attack" or _clip == "crawl_death"
		):
			continue
		var lp := _sprite_lowest_local(spr)
		if not any or lp.y > lowest:
			lowest = lp.y
			any = true
	return lowest if any else 0.0


func visible_aabb_local() -> Rect2:
	## Tight bounds of visible texels, plus a few pixels of grass under the
	## lowest contact so the ground line stays in frame.
	var minp := Vector2(9999.0, 9999.0)
	var maxp := Vector2(-9999.0, -9999.0)
	var any := false
	for spr in _all_sprites():
		if spr == null or spr.texture == null:
			continue
		if not _sprite_on_screen(spr):
			continue
		var box := _sprite_opaque_aabb_local(spr)
		if box.size.x <= 0.0 and box.size.y <= 0.0:
			for p in _sprite_quad_points_local(spr):
				if not any:
					minp = p
					maxp = p
					any = true
				else:
					minp.x = minf(minp.x, p.x)
					minp.y = minf(minp.y, p.y)
					maxp.x = maxf(maxp.x, p.x)
					maxp.y = maxf(maxp.y, p.y)
			continue
		if not any:
			minp = box.position
			maxp = box.end
			any = true
		else:
			minp.x = minf(minp.x, box.position.x)
			minp.y = minf(minp.y, box.position.y)
			maxp.x = maxf(maxp.x, box.end.x)
			maxp.y = maxf(maxp.y, box.end.y)
	if not any:
		return Rect2(Vector2(-10.0, -20.0), Vector2(20.0, 28.0))
	## Keep a strip of grass under the lowest visible pixel.
	maxp.y += 5.0
	minp.x -= 3.0
	maxp.x += 3.0
	minp.y -= 3.0
	return Rect2(minp, maxp - minp)


func _sprite_opaque_aabb_local(spr: Sprite2D) -> Rect2:
	var img := _part_image(spr)
	if img == null:
		return Rect2()
	var xf := spr.global_transform
	var inv := global_transform.affine_inverse()
	var off := spr.offset
	if spr.centered:
		off = -img.get_size() * 0.5
	var minp := Vector2(9999.0, 9999.0)
	var maxp := Vector2(-9999.0, -9999.0)
	var found := false
	var step := 1
	if img.get_width() * img.get_height() > 2500:
		step = 2
	for y in range(0, img.get_height(), step):
		for x in range(0, img.get_width(), step):
			if img.get_pixel(x, y).a < 0.35:
				continue
			var lp: Vector2 = inv * (xf * (off + Vector2(x, y)))
			if not found:
				minp = lp
				maxp = lp
				found = true
			else:
				minp.x = minf(minp.x, lp.x)
				minp.y = minf(minp.y, lp.y)
				maxp.x = maxf(maxp.x, lp.x)
				maxp.y = maxf(maxp.y, lp.y)
	if not found:
		return Rect2()
	return Rect2(minp, maxp - minp)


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


func _add_arm(torso: Node2D, side: String, z_upper: int, z_fore: int) -> void:
	var sh := Node2D.new()
	sh.name = "Shoulder" + side
	sh.position = _rest_xy(
		"shoulder_near" if side == "Near" else "shoulder_far",
		Vector2(-6.0 if side == "Near" else 2.0, -27.0)
	)
	var arm := Node2D.new()
	arm.name = "Arm" + side
	arm.rotation = 0.0
	var part := "arm_near" if side == "Near" else "arm_far"
	arm.add_child(_make_sprite(part, z_upper))
	var elbow := Node2D.new()
	elbow.name = "Elbow" + side
	elbow.position = Vector2(0.2 if side == "Near" else -0.2, _elbow_y)
	var fore := Node2D.new()
	fore.name = "Forearm" + side
	fore.rotation = 0.0
	var fpart := "forearm_near" if side == "Near" else "forearm_far"
	fore.add_child(_make_sprite(fpart, z_fore))
	elbow.add_child(fore)
	arm.add_child(elbow)
	sh.add_child(arm)
	torso.add_child(sh)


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
	thigh_far.position = _rest_xy("thigh_far", Vector2(-3.0, 0.0))
	thigh_far.rotation = 0.0
	thigh_far.add_child(_make_sprite("thigh_far", 0))
	var knee_far := Node2D.new()
	knee_far.name = "KneeFar"
	knee_far.position = Vector2(0.2, _knee_y)
	var shin_far := Node2D.new()
	shin_far.name = "ShinFar"
	shin_far.rotation = 0.0
	shin_far.add_child(_make_sprite("shin_far", 1))
	knee_far.add_child(shin_far)
	thigh_far.add_child(knee_far)
	_hip.add_child(thigh_far)

	var torso := Node2D.new()
	torso.name = "Torso"
	torso.rotation = 0.0
	torso.add_child(_make_sprite("torso", 3))
	_hip.add_child(torso)

	var neck := Node2D.new()
	neck.name = "Neck"
	neck.position = _rest_xy("neck", Vector2(1.2, -28.0))
	var head := Node2D.new()
	head.name = "Head"
	head.add_child(_make_sprite("head", 4))
	neck.add_child(head)
	torso.add_child(neck)

	_add_arm(torso, "Far", 2, 2)
	_add_arm(torso, "Near", 7, 8)

	var thigh_near := Node2D.new()
	thigh_near.name = "ThighNear"
	thigh_near.position = _rest_xy("thigh_near", Vector2(3.0, 0.0))
	thigh_near.rotation = 0.0
	thigh_near.add_child(_make_sprite("thigh_near", 5))
	var knee_near := Node2D.new()
	knee_near.name = "KneeNear"
	knee_near.position = Vector2(-0.2, _knee_y)
	var shin_near := Node2D.new()
	shin_near.name = "ShinNear"
	shin_near.rotation = 0.0
	shin_near.add_child(_make_sprite("shin_near", 6))
	knee_near.add_child(shin_near)
	thigh_near.add_child(knee_near)
	_hip.add_child(thigh_near)

	var stump_n := _make_sprite("stump_hip", 2)
	stump_n.name = "StumpNear"
	stump_n.position = Vector2(2.0, 0.5)
	stump_n.visible = false
	_hip.add_child(stump_n)
	var stump_f := _make_sprite("stump_hip", 1)
	stump_f.name = "StumpFar"
	stump_f.position = Vector2(-2.0, 0.5)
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
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	add_child(player)
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _anim_idle())
	lib.add_animation("walk", _anim_walk())
	lib.add_animation("attack", _anim_attack())
	lib.add_animation("flinch", _anim_flinch())
	lib.add_animation("death", _anim_death())
	lib.add_animation("fall_down", _anim_fall_down())
	lib.add_animation("one_leg", _anim_idle())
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
	## Rest pose matches the python blit — joints stay overlapped so the
	## figure reads as one drawing. Tiny breathe only.
	var a := Animation.new()
	a.length = 1.8
	a.loop_mode = Animation.LOOP_LINEAR
	var t := [0.0, 0.9, 1.8]
	var y := _stand_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(0, y + 0.3), Vector2(0, y)])
	_keys(a, "Hip:rotation", t, [0.0, 0.01, 0.0])
	_keys(a, "Hip/Torso:rotation", t, [0.0, -0.015, 0.0])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.0, -0.02, 0.0])
	_keys(a, "Hip/ThighNear:rotation", t, [0.02, 0.03, 0.02])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.0, 0.0, 0.0])
	_keys(a, "Hip/ThighFar:rotation", t, [-0.02, -0.03, -0.02])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.0, 0.0, 0.0])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.08, -0.12, -0.08])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear:rotation", t, [0.04, 0.06, 0.04])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.06, 0.10, 0.06])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar:rotation", t, [0.04, 0.05, 0.04])
	return a


func _anim_walk() -> Animation:
	## Slow shamble: small stride so knee overlap holds, opposite arm swing
	## from the shoulder (elbow stays nearly straight so the split doesn't
	## open), feet stay near the ground line, slight torso sway.
	var a := Animation.new()
	a.length = 1.12
	a.loop_mode = Animation.LOOP_LINEAR
	var t := [0.0, 0.28, 0.56, 0.84, 1.12]
	var y := _stand_hip_y
	_keys(a, "Hip:position", t, [
		Vector2(0, y), Vector2(0, y + 0.7), Vector2(0, y), Vector2(0, y + 0.7), Vector2(0, y)
	])
	_keys(a, "Hip:rotation", t, [0.175, 0.21, 0.175, 0.14, 0.175])
	_keys(a, "Hip/Torso:rotation", t, [-0.04, -0.07, -0.04, -0.01, -0.04])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.06, -0.10, 0.06, 0.12, 0.06])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.10, -0.16, 0.08, 0.14, -0.10])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.06, 0.14, 0.04, 0.02, 0.06])
	_keys(a, "Hip/ThighFar:rotation", t, [0.08, 0.14, -0.10, -0.16, 0.08])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.04, 0.02, 0.06, 0.14, 0.04])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.22, -0.40, -0.08, 0.04, -0.22])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear:rotation", t, [0.06, 0.10, 0.04, 0.04, 0.06])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.04, 0.14, -0.24, -0.38, 0.04])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar:rotation", t, [0.04, 0.04, 0.08, 0.10, 0.04])
	return a


func _anim_flinch() -> Animation:
	## Short hit recoil — keep joints overlapped, no limb hyperextension.
	var a := Animation.new()
	a.length = 0.28
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.08, 0.18, 0.28]
	var y := _stand_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(-3, y + 1.0), Vector2(-1, y), Vector2(0, y)])
	_keys(a, "Hip:rotation", t, [0.0, -0.08, -0.03, 0.0])
	_keys(a, "Hip/Torso:rotation", t, [0.0, -0.10, -0.04, 0.0])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.0, 0.12, 0.04, 0.0])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.08, -0.35, -0.18, -0.08])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.06, -0.22, -0.08, 0.06])
	_keys(a, "Hip/ThighNear:rotation", t, [0.02, 0.10, 0.04, 0.02])
	_keys(a, "Hip/ThighFar:rotation", t, [-0.02, -0.08, -0.04, -0.02])
	return a


func _anim_attack() -> Animation:
	var a := Animation.new()
	a.length = 0.42
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.10, 0.22, 0.42]
	var y := _stand_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(2, y), Vector2(4, y + 0.6), Vector2(0, y)])
	_keys(a, "Hip:rotation", t, [0.0, -0.06, -0.10, 0.0])
	_keys(a, "Hip/Torso:rotation", t, [0.0, -0.08, -0.12, 0.0])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.10, -0.85, -1.15, -0.10])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear:rotation", t, [0.04, 0.02, -0.04, 0.04])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [0.06, -0.20, -0.10, 0.06])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.0, -0.08, -0.04, 0.0])
	_keys(a, "Hip/ThighNear:rotation", t, [0.02, -0.08, -0.04, 0.02])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.0, 0.08, 0.04, 0.0])
	_keys(a, "Hip/ThighFar:rotation", t, [-0.02, 0.06, 0.02, -0.02])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.0, 0.04, 0.02, 0.0])
	return a


func _anim_fall_down() -> Animation:
	var a := Animation.new()
	a.length = 0.62
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.18, 0.38, 0.62]
	var y := _stand_hip_y
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(2, lerpf(y, c, 0.45)), Vector2(4, lerpf(y, c, 0.82)), Vector2(2, c)])
	_keys(a, "Hip:rotation", t, [-0.04, 0.55, 1.15, 1.57])
	_keys(a, "Hip/Torso:rotation", t, [-0.04, -0.02, 0.00, 0.00])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.02, -0.35, -0.70, -0.90])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.06, 0.2, 0.15, 0.05])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.10, 0.3, 0.2, 0.08])
	_keys(a, "Hip/ThighFar:rotation", t, [0.08, 0.22, 0.16, 0.06])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.06, 0.25, 0.16, 0.08])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.40, 0.8, 2.2, 3.14])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear:rotation", t, [0.18, 0.30, 0.45, 0.55])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [-0.28, 0.9, 2.3, 3.00])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar:rotation", t, [0.14, 0.28, 0.40, 0.50])
	return a


func _anim_crawl() -> Animation:
	## Belly on the lane, legs hidden, head toward +X. After hip ~90° CW,
	## arm rot ≈ π points the hanging arm toward the head (forward drag).
	## Opposite-phase reach / pull so both arms read as dragging the torso.
	var a := Animation.new()
	a.length = 1.28
	a.loop_mode = Animation.LOOP_LINEAR
	var t := [0.0, 0.32, 0.64, 0.96, 1.28]
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [
		Vector2(2, c), Vector2(6, c), Vector2(2, c), Vector2(-2, c), Vector2(2, c)
	])
	_keys(a, "Hip:rotation", t, [1.57, 1.54, 1.57, 1.60, 1.57])
	_keys(a, "Hip/Torso:rotation", t, [0.00, 0.04, 0.00, -0.04, 0.00])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [-0.62, -0.50, -0.62, -0.74, -0.62])
	## Stay near π so both arms stay on the grass reaching toward the head.
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [2.95, 2.78, 3.28, 3.42, 2.95])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear/ElbowNear/ForearmNear:rotation", t, [0.35, 0.18, 0.12, 0.28, 0.35])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [3.28, 3.42, 2.95, 2.78, 3.28])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar/ElbowFar/ForearmFar:rotation", t, [0.12, 0.28, 0.35, 0.18, 0.12])
	_keys(a, "Hip/ThighNear:rotation", t, [0.0, 0.0, 0.0, 0.0, 0.0])
	_keys(a, "Hip/ThighFar:rotation", t, [0.0, 0.0, 0.0, 0.0, 0.0])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.0, 0.0, 0.0, 0.0, 0.0])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.0, 0.0, 0.0, 0.0, 0.0])
	return a


func _anim_crawl_attack() -> Animation:
	var a := Animation.new()
	a.length = 0.50
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.16, 0.32, 0.50]
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [Vector2(2, c), Vector2(8, c), Vector2(12, c), Vector2(2, c)])
	_keys(a, "Hip:rotation", t, [1.57, 1.45, 1.38, 1.57])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [2.85, 3.30, 3.50, 2.85])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [3.05, 3.25, 3.40, 3.05])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [-0.72, -0.50, -0.62, -0.72])
	_keys(a, "Hip/Torso:rotation", t, [0.00, -0.06, -0.02, 0.00])
	return a


func _anim_death() -> Animation:
	var a := Animation.new()
	a.length = 0.78
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.22, 0.48, 0.78]
	var y := _stand_hip_y
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [Vector2(0, y), Vector2(-4, lerpf(y, c, 0.4)), Vector2(-8, lerpf(y, c, 0.75)), Vector2(-10, c)])
	_keys(a, "Hip:rotation", t, [-0.04, -0.55, -1.15, -1.48])
	_keys(a, "Hip/Torso:rotation", t, [-0.04, 0.06, 0.10, 0.06])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [0.02, 0.20, 0.35, 0.50])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [-0.40, 0.2, 0.7, 1.05])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [-0.28, 0.35, 0.8, 1.15])
	_keys(a, "Hip/ThighNear:rotation", t, [-0.06, 0.12, 0.25, 0.38])
	_keys(a, "Hip/ThighFar:rotation", t, [0.08, 0.20, 0.32, 0.42])
	_keys(a, "Hip/ThighNear/KneeNear/ShinNear:rotation", t, [0.10, 0.20, 0.14, 0.08])
	_keys(a, "Hip/ThighFar/KneeFar/ShinFar:rotation", t, [0.06, 0.16, 0.12, 0.08])
	return a


func _anim_crawl_death() -> Animation:
	## Flatten face-down from the crawl, arms splayed along the dirt.
	var a := Animation.new()
	a.length = 0.75
	a.loop_mode = Animation.LOOP_NONE
	var t := [0.0, 0.28, 0.75]
	var c := _crawl_hip_y
	_keys(a, "Hip:position", t, [Vector2(4, c), Vector2(2, c + 1.5), Vector2(0, c + 3.0)])
	_keys(a, "Hip:rotation", t, [1.57, 1.62, 1.66])
	_keys(a, "Hip/Torso:rotation", t, [0.00, 0.04, 0.08])
	_keys(a, "Hip/Torso/Neck/Head:rotation", t, [-0.72, -0.16, 0.35])
	_keys(a, "Hip/Torso/ShoulderNear/ArmNear:rotation", t, [2.85, 2.20, 1.45])
	_keys(a, "Hip/Torso/ShoulderFar/ArmFar:rotation", t, [3.20, 3.70, 4.20])
	return a
