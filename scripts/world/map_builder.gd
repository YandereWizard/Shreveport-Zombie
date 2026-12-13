class_name MapBuilder
extends RefCounted

const ART_MARGIN := 240.0
const ART_MARGIN_Y := 120.0
const SKY_PATH := "res://assets/sprites/world/sky_dusk.png"
const BACKDROP_PATH := "res://assets/sprites/world/neighborhood_backdrop.png"
const STREET_PATH := "res://assets/sprites/world/street.png"
const LAWN_PATH := "res://assets/sprites/world/front_lawn.png"
const CURB_PATH := "res://assets/sprites/world/curb.png"
const SCENE_PATH := "res://assets/sprites/world/neighborhood_scene.png"
const FARM_SCENE_PATH := "res://assets/sprites/world/farm_scene.png"
const HOUSE_PATH := "res://assets/sprites/world/house_facade.png"
const PORCH_PATH := "res://assets/sprites/world/porch_yard.png"
const CASINO_SCENE_PATH := "res://assets/sprites/world/casino_scene_padded.png"
const CASINO_SCENE_SRC_PATH := "res://assets/sprites/world/casino_scene.png"
const CASINO_SKY_PATH := "res://assets/sprites/world/casino_sky.png"
const CASINO_BACKDROP_PATH := "res://assets/sprites/world/casino_backdrop.png"
const CASINO_TERRACE_PATH := "res://assets/sprites/world/casino_terrace.png"
const CASINO_ENTRANCE_PATH := "res://assets/sprites/world/casino_entrance.png"
const CASINO_RIVER_PATH := "res://assets/sprites/world/casino_river_band.png"
const CASINO_RIVER_FULL_PATH := "res://assets/sprites/world/casino_river.png"
const CASINO_FAR_RIVER_PATH := "res://assets/sprites/world/casino_far_river.png"
const CASINO_PROMENADE_PATH := "res://assets/sprites/world/casino_promenade.png"
const CASINO_STRUCTURE_PATH := "res://assets/sprites/world/casino_structure.png"
const FARM_FAR_PATH := "res://assets/sprites/world/farm_far.png"
const FARM_GROUND_PATH := "res://assets/sprites/world/farm_ground.png"
const FARM_STRUCTURE_PATH := "res://assets/sprites/world/farm_structure.png"
const NEIGHBORHOOD_FAR_PATH := "res://assets/sprites/world/neighborhood_far.png"
const NEIGHBORHOOD_GROUND_PATH := "res://assets/sprites/world/neighborhood_ground.png"
const NEIGHBORHOOD_STRUCTURE_PATH := "res://assets/sprites/world/neighborhood_structure.png"
const RESIDENTIAL_SCENE_PATH := "res://assets/sprites/world/residential_scene.png"
const RESIDENTIAL_FAR_PATH := "res://assets/sprites/world/residential_far.png"
const RESIDENTIAL_GROUND_PATH := "res://assets/sprites/world/residential_ground.png"
const RESIDENTIAL_STRUCTURE_PATH := "res://assets/sprites/world/residential_structure.png"


static func world_texture_paths() -> PackedStringArray:
	return PackedStringArray([
		SKY_PATH, BACKDROP_PATH, STREET_PATH, LAWN_PATH, CURB_PATH,
		SCENE_PATH, FARM_SCENE_PATH, HOUSE_PATH, PORCH_PATH,
		CASINO_SCENE_PATH, CASINO_SCENE_SRC_PATH, CASINO_SKY_PATH, CASINO_BACKDROP_PATH,
		CASINO_TERRACE_PATH, CASINO_ENTRANCE_PATH, CASINO_RIVER_PATH,
		CASINO_RIVER_FULL_PATH, CASINO_FAR_RIVER_PATH, CASINO_PROMENADE_PATH,
		CASINO_STRUCTURE_PATH, FARM_FAR_PATH, FARM_GROUND_PATH, FARM_STRUCTURE_PATH,
		NEIGHBORHOOD_FAR_PATH, NEIGHBORHOOD_GROUND_PATH, NEIGHBORHOOD_STRUCTURE_PATH,
		RESIDENTIAL_SCENE_PATH, RESIDENTIAL_FAR_PATH, RESIDENTIAL_GROUND_PATH,
		RESIDENTIAL_STRUCTURE_PATH,
		"res://assets/sprites/world/grass_field_scene.png",
		"res://assets/sprites/world/grass_field_far.png",
		"res://assets/sprites/world/grass_field_ground.png",
	])


