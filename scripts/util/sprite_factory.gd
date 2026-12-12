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


static func zombie_sprite_frames(kind: String = "skinny") -> SpriteFrames:
	return ZombieAnimationLibrary.sprite_frames_for(ZombieAnimationLibrary.set_for_type(kind))


static func survivor_sprite_frames(character_id: String = "survivor_1") -> SpriteFrames:
	return SurvivorAnimationLibrary.sprite_frames_for(character_id)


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


static var _weapon_cache: Dictionary = {}
static var _fx_cache: Dictionary = {}

## Grip is the hand attach point in texture pixels. Barrel tip is the muzzle.
## `on_screen_length` is the drawn width in world pixels next to Caleb (~76 px tall).
const PISTOL_ON_SCREEN_MIN := 16.0
const PISTOL_ON_SCREEN_MAX := 22.0
const RIFLE_ON_SCREEN_MIN := 36.0
const RIFLE_ON_SCREEN_MAX := 46.0
const BAT_ON_SCREEN_MIN := 32.0
const BAT_ON_SCREEN_MAX := 38.0

const WEAPON_SPEC := {
	"pistol": {"size": Vector2i(56, 28), "grip": Vector2(12, 20), "barrel_tip": Vector2(54, 10), "on_screen_length": 19.0},
	"hunting_rifle": {"size": Vector2i(108, 32), "grip": Vector2(26, 22), "barrel_tip": Vector2(104, 12), "on_screen_length": 41.0},
	"revolver": {"size": Vector2i(56, 28), "grip": Vector2(12, 20), "barrel_tip": Vector2(52, 10), "on_screen_length": 20.0},
	"shotgun": {"size": Vector2i(96, 28), "grip": Vector2(20, 20), "barrel_tip": Vector2(92, 12), "on_screen_length": 40.0},
	"assault_rifle": {"size": Vector2i(88, 28), "grip": Vector2(22, 20), "barrel_tip": Vector2(84, 11), "on_screen_length": 38.0},
	"baseball_bat": {"size": Vector2i(84, 24), "grip": Vector2(10, 12), "barrel_tip": Vector2(80, 12), "on_screen_length": 35.0},
}


static func weapon_spec(id: String) -> Dictionary:
	if WEAPON_SPEC.has(id):
		return WEAPON_SPEC[id]
	return WEAPON_SPEC["pistol"]


static func weapon_barrel_length(id: String) -> float:
	var spec := weapon_spec(id)
	return float((spec["barrel_tip"] as Vector2).x - (spec["grip"] as Vector2).x)


static func weapon_on_screen_length(id: String) -> float:
	var spec := weapon_spec(id)
	var sz: Vector2i = spec["size"]
	return float(spec.get("on_screen_length", float(sz.x)))


static func weapon_display_scale(id: String) -> float:
	var spec := weapon_spec(id)
	var sz: Vector2i = spec["size"]
	if sz.x <= 0:
		return 1.0
	return weapon_on_screen_length(id) / float(sz.x)


static func weapon_drawn_size(id: String) -> Vector2:
	var spec := weapon_spec(id)
	var sz: Vector2i = spec["size"]
	var s := weapon_display_scale(id)
	return Vector2(float(sz.x) * s, float(sz.y) * s)


static func weapon_texture(id: String) -> Texture2D:
	if _weapon_cache.has(id):
		return _weapon_cache[id]
	var spec := weapon_spec(id)
	var sz: Vector2i = spec["size"]
	var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match id:
		"hunting_rifle":
			_draw_hunting_rifle(img)
		"revolver":
			_draw_pistol(img)
			_rect(img, 22, 8, 10, 8, Color(0.28, 0.22, 0.16))
		"shotgun":
			_draw_hunting_rifle(img)
		"assault_rifle":
			_draw_pistol(img)
			_rect(img, 28, 6, 40, 5, Color(0.18, 0.2, 0.18))
		"baseball_bat":
			_draw_baseball_bat(img)
		_:
			_draw_pistol(img)
	var tex := ImageTexture.create_from_image(img)
	_weapon_cache[id] = tex
	return tex


