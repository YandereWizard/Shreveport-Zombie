extends Node2D

@export var barricade_id: String = "front"
@export var lane: int = 0
@export var line_top: float = BarricadeSystem.PLAYABLE_TOP
@export var section_h: float = BarricadeSystem.SECTION_HEIGHT
@export var kit_id: String = ""
@export var approach_dir: float = 1.0
@export var location_id: String = ""

## Stack height above the local ground = hip of a survivor at that depth.
const SIDE_HIP_FRAC := 0.50
## Bag width vs that hip height. Wide and flat, not a tall loaf.
const SIDE_BAG_W_FRAC := 1.02
## Extra width so neighboring level bags overlap and grass does not show in the step.
const SIDE_BAG_X_MUL := 1.70
const SAND_BAG_PATHS: Array[String] = [
	"res://assets/sprites/barricade/sandbag_0.png",
	"res://assets/sprites/barricade/sandbag_1.png",
	"res://assets/sprites/barricade/sandbag_2.png",
	"res://assets/sprites/barricade/sandbag_3.png",
	"res://assets/sprites/barricade/sandbag_4.png",
	"res://assets/sprites/barricade/sandbag_5.png",
]

var visual: String = "intact"
var pct: float = 100.0
var gap_index: int = -1
var section_stages: Array = [1, 1, 1, 1, 1, 1]

static var _opaque_cache: Dictionary = {}

const BOX_COLORS := {
	"intact": Color(0.42, 0.30, 0.18, 0.96),
	"minor": Color(0.38, 0.24, 0.12, 0.92),
	"significant": Color(0.34, 0.18, 0.10, 0.84),
	"near_collapse": Color(0.30, 0.12, 0.08, 0.72),
	"destroyed": Color(0.10, 0.07, 0.05, 0.28),
}


func _ready() -> void:
	add_to_group("barricades")
	set_meta("barricade_id", barricade_id)
	_ensure_sections()
	GameState.barricade_changed.connect(_on_changed)
	GameState.snapshot_applied.connect(_refresh_from_state)
	_refresh_from_state()


func _kit() -> BarricadeKit:
	if kit_id != "" and Catalog:
		var named: BarricadeKit = Catalog.get_barricade_kit(kit_id)
		if named:
			return named
	return BarricadeSystem.kit_for()


func damage_stage_for_ratio(ratio: float) -> int:
	return BarricadeSystem.damage_stage_for_ratio(ratio)


func section_stage(index: int) -> int:
	if index >= 0 and index < section_stages.size():
		return int(section_stages[index])
	return BarricadeSystem.section_stage_from_hp(GameState.barricade_section_hp(barricade_id, index))


func _ensure_sections() -> void:
	for i in range(BarricadeSystem.SECTION_COUNT):
		var name_i := "Section%d" % i
		var holder: Node2D = get_node_or_null(name_i)
		if holder == null:
			holder = Node2D.new()
			holder.name = name_i
			var box := ColorRect.new()
			box.name = "Box"
			box.color = BOX_COLORS["intact"]
			box.visible = false
			holder.add_child(box)
			var spr := Sprite2D.new()
			spr.name = "Sprite"
			spr.centered = true
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			spr.z_index = 0
			holder.add_child(spr)
			var lab := Label.new()
			lab.name = "Label"
			lab.position = Vector2(-28, -8)
			lab.z_index = 2
			lab.add_theme_font_size_override("font_size", 11)
			lab.add_theme_color_override("font_color", Color(0.92, 0.82, 0.55))
			lab.visible = false
			holder.add_child(lab)
			var body := StaticBody2D.new()
			body.name = "Body"
			body.collision_layer = 8
			body.collision_mask = 0
			var sh := CollisionShape2D.new()
			sh.name = "Shape"
			sh.shape = RectangleShape2D.new()
			body.add_child(sh)
			holder.add_child(body)
			add_child(holder)
		_layout_section(holder, i)
		DepthSort.apply(holder, -1)