static func _uses_native_plate(location_id: String) -> bool:
	## 1280×720 Last Stand plates placed 1:1. Never stretch with ART_MARGIN.
	if location_id == "casino" or location_id == "residential" or location_id == "test_lanes":
		return true
	var loc: LocationData = Catalog.get_location(location_id) if Catalog else null
	return loc != null and loc.native_plate


static func scene_path_for(location_id: String) -> String:
	if location_id == "casino":
		## Always the unpadded 1280×720 plate. LocationData.scene_path used to
		## point at casino_scene_padded.png, which ghosted the marquee when
		## stretched across the art margin.
		if ResourceLoader.exists(CASINO_SCENE_SRC_PATH):
			return CASINO_SCENE_SRC_PATH
		if ResourceLoader.exists(CASINO_SCENE_PATH):
			return CASINO_SCENE_PATH
	var loc: LocationData = Catalog.get_location(location_id) if Catalog else null
	if loc and str(loc.scene_path) != "" and ResourceLoader.exists(loc.scene_path):
		return loc.scene_path
	if location_id == "farm":
		return FARM_SCENE_PATH
	return SCENE_PATH


static func build(parent: Node2D, location_id: String) -> Dictionary:
	_clear_built(parent)
	var loc: LocationData = Catalog.get_location(location_id)
	var ground_y: float = loc.ground_y if loc else BarricadeSystem.PLAYABLE_BOTTOM
	var info := {
		"location_id": location_id,
		"ground_y": ground_y,
		"barricade_ids": loc.barricade_ids if loc else PackedStringArray(["front"]),
		"lane_count": loc.lane_count if loc else BarricadeSystem.SECTION_COUNT,
		"barricade_x": BarricadeSystem.layout_for(location_id, "front").get("x", BarricadeSystem.BARRICADE_X),
		"spawn_points": [],
		"player_spawns": [],
		"posts": [],
	}
	_sky(parent, location_id)
	_far_background(parent, location_id)
	if location_id == "casino":
		_red_river(parent)
	_scene(parent, location_id)
	if not _uses_native_plate(location_id):
		## Street / lawn / curb / porch crops are Highland leftovers. On the
		## native Airline Dr. / casino plates they smear under the painted yard.
		_field(parent, location_id)
	_house_sprite(parent, location_id)
	_foreground_structure(parent, location_id)
	_bounds(parent)
	if not _uses_native_plate(location_id):
		## Painted porch / terrace lamps already live in the native plates.
		_lights(parent, location_id)
	info.player_spawns = [BarricadeSystem.player_spawn(0), BarricadeSystem.player_spawn(1)]
	var bids: PackedStringArray = info.barricade_ids
	if location_id == "commercial":
		var front_lay: Dictionary = BarricadeSystem.layout_for("commercial", "front")
		var alley_lay: Dictionary = BarricadeSystem.layout_for("commercial", "alley")
		info.posts = [
			{"id": "front", "pos": Vector2(BarricadeSystem.DEFENSE_MIN_X + 36.0, BarricadeSystem.section_center_y(1, float(front_lay.top), float(front_lay.section_h))), "facing": -1.0},
			{"id": "alley", "pos": Vector2(BarricadeSystem.DEFENSE_MIN_X + 36.0, BarricadeSystem.section_center_y(1, float(alley_lay.top), float(alley_lay.section_h))), "facing": -1.0},
		]
		_add_barricade(parent, "front", location_id)
		_add_barricade(parent, "alley", location_id)
		_label(parent, Vector2(24, 18), "LINE AVE — SMALL COMMERCIAL  •  front (upper) + alley (lower)")
	elif location_id == "test_lanes":
		var left_lay: Dictionary = BarricadeSystem.layout_for(location_id, "left")
		var right_lay: Dictionary = BarricadeSystem.layout_for(location_id, "right")
		var hold_y: float = BarricadeSystem.section_center_y(1, float(left_lay.top), float(left_lay.section_h))
		var left_hold_x: float = loc.player_min_x + 28.0 if loc else float(left_lay.x) + 90.0
		var right_hold_x: float = loc.resolved_player_max_x() - 28.0 if loc else float(right_lay.x) - 90.0
		info.posts = [
			{"id": "left", "pos": Vector2(left_hold_x, hold_y), "facing": -1.0},
			{"id": "right", "pos": Vector2(right_hold_x, hold_y), "facing": 1.0},
		]
		_add_barricade(parent, "left", location_id)
		_add_barricade(parent, "right", location_id)
		var caption := "TEST LANES  •  hold the center — both sides"
		if loc and str(loc.map_label) != "":
			caption = loc.map_label
		_label(parent, Vector2(24, 18), caption)
	else:
		var front_lay: Dictionary = BarricadeSystem.layout_for(location_id, "front")
		var post_x: float = loc.player_min_x + 40.0 if loc else BarricadeSystem.DEFENSE_MIN_X + 40.0
		info.posts = [{"id": "front", "pos": Vector2(post_x, BarricadeSystem.section_center_y(1, float(front_lay.top), float(front_lay.section_h))), "facing": -1.0}]
		_add_barricade(parent, "front", location_id)
		if location_id != "casino":
			var caption := "AIRLINE DR. — SHREVEPORT  •  hold the porch wall"
			if loc and str(loc.map_label) != "":
				caption = loc.map_label
			elif location_id == "farm":
				caption = "CADDO PARISH FARM  •  hold the hay-and-tire wall"
			_label(parent, Vector2(24, 18), caption)
	info.spawn_points = []
	for i in range(BarricadeSystem.SECTION_COUNT):
		var bid: String = str(bids[posmod(i, bids.size())])
		info.spawn_points.append(BarricadeSystem.zombie_spawn(location_id, bid, i))
	parent.set_meta("map_info", info)
	return info


