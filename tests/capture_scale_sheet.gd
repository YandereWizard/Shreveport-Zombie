extends Node

## Renders a 2×2 Godot comparison sheet: every human rig + zombie archetype
## standing on the same world Y next to doors/props on every playable map.
## Camera zoom and reference spots are fixed so before/after matches.

var out_dir: String = "/opt/cursor/artifacts"
var out_name: String = "scale_sheet.png"
var metrics_name: String = "scale_metrics.json"

const SHEET_ZOOM := 1.72
## Same camera / foot-line on every map so before/after and cross-map
## comparison stay aligned. X stays on the defender porch (x ≥ 1044).
const MAPS := [
	{
		"id": "residential",
		"cam": Vector2(1164.0, 228.0),
		"y": 252.0,
		"x0": 1054.0,
		"gap": 34.0,
		"caption": "RESIDENTIAL  •  boarded windows + illustrated wall",
	},
	{
		"id": "farm",
		"cam": Vector2(1164.0, 228.0),
		"y": 252.0,
		"x0": 1054.0,
		"gap": 34.0,
		"caption": "FARM  •  porch door + hay / crates",
	},
	{
		"id": "casino",
		"cam": Vector2(1164.0, 228.0),
		"y": 252.0,
		"x0": 1054.0,
		"gap": 34.0,
		"caption": "CASINO  •  entrance + terrace lamps / tables",
	},
	{
		"id": "commercial",
		"cam": Vector2(1164.0, 228.0),
		"y": 252.0,
		"x0": 1054.0,
		"gap": 34.0,
		"caption": "COMMERCIAL  •  storefront + dual barricades",
	},
]

const LINEUP := [
	{"kind": "player", "id": "convict", "label": "CALEB"},
	{"kind": "npc", "id": "dee", "label": "DEE"},
	{"kind": "npc", "id": "roland", "label": "ROLAND"},
	{"kind": "zombie", "id": "standard", "label": "STD"},
	{"kind": "zombie", "id": "hoodie_skinny", "label": "HOODIE"},
	{"kind": "zombie", "id": "heavy", "label": "HEAVY"},
	{"kind": "zombie", "id": "riot_police", "label": "RIOT"},
	{"kind": "zombie", "id": "armored", "label": "ARMR"},
]


func run(args: PackedStringArray) -> void:
	out_dir = _arg(args, "--out", out_dir)
	out_name = _arg(args, "--name", out_name)
	metrics_name = _arg(args, "--metrics", metrics_name)
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.test_mode = true
	var panels: Array = []
	var metrics := {
		"zoom": SHEET_ZOOM,
		"maps": {},
		"identity": {},
		"actors": {},
	}
	for spec in MAPS:
		var row: Dictionary = await _capture_map(spec)
		panels.append(row.get("image"))
		metrics["maps"][str(spec["id"])] = row.get("metrics")
	var sheet := _stitch_2x2(panels)
	if sheet:
		var dest := out_dir.path_join(out_name)
		sheet.save_png(dest)
		print("SCALE_SHEET ", dest, " ", sheet.get_width(), "x", sheet.get_height())
	var ident: Dictionary = metrics["identity"]
	ident["player_standing_px"] = SurvivorAnimationLibrary.standing_height_px("convict")
	ident["zombie_target_px"] = ZombieAnimationLibrary.TARGET_STANDING_PX
	ident["human_target_px"] = SurvivorRoster.TARGET_STANDING_PX
	for zid in ["standard", "hoodie_skinny", "heavy", "riot_police", "armored", "armed", "skinny"]:
		ident["zombie_%s_px" % zid] = ZombieAnimationLibrary.standing_height_px(zid)
		ident["zombie_%s_world_scale" % zid] = ZombieAnimationLibrary.world_scale_for(zid)
	for hid in ["convict", "survivor_1", "rescued_dee", "rescued_roland"]:
		ident["human_%s_px" % hid] = SurvivorAnimationLibrary.standing_height_px(hid)
		ident["human_%s_world_scale" % hid] = SurvivorAnimationLibrary.world_scale_for(hid)
	ident["door_farm_px"] = ModelScale.FARM_DOOR_HEIGHT_PX
	ident["door_ratio_identity"] = ident["player_standing_px"] / ModelScale.FARM_DOOR_HEIGHT_PX
	var mpath := out_dir.path_join(metrics_name)
	var f := FileAccess.open(mpath, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(metrics, "\t"))
		f.close()
		print("SCALE_METRICS ", mpath)
	get_tree().quit(0)


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback


func _capture_map(spec: Dictionary) -> Dictionary:
	GameState.reset_run_economy()
	GameState.test_mode = true
	GameState.location_id = str(spec["id"])
	GameState.night_index = 3
	GameState.ensure_player(1, "convict")
	var night: Node = load("res://scenes/world/night_defense.tscn").instantiate()
	add_child(night)
	await get_tree().process_frame
	await get_tree().process_frame
	_hide_chrome(night)
	var waves: Node = night.get_node_or_null("WaveDirector")
	if waves:
		waves.set_process(false)
		waves.set_physics_process(false)
	var cam: Camera2D = night.get_node_or_null("Camera2D")
	if cam:
		cam.set_process(false)
		cam.position = spec["cam"]
		cam.zoom = Vector2(SHEET_ZOOM, SHEET_ZOOM)
		cam.enabled = true
		cam.make_current()
	var actors: Array = []
	var x := float(spec["x0"])
	var y := float(spec["y"])
	var gap := float(spec["gap"])
	var player: Node = null
	for n in night.get_tree().get_nodes_in_group("players"):
		player = n
		break
	for i in range(LINEUP.size()):
		var rec: Dictionary = LINEUP[i]
		var node: Node2D = null
		var kind := str(rec["kind"])
		if kind == "player" and player:
			node = player
			player.character_id = str(rec["id"])
			if player.has_method("_setup_animation"):
				player._setup_animation()
		elif kind == "npc":
			node = _spawn_npc(night, str(rec["id"]))
		else:
			node = night.spawn_test_zombie(str(rec["id"]), 1) if night.has_method("spawn_test_zombie") else null
		if node == null:
			continue
		node.global_position = Vector2(x + gap * float(i), y)
		if "velocity" in node:
			node.velocity = Vector2.ZERO
		if "attacking_players" in node:
			node.attacking_players = false
		_pose_idle_left(node)
		_hide_actor_chrome(node)
		if node.has_method("_sync_perspective"):
			node._last_persp = -1.0
			node._sync_perspective()
		if node.has_method("_apply_archetype_visual"):
			node._apply_archetype_visual()
		if node.has_method("_update_anim"):
			node._update_anim(0.016)
		if node.has_method("_refresh_ground_shadow"):
			node._refresh_ground_shadow()
		node.set_physics_process(false)
		node.set_process(false)
		actors.append({"rec": rec, "node": node})
	await get_tree().process_frame
	await get_tree().process_frame
	var overlay := _build_overlay(night, spec, actors, cam)
	await get_tree().process_frame
	await get_tree().create_timer(0.12).timeout
	var img: Image = get_viewport().get_texture().get_image()
	var map_metrics := _metrics_for_actors(str(spec["id"]), y, actors)
	if overlay:
		overlay.queue_free()
	night.queue_free()
	await get_tree().process_frame
	return {"image": img, "metrics": map_metrics}


func _spawn_npc(night: Node, survivor_id: String) -> Node2D:
	var scn: PackedScene = load("res://scenes/entities/survivor_npc.tscn")
	if scn == null:
		return null
	var n: Node2D = scn.instantiate()
	n.name = "ScaleNpc_%s" % survivor_id
	n.set("survivor_id", survivor_id)
	n.set("post_id", "front")
	night.add_child(n)
	n.set_physics_process(false)
	n.set_process(false)
	return n


func _pose_idle_left(node: Node) -> void:
	if "facing" in node:
		node.facing = -1.0
	if "aim_angle" in node:
		node.aim_angle = PI
	var sm: Object = node.get("anim_sm")
	if sm:
		if sm.has_method("set_facing_x"):
			sm.set_facing_x(-1.0)
		if sm.has_method("set_moving"):
			sm.set_moving(false)
		if sm.has_method("set_running"):
			sm.set_running(false)
		if sm.has_method("tick"):
			sm.tick(0.0)
	var spr: AnimatedSprite2D = node.get_node_or_null("Sprite")
	if spr and spr.sprite_frames:
		var idle := "idle"
		if spr.sprite_frames.has_animation(idle):
			spr.animation = idle
			spr.frame = 0
			spr.stop()
		spr.flip_h = false


func _hide_actor_chrome(node: Node) -> void:
	for name in ["NameLabel", "HpBar", "HpBarBg"]:
		var c: CanvasItem = node.get_node_or_null(name)
		if c:
			c.visible = false
	if "name_label" in node and node.name_label:
		node.name_label.visible = false
	if "hp_bar" in node and node.hp_bar:
		node.hp_bar.visible = false
	if "hp_bar_bg" in node and node.hp_bar_bg:
		node.hp_bar_bg.visible = false