static func muzzle_flash_texture() -> Texture2D:
	if _fx_cache.has("muzzle"):
		return _fx_cache["muzzle"]
	var img := Image.create(28, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 0, 6, 10, 4, Color(1.0, 0.92, 0.45, 0.95))
	_rect(img, 8, 4, 12, 8, Color(1.0, 0.72, 0.22, 0.9))
	_rect(img, 16, 2, 8, 12, Color(1.0, 0.55, 0.12, 0.75))
	_rect(img, 22, 5, 6, 6, Color(1.0, 0.95, 0.7, 0.55))
	_rect(img, 4, 1, 3, 3, Color(1.0, 0.85, 0.3, 0.7))
	_rect(img, 4, 12, 3, 3, Color(1.0, 0.85, 0.3, 0.7))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["muzzle"] = tex
	return tex


static func stomach_gore_texture(level: int = 1) -> Texture2D:
	var lv := clampi(level, 1, 3)
	var key := "stomach_gore_%d" % lv
	if _fx_cache.has(key):
		return _fx_cache[key]
	var img := Image.create(36, 44, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	## Torn tank + missing flesh cavity + viscera, scaled by gore level.
	var hole := 7 + lv * 3
	var cx := 18
	var cy := 16
	_rect(img, cx - hole, cy - hole + 2, hole * 2, hole * 2 - 2, Color(0.12, 0.03, 0.03, 0.98))
	_rect(img, cx - hole + 2, cy - hole + 4, hole * 2 - 4, hole * 2 - 6, Color(0.42, 0.05, 0.04, 0.96))
	_rect(img, cx - 4, cy - 3, 8, 8, Color(0.62, 0.08, 0.06, 1.0))
	_rect(img, cx - 2, cy - 1, 4, 4, Color(0.18, 0.02, 0.02, 1.0))
	## Ragged flesh chunks around the cavity.
	_rect(img, cx - hole - 2, cy - 2, 4, 5, Color(0.55, 0.18, 0.14, 0.95))
	_rect(img, cx + hole - 2, cy, 4, 6, Color(0.5, 0.12, 0.1, 0.92))
	_rect(img, cx - 3, cy - hole, 7, 3, Color(0.72, 0.22, 0.18, 0.9))
	## Blood drips that hang off the gut while walking.
	var drip_h := 8 + lv * 5
	_rect(img, cx - 1, cy + hole - 2, 3, drip_h, Color(0.48, 0.05, 0.05, 0.95))
	_rect(img, cx - 5, cy + hole, 2, drip_h - 3, Color(0.38, 0.04, 0.04, 0.88))
	_rect(img, cx + 4, cy + hole - 1, 2, drip_h - 2, Color(0.42, 0.04, 0.04, 0.9))
	if lv >= 2:
		_rect(img, cx - hole + 1, cy + 2, 5, 4, Color(0.28, 0.04, 0.03, 1.0))
		_rect(img, cx + 2, cy + hole + 4, 3, drip_h - 1, Color(0.5, 0.06, 0.05, 0.92))
	if lv >= 3:
		_rect(img, cx - 8, cy + 4, 6, 5, Color(0.2, 0.02, 0.02, 1.0))
		_rect(img, cx - 6, cy + hole + 6, 4, 8, Color(0.44, 0.05, 0.04, 0.9))
		_rect(img, cx + 6, cy - 4, 5, 4, Color(0.58, 0.1, 0.08, 0.85))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache[key] = tex
	return tex


static func severed_arm_texture() -> Texture2D:
	if _fx_cache.has("severed_arm"):
		return _fx_cache["severed_arm"]
	var img := Image.create(22, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var skin := Color(0.42, 0.48, 0.36, 1)
	var skin_d := Color(0.28, 0.32, 0.22, 1)
	## Upper arm + forearm + hand, bloody shoulder stump at top.
	_rect(img, 6, 8, 10, 16, skin)
	_rect(img, 7, 22, 8, 12, skin_d)
	_rect(img, 8, 32, 7, 6, skin)
	_rect(img, 14, 34, 5, 4, skin_d)
	_rect(img, 4, 0, 14, 10, Color(0.55, 0.08, 0.06, 1))
	_rect(img, 6, 2, 10, 6, Color(0.28, 0.04, 0.03, 1))
	_rect(img, 8, 4, 6, 4, Color(0.7, 0.12, 0.08, 1))
	_rect(img, 5, 10, 3, 8, Color(0.5, 0.06, 0.05, 0.9))
	_rect(img, 12, 18, 2, 10, Color(0.38, 0.05, 0.04, 0.85))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["severed_arm"] = tex
	return tex


static func arm_stump_texture() -> Texture2D:
	if _fx_cache.has("arm_stump"):
		return _fx_cache["arm_stump"]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 3, 3, 10, 10, Color(0.5, 0.08, 0.06, 1))
	_rect(img, 5, 5, 6, 6, Color(0.22, 0.03, 0.03, 1))
	_rect(img, 6, 6, 4, 4, Color(0.68, 0.12, 0.08, 1))
	_rect(img, 7, 11, 2, 4, Color(0.42, 0.05, 0.04, 0.9))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["arm_stump"] = tex
	return tex


static func gore_texture_has_flesh_and_blood(tex: Texture2D) -> bool:
	if tex == null:
		return false
	var img: Image = tex.get_image()
	if img == null:
		return false
	var saw_dark := false
	var saw_blood := false
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var p := img.get_pixel(x, y)
			if p.a < 0.4:
				continue
			if p.r > 0.3 and p.r > p.g + 0.12 and p.r > p.b + 0.1:
				saw_blood = true
			if p.r + p.g + p.b < 0.55:
				saw_dark = true
			if saw_dark and saw_blood:
				return true
	return saw_dark and saw_blood


static func blood_burst_texture() -> Texture2D:
	if _fx_cache.has("blood"):
		return _fx_cache["blood"]
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 8, 8, 6, 6, Color(0.55, 0.08, 0.07, 0.95))
	_rect(img, 4, 9, 4, 3, Color(0.42, 0.06, 0.05, 0.85))
	_rect(img, 14, 7, 5, 4, Color(0.48, 0.07, 0.06, 0.8))
	_rect(img, 9, 3, 3, 5, Color(0.38, 0.05, 0.05, 0.75))
	_rect(img, 6, 14, 4, 4, Color(0.32, 0.04, 0.04, 0.7))
	_rect(img, 15, 13, 3, 3, Color(0.45, 0.08, 0.06, 0.65))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blood"] = tex
	return tex