func _layout_section(holder: Node2D, index: int) -> void:
	var bh := BarricadeSystem.section_band_height(index, section_h)
	var stagger := BarricadeSystem.section_stagger_x(index, _kit())
	if _uses_side_stack():
		var loc := PerspectiveScale.current_location(location_id)
		stagger = loc.side_lane_offset(index) if loc else 0.0
		holder.z_as_relative = false
	holder.position = Vector2(stagger, BarricadeSystem.section_local_y(index, line_top, section_h))
	var box: ColorRect = holder.get_node_or_null("Box")
	if box:
		box.size = Vector2(BarricadeSystem.SECTION_WIDTH, bh - 4.0)
		box.position = Vector2(-BarricadeSystem.SECTION_WIDTH * 0.5, -(bh - 4.0) * 0.5)
	var body: StaticBody2D = holder.get_node_or_null("Body")
	if body:
		for c in body.get_children():
			if c is CollisionShape2D and c.shape is RectangleShape2D:
				(c.shape as RectangleShape2D).size = Vector2(BarricadeSystem.SECTION_WIDTH, maxf(8.0, bh - 4.0))


func _on_changed(id: String, _hp: float, p: float, vis: String) -> void:
	if id != barricade_id:
		return
	pct = p
	visual = vis
	_apply_sections()


func _refresh_from_state() -> void:
	pct = GameState.barricade_pct(barricade_id)
	visual = GameState.barricade_visual(barricade_id)
	_apply_sections()


func _apply_sections() -> void:
	gap_index = GameState.barricade_gap_index(barricade_id)
	if section_stages.size() != BarricadeSystem.SECTION_COUNT:
		section_stages.resize(BarricadeSystem.SECTION_COUNT)
	for i in range(BarricadeSystem.SECTION_COUNT):
		var holder := get_node_or_null("Section%d" % i)
		if holder == null:
			continue
		var hp := GameState.barricade_section_hp(barricade_id, i)
		var ratio := hp / BarricadeSystem.SECTION_MAX_HP
		var stage := BarricadeSystem.damage_stage_for_ratio(ratio)
		section_stages[i] = stage
		var spct := 100.0 * ratio
		var vis := CombatResolver.visual_barricade_state(spct)
		var box: ColorRect = holder.get_node_or_null("Box")
		var spr: Sprite2D = holder.get_node_or_null("Sprite")
		var lab: Label = holder.get_node_or_null("Label")
		var body: StaticBody2D = holder.get_node_or_null("Body")
		_layout_section(holder, i)
		DepthSort.apply(holder, -1)
		_apply_section_sprite(spr, i, stage)
		if not _uses_side_stack():
			_apply_kit_hooks(holder, i, stage)
		elif spr:
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var prev_hp := float(holder.get_meta("section_hp", hp))
		if hp < prev_hp - 0.01 and stage > 0:
			BarricadeHooks.trigger_hit(holder, stage)
		holder.set_meta("section_hp", hp)
		if box:
			box.color = BOX_COLORS.get(vis, BOX_COLORS["intact"])
			box.visible = not _uses_side_stack() and (spr == null or spr.texture == null)
			if box.visible:
				var bh := BarricadeSystem.section_band_height(i, section_h)
				box.size.y = 8.0 if vis == "destroyed" else bh - 4.0
				box.position.y = -box.size.y * 0.5
				box.modulate.a = 0.35 if vis == "destroyed" else 1.0
		if lab:
			lab.visible = false
			lab.text = "%s%d %d%%" % [barricade_id.substr(0, 1).to_upper(), i + 1, int(round(spct))]
			if i == gap_index:
				lab.text = "GAP"
				lab.add_theme_color_override("font_color", Color(0.95, 0.35, 0.2))
			else:
				lab.add_theme_color_override("font_color", Color(0.92, 0.82, 0.55))
		if body:
			var destroyed := stage <= 0 or vis == "destroyed"
			body.collision_layer = 0 if destroyed else 8
			for c in body.get_children():
				if c is CollisionShape2D:
					c.disabled = destroyed


