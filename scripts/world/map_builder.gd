class_name MapBuilder
extends RefCounted


static func build(parent: Node2D, location_id: String) -> Dictionary:
	_clear_built(parent)
	var loc: LocationData = Catalog.get_location(location_id)
	var ground_y: float = loc.ground_y if loc else 560.0
	var info := {
		"location_id": location_id,
		"ground_y": ground_y,
		"barricade_ids": loc.barricade_ids if loc else PackedStringArray(["front"]),
		"lane_count": loc.lane_count if loc else 1,
		"spawn_points": [],
		"player_spawns": [],
		"posts": [],
	}
	_sky(parent, location_id)
	_ground(parent, ground_y)
	_houses(parent, ground_y, location_id)
	_cars(parent, ground_y, location_id)
	_fences(parent, ground_y)
	_lights(parent, ground_y, location_id)
	info.player_spawns = [Vector2(180, ground_y - 4), Vector2(240, ground_y - 4)]
	if location_id == "commercial":
		info.spawn_points = [Vector2(1240, ground_y - 40), Vector2(1240, ground_y - 40)]
		info.posts = [{"id": "front", "pos": Vector2(390, ground_y - 8), "facing": 1.0}, {"id": "alley", "pos": Vector2(680, ground_y - 8), "facing": 1.0}]
		_add_barricade(parent, "front", Vector2(470, ground_y), 0)
		_add_barricade(parent, "alley", Vector2(760, ground_y), 1)
		_label(parent, Vector2(520, 18), "LINE AVE — SMALL COMMERCIAL  •  two approaches")
	else:
		info.spawn_points = [Vector2(1260, ground_y - 40)]
		info.posts = [{"id": "front", "pos": Vector2(430, ground_y - 8), "facing": 1.0}]
		_add_barricade(parent, "front", Vector2(520, ground_y), 0)
		_label(parent, Vector2(520, 18), "HIGHLAND — SHREVEPORT  •  hold the porch")
	parent.set_meta("map_info", info)
	return info


static func _clear_built(parent: Node2D) -> void:
	for c in parent.get_children():
		if c.is_in_group("map_built"):
			c.queue_free()


static func _tag(n: Node) -> void:
	n.add_to_group("map_built")


static func _sky(parent: Node2D, location_id: String) -> void:
	var sky := ColorRect.new()
	sky.size = Vector2(1600, 720)
	sky.position = Vector2(-80, -40)
	sky.color = Color(0.05, 0.045, 0.07, 1) if location_id == "residential" else Color(0.045, 0.04, 0.055, 1)
	sky.z_index = -20
	_tag(sky)
	parent.add_child(sky)
	var haze := ColorRect.new()
	haze.size = Vector2(1600, 180)
	haze.position = Vector2(-80, 300)
	haze.color = Color(0.18, 0.1, 0.05, 0.18)
	haze.z_index = -19
	_tag(haze)
	parent.add_child(haze)
	var mod := CanvasModulate.new()
	mod.color = Color(0.42, 0.4, 0.48, 1)
	mod.name = "NightModulate"
	_tag(mod)
	parent.add_child(mod)


static func _ground(parent: Node2D, ground_y: float) -> void:
	var street := ColorRect.new()
	street.size = Vector2(1600, 220)
	street.position = Vector2(-80, ground_y)
	street.color = Color(0.09, 0.08, 0.07, 1)
	street.z_index = -5
	_tag(street)
	parent.add_child(street)
	var curb := ColorRect.new()
	curb.size = Vector2(1600, 10)
	curb.position = Vector2(-80, ground_y - 4)
	curb.color = Color(0.16, 0.14, 0.12, 1)
	_tag(curb)
	parent.add_child(curb)
	var yard := ColorRect.new()
	yard.size = Vector2(560, 16)
	yard.position = Vector2(0, ground_y - 8)
	yard.color = Color(0.1, 0.14, 0.08, 1)
	_tag(yard)
	parent.add_child(yard)
	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(2000, 40)
	shape.shape = rect
	body.position = Vector2(640, ground_y + 22)
	body.collision_layer = 1
	body.add_child(shape)
	_tag(body)
	parent.add_child(body)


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
		p.size = Vector2(w * 0.7, 8)
		p.position = pos + Vector2(10, h)
		p.color = Color(0.18, 0.12, 0.08, 1)
		_tag(p)
		parent.add_child(p)