static func blood_spray_frames() -> SpriteFrames:
	if _fx_cache.has("spray_frames"):
		return _fx_cache["spray_frames"]
	var sf := SpriteFrames.new()
	sf.add_animation("spray")
	sf.set_animation_speed("spray", 16.0)
	sf.set_animation_loop("spray", false)
	for i in range(6):
		sf.add_frame("spray", _blood_spray_frame(i))
	_fx_cache["spray_frames"] = sf
	return sf


static func _blood_spray_frame(frame: int) -> Texture2D:
	var img := Image.create(96, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var reach := 22 + frame * 12
	var fan := 4 + frame * 2
	var core := Color(0.68, 0.07, 0.06, 0.97 - float(frame) * 0.07)
	var mid := Color(0.5, 0.05, 0.05, 0.85 - float(frame) * 0.07)
	var mist := Color(0.4, 0.04, 0.04, 0.5)
	_rect(img, 0, 20, reach, 6, core)
	_rect(img, 6, 16, reach - 2, 14, mid)
	_rect(img, 12, 12, maxi(reach - 10, 6), 22, mist)
	for k in range(6):
		var y: int = 10 + k * 5 + (frame % 3)
		var len: int = reach - 8 - k * 4
		if len > 5:
			_rect(img, 14 + k * 2, y, len, 3, Color(0.58, 0.06, 0.05, 0.78))
	_rect(img, reach - 6, 16 - fan, 10, 4 + fan * 2, Color(0.52, 0.05, 0.04, 0.6))
	_rect(img, 2, 18, 10, 10, Color(0.78, 0.1, 0.08, 0.98))
	_rect(img, reach - 12, 14, 8, 4, Color(0.45, 0.04, 0.04, 0.45))
	return ImageTexture.create_from_image(img)


static func blood_mist_texture() -> Texture2D:
	if _fx_cache.has("mist"):
		return _fx_cache["mist"]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 20, 20, 24, 24, Color(0.58, 0.07, 0.06, 0.58))
	_rect(img, 14, 16, 36, 30, Color(0.44, 0.05, 0.05, 0.36))
	_rect(img, 8, 12, 48, 40, Color(0.32, 0.04, 0.04, 0.18))
	_rect(img, 22, 22, 16, 16, Color(0.74, 0.1, 0.08, 0.75))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["mist"] = tex
	return tex


static func blood_droplet_texture() -> Texture2D:
	if _fx_cache.has("droplet"):
		return _fx_cache["droplet"]
	var img := Image.create(10, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 4, 0, 3, 4, Color(0.68, 0.08, 0.06, 0.98))
	_rect(img, 2, 4, 6, 7, Color(0.52, 0.06, 0.05, 0.95))
	_rect(img, 4, 11, 3, 3, Color(0.38, 0.04, 0.04, 0.88))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["droplet"] = tex
	return tex