static func _clear_built(parent: Node2D) -> void:
	for c in parent.get_children():
		if c.is_in_group("map_built"):
			c.queue_free()


static func _tag(n: Node) -> void:
	n.add_to_group("map_built")


static func _place_sprite(parent: Node2D, path: String, pos: Vector2, size: Vector2, z: int, name: String = "") -> Sprite2D:
	var spr := Sprite2D.new()
	if name != "":
		spr.name = name
	spr.centered = false
	spr.position = pos
	spr.z_index = z
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var tex: Texture2D = load(path) as Texture2D
	spr.texture = tex
	if tex:
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		if tw > 0.0 and th > 0.0:
			spr.scale = Vector2(size.x / tw, size.y / th)
	_tag(spr)
	parent.add_child(spr)
	return spr


static func _sky(parent: Node2D, location_id: String) -> void:
	var cover := Vector2(BarricadeSystem.PLAYFIELD_WIDTH + ART_MARGIN * 2.0, BarricadeSystem.PLAYFIELD_HEIGHT + ART_MARGIN_Y * 2.0)
	if _uses_native_plate(location_id):
		## Solid night fill for threat-zoom margins. Stretching the painted
		## sky/backdrop ghosted landmarks (Airline Dr. sign, casino marquee).
		var fill := ColorRect.new()
		fill.name = "Sky"
		fill.position = Vector2(-ART_MARGIN, -ART_MARGIN_Y)
		fill.size = cover
		if location_id == "residential" or location_id == "test_lanes":
			fill.color = Color(0.041, 0.054, 0.084, 1)
		elif location_id == "grass_field":
			## Dusk navy so zoom margins match the painted sky, not turf.
			fill.color = Color(0.09, 0.11, 0.20, 1)
		else:
			fill.color = Color(0.0, 0.02, 0.067, 1)
		fill.z_index = MapDepth.FAR_SKY
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tag(fill)
		parent.add_child(fill)
	else:
		var sky := _place_sprite(parent, SKY_PATH, Vector2(-ART_MARGIN, -ART_MARGIN_Y), cover, MapDepth.FAR_SKY, "Sky")
		sky.modulate = Color(1, 1, 1, 1)
		var back_h := BarricadeSystem.PLAYABLE_TOP + 48.0 + ART_MARGIN_Y
		var backdrop := _place_sprite(
			parent,
			BACKDROP_PATH,
			Vector2(-ART_MARGIN, -ART_MARGIN_Y),
			Vector2(cover.x, back_h),
			MapDepth.FAR_HORIZON,
			"NeighborhoodBackdrop"
		)
		backdrop.modulate = Color(1, 1, 1, 1)
	var mod := CanvasModulate.new()
	## Scene plates are already painted — keep a light wash only. Native
	## Airline Dr. / casino plates stay as illustrated.
	if location_id == "casino" or location_id == "residential" or location_id == "test_lanes" or location_id == "grass_field":
		mod.color = Color(1, 1, 1, 1)
	elif location_id == "farm":
		mod.color = Color(0.93, 0.90, 0.86, 1)
	else:
		mod.color = Color(0.90, 0.88, 0.94, 1)
	mod.name = "NightModulate"
	_tag(mod)
	parent.add_child(mod)