func _uses_side_stack() -> bool:
	var id := location_id
	if id == "" and GameState:
		id = str(GameState.location_id)
	return PerspectiveScale.barrier_side_view(id)


func _apply_section_sprite(spr: Sprite2D, index: int, stage: int) -> void:
	if spr == null:
		return
	if _uses_side_stack():
		if spr:
			spr.visible = false
		if index == 0:
			_apply_continuous_wall()
		return
	var kit := _kit()
	var path := BarricadeSystem.section_sprite_path(index, stage, kit)
	var tex: Texture2D = load(path) as Texture2D
	spr.texture = tex
	spr.visible = tex != null
	if tex == null:
		return
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	if tw < 1.0 or th < 1.0:
		return
	if kit and kit.per_bay_layout:
		_apply_per_bay_sprite(spr, index, stage, kit, tex, tw, th)
		return
	spr.region_enabled = false
	## Full-canvas masked bays share one wall transform so intact segments
	## composite as a single unbroken illustration.
	var line_span := section_h * float(BarricadeSystem.SECTION_COUNT)
	var wall_center_y := line_top + line_span * 0.5
	var s0 := line_span / th
	s0 *= PerspectiveScale.at_y(wall_center_y)
	var barrier_mul := PerspectiveScale.barrier_mul()
	var s := s0 * barrier_mul
	var dir := approach_dir if absf(approach_dir) > 0.01 else 1.0
	spr.scale = Vector2(-s if dir < 0.0 else s, s)
	spr.position.x = BarricadeSystem.front_offset_x(tw, s, kit, dir)
	var holder := spr.get_parent() as Node2D
	## Masked bays share one transform. Grow uniformly around the original
	## south edge so the receding palisade stays a single wall (Airline
	## identity when mul == 1).
	var center_y := wall_center_y
	if absf(barrier_mul - 1.0) > 0.001:
		var south_at_1 := wall_center_y + th * 0.5 * s0
		center_y = south_at_1 - th * 0.5 * s
	spr.position.y = center_y - holder.position.y if holder else 0.0
	spr.z_index = -1 if stage <= 0 else 0
	spr.modulate = Color(1, 1, 1, 1)
	if index == 0:
		_ensure_ground_shadow()


func _wall_stage() -> int:
	var worst := 1
	for s in section_stages:
		var st := int(s)
		if st < worst:
			worst = st
	return worst


func side_stack_ground_y(index: int) -> float:
	return BarricadeSystem.section_center_y(index, line_top, section_h)


func side_stack_height(index: int) -> float:
	return _survivor_standing(side_stack_ground_y(index)) * SIDE_HIP_FRAC * PerspectiveScale.barrier_mul(location_id)


func _survivor_standing(y: float) -> float:
	var loc := PerspectiveScale.current_location(location_id)
	var char_s := loc.character_scale if loc else 1.0
	var surv := loc.actor_scale_mul("survivor") if loc else 1.0
	return ModelScale.HUMAN_STANDING_PX * char_s * PerspectiveScale.at_y(y) * surv


func _apply_continuous_wall() -> void:
	## Hip-high sandbag wall on a diagonal. Two brick courses of pillow bags
	## follow the ground line, overlapping so the top edge is one slope.
	## Crisp Polygon2D fills — no filtered texture.
	var old: Node = get_node_or_null("WallSprite")
	if old:
		old.visible = false
	var root: Node2D = get_node_or_null("SideWall") as Node2D
	if root == null:
		root = Node2D.new()
		root.name = "SideWall"
		root.z_as_relative = false
		root.z_index = 0
		add_child(root)
	for c in root.get_children():
		c.free()
	_draw_sandbag_courses(root, _wall_stage())


