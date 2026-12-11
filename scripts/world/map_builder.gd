class_name MapBuilder
extends RefCounted

## Night-defense layout. Collision, spawn points, and barricade IDs stay fixed;
## only the pixels (tiles + Last Stand placeholder sprites) changed.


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
	_cover(parent, ground_y, location_id)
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


static func _spr(parent: Node2D, path: String, pos: Vector2, z: int, target_size: Vector2 = Vector2.ZERO) -> Sprite2D:
	var s := Sprite2D.new()
	if ResourceLoader.exists(path):
		s.texture = load(path)
	s.centered = false
	s.position = pos
	s.z_index = z
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if target_size != Vector2.ZERO and s.texture:
		var sz := s.texture.get_size()
		if sz.x > 0.0 and sz.y > 0.0:
			s.scale = Vector2(target_size.x / sz.x, target_size.y / sz.y)
	_tag(s)
	parent.add_child(s)
	return s


static func _sky(parent: Node2D, location_id: String) -> void:
	var path := "res://assets/sprites/world/sky_commercial.png" if location_id == "commercial" else "res://assets/sprites/world/sky_residential.png"
	_spr(parent, path, Vector2(-80, -40), -20)
	var sil := _spr(parent, "res://assets/sprites/world/city_silhouette.png", Vector2(-40, 250), -18)
	sil.modulate = Color(0.85, 0.85, 0.9, 0.9)
	var mod := CanvasModulate.new()
	mod.color = Color(0.62, 0.6, 0.66, 1)
	mod.name = "NightModulate"
	_tag(mod)
	parent.add_child(mod)


static func _ground(parent: Node2D, ground_y: float) -> void:
	var tm := TileMapLayer.new()
	tm.name = "GroundTiles"
	tm.tile_set = SpriteFactory.urban_tileset()
	tm.z_index = -5
	tm.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tag(tm)
	parent.add_child(tm)
	var gy := int(ground_y / float(SpriteFactory.TILE))
	for x in range(-8, 108):
		tm.set_cell(Vector2i(x, gy - 1), 0, Vector2i(0, 2))
		for y in range(gy, gy + 14):
			var atlas := Vector2i(absi(x + y * 3) % 8, 0)
			if y == gy + 4:
				atlas = Vector2i(8 + absi(x) % 4, 0)
			if (x * 13 + y * 7) % 19 == 0:
				atlas = Vector2i(12 + absi(x) % 4, 0)
			tm.set_cell(Vector2i(x, y), 0, atlas)
		if x < 35:
			tm.set_cell(Vector2i(x, gy - 1), 0, Vector2i(8 + absi(x) % 4, 2))
			tm.set_cell(Vector2i(x, gy - 2), 0, Vector2i(12 + absi(x) % 4, 2))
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


static func _houses(parent: Node2D, ground_y: float, location_id: String) -> void:
	if location_id == "commercial":
		_spr(parent, "res://assets/sprites/props/shop_wide.png", Vector2(40, ground_y - 168), -8, Vector2(210, 168))
		_spr(parent, "res://assets/sprites/props/shop_narrow.png", Vector2(270, ground_y - 128), -8, Vector2(90, 128))
		_spr(parent, "res://assets/sprites/props/storefront.png", Vector2(40, ground_y - 150), -7, Vector2(280, 150))
	else:
		_spr(parent, "res://assets/sprites/props/house_porch.png", Vector2(36, ground_y - 176), -8, Vector2(150, 176))
		_spr(parent, "res://assets/sprites/props/house_mid.png", Vector2(640, ground_y - 150), -8, Vector2(120, 150))
		_spr(parent, "res://assets/sprites/props/house_small.png", Vector2(790, ground_y - 132), -8, Vector2(100, 132))
		_spr(parent, "res://assets/sprites/props/house_tall.png", Vector2(960, ground_y - 160), -8, Vector2(130, 160))
		_spr(parent, "res://assets/sprites/props/dumpster.png", Vector2(200, ground_y - 36), -4)


static func _cars(parent: Node2D, ground_y: float, location_id: String) -> void:
	_spr(parent, "res://assets/sprites/props/car_wreck.png", Vector2(580, ground_y - 36), -4)
	_spr(parent, "res://assets/sprites/props/car_wreck.png", Vector2(880, ground_y - 36), -4)
	if location_id == "commercial":
		_spr(parent, "res://assets/sprites/props/car_wreck.png", Vector2(1040, ground_y - 36), -4)
		_spr(parent, "res://assets/sprites/props/car.png", Vector2(300, ground_y - 36), -4)


static func _fences(parent: Node2D, ground_y: float) -> void:
	for i in range(5):
		_spr(parent, "res://assets/sprites/props/fence.png", Vector2(250 + i * 48, ground_y - 44), -4)


static func _cover(parent: Node2D, ground_y: float, location_id: String) -> void:
	_spr(parent, "res://assets/sprites/props/crate.png", Vector2(360, ground_y - 28), -3)
	_spr(parent, "res://assets/sprites/props/crate.png", Vector2(392, ground_y - 28), -3)
	if location_id == "commercial":
		_spr(parent, "res://assets/sprites/props/dumpster.png", Vector2(700, ground_y - 36), -4)
		_spr(parent, "res://assets/sprites/props/crate.png", Vector2(820, ground_y - 28), -3)


static func _lights(parent: Node2D, ground_y: float, location_id: String) -> void:
	var spots: Array = [Vector2(160, ground_y - 160), Vector2(520, ground_y - 160), Vector2(900, ground_y - 160)]
	if location_id == "commercial":
		spots.append(Vector2(760, ground_y - 160))
	for i in range(spots.size()):
		_spr(parent, "res://assets/sprites/props/streetlight.png", spots[i] + Vector2(-8, 0), -2)
		var light := PointLight2D.new()
		light.position = spots[i] + Vector2(4, 10)
		light.color = Color(1.0, 0.78, 0.5, 1) if i == 0 else Color(0.95, 0.82, 0.62, 1)
		light.energy = 1.05 if i == 0 else 0.8
		light.texture_scale = 2.4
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
	posts.color = Color(0.2, 0.14, 0.1, 0)
	posts.visible = false
	b.add_child(posts)
	var body := ColorRect.new()
	body.name = "Body"
	body.size = Vector2(70, 86)
	body.position = Vector2(-35, -86)
	body.color = Color(0.38, 0.28, 0.18, 0)
	body.visible = false
	b.add_child(body)
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.centered = false
	spr.position = Vector2(-40, -100)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.texture = SpriteFactory.barricade_texture("intact")
	spr.z_index = 2
	b.add_child(spr)
	var lab := Label.new()
	lab.name = "Label"
	lab.position = Vector2(-40, -118)
	lab.add_theme_font_size_override("font_size", 12)
	lab.add_theme_color_override("font_color", Color(0.82, 0.8, 0.74))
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
	lab.add_theme_color_override("font_color", Color(0.72, 0.72, 0.7, 0.85))
	_tag(lab)
	parent.add_child(lab)
