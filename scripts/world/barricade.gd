extends Node2D

@export var barricade_id: String = "front"
@export var lane: int = 0
@export var line_top: float = BarricadeSystem.PLAYABLE_TOP
@export var section_h: float = BarricadeSystem.SECTION_HEIGHT
@export var kit_id: String = ""
@export var approach_dir: float = 1.0
@export var location_id: String = ""

## Waist-high vs Convict at the same Y. Grass Field side-view only.
const SIDE_HEIGHT_FRAC := 0.50
## About one character across. Cap without squash so sacks stay side-on.
const SIDE_WIDTH_FRAC := 1.12
## Far lanes keep a little extra shrink so the line recedes in depth.
const SIDE_FAR_SCALE := 0.86
const SIDE_STAGE_PATH := {
	1: "res://assets/sprites/barricade/grass_field_side_intact.png",
	2: "res://assets/sprites/barricade/grass_field_side_damaged.png",
	3: "res://assets/sprites/barricade/grass_field_side_collapsing.png",
	0: "res://assets/sprites/barricade/grass_field_side_rubble.png",
}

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
		stagger = _side_lane_stagger(index)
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
			box.visible = spr == null or spr.texture == null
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


func _side_lane_stagger(index: int) -> float:
	## Same X as zombie stop: near lanes sit further west so each bay is
	## its own fighting position, not one east-receding column.
	var loc := PerspectiveScale.current_location(location_id)
	var ws := loc.wall_stagger_px if loc else 0.0
	return -float(index) * ws


func _apply_section_sprite(spr: Sprite2D, index: int, stage: int) -> void:
	if spr == null:
		return
	if _uses_side_stack():
		_apply_side_stack_sprite(spr, index, stage)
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


func _apply_side_stack_sprite(spr: Sprite2D, index: int, stage: int) -> void:
	## One low sandbag wall per lane, side-on. Uniform scale keeps the sacks
	## elongated. Left face sits on this lane's collision box so zombies press
	## the bags from the west. Far bays sit higher (their lane ground), shrink
	## slightly, and draw behind via Y-sort.
	var path := str(SIDE_STAGE_PATH.get(stage, SIDE_STAGE_PATH[1]))
	var tex: Texture2D = load(path) as Texture2D
	var intact: Texture2D = load(str(SIDE_STAGE_PATH[1])) as Texture2D
	spr.texture = tex
	spr.visible = tex != null
	spr.centered = true
	if tex == null:
		return
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var holder := spr.get_parent() as Node2D
	var y := holder.global_position.y if holder else BarricadeSystem.section_center_y(index, line_top, section_h)
	var loc := PerspectiveScale.current_location(location_id)
	var char_s := loc.character_scale if loc else 1.0
	var surv := loc.actor_scale_mul("survivor") if loc else 1.0
	var convict_h := ModelScale.HUMAN_STANDING_PX * char_s * PerspectiveScale.at_y(y) * surv
	var target_h := convict_h * SIDE_HEIGHT_FRAC * PerspectiveScale.barrier_mul(location_id)
	var opaque := _texture_opaque_rect(tex)
	if opaque.size.x < 2.0 or opaque.size.y < 2.0:
		opaque = _texture_opaque_rect(intact) if intact else Rect2(0, 0, tw, th)
	if opaque.size.x < 2.0 or opaque.size.y < 2.0:
		opaque = Rect2(0, 0, tw, th)
	spr.region_enabled = true
	spr.region_rect = opaque
	var oh := opaque.size.y
	var ow := opaque.size.x
	var lane_t := clampf(float(index) / maxf(1.0, float(BarricadeSystem.SECTION_COUNT - 1)), 0.0, 1.0)
	var s := target_h / maxf(8.0, oh)
	s *= lerpf(SIDE_FAR_SCALE, 1.0, lane_t)
	var max_w := convict_h * SIDE_WIDTH_FRAC
	if ow * s > max_w:
		s = max_w / ow
	spr.scale = Vector2(s, s)
	var bh := BarricadeSystem.section_band_height(index, section_h)
	## Region is centered. Plant the opaque bottom on this lane's south edge.
	spr.position.y = bh * 0.5 - oh * 0.5 * s
	## Collision box left face is -SECTION_WIDTH/2. Holder X already carries
	## the per-lane wall_stagger so visual and hit share one west face.
	spr.position.x = -BarricadeSystem.SECTION_WIDTH * 0.5 + ow * 0.5 * s
	spr.z_index = -1 if stage <= 0 else 0
	spr.modulate = Color(1, 1, 1, 1)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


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