func _draw_sandbag_courses(root: Node2D, stage: int) -> void:
	## Level painted bags on the old diagonal. Two courses, no shear.
	var n := BarricadeSystem.SECTION_COUNT
	var draw_top := stage > 0 and stage != 3
	for i in range(n):
		if stage <= 0 and i % 2 == 1:
			continue
		var rows := 2
		if not draw_top or (stage == 2 and i % 3 == 1):
			rows = 1
		_place_level_stack(root, i, rows)
	if stage == 3:
		_place_level_bag(root, n - 1, 0, 5, 0.42, side_bag_width(n - 1) * 0.55)


func _sand_texture(index: int) -> Texture2D:
	return load(SAND_BAG_PATHS[posmod(index, SAND_BAG_PATHS.size())]) as Texture2D


func _place_level_stack(root: Node2D, index: int, rows: int) -> void:
	var ground := side_stack_ground_y(index)
	var course := side_stack_height(index) * 0.5
	var face := _side_face_local(index)
	var z := int(round(ground)) + 8
	var tex0 := _sand_texture(index)
	var s0 := course / maxf(1.0, tex0.get_height())
	var vis_w := tex0.get_width() * s0 * SIDE_BAG_X_MUL
	_add_poly(root, _contact_shadow(face, ground, vis_w), Color(0.10, 0.12, 0.05, 1.0), z - 1, "SandShadow%d" % index)
	for row in range(rows):
		var slide := vis_w * 0.08 if row == 1 else 0.0
		_place_level_bag(root, index, row, index + row * 3, 1.0, slide)


func _place_level_bag(root: Node2D, index: int, row: int, tex_i: int, height_mul: float, slide: float) -> void:
	var tex := _sand_texture(tex_i)
	var ground := side_stack_ground_y(index)
	var course := side_stack_height(index) * 0.5 * height_mul
	var s := course / maxf(1.0, tex.get_height())
	var vis_w := tex.get_width() * s * SIDE_BAG_X_MUL
	var spr := Sprite2D.new()
	spr.name = "SandBag%d_%d" % [index, row]
	spr.texture = tex
	spr.centered = true
	spr.rotation = 0.0
	spr.flip_h = posmod(index + row, 2) == 1
	spr.scale = Vector2(s * SIDE_BAG_X_MUL, s)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var y := ground - course * 0.5
	if row > 0:
		## Crown stays on the hip line. The top bag hangs into the course below.
		var hip := side_stack_height(index)
		var overlap := course * 0.22
		var top := ground - hip
		var bottom := ground - hip * 0.5 + overlap
		y = (top + bottom) * 0.5
	spr.position = Vector2(_side_face_local(index) + slide + vis_w * 0.5, y)
	spr.z_as_relative = false
	spr.z_index = int(round(ground)) + 8
	root.add_child(spr)


func _contact_shadow(face: float, ground: float, bag_w: float) -> PackedVector2Array:
	var y := ground - 3.0
	var inset := bag_w * 0.30
	return PackedVector2Array([
		Vector2(face + inset, y), Vector2(face + bag_w - inset, y),
		Vector2(face + bag_w - inset, y + 3.0), Vector2(face + inset, y + 3.0),
	])


func _wall_span() -> Vector2:
	## Local X from the far collision face to the near bags' right edge.
	var n := BarricadeSystem.SECTION_COUNT
	var reach := side_bag_width(n - 1) * 0.92
	return Vector2(_side_face_local(0), _side_face_local(n - 1) + reach)


func _ground_at_local_x(x: float) -> float:
	var n := BarricadeSystem.SECTION_COUNT
	var loc := PerspectiveScale.current_location(location_id)
	var x0 := loc.side_lane_offset(0) if loc else 0.0
	var x1 := loc.side_lane_offset(n - 1) if loc else 1.0
	var y0 := side_stack_ground_y(0)
	var y1 := side_stack_ground_y(n - 1)
	var denom := x1 - x0
	if absf(denom) < 1.0:
		return y1
	return lerpf(y0, y1, (x - x0) / denom)