func _hide_chrome(night: Node) -> void:
	for path in ["HUD", "PauseMenu", "TrapGrid"]:
		var n: Node = night.get_node_or_null(path)
		if n:
			n.visible = false
	for n in night.find_children("*", "", true, false):
		var nm := str(n.name)
		if nm.begins_with("Trap") or nm == "HUD" or nm == "PauseMenu":
			if "visible" in n:
				n.visible = false
	var world: Node = night.get_node_or_null("World")
	if world:
		for c in world.get_children():
			if c is Label:
				c.visible = false
		var bar: Node = world.get_node_or_null("Barricade_front")
		if bar:
			var lab: Node = bar.get_node_or_null("Label")
			if lab:
				lab.visible = false
			for i in range(6):
				var sec: Node = bar.get_node_or_null("Section%d" % i)
				if sec:
					var sl: Node = sec.get_node_or_null("Label")
					if sl:
						sl.visible = false
		for bname in ["Barricade_front", "Barricade_alley"]:
			var bar_n: Node = world.get_node_or_null(bname)
			if bar_n == null:
				continue
			for labn in bar_n.find_children("*", "Label", true, false):
				labn.visible = false


func _build_overlay(night: Node, spec: Dictionary, actors: Array, cam: Camera2D) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "ScaleOverlay"
	layer.layer = 90
	night.add_child(layer)
	var title := Label.new()
	title.text = "%s    zoom=%.2f    y=%.0f" % [str(spec["caption"]), SHEET_ZOOM, float(spec["y"])]
	title.position = Vector2(16, 10)
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.96, 0.88, 0.58))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	title.add_theme_constant_override("outline_size", 8)
	layer.add_child(title)
	var env := Label.new()
	env.text = _env_caption(str(spec["id"]))
	env.position = Vector2(16, 34)
	env.add_theme_font_size_override("font_size", 14)
	env.add_theme_color_override("font_color", Color(0.82, 0.9, 0.78))
	env.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	env.add_theme_constant_override("outline_size", 6)
	layer.add_child(env)
	for a in actors:
		var node: Node2D = a["node"]
		var rec: Dictionary = a["rec"]
		var sz := _rendered_opaque_size(node)
		var ident := _identity_height(node, rec)
		var persp := PerspectiveScale.at_y(node.global_position.y)
		var text := "%s  %d×%d px  (ident %.0f  p=%.2f)" % [
			str(rec["label"]),
			int(round(sz.y)),
			int(round(sz.x)),
			ident,
			persp,
		]
		var lab := Label.new()
		var screen := _world_to_screen(cam, node.global_position + Vector2(0.0, 10.0))
		lab.text = text
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.position = screen + Vector2(-70.0, 4.0)
		lab.add_theme_font_size_override("font_size", 11)
		lab.add_theme_color_override("font_color", Color(1, 0.95, 0.75))
		lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		lab.add_theme_constant_override("outline_size", 6)
		layer.add_child(lab)
		var tick := ColorRect.new()
		tick.size = Vector2(2.0, maxf(sz.y, 8.0))
		var head := _world_to_screen(cam, node.global_position + Vector2(-18.0, -sz.y))
		tick.position = head
		tick.color = Color(1.0, 0.82, 0.28, 0.85)
		layer.add_child(tick)
	_add_env_rulers(layer, cam, str(spec["id"]))
	return layer


func _env_caption(loc: String) -> String:
	return "door/opening %.0f px   barricade shoot-over %.0f px   body-width %.0f px" % [
		ModelScale.door_height_px(loc),
		ModelScale.BARRICADE_SHOOT_OVER_PX,
		BarricadeSystem.BODY_WIDTH_PX,
	]