static func blood_ground_decal_texture() -> Texture2D:
	if _fx_cache.has("decal"):
		return _fx_cache["decal"]
	var img := Image.create(72, 28, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 10, 8, 52, 12, Color(0.26, 0.03, 0.03, 0.92))
	_rect(img, 16, 4, 38, 18, Color(0.32, 0.04, 0.04, 0.8))
	_rect(img, 4, 10, 14, 8, Color(0.2, 0.02, 0.02, 0.72))
	_rect(img, 52, 9, 14, 10, Color(0.22, 0.03, 0.03, 0.68))
	_rect(img, 26, 2, 16, 6, Color(0.4, 0.05, 0.04, 0.58))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["decal"] = tex
	return tex


static func _draw_baseball_bat(img: Image) -> void:
	var outline := Color(0.12, 0.07, 0.04, 1)
	var wood := Color(0.62, 0.4, 0.18, 1)
	var wood_h := Color(0.78, 0.54, 0.26, 1)
	var wood_d := Color(0.42, 0.25, 0.1, 1)
	var grain := Color(0.5, 0.3, 0.12, 1)
	var tape := Color(0.82, 0.78, 0.68, 1)
	var tape_d := Color(0.58, 0.54, 0.44, 1)
	var knob := Color(0.36, 0.2, 0.08, 1)
	# Outline silhouette — knob, handle, tapering barrel.
	_rect(img, 1, 8, 8, 8, outline)
	_rect(img, 6, 9, 18, 6, outline)
	_rect(img, 22, 8, 22, 8, outline)
	_rect(img, 42, 6, 26, 12, outline)
	_rect(img, 66, 5, 16, 14, outline)
	# Knob.
	_rect(img, 2, 9, 6, 6, knob)
	_rect(img, 3, 10, 4, 2, wood_h)
	# Taped handle.
	_rect(img, 8, 10, 16, 4, tape)
	_rect(img, 8, 10, 16, 1, tape_d)
	for i in range(4):
		_rect(img, 9 + i * 4, 11, 2, 3, tape_d)
	# Mid taper / throat.
	_rect(img, 24, 9, 20, 6, wood_d)
	_rect(img, 26, 10, 16, 2, wood_h)
	# Barrel.
	_rect(img, 44, 7, 24, 10, wood)
	_rect(img, 46, 8, 20, 2, wood_h)
	_rect(img, 48, 13, 18, 3, wood_d)
	_rect(img, 50, 9, 14, 1, grain)
	_rect(img, 52, 11, 12, 1, grain)
	# Sweet spot / barrel end.
	_rect(img, 68, 6, 13, 12, wood)
	_rect(img, 70, 7, 9, 3, wood_h)
	_rect(img, 71, 14, 8, 3, wood_d)
	_rect(img, 78, 9, 3, 6, wood_d)
	_rect(img, 79, 10, 2, 4, Color(0.22, 0.12, 0.06, 1))


static func _draw_pistol(img: Image) -> void:
	var outline := Color(0.07, 0.06, 0.05, 1)
	var steel := Color(0.42, 0.44, 0.48, 1)
	var steel_d := Color(0.22, 0.23, 0.26, 1)
	var steel_h := Color(0.72, 0.74, 0.78, 1)
	var slide := Color(0.36, 0.38, 0.42, 1)
	var grip := Color(0.32, 0.2, 0.12, 1)
	var grip_h := Color(0.46, 0.3, 0.16, 1)
	var guard := Color(0.16, 0.16, 0.18, 1)
	# Outline silhouette.
	_rect(img, 9, 3, 38, 12, outline)
	_rect(img, 44, 6, 11, 8, outline)
	_rect(img, 3, 11, 16, 16, outline)
	_rect(img, 13, 12, 14, 12, outline)
	# Metallic slide with rear serrations and top highlight.
	_rect(img, 10, 4, 36, 10, slide)
	_rect(img, 10, 4, 36, 3, steel_h)
	_rect(img, 10, 12, 36, 2, steel_d)
	for i in range(6):
		_rect(img, 12 + i * 2, 6, 1, 6, steel_d)
	# Barrel + front sight.
	_rect(img, 45, 7, 9, 6, steel_d)
	_rect(img, 45, 7, 9, 2, steel)
	_rect(img, 51, 5, 3, 3, steel_h)
	_rect(img, 52, 8, 2, 3, Color(0.1, 0.1, 0.12, 1))
	# Rear sight.
	_rect(img, 12, 3, 5, 3, steel_d)
	_rect(img, 13, 3, 3, 2, steel_h)
	# Frame / trigger guard / trigger.
	_rect(img, 16, 13, 16, 3, steel)
	_rect(img, 15, 14, 13, 9, outline)
	_rect(img, 16, 15, 11, 7, guard)
	_rect(img, 18, 16, 7, 5, Color(0, 0, 0, 0))
	_rect(img, 20, 16, 2, 5, steel_d)
	# Angled polymer / wood grip.
	_rect(img, 4, 12, 13, 4, grip_h)
	_rect(img, 5, 15, 12, 4, grip)
	_rect(img, 6, 18, 11, 4, grip.darkened(0.08))
	_rect(img, 7, 21, 10, 5, grip.darkened(0.16))
	_rect(img, 6, 14, 2, 11, grip_h)
	_rect(img, 8, 24, 8, 2, outline)