static func _scene(parent: Node2D, location_id: String = "residential") -> void:
	if location_id == "casino":
		## Driveway plate with the far Red River punched so the water
		## shader sits strictly behind the railing, SUV, and porte-cochère.
		var ground_path := CASINO_PROMENADE_PATH
		if not ResourceLoader.exists(ground_path):
			ground_path = scene_path_for(location_id)
		var scene := _place_sprite(
			parent,
			ground_path,
			Vector2.ZERO,
			Vector2(BarricadeSystem.PLAYFIELD_WIDTH, BarricadeSystem.PLAYFIELD_HEIGHT),
			MapDepth.MID_SCENE,
			"CasinoScene"
		)
		scene.modulate = Color(1, 1, 1, 1)
		scene.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		return
	if location_id == "residential" or location_id == "test_lanes" or _uses_native_plate(location_id):
		## Native 1280×720 grass / Last Stand plane. Landmarks live on FarBackground.
		var ground_path := RESIDENTIAL_GROUND_PATH if location_id == "residential" else ""
		if location_id == "test_lanes":
			ground_path = NEIGHBORHOOD_GROUND_PATH
		var loc: LocationData = Catalog.get_location(location_id) if Catalog else null
		if loc and str(loc.ground_path) != "" and ResourceLoader.exists(loc.ground_path):
			ground_path = loc.ground_path
		elif ground_path == "" or not ResourceLoader.exists(ground_path):
			ground_path = scene_path_for(location_id)
		var scene := _place_sprite(
			parent,
			ground_path,
			Vector2.ZERO,
			Vector2(BarricadeSystem.PLAYFIELD_WIDTH, BarricadeSystem.PLAYFIELD_HEIGHT),
			MapDepth.MID_SCENE,
			"NeighborhoodScene"
		)
		scene.modulate = Color(1, 1, 1, 1)
		scene.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		return
	var size := Vector2(
		BarricadeSystem.PLAYFIELD_WIDTH + ART_MARGIN * 2.0,
		BarricadeSystem.PLAYFIELD_HEIGHT + ART_MARGIN_Y * 2.0
	)
	var scene := _place_sprite(
		parent,
		scene_path_for(location_id),
		Vector2(-ART_MARGIN, -ART_MARGIN_Y),
		size,
		MapDepth.MID_SCENE,
		"NeighborhoodScene"
	)
	scene.modulate = Color(1, 1, 1, 1)


