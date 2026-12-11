class_name SpriteFactory
extends RefCounted


static func character_texture(id: String, frame: int = 0) -> Texture2D:
	var w := 48
	var h := 80
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var is_mike := id == "big_mike"
	var body := Color(0.42, 0.28, 0.18) if not is_mike else Color(0.22, 0.18, 0.16)
	var pants := Color(0.12, 0.13, 0.16) if not is_mike else Color(0.14, 0.12, 0.1)
	var skin := Color(0.62, 0.48, 0.38) if not is_mike else Color(0.45, 0.32, 0.24)
	var accent := Color(0.72, 0.45, 0.18) if not is_mike else Color(0.55, 0.16, 0.12)
	var lean := 0
	if frame % 4 == 1:
		lean = 1
	elif frame % 4 == 3:
		lean = -1
	var bw := 18 if is_mike else 14
	var cx := w / 2 + lean
	_rect(img, cx - bw / 2, 28, bw, 30, body)
	_rect(img, cx - bw / 2 - 1, 30, 5, 18, body.darkened(0.15))
	_rect(img, cx + bw / 2 - 4, 30, 5, 18, body.darkened(0.15))
	_rect(img, cx - bw / 2, 54, bw, 22, pants)
	_rect(img, cx - bw / 2 + 1 + lean, 54, 6, 24, pants.darkened(0.1))
	_rect(img, cx + 2 - lean, 54, 6, 24, pants.darkened(0.2))
	_rect(img, cx - 7, 14, 14, 16, skin)
	if is_mike:
		_rect(img, cx - 8, 12, 16, 5, Color(0.08, 0.08, 0.09))
		_rect(img, cx - bw / 2 - 2, 26, bw + 4, 8, accent)
	else:
		_rect(img, cx - 6, 18, 12, 3, Color(0.15, 0.12, 0.1))
		_rect(img, cx + 6, 40, 5, 4, Color(0.18, 0.2, 0.16))
	_rect(img, cx - 4, 20, 2, 2, Color(0.08, 0.08, 0.08))
	_rect(img, cx + 2, 20, 2, 2, Color(0.08, 0.08, 0.08))
	return ImageTexture.create_from_image(img)


static func zombie_texture(kind: String, frame: int = 0) -> Texture2D:
	var w := 48
	var h := 80
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body := Color(0.2, 0.24, 0.16)
	if kind == "armored":
		body = Color(0.18, 0.2, 0.22)
	elif kind == "armed":
		body = Color(0.24, 0.2, 0.14)
	var skin := Color(0.32, 0.38, 0.28)
	var lean := (frame % 4) - 1
	var cx := w / 2 + lean
	_rect(img, cx - 8, 26, 16, 32, body)
	_rect(img, cx - 14, 30, 8, 6, skin.darkened(0.2))
	_rect(img, cx + 6, 32, 12, 5, skin.darkened(0.25))
	_rect(img, cx - 7, 54, 6, 24, body.darkened(0.2))
	_rect(img, cx + 2, 56, 6, 22, body.darkened(0.3))
	_rect(img, cx - 6, 12, 13, 16, skin)
	if kind == "armored":
		_rect(img, cx - 8, 10, 16, 10, Color(0.12, 0.13, 0.14))
		_rect(img, cx - 7, 14, 14, 4, Color(0.08, 0.08, 0.09))
	_rect(img, cx - 3, 18, 2, 2, Color(0.7, 0.12, 0.08))
	_rect(img, cx + 2, 18, 2, 2, Color(0.65, 0.1, 0.07))
	if kind == "armed":
		_rect(img, cx + 10, 34, 14, 3, Color(0.12, 0.12, 0.12))
	return ImageTexture.create_from_image(img)


## Last Stand zombie atlases (see tools/gen_zombie_sprites.py).
const ZOMBIE_FRAME_W := 64
const ZOMBIE_FRAME_H := 96
const ZOMBIE_SHEET_COLS := 6
const ZOMBIE_SHEET_ROWS := 4
const ZOMBIE_SHEET_W := 384
const ZOMBIE_SHEET_H := 384

