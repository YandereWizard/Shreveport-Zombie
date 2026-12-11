class_name MapBuilder
extends RefCounted

const ART_MARGIN := 240.0
const SKY_PATH := "res://assets/sprites/world/sky_dusk.png"
const BACKDROP_PATH := "res://assets/sprites/world/neighborhood_backdrop.png"
const STREET_PATH := "res://assets/sprites/world/street.png"
const LAWN_PATH := "res://assets/sprites/world/front_lawn.png"
const CURB_PATH := "res://assets/sprites/world/curb.png"


static func world_texture_paths() -> PackedStringArray:
	return PackedStringArray([SKY_PATH, BACKDROP_PATH, STREET_PATH, LAWN_PATH, CURB_PATH])


static func build(parent: Node2D, location_id: String) -> Dictionary:
	_clear_built(parent)
	var loc: LocationData = Catalog.get_location(location_id)
	var ground_y: float = loc.ground_y if loc else BarricadeSystem.PLAYABLE_BOTTOM
	var info := {
		"location_id": location_id,
		"ground_y": ground_y,
		"barricade_ids": loc.barricade_ids if loc else PackedStringArray(["front"]),
		"lane_count": loc.lane_count if loc else BarricadeSystem.SECTION_COUNT,
		"barricade_x": BarricadeSystem.BARRICADE_X,
		"spawn_points": [],
		"player_spawns": [],
		"posts": [],
	}
	_sky(parent, location_id)
	_field(parent, location_id)
	_bounds(parent)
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
	else:
		info.posts = [{"id": "front", "pos": Vector2(BarricadeSystem.DEFENSE_MIN_X + 40.0, BarricadeSystem.section_center_y(1)), "facing": -1.0}]
		_add_barricade(parent, "front", location_id)
		_label(parent, Vector2(24, 18), "HIGHLAND — SHREVEPORT  •  hold the right-side porch")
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
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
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
	var cover := Vector2(BarricadeSystem.PLAYFIELD_WIDTH + ART_MARGIN * 2.0, BarricadeSystem.PLAYFIELD_HEIGHT + ART_MARGIN * 1.5)
	var sky := _place_sprite(parent, SKY_PATH, Vector2(-ART_MARGIN, -ART_MARGIN * 0.75), cover, -20, "Sky")
	sky.modulate = Color(0.78, 0.76, 0.82, 1) if location_id == "residential" else Color(0.72, 0.70, 0.78, 1)
	var back_h := BarricadeSystem.PLAYABLE_TOP + 24.0 + ART_MARGIN * 0.75
	var backdrop := _place_sprite(
		parent,
		BACKDROP_PATH,
		Vector2(-ART_MARGIN, -ART_MARGIN * 0.75),
		Vector2(cover.x, back_h),
		-18,
		"NeighborhoodBackdrop"
	)
	backdrop.modulate = Color(0.72, 0.70, 0.74, 1)
	var haze := ColorRect.new()
	haze.name = "Haze"
	haze.size = Vector2(cover.x, 160)
	haze.position = Vector2(-ART_MARGIN, 40)
	haze.color = Color(0.16, 0.12, 0.10, 0.10)
	haze.z_index = -17
	_tag(haze)
	parent.add_child(haze)
	var mod := CanvasModulate.new()
	mod.color = Color(0.50, 0.48, 0.56, 1)
	mod.name = "NightModulate"
	_tag(mod)
	parent.add_child(mod)


static func _field(parent: Node2D, location_id: String) -> void:
	var top := BarricadeSystem.PLAYABLE_TOP - 12.0
	var bottom := BarricadeSystem.PLAYABLE_BOTTOM + 80.0
	var field_h := bottom - top
	var bx := BarricadeSystem.BARRICADE_X
	var street := _place_sprite(
		parent,
		STREET_PATH,
		Vector2(-ART_MARGIN, top),
		Vector2(bx + ART_MARGIN - 6.0, field_h),
		-6,
		"Street"
	)
	street.modulate = Color(0.82, 0.80, 0.84, 1)
	var lawn := _place_sprite(
		parent,
		LAWN_PATH,
		Vector2(bx + 6.0, top),
		Vector2(BarricadeSystem.PLAYFIELD_WIDTH - bx + ART_MARGIN, field_h),
		-6,
		"FrontLawn"
	)
	lawn.modulate = Color(0.80, 0.82, 0.78, 1)
	var curb := _place_sprite(
		parent,
		CURB_PATH,
		Vector2(bx - 10.0, top),
		Vector2(16.0, field_h),
		-4,
		"Curb"
	)
	curb.modulate = Color(0.86, 0.84, 0.82, 1)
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
	var spots: Array = [Vector2(140, 90), Vector2(460, 90), Vector2(780, 90), Vector2(1100, 90)]
	if location_id == "commercial":
		spots.append(Vector2(780, 380))
	for i in range(spots.size()):
		var pole := ColorRect.new()
		pole.size = Vector2(4, 80)
		pole.position = spots[i]
		pole.color = Color(0.12, 0.12, 0.1, 1)
		_tag(pole)
		parent.add_child(pole)
		var light := PointLight2D.new()
		light.position = spots[i] + Vector2(2, 40)
		light.color = Color(1.0, 0.72, 0.38, 1) if i == 0 else Color(1.0, 0.78, 0.45, 1)
		light.energy = 1.15 if i == 0 else 0.85
		light.texture_scale = 2.4
		light.z_index = 8
		light.texture = _light_tex()
		_tag(light)
		parent.add_child(light)
		var glow := ColorRect.new()
		glow.size = Vector2(90, 70)
		glow.position = spots[i] + Vector2(-44, 20)
		glow.color = Color(1.0, 0.7, 0.3, 0.07)
		glow.z_index = -3
		_tag(glow)
		parent.add_child(glow)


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
	b.set("lane", 0 if id == "front" else 1)
	b.set("line_top", float(lay.top))
	b.set("section_h", float(lay.section_h))
	var title := Label.new()
	title.name = "Label"
	title.position = Vector2(-40, float(lay.top) - 22.0)
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.9, 0.78, 0.5))
	title.text = "%s  4-box" % id.capitalize()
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
