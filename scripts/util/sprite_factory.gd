class_name SpriteFactory
extends RefCounted

## Loads The Last Stand–style placeholder sheets from assets/.
## Gameplay code keeps calling the same helpers; only the pixels changed.

const CHAR_W := 48
const CHAR_H := 80
const ZOMBIE_W := 48
const ZOMBIE_H := 80
const SURV_W := 40
const SURV_H := 72
const BAR_W := 80
const BAR_H := 100
const TILE := 16
const WEAPON_W := 64
const WEAPON_H := 24

static var _tex: Dictionary = {}
static var _tileset: TileSet


static func character_texture(id: String, frame: int = 0, row: int = 1) -> Texture2D:
	var t := _frame("res://assets/sprites/characters/%s.png" % id, frame % 4, row, CHAR_W, CHAR_H)
	if t:
		return t
	return _character_fallback(id, frame)


static func zombie_texture(kind: String, frame: int = 0, row: int = 0) -> Texture2D:
	var sheet := kind
	var r := row
	if kind == "armored_broken":
		sheet = "armored"
		r = 3
	var t := _frame("res://assets/sprites/zombies/%s.png" % sheet, frame % 4, r, ZOMBIE_W, ZOMBIE_H)
	if t:
		return t
	return _zombie_fallback(kind, frame)


static func survivor_texture(id: String) -> Texture2D:
	var t := _frame("res://assets/sprites/survivors/%s.png" % id, 0, 0, SURV_W, SURV_H)
	if t:
		return t
	return _survivor_fallback(id)


static func barricade_texture(vis: String) -> Texture2D:
	var idx := 0
	match vis:
		"intact":
			idx = 0
		"minor":
			idx = 1
		"significant":
			idx = 2
		"near_collapse":
			idx = 3
		"destroyed":
			idx = 4
		_:
			idx = 0
	var t := _frame("res://assets/sprites/world/barricade_states.png", idx, 0, BAR_W, BAR_H)
	if t:
		return t
	return _barricade_fallback(idx)


static func weapon_texture(id: String) -> Texture2D:
	var t := _load_tex("res://assets/sprites/weapons/%s.png" % id)
	if t:
		return t
	return _load_tex("res://assets/sprites/weapons/pistol.png")


static func muzzle_texture() -> Texture2D:
	var t := _frame("res://assets/sprites/fx/muzzle_flash.png", 1, 0, 24, 16)
	if t:
		return t
	return _load_tex("res://assets/sprites/fx/muzzle_flash.png")


static func blood_texture(frame: int = 0) -> Texture2D:
	return _frame("res://assets/sprites/fx/blood_splatter.png", frame % 4, 0, 16, 16)


static func pickup_texture(kind: String) -> Texture2D:
	return _load_tex("res://assets/sprites/pickups/%s.png" % kind)


static func urban_tileset() -> TileSet:
	if _tileset:
		return _tileset
	var tex: Texture2D = _load_tex("res://assets/tilesets/urban.png")
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	if tex:
		var src := TileSetAtlasSource.new()
		src.texture = tex
		src.texture_region_size = Vector2i(TILE, TILE)
		var cols := int(tex.get_width()) / TILE
		var rows := int(tex.get_height()) / TILE
		for y in range(rows):
			for x in range(cols):
				src.create_tile(Vector2i(x, y))
		ts.add_source(src, 0)
	_tileset = ts
	return ts