const ZOMBIE_SHEETS := {
	"skinny": "res://assets/sprites/zombies/skinny.png",
	"skinny_armed": "res://assets/sprites/zombies/skinny_armed.png",
	"bulky": "res://assets/sprites/zombies/bulky.png",
	"bulky_armored": "res://assets/sprites/zombies/bulky_armored.png",
}

static var _zombie_frames: Dictionary = {}


static func zombie_archetype(type_id: String) -> String:
	if type_id == "armored":
		return "bulky"
	return "skinny"


static func zombie_sheet_key(type_id: String, helmet_hp: float = 1.0) -> String:
	if type_id == "armored":
		return "bulky_armored" if helmet_hp > 0.0 else "bulky"
	if type_id == "armed":
		return "skinny_armed"
	return "skinny"


static func zombie_sheet_path(type_id: String, helmet_hp: float = 1.0) -> String:
	return str(ZOMBIE_SHEETS.get(zombie_sheet_key(type_id, helmet_hp), ZOMBIE_SHEETS["skinny"]))


static func zombie_sheet_exists(type_id: String, helmet_hp: float = 1.0) -> bool:
	return ResourceLoader.exists(zombie_sheet_path(type_id, helmet_hp))


static func zombie_frames(type_id: String, helmet_hp: float = 1.0) -> SpriteFrames:
	var key := zombie_sheet_key(type_id, helmet_hp)
	if _zombie_frames.has(key):
		return _zombie_frames[key]
	var frames := _build_zombie_frames(key)
	_zombie_frames[key] = frames
	return frames


static func _build_zombie_frames(key: String) -> SpriteFrames:
	var sf := SpriteFrames.new()
	var path := str(ZOMBIE_SHEETS.get(key, ZOMBIE_SHEETS["skinny"]))
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	var bulky := key.begins_with("bulky")
	var specs := [
		{"name": "idle", "row": 0, "frames": 4, "fps": 5.0, "loop": true},
		{"name": "walk", "row": 1, "frames": 6, "fps": 6.0 if bulky else 10.0, "loop": true},
		{"name": "hit", "row": 2, "frames": 4, "fps": 14.0, "loop": false},
		{"name": "death", "row": 3, "frames": 6, "fps": 10.0, "loop": false},
	]
	for spec in specs:
		var anim: String = spec["name"]
		if not sf.has_animation(anim):
			sf.add_animation(anim)
		sf.set_animation_loop(anim, bool(spec["loop"]))
		sf.set_animation_speed(anim, float(spec["fps"]))
		sf.clear(anim)
		for i in range(int(spec["frames"])):
			if tex:
				var at := AtlasTexture.new()
				at.atlas = tex
				at.filter_clip = true
				at.region = Rect2(i * ZOMBIE_FRAME_W, int(spec["row"]) * ZOMBIE_FRAME_H, ZOMBIE_FRAME_W, ZOMBIE_FRAME_H)
				sf.add_frame(anim, at)
			else:
				var kind := "armored" if bulky else ("armed" if key == "skinny_armed" else "standard")
				sf.add_frame(anim, zombie_texture(kind, i))
	if sf.has_animation("default") and sf.get_animation_names().size() > 1:
		sf.remove_animation("default")
	return sf


static func survivor_texture(id: String) -> Texture2D:
	var img := Image.create(40, 72, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var body := Color(0.3, 0.28, 0.26)
	if id == "dee":
		body = Color(0.25, 0.3, 0.36)
	elif id == "kay":
		body = Color(0.36, 0.24, 0.22)
	_rect(img, 12, 24, 16, 28, body)
	_rect(img, 13, 50, 6, 20, Color(0.12, 0.12, 0.14))
	_rect(img, 21, 50, 6, 20, Color(0.1, 0.1, 0.12))
	_rect(img, 14, 12, 12, 14, Color(0.55, 0.42, 0.34))
	_rect(img, 16, 18, 2, 2, Color(0.05, 0.05, 0.05))
	_rect(img, 22, 18, 2, 2, Color(0.05, 0.05, 0.05))
	return ImageTexture.create_from_image(img)


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for iy in range(h):
		for ix in range(w):
			var px := x + ix
			var py := y + iy
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
				var dirt := 0.92 + 0.08 * float((px * 13 + py * 7) % 5) / 5.0
				img.set_pixel(px, py, Color(c.r * dirt, c.g * dirt, c.b * dirt, c.a))