func _add_env_rulers(layer: CanvasLayer, cam: Camera2D, loc: String) -> void:
	var door_h := ModelScale.door_height_px(loc)
	var door_pos := ModelScale.door_threshold(loc)
	var foot := _world_to_screen(cam, door_pos)
	var top := _world_to_screen(cam, door_pos + Vector2(0.0, -door_h))
	var bar := ColorRect.new()
	bar.color = Color(0.35, 0.85, 1.0, 0.9)
	bar.size = Vector2(4.0, maxf(8.0, foot.y - top.y))
	bar.position = Vector2(foot.x + 8.0, top.y)
	layer.add_child(bar)
	var lab := Label.new()
	lab.text = "DOOR %.0f px" % door_h
	lab.position = Vector2(foot.x + 14.0, top.y)
	lab.add_theme_font_size_override("font_size", 12)
	lab.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0))
	lab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	lab.add_theme_constant_override("outline_size", 6)
	layer.add_child(lab)
	var shoot := BarricadeSystem.BARRICADE_MIDDLE_PROP_HEIGHT
	var bx := Vector2(BarricadeSystem.BARRICADE_X - 8.0, door_pos.y)
	var bfoot := _world_to_screen(cam, bx)
	var btop := _world_to_screen(cam, bx + Vector2(0.0, -shoot))
	var bbar := ColorRect.new()
	bbar.color = Color(1.0, 0.55, 0.28, 0.9)
	bbar.size = Vector2(4.0, maxf(8.0, bfoot.y - btop.y))
	bbar.position = Vector2(bfoot.x, btop.y)
	layer.add_child(bbar)
	var blab := Label.new()
	blab.text = "WALL %.0f px" % shoot
	blab.position = Vector2(bfoot.x - 78.0, btop.y - 4.0)
	blab.add_theme_font_size_override("font_size", 12)
	blab.add_theme_color_override("font_color", Color(1.0, 0.7, 0.42))
	blab.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	blab.add_theme_constant_override("outline_size", 6)
	layer.add_child(blab)


func _world_to_screen(cam: Camera2D, world: Vector2) -> Vector2:
	if cam == null:
		return world
	var vp := cam.get_viewport_rect().size
	return (world - cam.global_position) * cam.zoom + vp * 0.5


func _identity_height(node: Node, rec: Dictionary) -> float:
	var kind := str(rec["kind"])
	if kind == "zombie" and node.has_method("rendered_standing_height"):
		return float(node.rendered_standing_height())
	if kind == "zombie":
		return ZombieAnimationLibrary.standing_height_px(str(rec["id"]))
	var cid := "convict"
	if kind == "npc":
		cid = SurvivorRoster.variant_for(str(rec["id"]))
	elif kind == "player":
		cid = SurvivorRoster.resolve_id(str(rec["id"]))
	return SurvivorAnimationLibrary.standing_height_px(cid)


func _rendered_opaque_size(node: Node) -> Vector2:
	var spr: AnimatedSprite2D = node.get_node_or_null("Sprite")
	if spr == null:
		return Vector2.ZERO
	var tex: Texture2D = null
	if spr.sprite_frames and spr.sprite_frames.has_animation(spr.animation):
		tex = spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	if tex == null:
		return Vector2.ZERO
	var img: Image = tex.get_image()
	if img == null:
		return Vector2(float(tex.get_width()) * spr.scale.x, float(tex.get_height()) * spr.scale.y)
	var w := img.get_width()
	var h := img.get_height()
	var minx := w
	var miny := h
	var maxx := -1
	var maxy := -1
	for yy in range(h):
		for xx in range(w):
			if img.get_pixel(xx, yy).a >= 0.12:
				if xx < minx:
					minx = xx
				if yy < miny:
					miny = yy
				if xx > maxx:
					maxx = xx
				if yy > maxy:
					maxy = yy
	if maxx < 0:
		return Vector2.ZERO
	return Vector2(float(maxx - minx + 1) * absf(spr.scale.x), float(maxy - miny + 1) * absf(spr.scale.y))


func _metrics_for_actors(loc: String, y: float, actors: Array) -> Dictionary:
	var out := {
		"location": loc,
		"y": y,
		"perspective": PerspectiveScale.at_y(y),
		"actors": [],
	}
	for a in actors:
		var node: Node2D = a["node"]
		var rec: Dictionary = a["rec"]
		var sz := _rendered_opaque_size(node)
		var ident := _identity_height(node, rec)
		var ws := 1.0
		if node.has_method("world_scale"):
			ws = float(node.world_scale())
		out["actors"].append({
			"id": rec["id"],
			"kind": rec["kind"],
			"label": rec["label"],
			"world_h": sz.y,
			"world_w": sz.x,
			"identity_h": ident,
			"world_scale": ws,
			"pos": [node.global_position.x, node.global_position.y],
		})
	return out


func _stitch_2x2(panels: Array) -> Image:
	var valid: Array = []
	for p in panels:
		if p is Image:
			valid.append(p)
	if valid.is_empty():
		return null
	var w: int = (valid[0] as Image).get_width()
	var h: int = (valid[0] as Image).get_height()
	var sheet := Image.create(w * 2, h * 2, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.04, 0.03, 0.03, 1))
	var origins := [Vector2i(0, 0), Vector2i(w, 0), Vector2i(0, h), Vector2i(w, h)]
	for i in range(mini(valid.size(), 4)):
		var im: Image = valid[i]
		if im.get_format() != Image.FORMAT_RGBA8:
			im.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(im, Rect2i(0, 0, im.get_width(), im.get_height()), origins[i])
	return sheet