static func _draw_hunting_rifle(img: Image) -> void:
	var outline := Color(0.08, 0.05, 0.03, 1)
	var wood := Color(0.48, 0.3, 0.14, 1)
	var wood_d := Color(0.32, 0.18, 0.08, 1)
	var wood_h := Color(0.62, 0.42, 0.2, 1)
	var steel := Color(0.22, 0.23, 0.26, 1)
	var steel_h := Color(0.55, 0.56, 0.6, 1)
	var steel_d := Color(0.12, 0.12, 0.14, 1)
	# Stock + forend silhouette.
	_rect(img, 1, 12, 30, 18, outline)
	_rect(img, 46, 13, 34, 10, outline)
	_rect(img, 24, 8, 28, 12, outline)
	_rect(img, 48, 8, 57, 9, outline)
	# Warm wooden stock and recoil pad.
	_rect(img, 2, 13, 12, 16, wood_d)
	_rect(img, 2, 13, 3, 16, Color(0.18, 0.1, 0.08, 1))
	_rect(img, 12, 12, 16, 10, wood)
	_rect(img, 14, 14, 12, 3, wood_h)
	_rect(img, 18, 18, 12, 11, wood_d)
	_rect(img, 20, 20, 8, 8, wood)
	# Receiver / bolt.
	_rect(img, 28, 9, 22, 8, steel)
	_rect(img, 28, 9, 22, 2, steel_h)
	_rect(img, 34, 7, 10, 3, steel_d)
	_rect(img, 42, 6, 4, 4, steel_h)
	# Mounted scope.
	_rect(img, 38, 2, 24, 6, outline)
	_rect(img, 39, 3, 22, 4, steel_d)
	_rect(img, 40, 3, 5, 4, Color(0.18, 0.32, 0.28, 1))
	_rect(img, 55, 3, 5, 4, Color(0.16, 0.3, 0.26, 1))
	_rect(img, 46, 2, 8, 2, steel_h)
	_rect(img, 48, 8, 3, 2, steel)
	# Trigger guard.
	_rect(img, 27, 16, 12, 8, outline)
	_rect(img, 28, 17, 10, 6, steel_d)
	_rect(img, 30, 18, 6, 4, Color(0, 0, 0, 0))
	_rect(img, 32, 17, 2, 5, steel)
	# Forend wood under the barrel.
	_rect(img, 48, 14, 30, 8, wood)
	_rect(img, 50, 15, 24, 2, wood_h)
	_rect(img, 52, 18, 20, 3, wood_d)
	# Long dark steel barrel.
	_rect(img, 48, 9, 56, 5, steel_d)
	_rect(img, 48, 9, 56, 2, steel)
	_rect(img, 100, 8, 6, 6, steel_d)
	_rect(img, 102, 10, 3, 3, Color(0.08, 0.08, 0.1, 1))
	_rect(img, 96, 8, 2, 2, steel_h)


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for iy in range(h):
		for ix in range(w):
			var px := x + ix
			var py := y + iy
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
				if c.a <= 0.001:
					img.set_pixel(px, py, Color(0, 0, 0, 0))
					continue
				var dirt := 0.92 + 0.08 * float((px * 13 + py * 7) % 5) / 5.0
				img.set_pixel(px, py, Color(c.r * dirt, c.g * dirt, c.b * dirt, c.a))