static func _load_tex(path: String) -> Texture2D:
	if _tex.has(path):
		return _tex[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	_tex[path] = t
	return t


static func _frame(path: String, col: int, row: int, fw: int, fh: int) -> Texture2D:
	var key := "%s:%d:%d:%d:%d" % [path, col, row, fw, fh]
	if _tex.has(key):
		return _tex[key]
	var base := _load_tex(path)
	if base == null:
		return null
	var a := AtlasTexture.new()
	a.atlas = base
	a.region = Rect2(col * fw, row * fh, fw, fh)
	a.filter_clip = true
	_tex[key] = a
	return a


static func _character_fallback(id: String, frame: int) -> Texture2D:
	var w := CHAR_W
	var h := CHAR_H
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var is_mike := id == "big_mike"
	var body := Color(0.66, 0.35, 0.17) if not is_mike else Color(0.16, 0.16, 0.19)
	var pants := Color(0.5, 0.25, 0.13) if not is_mike else Color(0.11, 0.12, 0.13)
	var skin := Color(0.77, 0.64, 0.52) if not is_mike else Color(0.52, 0.38, 0.28)
	var accent := Color(0.2, 0.23, 0.18) if not is_mike else Color(0.52, 0.13, 0.12)
	var lean := 0
	if frame % 4 == 1:
		lean = 1
	elif frame % 4 == 3:
		lean = -1
	var bw := 18 if is_mike else 14
	var cx := w / 2 + lean
	_rect(img, cx - bw / 2, 28, bw, 30, body)
	_rect(img, cx - bw / 2, 54, bw, 22, pants)
	_rect(img, cx - 7, 14, 14, 16, skin)
	if is_mike:
		_rect(img, cx - 8, 12, 16, 5, Color(0.12, 0.13, 0.14))
		_rect(img, cx - 2, 32, 6, 14, accent)
	else:
		_rect(img, cx + 6, 40, 5, 4, accent)
	_rect(img, cx - 4, 20, 2, 2, Color(0.05, 0.05, 0.06))
	_rect(img, cx + 2, 20, 2, 2, Color(0.05, 0.05, 0.06))
	return ImageTexture.create_from_image(img)


static func _zombie_fallback(kind: String, frame: int) -> Texture2D:
	var img := Image.create(ZOMBIE_W, ZOMBIE_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body := Color(0.2, 0.2, 0.19)
	if kind == "armored":
		body = Color(0.16, 0.17, 0.19)
	elif kind == "armed":
		body = Color(0.27, 0.23, 0.19)
	var skin := Color(0.42, 0.45, 0.38)
	var lean := (frame % 4) - 1
	var cx := ZOMBIE_W / 2 + lean
	_rect(img, cx - 8, 26, 16, 32, body)
	_rect(img, cx - 14, 30, 8, 6, skin.darkened(0.2))
	_rect(img, cx + 6, 32, 12, 5, skin.darkened(0.25))
	_rect(img, cx - 7, 54, 6, 24, body.darkened(0.2))
	_rect(img, cx + 2, 56, 6, 22, body.darkened(0.3))
	_rect(img, cx - 6, 12, 13, 16, skin)
	if kind == "armored" or kind == "armored_broken":
		if kind != "armored_broken":
			_rect(img, cx - 8, 10, 16, 10, Color(0.12, 0.13, 0.15))
	_rect(img, cx - 3, 18, 2, 2, Color(0.77, 0.11, 0.09))
	_rect(img, cx + 2, 18, 2, 2, Color(0.72, 0.1, 0.08))
	_rect(img, cx - 2, 34, 6, 4, Color(0.55, 0.1, 0.09))
	if kind == "armed":
		_rect(img, cx + 10, 34, 14, 3, Color(0.12, 0.12, 0.13))
	return ImageTexture.create_from_image(img)


static func _survivor_fallback(id: String) -> Texture2D:
	var img := Image.create(SURV_W, SURV_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body := Color(0.3, 0.28, 0.26)
	if id == "dee":
		body = Color(0.18, 0.23, 0.24)
	elif id == "kay":
		body = Color(0.23, 0.16, 0.16)
	_rect(img, 12, 24, 16, 28, body)
	_rect(img, 13, 50, 6, 20, Color(0.12, 0.12, 0.14))
	_rect(img, 21, 50, 6, 20, Color(0.1, 0.1, 0.12))
	_rect(img, 14, 12, 12, 14, Color(0.55, 0.42, 0.34))
	return ImageTexture.create_from_image(img)


static func _barricade_fallback(idx: int) -> Texture2D:
	var img := Image.create(BAR_W, BAR_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var heights := [86, 78, 64, 42, 16]
	var hh: int = heights[clampi(idx, 0, 4)]
	_rect(img, 8, BAR_H - hh, 64, hh, Color(0.29, 0.21, 0.15))
	return ImageTexture.create_from_image(img)


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for iy in range(h):
		for ix in range(w):
			var px := x + ix
			var py := y + iy
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
				var dirt := 0.92 + 0.08 * float((px * 13 + py * 7) % 5) / 5.0
				img.set_pixel(px, py, Color(c.r * dirt, c.g * dirt, c.b * dirt, c.a))