static func _houses(parent: Node2D, ground_y: float, location_id: String) -> void:
	if location_id == "commercial":
		_house(parent, Vector2(40, ground_y - 168), 210, 168, true, false)
		_house(parent, Vector2(270, ground_y - 128), 90, 128, true, false)
		var store := ColorRect.new()
		store.size = Vector2(280, 150)
		store.position = Vector2(40, ground_y - 150)
		store.color = Color(0.16, 0.15, 0.16, 1)
		store.z_index = -8
		_tag(store)
		parent.add_child(store)
		var awning := ColorRect.new()
		awning.size = Vector2(280, 14)
		awning.position = Vector2(40, ground_y - 78)
		awning.color = Color(0.28, 0.12, 0.1, 1)
		_tag(awning)
		parent.add_child(awning)
	else:
		_house(parent, Vector2(36, ground_y - 176), 150, 176, true, true)
		_house(parent, Vector2(640, ground_y - 150), 120, 150, true, false)
		_house(parent, Vector2(790, ground_y - 132), 100, 132, true, false)
		_house(parent, Vector2(960, ground_y - 160), 130, 160, true, false)
		var bush := ColorRect.new()
		bush.size = Vector2(40, 22)
		bush.position = Vector2(200, ground_y - 22)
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


static func _cars(parent: Node2D, ground_y: float, location_id: String) -> void:
	_car(parent, Vector2(580, ground_y - 28), true)
	_car(parent, Vector2(880, ground_y - 28), true)
	if location_id == "commercial":
		_car(parent, Vector2(1040, ground_y - 28), true)
		_car(parent, Vector2(300, ground_y - 28), false)


static func _fences(parent: Node2D, ground_y: float) -> void:
	for i in range(8):
		var post := ColorRect.new()
		post.size = Vector2(4, 36)
		post.position = Vector2(250 + i * 28, ground_y - 36)
		post.color = Color(0.25, 0.22, 0.18, 1)
		_tag(post)
		parent.add_child(post)
	var rail := ColorRect.new()
	rail.size = Vector2(220, 3)
	rail.position = Vector2(250, ground_y - 24)
	rail.color = Color(0.3, 0.26, 0.2, 1)
	_tag(rail)
	parent.add_child(rail)


static func _lights(parent: Node2D, ground_y: float, location_id: String) -> void:
	var spots: Array = [Vector2(160, ground_y - 150), Vector2(520, ground_y - 170), Vector2(900, ground_y - 170)]
	if location_id == "commercial":
		spots.append(Vector2(760, ground_y - 150))
	for i in range(spots.size()):
		var pole := ColorRect.new()
		pole.size = Vector2(4, 150)
		pole.position = spots[i]
		pole.color = Color(0.12, 0.12, 0.1, 1)
		_tag(pole)
		parent.add_child(pole)
		var light := PointLight2D.new()
		light.position = spots[i] + Vector2(2, 8)
		light.color = Color(1.0, 0.72, 0.38, 1) if i == 0 else Color(1.0, 0.78, 0.45, 1)
		light.energy = 1.15 if i == 0 else 0.85
		light.texture_scale = 2.4
		light.z_index = 8
		var tex := _light_tex()
		light.texture = tex
		_tag(light)
		parent.add_child(light)
		var glow := ColorRect.new()
		glow.size = Vector2(90, 70)
		glow.position = spots[i] + Vector2(-44, 8)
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


static func _add_barricade(parent: Node2D, id: String, pos: Vector2, lane: int) -> void:
	var b := Node2D.new()
	b.name = "Barricade_%s" % id
	b.position = pos
	b.set_script(load("res://scripts/world/barricade.gd"))
	b.set("barricade_id", id)
	b.set("lane", lane)
	var posts := ColorRect.new()
	posts.name = "Posts"
	posts.size = Vector2(18, 90)
	posts.position = Vector2(-9, -90)
	posts.color = Color(0.2, 0.14, 0.1, 1)
	b.add_child(posts)
	var body := ColorRect.new()
	body.name = "Body"
	body.size = Vector2(70, 86)
	body.position = Vector2(-35, -86)
	body.color = Color(0.38, 0.28, 0.18, 0.95)
	b.add_child(body)
	var lab := Label.new()
	lab.name = "Label"
	lab.position = Vector2(-40, -110)
	lab.add_theme_font_size_override("font_size", 12)
	lab.add_theme_color_override("font_color", Color(0.9, 0.78, 0.5))
	b.add_child(lab)
	var col := StaticBody2D.new()
	var sh := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(70, 86)
	sh.shape = r
	col.position = Vector2(0, -43)
	col.collision_layer = 8
	col.collision_mask = 0
	col.add_child(sh)
	b.add_child(col)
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