static func _far_background(parent: Node2D, location_id: String) -> void:
	if location_id == "casino":
		return
	var path := _resolved_far_path(location_id)
	if path == "" or not ResourceLoader.exists(path):
		return
	var spr := _place_sprite(
		parent,
		path,
		Vector2.ZERO,
		Vector2(BarricadeSystem.PLAYFIELD_WIDTH, BarricadeSystem.PLAYFIELD_HEIGHT),
		MapDepth.FAR_FEATURE,
		"FarBackground"
	)
	spr.modulate = Color(1, 1, 1, 1)
	spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED


static func _foreground_structure(parent: Node2D, location_id: String) -> void:
	if location_id == "test_lanes":
		## Dual-lane test yard keeps both approaches open. No porch overlay.
		return
	var path := _resolved_structure_path(location_id)
	if path == "" or not ResourceLoader.exists(path):
		return
	var struct_name := "CasinoStructure" if location_id == "casino" else "ForegroundStructure"
	var spr := _place_sprite(
		parent,
		path,
		Vector2.ZERO,
		Vector2(BarricadeSystem.PLAYFIELD_WIDTH, BarricadeSystem.PLAYFIELD_HEIGHT),
		MapDepth.FOREGROUND,
		struct_name
	)
	spr.modulate = Color(1, 1, 1, 1)
	spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED


static func _resolved_far_path(location_id: String) -> String:
	var loc: LocationData = Catalog.get_location(location_id) if Catalog else null
	if loc and str(loc.far_bg_path) != "" and ResourceLoader.exists(loc.far_bg_path):
		return loc.far_bg_path
	if loc and loc.sandbox:
		return ""
	if location_id == "casino":
		return CASINO_FAR_RIVER_PATH
	if location_id == "farm":
		return FARM_FAR_PATH
	if location_id == "residential":
		return RESIDENTIAL_FAR_PATH
	return NEIGHBORHOOD_FAR_PATH


static func _resolved_structure_path(location_id: String) -> String:
	var loc: LocationData = Catalog.get_location(location_id) if Catalog else null
	if loc and str(loc.structure_path) != "" and ResourceLoader.exists(loc.structure_path):
		return loc.structure_path
	if loc and loc.sandbox:
		## Sandbox maps (Grass Field, later Test Lanes) skip the Highland house.
		return ""
	if location_id == "casino":
		return CASINO_STRUCTURE_PATH
	if location_id == "farm":
		return FARM_STRUCTURE_PATH
	if location_id == "residential":
		return RESIDENTIAL_STRUCTURE_PATH
	return NEIGHBORHOOD_STRUCTURE_PATH


static func _red_river(parent: Node2D) -> void:
	var river: Sprite2D = load("res://scripts/world/red_river_water.gd").new()
	river.name = "RedRiverWater"
	river.centered = false
	## Far-background plate, 1:1 with the promenade. Never the padded band.
	river.position = Vector2.ZERO
	river.z_index = MapDepth.FAR_FEATURE
	river.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	river.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	var tex: Texture2D = load(CASINO_FAR_RIVER_PATH) as Texture2D
	if tex == null:
		tex = load(CASINO_RIVER_FULL_PATH) as Texture2D
	if tex == null:
		tex = load(CASINO_RIVER_PATH) as Texture2D
	river.texture = tex
	if tex:
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		if tw > 0.0 and th > 0.0:
			river.scale = Vector2(
				BarricadeSystem.PLAYFIELD_WIDTH / tw,
				BarricadeSystem.PLAYFIELD_HEIGHT / th
			)
	var sh: Shader = load("res://shaders/red_river_flow.gdshader") as Shader
	if sh:
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("flow_speed", 0.028)
		mat.set_shader_parameter("ripple_amp", 0.0035)
		mat.set_shader_parameter("shimmer", 0.10)
		mat.set_shader_parameter("use_silhouette", 1.0)
		mat.set_shader_parameter("reflect_strength", 0.16)
		## Open water band on the 1280×720 plate (below bridge, above railing).
		mat.set_shader_parameter("river_uv", Vector4(0.03125, 0.3722, 0.546875, 0.4389))
		river.material = mat
	_tag(river)
	parent.add_child(river)