func _hip_at_local_x(x: float) -> float:
	return _survivor_standing(_ground_at_local_x(x)) * SIDE_HIP_FRAC * PerspectiveScale.barrier_mul(location_id)


func side_bag_width(index: int) -> float:
	return clampf(side_stack_height(index) * SIDE_BAG_W_FRAC, 78.0, 150.0)


func side_cover_x(index: int) -> float:
	## World X inside this stack, so a zombie here is covered to the hip.
	return global_position.x + _side_face_local(index) + side_bag_width(index) * 0.38


func _side_face_local(index: int) -> float:
	var loc := PerspectiveScale.current_location(location_id)
	var center := loc.side_lane_offset(index) if loc else 0.0
	return center - BarricadeSystem.SECTION_WIDTH * 0.5


func _side_palette(index: int, stage: int) -> Array:
	var sets := [
		[Color(0.84, 0.70, 0.44), Color(0.70, 0.54, 0.30), Color(0.48, 0.34, 0.16)],
		[Color(0.76, 0.60, 0.36), Color(0.62, 0.46, 0.24), Color(0.42, 0.28, 0.14)],
		[Color(0.88, 0.74, 0.48), Color(0.74, 0.58, 0.34), Color(0.52, 0.36, 0.18)],
	]
	var pal: Array = sets[posmod(index, sets.size())]
	if stage == 2:
		pal = [pal[0].darkened(0.12), pal[1].darkened(0.12), pal[2].darkened(0.08)]
	elif stage <= 0 or stage == 3:
		pal = [pal[0].darkened(0.22), pal[1].darkened(0.22), pal[2].darkened(0.16)]
	return pal


func _draw_pillow(root: Node2D, x: float, bag_w: float, lift_frac: float, index: int, stage: int, bag_name: String, squash: float) -> void:
	## lift_frac is how far above the ground this course starts, as a fraction of hip.
	## Crown of a full top-course bag lands on the hip line.
	var mid_x := x + bag_w * 0.46
	var hip := _hip_at_local_x(mid_x) * squash
	var ground := _ground_at_local_x(mid_x)
	var z := int(round(ground)) + 8
	var pal: Array = _side_palette(index, stage)
	var outline := Color(0.14, 0.07, 0.03, 1.0)
	var body := _pillow_poly(x, bag_w, hip, lift_frac, 0.0)
	if lift_frac < 0.05:
		var shadow := _pillow_poly(x + 4.0, bag_w * 0.86, hip * 0.22, 0.0, hip * 0.05)
		_add_poly(root, shadow, Color(0.11, 0.14, 0.06, 1.0), z, bag_name + "Sh")
	_add_poly(root, _expand_poly(body, 2.5), outline, z, bag_name + "Out")
	_add_poly(root, body, pal[1], z, bag_name + "Mid")
	_add_poly(root, _pillow_cap(x, bag_w, hip, lift_frac), pal[0], z, bag_name + "Hi")
	_add_poly(root, _pillow_span(x, bag_w, hip, lift_frac, 0.84, 1.0), pal[1].darkened(0.16), z, bag_name + "End")
	_add_tie(root, x, bag_w, hip, lift_frac, outline, z, bag_name)
	_add_flecks(root, x, bag_w, hip, lift_frac, pal, outline, z, bag_name)


func _course_crown(hip: float, lift_frac: float) -> float:
	## Top course crown + lift == hip. Bottom course is the lower half, overlapping the top.
	return hip * (0.64 if lift_frac > 0.2 else 0.62)


func _pillow_poly(x: float, bag_w: float, hip: float, lift_frac: float, drop: float) -> PackedVector2Array:
	return _pillow_span(x, bag_w, hip, lift_frac, 0.0, 1.0, drop)


func _pillow_span(x: float, bag_w: float, hip: float, lift_frac: float, t0: float, t1: float, drop: float = 0.0) -> PackedVector2Array:
	## Sheared pillow between t0 and t1. The top follows the diagonal.
	var samples := _pillow_samples(hip)
	var crown := _course_crown(hip, lift_frac)
	var base := hip * lift_frac
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for s in samples:
		var t: float = clampf(float(s[0]), t0, t1)
		var px := x + bag_w * t + float(s[3]) * (1.0 if t > t0 and t < t1 else 0.35)
		var g := _ground_at_local_x(px)
		var rise: float = base + crown * float(s[1])
		var sag: float = crown * float(s[2])
		var pt := Vector2(px, g - rise + drop)
		var pb := Vector2(px, g - base + sag + drop)
		if top.is_empty() or top[top.size() - 1].distance_to(pt) > 0.75:
			top.append(pt)
			bot.append(pb)
	return _join_poly(top, bot)


func _pillow_cap(x: float, bag_w: float, hip: float, lift_frac: float) -> PackedVector2Array:
	## Light burlap on the bulging top, not a stripe across the middle.
	var samples := _pillow_samples(hip)
	var crown := _course_crown(hip, lift_frac)
	var base := hip * lift_frac
	var top := PackedVector2Array()
	var cut := PackedVector2Array()
	for s in samples:
		var px := x + bag_w * float(s[0]) + float(s[3])
		var g := _ground_at_local_x(px)
		var rise: float = base + crown * float(s[1])
		var y_top := g - rise
		top.append(Vector2(px, y_top))
		cut.append(Vector2(px, y_top + crown * float(s[1]) * 0.40))
	return _join_poly(top, cut)


func _pillow_samples(hip: float) -> Array:
	var b := hip * 0.045
	return [
		[0.00, 0.78, 0.02, -b * 0.4],
		[0.08, 0.90, 0.06, -b],
		[0.22, 0.98, 0.12, -b * 0.3],
		[0.40, 1.00, 0.16, 0.0],
		[0.60, 0.99, 0.17, 0.0],
		[0.78, 0.94, 0.12, b * 0.3],
		[0.92, 0.86, 0.06, b * 0.7],
		[1.00, 0.78, 0.02, b * 0.3],
	]