static func _field(parent: Node2D, location_id: String) -> void:
	var top := 70.0
	var field_h := BarricadeSystem.PLAYFIELD_HEIGHT - top
	var bx := BarricadeSystem.BARRICADE_X
	var curb_x := BarricadeSystem.CURB_X
	## Named ground slices sit behind the painted scene so tests can find them
	## without covering the Last Stand plate.
	var street_path := CASINO_TERRACE_PATH if location_id == "casino" else STREET_PATH
	var lawn_path := CASINO_TERRACE_PATH if location_id == "casino" else LAWN_PATH
	var street := _place_sprite(
		parent,
		street_path,
		Vector2(-ART_MARGIN, top),
		Vector2(curb_x + ART_MARGIN, field_h),
		MapDepth.MID_GROUND,
		"Street"
	)
	street.modulate = Color(1, 1, 1, 1)
	var lawn := _place_sprite(
		parent,
		lawn_path,
		Vector2(curb_x, top),
		Vector2(bx - curb_x, field_h),
		MapDepth.MID_GROUND,
		"FrontLawn"
	)
	lawn.modulate = Color(1, 1, 1, 1)
	var curb := _place_sprite(
		parent,
		CURB_PATH,
		Vector2(curb_x - 10.0, top),
		Vector2(20.0, field_h),
		MapDepth.MID_EDGE,
		"Curb"
	)
	curb.modulate = Color(1, 1, 1, 1)
	var porch_path := CASINO_ENTRANCE_PATH if location_id == "casino" else PORCH_PATH
	var porch := _place_sprite(
		parent,
		porch_path,
		Vector2(bx, top),
		Vector2(BarricadeSystem.PLAYFIELD_WIDTH - bx + ART_MARGIN, field_h),
		MapDepth.MID_GROUND,
		"PorchYard"
	)
	porch.modulate = Color(1, 1, 1, 1)
	if location_id == "commercial":
		var mid := BarricadeSystem.PLAYABLE_TOP + BarricadeSystem.playable_span() * 0.5
		var split := ColorRect.new()
		split.size = Vector2(bx - 16.0, 4)
		split.position = Vector2(12, mid - 2.0)
		split.color = Color(0.28, 0.12, 0.10, 0.40)
		split.z_index = -2
		_tag(split)
		parent.add_child(split)
		_label(parent, Vector2(20, BarricadeSystem.PLAYABLE_TOP + 8.0), "FRONT LOT")
		_label(parent, Vector2(20, mid + 8.0), "ALLEY")


static func _house_sprite(parent: Node2D, location_id: String) -> void:
	if location_id == "casino" or location_id == "farm" or location_id == "residential" or location_id == "test_lanes" or _uses_native_plate(location_id):
		## Full-plate maps already paint the building. Don't overlay the Highland house.
		return
	var hx := BarricadeSystem.HOUSE_X
	var house := _place_sprite(
		parent,
		HOUSE_PATH,
		Vector2(hx, 8.0),
		Vector2(BarricadeSystem.PLAYFIELD_WIDTH - hx + ART_MARGIN * 0.35, BarricadeSystem.PLAYFIELD_HEIGHT - 16.0),
		MapDepth.FOREGROUND,
		"HouseFacade"
	)
	house.modulate = Color(1, 1, 1, 1) if location_id == "residential" else Color(0.86, 0.84, 0.88, 1)


static func _bounds(parent: Node2D) -> void:
	var body := StaticBody2D.new()
	body.name = "PlayBounds"
	body.collision_layer = 1
	body.collision_mask = 0
	_add_bound_shape(body, Vector2(640, 20), Vector2(1320, 40))
	_add_bound_shape(body, Vector2(640, 700), Vector2(1320, 40))
	_add_bound_shape(body, Vector2(8, 360), Vector2(16, 760))
	_add_bound_shape(body, Vector2(1272, 360), Vector2(16, 760))
	_tag(body)
	parent.add_child(body)


static func _add_bound_shape(body: StaticBody2D, pos: Vector2, size: Vector2) -> void:
	var sh := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	sh.shape = rect
	sh.position = pos
	body.add_child(sh)


static func _house(parent: Node2D, pos: Vector2, w: float, h: float, boarded: bool, porch: bool) -> void:
	var wall := ColorRect.new()
	wall.size = Vector2(w, h)
	wall.position = pos
	wall.color = Color(0.22, 0.16, 0.12, 1)
	wall.z_index = -8
	_tag(wall)
	parent.add_child(wall)
	var roof := ColorRect.new()
	roof.size = Vector2(w + 16, 18)
	roof.position = pos + Vector2(-8, -16)
	roof.color = Color(0.12, 0.1, 0.09, 1)
	roof.z_index = -7
	_tag(roof)
	parent.add_child(roof)
	for i in range(2):
		var win := ColorRect.new()
		win.size = Vector2(18, 22)
		win.position = pos + Vector2(16 + i * 36, 28)
		win.color = Color(0.05, 0.045, 0.04, 1)
		win.z_index = -6
		_tag(win)
		parent.add_child(win)
		if boarded:
			var board := ColorRect.new()
			board.size = Vector2(18, 4)
			board.position = win.position + Vector2(0, 8)
			board.color = Color(0.28, 0.18, 0.1, 1)
			_tag(board)
			parent.add_child(board)
	if porch:
		var p := ColorRect.new()
		p.size = Vector2(12, h * 0.7)
		p.position = pos + Vector2(-10, h * 0.15)
		p.color = Color(0.18, 0.12, 0.08, 1)
		_tag(p)
		parent.add_child(p)


static func _houses(parent: Node2D, location_id: String) -> void:
	## Structures sit in the right-side defense zone, behind the vertical wall.
	if location_id == "commercial":
		_house(parent, Vector2(1148, 90), 120, 200, true, false)
		var store := ColorRect.new()
		store.size = Vector2(118, 240)
		store.position = Vector2(1154, 320)
		store.color = Color(0.16, 0.15, 0.16, 1)
		store.z_index = -8
		_tag(store)
		parent.add_child(store)
		var awning := ColorRect.new()
		awning.size = Vector2(14, 240)
		awning.position = Vector2(1144, 320)
		awning.color = Color(0.28, 0.12, 0.1, 1)
		_tag(awning)
		parent.add_child(awning)
	else:
		_house(parent, Vector2(1140, 100), 128, 220, true, true)
		_house(parent, Vector2(1160, 360), 110, 180, true, false)
		var bush := ColorRect.new()
		bush.size = Vector2(22, 40)
		bush.position = Vector2(1118, 300)
		bush.color = Color(0.08, 0.14, 0.07, 1)
		_tag(bush)
		parent.add_child(bush)


static func _car(parent: Node2D, pos: Vector2, wrecked: bool) -> void:
	var body := ColorRect.new()
	body.size = Vector2(78, 28)
	body.position = pos
	body.color = Color(0.18, 0.2, 0.16, 1) if wrecked else Color(0.12, 0.14, 0.18, 1)
	body.z_index = -4
	_tag(body)
	parent.add_child(body)
	var cab := ColorRect.new()
	cab.size = Vector2(36, 16)
	cab.position = pos + Vector2(18, -14)
	cab.color = Color(0.1, 0.11, 0.12, 1)
	_tag(cab)
	parent.add_child(cab)
	for i in range(2):
		var wheel := ColorRect.new()
		wheel.size = Vector2(10, 10)
		wheel.position = pos + Vector2(10 + i * 48, 22)
		wheel.color = Color(0.05, 0.05, 0.05, 1)
		_tag(wheel)
		parent.add_child(wheel)


static func _cars(parent: Node2D, location_id: String) -> void:
	_car(parent, Vector2(180, 160), true)
	_car(parent, Vector2(420, 380), true)
	_car(parent, Vector2(640, 520), true)
	if location_id == "commercial":
		_car(parent, Vector2(260, 500), true)
		_car(parent, Vector2(720, 140), false)