func _join_poly(top: PackedVector2Array, bot: PackedVector2Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in top:
		pts.append(p)
	for i in range(bot.size() - 1, -1, -1):
		pts.append(bot[i])
	return _snap_poly(pts)


func _add_tie(root: Node2D, x: float, bag_w: float, hip: float, lift_frac: float, outline: Color, z: int, bag_name: String) -> void:
	## Short cinch and knot on the near end. Stays inside the pillow.
	var kx := x + bag_w * 0.90
	var g := _ground_at_local_x(kx)
	var mid := g - hip * lift_frac - _course_crown(hip, lift_frac) * 0.55
	var wrap := PackedVector2Array([
		Vector2(kx - 5.0, mid - 1.5),
		Vector2(kx + 3.0, mid - 1.5),
		Vector2(kx + 3.0, mid + 1.5),
		Vector2(kx - 5.0, mid + 1.5),
	])
	_add_poly(root, _snap_poly(wrap), outline, z, bag_name + "Tie")
	var knot := PackedVector2Array([
		Vector2(kx + 1.0, mid - 3.0),
		Vector2(kx + 5.0, mid - 1.0),
		Vector2(kx + 4.0, mid + 3.0),
		Vector2(kx, mid + 2.0),
	])
	_add_poly(root, _snap_poly(knot), outline, z, bag_name + "Knot")


func _add_flecks(root: Node2D, x: float, bag_w: float, hip: float, lift_frac: float, pal: Array, outline: Color, z: int, bag_name: String) -> void:
	var spots := [
		[0.18, 0.62, 5.0, 3.0],
		[0.30, 0.40, 3.0, 4.0],
		[0.42, 0.70, 4.0, 3.0],
		[0.52, 0.48, 6.0, 3.0],
		[0.28, 0.78, 3.0, 3.0],
		[0.60, 0.58, 4.0, 4.0],
		[0.48, 0.34, 3.0, 3.0],
		[0.36, 0.52, 5.0, 2.0],
	]
	var base := hip * lift_frac
	var crown := hip * 0.50
	for i in range(spots.size()):
		var s: Array = spots[i]
		var px := x + bag_w * float(s[0])
		var g := _ground_at_local_x(px)
		var py := g - base - crown * float(s[1])
		var w := float(s[2])
		var h := float(s[3])
		var fleck := PackedVector2Array([
			Vector2(px, py), Vector2(px + w, py),
			Vector2(px + w, py + h), Vector2(px, py + h),
		])
		var col: Color = pal[2] if i % 2 == 0 else pal[0].darkened(0.08)
		if i == 2:
			col = outline
		_add_poly(root, _snap_poly(fleck), col, z, "%sF%d" % [bag_name, i])


func _snap_poly(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		var s := Vector2(round(p.x), round(p.y))
		if out.is_empty() or out[out.size() - 1] != s:
			out.append(s)
	if out.size() >= 2 and out[0] == out[out.size() - 1]:
		out.remove_at(out.size() - 1)
	return out


func _expand_poly(pts: PackedVector2Array, amount: float) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= float(maxi(pts.size(), 1))
	var out := PackedVector2Array()
	for p in pts:
		var d: Vector2 = p - c
		var length := maxf(d.length(), 0.001)
		out.append(c + d * ((length + amount) / length))
	return out


func _add_poly(root: Node2D, pts: PackedVector2Array, color: Color, z: int, poly_name: String) -> void:
	var poly := Polygon2D.new()
	poly.name = poly_name
	poly.polygon = pts
	poly.color = Color(color.r, color.g, color.b, 1.0)
	poly.z_as_relative = false
	poly.z_index = z
	root.add_child(poly)


func _apply_per_bay_sprite(spr: Sprite2D, index: int, stage: int, kit: BarricadeKit, tex: Texture2D, tw: float, th: float) -> void:
	## Each slot machine is its own prop on the defender line. Reconstructing
	## the full 3/4 canvas at wall-center stacked six copies over the awning.
	var region := _texture_opaque_rect(tex)
	if region.size.x < 2.0 or region.size.y < 2.0:
		region = Rect2(0, 0, tw, th)
	spr.region_enabled = true
	spr.region_rect = region
	var rw := region.size.x
	var rh := region.size.y
	var holder := spr.get_parent() as Node2D
	var y := holder.global_position.y if holder else BarricadeSystem.section_center_y(index, line_top, section_h)
	var bay_h := BarricadeSystem.section_band_height(index, section_h, kit)
	var overlap := kit.visual_overlap if kit.visual_overlap > 0.0 else 16.0
	## Fit each cabinet to its terrace bay so the stack stays flush with
	## the floor — no stretch into the awning or front railing.
	var s := (bay_h + overlap) / maxf(8.0, rh)
	s *= lerpf(0.94, 1.08, PerspectiveScale.t_at_y(y))
	var target_w := kit.visual_width if kit.visual_width > 8.0 else 84.0
	var vis_w := rw * s
	if vis_w > target_w + 8.0:
		s *= (target_w + 8.0) / vis_w
		vis_w = rw * s
	if vis_w < 56.0:
		s *= 56.0 / vis_w
		vis_w = rw * s
	spr.scale = Vector2(s, s)
	var fu := kit.bay_front_u if kit.bay_front_u >= 0.0 else kit.front_u
	spr.position.x = vis_w * (0.5 - fu) - BarricadeSystem.SECTION_WIDTH * 0.5
	spr.position.y = 0.0
	spr.centered = true
	spr.z_index = -1 if stage <= 0 else 0
	spr.modulate = Color(1, 1, 1, 1)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _ensure_ground_shadow() -> void:
	var sh: Sprite2D = get_node_or_null("GroundShadow") as Sprite2D
	var mul := PerspectiveScale.barrier_mul()
	if mul <= 1.001:
		if sh:
			sh.visible = false
		return
	if sh == null:
		sh = Sprite2D.new()
		sh.name = "GroundShadow"
		sh.centered = true
		sh.z_index = -2
		sh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var img := Image.create(80, 28, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in range(28):
			for x in range(80):
				var nx := (float(x) - 40.0) / 36.0
				var ny := (float(y) - 16.0) / 10.0
				var d := nx * nx + ny * ny
				if d < 1.0:
					img.set_pixel(x, y, Color(0.04, 0.03, 0.02, 0.50 * (1.0 - d)))
		sh.texture = ImageTexture.create_from_image(img)
		add_child(sh)
	var line_span := section_h * float(BarricadeSystem.SECTION_COUNT)
	sh.position = Vector2(4.0, line_top + line_span - 4.0)
	sh.scale = Vector2(3.2 * mul, 1.45 * mul)
	sh.visible = true
	sh.modulate = Color(1, 1, 1, 1)


func _texture_opaque_rect(tex: Texture2D) -> Rect2:
	if tex == null:
		return Rect2()
	var key := str(tex.resource_path)
	if key != "" and _opaque_cache.has(key):
		return _opaque_cache[key]
	var img: Image = tex.get_image()
	var rect := Rect2(0, 0, tex.get_width(), tex.get_height())
	if img:
		var minx := img.get_width()
		var miny := img.get_height()
		var maxx := -1
		var maxy := -1
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if img.get_pixel(x, y).a > 0.06:
					minx = mini(minx, x)
					miny = mini(miny, y)
					maxx = maxi(maxx, x)
					maxy = maxi(maxy, y)
		if maxx >= minx and maxy >= miny:
			rect = Rect2(minx, miny, maxx - minx + 1, maxy - miny + 1)
	if key != "":
		_opaque_cache[key] = rect
	return rect


func _apply_kit_hooks(holder: Node2D, index: int, stage: int) -> void:
	var kit := _kit()
	if kit == null or holder == null:
		return
	var hooked := false
	for p in kit.placements_for_section(index):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var hook := str(p.get("hook", kit.hook))
		if hook == "":
			continue
		BarricadeHooks.attach(holder, hook, _reel_placement(kit, index, p), stage)
		hooked = true
	if not hooked and str(kit.hook) != "":
		BarricadeHooks.attach(holder, str(kit.hook), _reel_placement(kit, index, {}), stage)


func _reel_placement(kit: BarricadeKit, index: int, base: Dictionary) -> Dictionary:
	var p: Dictionary = base.duplicate()
	if kit and index >= 0 and index < kit.segments.size() and typeof(kit.segments[index]) == TYPE_DICTIONARY:
		var seg: Dictionary = kit.segments[index]
		if not p.has("reel_u") and seg.has("reel_u"):
			p["reel_u"] = float(seg["reel_u"])
		if not p.has("reel_v") and seg.has("reel_v"):
			p["reel_v"] = float(seg["reel_v"])
	var frac := BarricadeSystem.segment_frac(index, kit)
	## One cabinet's glass: UV of this bay on the full-canvas sprite, then a
	## tiny game-pixel window so the strip cannot span neighboring machines.
	if not p.has("reel_u"):
		p["reel_u"] = 0.40
	if not p.has("reel_v"):
		p["reel_v"] = lerpf(frac.x, frac.y, 0.58)
	if not p.has("reel_game_w"):
		p["reel_game_w"] = 22.0
	if not p.has("reel_game_h"):
		p["reel_game_h"] = 12.0
	return p