static func _fences(parent: Node2D) -> void:
	for i in range(10):
		var post := ColorRect.new()
		post.size = Vector2(4, 20)
		post.position = Vector2(80 + i * 40, BarricadeSystem.PLAYABLE_TOP - 8)
		post.color = Color(0.25, 0.22, 0.18, 1)
		_tag(post)
		parent.add_child(post)
	var rail := ColorRect.new()
	rail.size = Vector2(380, 3)
	rail.position = Vector2(80, BarricadeSystem.PLAYABLE_TOP + 4)
	rail.color = Color(0.3, 0.26, 0.2, 1)
	_tag(rail)
	parent.add_child(rail)


static func _lights(parent: Node2D, location_id: String) -> void:
	## Distant poles live in the painted plate. One dim porch lamp keeps the
	## defender lane readable without washing out the dusk neighborhood.
	var porch := Vector2(BarricadeSystem.HOUSE_X + 24.0, 120.0)
	var spots: Array = [porch]
	var colors: Array = [Color(1.0, 0.78, 0.48, 1)]
	if location_id == "commercial":
		spots.append(Vector2(BarricadeSystem.CURB_X + 40.0, 96.0))
		colors.append(Color(1.0, 0.78, 0.48, 1))
	elif location_id == "casino":
		spots = [
			Vector2(BarricadeSystem.HOUSE_X + 18.0, 96.0),
			Vector2(BarricadeSystem.HOUSE_X + 8.0, 280.0),
			Vector2(220.0, 88.0),
		]
		colors = [
			Color(1.0, 0.55, 0.92, 1),
			Color(1.0, 0.78, 0.42, 1),
			Color(1.0, 0.82, 0.48, 1),
		]
	for i in range(spots.size()):
		var light := PointLight2D.new()
		light.position = spots[i]
		light.color = colors[i] if i < colors.size() else Color(1.0, 0.78, 0.48, 1)
		var energy := 0.42 if i == 0 else 0.28
		if location_id == "casino":
			energy = 0.55 if i == 0 else 0.36
		light.energy = energy
		light.texture_scale = 1.6
		light.z_index = 8
		light.texture = _light_tex()
		_tag(light)
		parent.add_child(light)


static func _light_tex() -> Texture2D:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var c := Vector2(64, 64)
	for y in range(128):
		for x in range(128):
			var d: float = Vector2(x, y).distance_to(c) / 64.0
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a
			img.set_pixel(x, y, Color(1, 0.85, 0.55, a))
	return ImageTexture.create_from_image(img)


static func _add_barricade(parent: Node2D, id: String, location_id: String) -> void:
	var lay: Dictionary = BarricadeSystem.layout_for(location_id, id)
	var b := Node2D.new()
	b.name = "Barricade_%s" % id
	b.position = Vector2(float(lay.x), 0.0)
	b.set_script(load("res://scripts/world/barricade.gd"))
	b.set("barricade_id", id)
	b.set("lane", 0 if id == "front" or id == "left" else 1)
	b.set("line_top", float(lay.top))
	b.set("section_h", float(lay.section_h))
	b.set("approach_dir", float(lay.get("approach_dir", 1.0)))
	b.set("location_id", location_id)
	var loc: LocationData = Catalog.get_location(location_id)
	if loc:
		b.set("kit_id", loc.barricade_kit_id)
	var title := Label.new()
	title.name = "Label"
	title.position = Vector2(-40, float(lay.top) - 22.0)
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.9, 0.78, 0.5))
	title.text = "%s  %d-seg" % [id.capitalize(), BarricadeSystem.SECTION_COUNT]
	title.visible = false
	b.add_child(title)
	_tag(b)
	parent.add_child(b)


static func _label(parent: Node2D, pos: Vector2, text: String) -> void:
	var lab := Label.new()
	lab.text = text
	lab.position = pos
	lab.add_theme_font_size_override("font_size", 14)
	lab.add_theme_color_override("font_color", Color(0.78, 0.7, 0.52, 0.8))
	_tag(lab)
	parent.add_child(lab)
