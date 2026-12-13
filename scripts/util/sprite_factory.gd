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
	if kind == "armored" or kind == "riot_police" or kind == "riot_police_bare":
		body = Color(0.16, 0.18, 0.22)
	elif kind == "armed":
		body = Color(0.24, 0.2, 0.14)
	elif kind == "heavy":
		body = Color(0.28, 0.16, 0.14)
	elif kind == "fat":
		body = Color(0.78, 0.74, 0.68)
	elif kind == "zombie_dog" or kind == "dog" or kind == "hound":
		body = Color(0.22, 0.18, 0.14)
	elif kind == "hoodie_skinny" or kind == "hoodie":
		body = Color(0.18, 0.20, 0.22)
	var skin := Color(0.32, 0.38, 0.28)
	if kind == "heavy":
		skin = Color(0.42, 0.34, 0.28)
	elif kind == "fat":
		skin = Color(0.28, 0.18, 0.12)
	elif kind == "zombie_dog" or kind == "dog" or kind == "hound":
		skin = Color(0.55, 0.48, 0.40)
	elif kind == "hoodie_skinny" or kind == "hoodie":
		skin = Color(0.36, 0.30, 0.24)
	var lean := (frame % 4) - 1
	var cx := w / 2 + lean
	var bw := 22 if kind == "heavy" or kind == "fat" else 16
	_rect(img, cx - bw / 2, 26, bw, 32, body)
	_rect(img, cx - 14, 30, 8, 6, skin.darkened(0.2))
	_rect(img, cx + 6, 32, 12, 5, skin.darkened(0.25))
	var pants := Color(0.18, 0.18, 0.22) if kind == "fat" else body.darkened(0.2)
	_rect(img, cx - 7, 54, 6, 24, pants)
	_rect(img, cx + 2, 56, 6, 22, pants.darkened(0.15))
	_rect(img, cx - 6, 12, 13, 16, skin)
	if kind == "armored" or kind == "riot_police":
		_rect(img, cx - 8, 10, 16, 10, Color(0.12, 0.13, 0.14))
		_rect(img, cx - 7, 14, 14, 4, Color(0.08, 0.08, 0.09))
		_rect(img, cx - 9, 26, 18, 12, Color(0.10, 0.11, 0.13))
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
static var _luger_img = null
static var _luger_img_tried: bool = false
static var _luger_spec_cache: Dictionary = {}
static var _pistol_spec_cache: Dictionary = {}

## Grip is the hand attach point in texture pixels. Barrel tip is the muzzle.
## `on_screen_length` is the drawn width in world pixels next to Caleb.
const PISTOL_ON_SCREEN_MIN := 26.0
const PISTOL_ON_SCREEN_MAX := 34.0
const RIFLE_ON_SCREEN_MIN := 50.0
const RIFLE_ON_SCREEN_MAX := 58.0
const BAT_ON_SCREEN_MIN := 32.0
const BAT_ON_SCREEN_MAX := 38.0
const SHOTGUN_ON_SCREEN_MIN := 52.0
const SHOTGUN_ON_SCREEN_MAX := 60.0
const DOUBLE_BARREL_ON_SCREEN_MIN := 86.0
const DOUBLE_BARREL_ON_SCREEN_MAX := 100.0
const MP5_ON_SCREEN_MIN := 44.0
const MP5_ON_SCREEN_MAX := 50.0
const UZI_ON_SCREEN_MIN := 48.0
const UZI_ON_SCREEN_MAX := 52.0
const REVOLVER_ON_SCREEN_MIN := 20.0
const REVOLVER_ON_SCREEN_MAX := 22.0
const LUGER_ON_SCREEN_MIN := 32.0
const LUGER_ON_SCREEN_MAX := 40.0
const LUGER_ILLUSTRATED_PATH := "res://assets/sprites/weapons/luger_p08.png"
const LUGER_SPEC_PATH := "res://assets/sprites/weapons/luger_p08_spec.json"
const PISTOL_ILLUSTRATED_PATH := "res://assets/sprites/weapons/pistol.png"
const PISTOL_SPEC_PATH := "res://assets/sprites/weapons/pistol_spec.json"
const CHAINSAW_ON_SCREEN_MIN := 48.0
const CHAINSAW_ON_SCREEN_MAX := 56.0
const AR_ON_SCREEN_MIN := 50.0
const AR_ON_SCREEN_MAX := 58.0
const CROSSBOW_ON_SCREEN_MIN := 58.0
const CROSSBOW_ON_SCREEN_MAX := 70.0
const MOSIN_ON_SCREEN_MIN := 76.0
const MOSIN_ON_SCREEN_MAX := 92.0
const MOSIN_ILLUSTRATED_PATH := "res://assets/sprites/weapons/mosin_nagant.png"
const M14_ON_SCREEN_MIN := 60.0
const M14_ON_SCREEN_MAX := 72.0
const GRENADE_ON_SCREEN_MIN := 24.0
const GRENADE_ON_SCREEN_MAX := 30.0

const WEAPON_SPEC := {
	"pistol": {"size": Vector2i(56, 28), "grip": Vector2(12, 20), "barrel_tip": Vector2(54, 10), "on_screen_length": 30.0},
	"luger_p08": {"size": Vector2i(487, 269), "grip": Vector2(94.0, 154.0), "barrel_tip": Vector2(480.0, 44.0), "on_screen_length": 36.0},
	"hunting_rifle": {"size": Vector2i(108, 32), "grip": Vector2(22, 22), "barrel_tip": Vector2(104, 12), "on_screen_length": 56.0},
	"mosin_nagant": {
		"size": Vector2i(1218, 177),
		"grip": Vector2(322, 108),
		"barrel_tip": Vector2(1215, 49),
		"on_screen_length": 82.0,
		"match_actor_scale": true,
		"filter": "linear",
		"illustrated_path": MOSIN_ILLUSTRATED_PATH,
	},
	"revolver": {"size": Vector2i(58, 30), "grip": Vector2(10, 21), "barrel_tip": Vector2(54, 11), "on_screen_length": 21.0},
	"shotgun": {"size": Vector2i(108, 32), "grip": Vector2(24, 22), "barrel_tip": Vector2(104, 12), "on_screen_length": 56.0},
	"double_barrel": {"size": Vector2i(950, 361), "grip": Vector2(242, 135), "barrel_tip": Vector2(946, 33), "on_screen_length": 92.0},
	"double_barrel_reload": {"size": Vector2i(950, 361), "grip": Vector2(242, 135), "barrel_tip": Vector2(946, 33), "on_screen_length": 92.0},
	"mp5": {"size": Vector2i(84, 28), "grip": Vector2(22, 22), "barrel_tip": Vector2(80, 10), "on_screen_length": 46.0},
	## High-res chroma-keyed plate (tools/extract_uzi_sprite.py). Grip sits on
	## the pistol-grip panel; mag hangs below the palm. Drawn ~1.45× the MP5
	## so the compact SMG has real presence in Caleb's fist at Airline Dr.
	"uzi": {"size": Vector2i(717, 559), "grip": Vector2(197, 270), "barrel_tip": Vector2(710, 109), "on_screen_length": 50.0},
	"assault_rifle": {"size": Vector2i(96, 30), "grip": Vector2(22, 22), "barrel_tip": Vector2(92, 11), "on_screen_length": 54.0},
	"m14": {"size": Vector2i(1198, 230), "grip": Vector2(254, 148), "barrel_tip": Vector2(1194, 56), "on_screen_length": 64.0, "illustrated": true},
	"baseball_bat": {"size": Vector2i(84, 24), "grip": Vector2(16, 12), "barrel_tip": Vector2(80, 12), "on_screen_length": 35.0},
	"chainsaw": {"size": Vector2i(92, 34), "grip": Vector2(10, 22), "barrel_tip": Vector2(88, 14), "on_screen_length": 52.0},
	"chainsaw_buzz": {"size": Vector2i(92, 34), "grip": Vector2(10, 22), "barrel_tip": Vector2(88, 14), "on_screen_length": 52.0},
	"crossbow": {"size": Vector2i(754, 216), "grip": Vector2(252, 175), "barrel_tip": Vector2(745, 73), "on_screen_length": 62.0},
	"grenade": {"size": Vector2i(64, 80), "grip": Vector2(32, 58), "barrel_tip": Vector2(32, 10), "on_screen_length": 26.0},
}


const ILLUSTRATED_WEAPON_PATHS := {
	"double_barrel": "res://assets/sprites/weapons/double_barrel.png",
	"double_barrel_reload": "res://assets/sprites/weapons/double_barrel_reload.png",
}


static func weapon_spec(id: String) -> Dictionary:
	if id == "chainsaw_buzz":
		return WEAPON_SPEC["chainsaw"]
	if id.begins_with("crossbow"):
		return WEAPON_SPEC["crossbow"]
	if id == "pistol" or id.begins_with("pistol_reload"):
		var pistol_illustrated := _pistol_illustrated_spec()
		if not pistol_illustrated.is_empty():
			return pistol_illustrated
	if id == "luger_p08":
		var illustrated := _luger_illustrated_spec()
		if not illustrated.is_empty():
			return illustrated
	if WEAPON_SPEC.has(id):
		return WEAPON_SPEC[id]
	return WEAPON_SPEC["pistol"]


static func luger_is_illustrated() -> bool:
	return FileAccess.file_exists(LUGER_ILLUSTRATED_PATH) or ResourceLoader.exists(LUGER_ILLUSTRATED_PATH)


static func _luger_illustrated_spec() -> Dictionary:
	if not _luger_spec_cache.is_empty():
		return _luger_spec_cache
	if not luger_is_illustrated():
		return {}
	var spec: Dictionary = WEAPON_SPEC["luger_p08"].duplicate()
	if FileAccess.file_exists(LUGER_SPEC_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(LUGER_SPEC_PATH))
		if parsed is Dictionary:
			var sz = parsed.get("size", [487, 269])
			spec["size"] = Vector2i(int(sz[0]), int(sz[1]))
			var g = parsed.get("grip", [94.0, 154.0])
			spec["grip"] = Vector2(float(g[0]), float(g[1]))
			var tip = parsed.get("barrel_tip", [480.0, 44.0])
			spec["barrel_tip"] = Vector2(float(tip[0]), float(tip[1]))
			spec["on_screen_length"] = float(parsed.get("on_screen_length", 36.0))
	var img := _luger_illustrated_image()
	if img:
		spec["size"] = Vector2i(img.get_width(), img.get_height())
	_luger_spec_cache = spec
	return spec


static func pistol_is_illustrated() -> bool:
	return FileAccess.file_exists(PISTOL_ILLUSTRATED_PATH) or ResourceLoader.exists(PISTOL_ILLUSTRATED_PATH)


static func _pistol_illustrated_spec() -> Dictionary:
	if not _pistol_spec_cache.is_empty():
		return _pistol_spec_cache
	if not pistol_is_illustrated():
		return {}
	var spec: Dictionary = WEAPON_SPEC["pistol"].duplicate()
	if FileAccess.file_exists(PISTOL_SPEC_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PISTOL_SPEC_PATH))
		if parsed is Dictionary:
			var sz = parsed.get("size", [56, 28])
			spec["size"] = Vector2i(int(sz[0]), int(sz[1]))
			var g = parsed.get("grip", [12.0, 20.0])
			spec["grip"] = Vector2(float(g[0]), float(g[1]))
			var tip = parsed.get("barrel_tip", [54.0, 10.0])
			spec["barrel_tip"] = Vector2(float(tip[0]), float(tip[1]))
			spec["on_screen_length"] = float(parsed.get("on_screen_length", 30.0))
	spec["illustrated"] = true
	_pistol_spec_cache = spec
	return spec


static func _luger_illustrated_image() -> Image:
	if _luger_img_tried:
		return _luger_img
	_luger_img_tried = true
	if not luger_is_illustrated():
		return null
	if ResourceLoader.exists(LUGER_ILLUSTRATED_PATH):
		var res = load(LUGER_ILLUSTRATED_PATH)
		if res is Texture2D:
			var from_tex: Image = (res as Texture2D).get_image()
			if from_tex:
				if from_tex.is_compressed():
					from_tex.decompress()
				_luger_img = from_tex
				return from_tex
	return null

static func weapon_barrel_world_length(id: String) -> float:
	return weapon_barrel_length(id) * weapon_display_scale(id)


static func weapon_muzzle_local(id: String, facing_left: bool, actor_scale: float = 1.0) -> Vector2:
	## Barrel tip relative to the palm, in world pixels (after overlay scale).
	var spec := weapon_spec(id)
	var vis := weapon_overlay_scale(id, actor_scale)
	var delta: Vector2 = ((spec["barrel_tip"] as Vector2) - (spec["grip"] as Vector2)) * vis
	if facing_left:
		delta.y = -delta.y
	return delta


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


static func illustrated_weapon_path(id: String) -> String:
	if id == "uzi":
		return "res://art/weapons/uzi.png"
	if id == "luger_p08":
		return "res://assets/sprites/weapons/luger_p08.png"
	if id == "mosin_nagant":
		return "res://assets/sprites/weapons/mosin_nagant.png"
	if id == "m14":
		return "res://art/weapons/m14.png"
	if id == "double_barrel" or id == "double_barrel_reload":
		return "res://assets/sprites/weapons/%s.png" % id
	if id == "crossbow" or id.begins_with("crossbow"):
		return "res://assets/sprites/weapons/%s.png" % id
	if id == "pistol" or id.begins_with("pistol_reload"):
		return "res://assets/sprites/weapons/%s.png" % id
	if id == "grenade":
		return "res://assets/sprites/weapons/grenade.png"
	return ""


static func weapon_uses_linear(id: String) -> bool:
	return illustrated_weapon_path(id) != ""


static func is_illustrated_weapon(id: String) -> bool:
	return weapon_uses_linear(id)


static func weapon_is_illustrated(id: String) -> bool:
	return is_illustrated_weapon(id)


static func weapon_texture_filter(id: String) -> CanvasItem.TextureFilter:
	if weapon_uses_linear(id):
		return CanvasItem.TEXTURE_FILTER_LINEAR
	return CanvasItem.TEXTURE_FILTER_NEAREST


static func weapon_filter(id: String) -> CanvasItem.TextureFilter:
	return weapon_texture_filter(id)


static func weapon_matches_actor_scale(id: String) -> bool:
	return bool(weapon_spec(id).get("match_actor_scale", false))


static func weapon_overlay_scale(id: String, actor_scale: float = 1.0) -> float:
	## Guns follow the actor (body) scale, not ARM_OVERLAY_SCALE. The sleeve
	## is a thinner human-arm overlay; the pistol must stay readable at
	## Airline Dr. 2.28×. Spec on-screen length stays identity for tests.
	return weapon_display_scale(id) * maxf(actor_scale, 0.01)


static func illustrated_visual_id(weapon_id: String, pose: String) -> String:
	if weapon_id == "double_barrel" and pose == "reload":
		return "double_barrel_reload"
	return weapon_id


static func weapon_has_reload_frames(id: String) -> bool:
	return id == "crossbow" or id == "pistol"


static func reload_frame_count(id: String) -> int:
	if id == "crossbow" or id == "pistol":
		return 4
	return 0


static func reload_frame_index(id: String, progress: float) -> int:
	var n := reload_frame_count(id)
	if n <= 0:
		return 0
	return clampi(int(floor(clampf(progress, 0.0, 0.999) * float(n))), 0, n - 1)


static func crossbow_reload_frame(progress: float) -> int:
	return reload_frame_index("crossbow", progress)


static func crossbow_reload_frame_count() -> int:
	return reload_frame_count("crossbow")


static func pistol_reload_frame(progress: float) -> int:
	return reload_frame_index("pistol", progress)


static func pistol_reload_frame_count() -> int:
	return reload_frame_count("pistol")


static func _load_png(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var tex: Texture2D = load(path)
		if tex:
			return tex
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and img.get_width() > 0:
			return ImageTexture.create_from_image(img)
	return null


static func weapon_texture(id: String, buzzing: bool = false, reload_progress: float = -1.0) -> Texture2D:
	var key := id
	if buzzing and (id == "chainsaw" or id == "chainsaw_buzz"):
		key = "chainsaw_buzz"
	var reload_frame := -1
	if weapon_has_reload_frames(id) and reload_progress >= 0.0:
		reload_frame = reload_frame_index(id, reload_progress)
		key = "%s_reload_%d" % [id, reload_frame]
	if _weapon_cache.has(key):
		return _weapon_cache[key]
	var illustrated_path := illustrated_weapon_path(key)
	if illustrated_path != "":
		var loaded := _load_png(illustrated_path)
		if loaded:
			_weapon_cache[key] = loaded
			return loaded
	var spec := weapon_spec(key)
	var from_spec := _load_png(str(spec.get("illustrated_path", "")))
	if from_spec:
		_weapon_cache[key] = from_spec
		return from_spec
	var sz: Vector2i = spec["size"]
	var img := Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match key:
		"hunting_rifle":
			_draw_hunting_rifle(img)
		"mosin_nagant":
			_draw_mosin_nagant(img)
		"revolver":
			_draw_revolver(img)
		"luger_p08":
			var illustrated := _luger_illustrated_image()
			if illustrated:
				var tex_hi := ImageTexture.create_from_image(illustrated)
				_weapon_cache[key] = tex_hi
				return tex_hi
			_draw_luger(img)
		"shotgun":
			_draw_shotgun(img)
		"double_barrel", "double_barrel_reload":
			_draw_double_barrel(img)
		"mp5":
			_draw_mp5(img)
		"uzi":
			_draw_uzi(img)
		"assault_rifle":
			_draw_assault_rifle(img)
		"m14":
			_draw_m14(img)
		"baseball_bat":
			_draw_baseball_bat(img)
		"chainsaw":
			_draw_chainsaw(img, false)
		"chainsaw_buzz":
			_draw_chainsaw(img, true)
		"crossbow":
			_draw_crossbow(img, 1.0, true, 3)
		"grenade":
			_draw_grenade(img)
		_:
			if key.begins_with("crossbow_reload_"):
				var crank: Array[float] = [0.08, 0.38, 0.78, 1.0]
				var t: float = crank[clampi(reload_frame, 0, crank.size() - 1)]
				var nock := reload_frame >= 3
				_draw_crossbow(img, t, nock, reload_frame)
			elif key.begins_with("pistol_reload_"):
				_draw_pistol(img, clampi(reload_frame, 0, 3))
			else:
				_draw_pistol(img)
	var tex := ImageTexture.create_from_image(img)
	_weapon_cache[key] = tex
	return tex


static func _load_illustrated_weapon(id: String) -> Texture2D:
	if not weapon_is_illustrated(id):
		return null
	var path := "res://art/weapons/%s.png" % id
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path)
	return tex


static func riot_helmet_texture() -> Texture2D:
	if _fx_cache.has("riot_helmet"):
		return _fx_cache["riot_helmet"]
	var path := "res://assets/sprites/zombies/riot_helmet_prop.png"
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	if tex == null:
		var img := Image.create(28, 22, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		_rect(img, 4, 2, 20, 12, Color(0.16, 0.18, 0.20, 1.0))
		_rect(img, 6, 10, 16, 8, Color(0.55, 0.62, 0.66, 0.7))
		_rect(img, 8, 12, 12, 2, Color(0.75, 0.78, 0.80, 0.85))
		tex = ImageTexture.create_from_image(img)
	_fx_cache["riot_helmet"] = tex
	return tex


static func vest_spark_texture() -> Texture2D:
	if _fx_cache.has("vest_spark"):
		return _fx_cache["vest_spark"]
	var img := Image.create(22, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 0, 5, 8, 4, Color(1.0, 0.95, 0.55, 0.95))
	_rect(img, 6, 3, 8, 8, Color(1.0, 0.82, 0.28, 0.9))
	_rect(img, 12, 5, 8, 4, Color(1.0, 0.95, 0.7, 0.75))
	_rect(img, 8, 0, 3, 3, Color(1.0, 0.98, 0.8, 0.7))
	_rect(img, 8, 11, 3, 3, Color(1.0, 0.9, 0.4, 0.65))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["vest_spark"] = tex
	return tex


static func bolt_projectile_texture() -> Texture2D:
	if _fx_cache.has("bolt_proj"):
		return _fx_cache["bolt_proj"]
	var illustrated := _load_png("res://assets/sprites/weapons/crossbow_bolt.png")
	if illustrated:
		_fx_cache["bolt_proj"] = illustrated
		return illustrated
	var img := Image.create(28, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 0, 3, 6, 4, Color(0.62, 0.22, 0.12, 1.0))
	_rect(img, 1, 2, 4, 2, Color(0.78, 0.32, 0.16, 1.0))
	_rect(img, 1, 6, 4, 2, Color(0.48, 0.14, 0.08, 1.0))
	_rect(img, 6, 4, 16, 2, Color(0.52, 0.32, 0.14, 1.0))
	_rect(img, 8, 3, 12, 1, Color(0.68, 0.46, 0.22, 1.0))
	_rect(img, 22, 3, 6, 4, Color(0.55, 0.56, 0.58, 1.0))
	_rect(img, 24, 4, 4, 2, Color(0.78, 0.80, 0.82, 1.0))
	_rect(img, 26, 4, 2, 2, Color(0.32, 0.34, 0.36, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["bolt_proj"] = tex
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


static func ankle_monitor_texture() -> Texture2D:
	if _fx_cache.has("ankle_led"):
		return _fx_cache["ankle_led"]
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 1, 2, 6, 4, Color(0.55, 0.08, 0.05, 1.0))
	_rect(img, 2, 3, 4, 2, Color(1.0, 0.28, 0.12, 1.0))
	_rect(img, 3, 3, 2, 2, Color(1.0, 0.85, 0.45, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["ankle_led"] = tex
	return tex


static func ankle_monitor_glow_texture() -> Texture2D:
	if _fx_cache.has("ankle_glow"):
		return _fx_cache["ankle_glow"]
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 3, 4, 12, 10, Color(0.95, 0.12, 0.05, 0.35))
	_rect(img, 5, 6, 8, 6, Color(1.0, 0.32, 0.10, 0.55))
	_rect(img, 7, 7, 4, 4, Color(1.0, 0.72, 0.28, 0.8))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["ankle_glow"] = tex
	return tex


static func stomach_gore_texture(level: int = 1) -> Texture2D:
	return anatomical_gore_texture("torso", level)


static func anatomical_gore_texture(zone: String, level: int = 1) -> Texture2D:
	var z := ZombieGore.canonicalize_zone(zone)
	var lv := clampi(level, 1, 3)
	var key := "anat_gore_%s_%d" % [z, lv]
	if _fx_cache.has(key):
		return _fx_cache[key]
	var img: Image
	match z:
		"head":
			img = _draw_head_wound(lv)
		"arm":
			img = _draw_arm_stump_layers(lv)
		"leg":
			img = _draw_leg_stump_layers(lv)
		_:
			img = _draw_torso_wound(lv)
	var tex := ImageTexture.create_from_image(img)
	_fx_cache[key] = tex
	return tex


static func _draw_torso_wound(lv: int) -> Image:
	var img := Image.create(36, 44, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hole := 7 + lv * 3
	var cx := 18
	var cy := 16
	## Dark cavity, exposed rib slats, viscera, hanging blood.
	_rect(img, cx - hole, cy - hole + 2, hole * 2, hole * 2 - 2, Color(0.10, 0.02, 0.02, 0.98))
	_rect(img, cx - hole + 2, cy - hole + 4, hole * 2 - 4, hole * 2 - 6, Color(0.38, 0.04, 0.04, 0.96))
	_rect(img, cx - 6, cy - 5, 12, 3, Color(0.78, 0.74, 0.68, 0.95))
	_rect(img, cx - 6, cy - 1, 12, 2, Color(0.70, 0.66, 0.60, 0.92))
	_rect(img, cx - 5, cy + 3, 10, 2, Color(0.62, 0.58, 0.52, 0.88))
	_rect(img, cx - 4, cy - 3, 8, 8, Color(0.58, 0.08, 0.06, 1.0))
	_rect(img, cx - 2, cy - 1, 4, 4, Color(0.14, 0.02, 0.02, 1.0))
	_rect(img, cx - hole - 2, cy - 2, 4, 5, Color(0.55, 0.18, 0.14, 0.95))
	_rect(img, cx + hole - 2, cy, 4, 6, Color(0.5, 0.12, 0.1, 0.92))
	_rect(img, cx - 3, cy - hole, 7, 3, Color(0.72, 0.22, 0.18, 0.9))
	var drip_h := 8 + lv * 5
	_rect(img, cx - 1, cy + hole - 2, 3, drip_h, Color(0.42, 0.04, 0.04, 0.95))
	_rect(img, cx - 5, cy + hole, 2, drip_h - 3, Color(0.32, 0.03, 0.03, 0.88))
	_rect(img, cx + 4, cy + hole - 1, 2, drip_h - 2, Color(0.38, 0.04, 0.04, 0.9))
	if lv >= 2:
		_rect(img, cx - hole + 1, cy + 2, 5, 4, Color(0.22, 0.03, 0.03, 1.0))
		_rect(img, cx + 2, cy + hole + 4, 3, drip_h - 1, Color(0.46, 0.05, 0.04, 0.92))
	if lv >= 3:
		_rect(img, cx - 8, cy + 4, 6, 5, Color(0.16, 0.02, 0.02, 1.0))
		_rect(img, cx - 6, cy + hole + 6, 4, 8, Color(0.40, 0.04, 0.04, 0.9))
		_rect(img, cx + 6, cy - 4, 5, 4, Color(0.58, 0.1, 0.08, 0.85))
	return img


static func _draw_head_wound(lv: int) -> Image:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := 4 + lv
	_rect(img, 11 - r, 8 - r + 2, r * 2, r * 2 - 1, Color(0.12, 0.02, 0.02, 0.95))
	_rect(img, 11 - r + 1, 9 - r + 2, r * 2 - 2, r * 2 - 3, Color(0.42, 0.05, 0.05, 0.92))
	_rect(img, 9, 8, 5, 3, Color(0.72, 0.70, 0.64, 0.9))
	_rect(img, 10, 10, 3, 3, Color(0.16, 0.03, 0.03, 1.0))
	_rect(img, 12, 14, 2, 4 + lv, Color(0.40, 0.04, 0.04, 0.9))
	return img


static func _draw_arm_stump_layers(lv: int) -> Image:
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 3, 3, 12, 11, Color(0.48, 0.08, 0.06, 1))
	_rect(img, 5, 5, 8, 7, Color(0.20, 0.03, 0.03, 1))
	_rect(img, 7, 6, 4, 5, Color(0.78, 0.74, 0.66, 1))
	_rect(img, 8, 7, 2, 3, Color(0.62, 0.58, 0.50, 1))
	_rect(img, 7, 12, 3, 3 + lv, Color(0.38, 0.04, 0.04, 0.92))
	return img


static func _draw_leg_stump_layers(lv: int) -> Image:
	var img := Image.create(20, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 3, 2, 14, 10, Color(0.42, 0.08, 0.06, 1))
	_rect(img, 5, 4, 10, 7, Color(0.18, 0.03, 0.03, 1))
	_rect(img, 7, 5, 6, 4, Color(0.80, 0.76, 0.68, 1))
	_rect(img, 8, 6, 4, 3, Color(0.58, 0.54, 0.48, 1))
	_rect(img, 8, 11, 3, 4 + lv, Color(0.36, 0.04, 0.04, 0.9))
	return img


static func gore_chunk_texture(zone: String = "torso") -> Texture2D:
	var z := ZombieGore.canonicalize_zone(zone)
	var key := "gore_chunk_%s" % z
	if _fx_cache.has(key):
		return _fx_cache[key]
	var img := Image.create(10, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 1, 2, 7, 6, Color(0.48, 0.10, 0.08, 1))
	_rect(img, 2, 3, 4, 3, Color(0.18, 0.03, 0.03, 1))
	if z == "arm" or z == "leg":
		_rect(img, 3, 3, 3, 4, Color(0.76, 0.72, 0.64, 1))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache[key] = tex
	return tex


static func zombie_leg_texture(type_id: String = "standard") -> Texture2D:
	var key := "leg_gib_%s" % type_id
	if _fx_cache.has(key):
		return _fx_cache[key]
	var cropped := _crop_zombie_limb_region(type_id, "leg")
	if cropped == null:
		cropped = _procedural_leg_for_type(type_id)
	var tex := ImageTexture.create_from_image(cropped)
	_fx_cache[key] = tex
	return tex


static func zombie_arm_texture(type_id: String = "standard") -> Texture2D:
	var key := "arm_gib_%s" % type_id
	if _fx_cache.has(key):
		return _fx_cache[key]
	var cropped := _crop_zombie_limb_region(type_id, "arm")
	if cropped == null:
		cropped = _procedural_arm_for_type(type_id)
	var tex := ImageTexture.create_from_image(cropped)
	_fx_cache[key] = tex
	return tex


static func _authored_leg_gib_image(type_id: String) -> Image:
	var meta: Dictionary = ZombieAnimationLibrary.sheet_meta(ZombieAnimationLibrary.set_for_type(type_id))
	var spec: Variant = meta.get("leg_gib", {})
	var path := ""
	if spec is Dictionary:
		path = str((spec as Dictionary).get("path", ""))
	elif spec is String:
		path = str(spec)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var img: Image = Image.new()
	if img.load(path) == OK:
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		return img
	var tex: Texture2D = load(path)
	if tex == null:
		return null
	img = tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


static func _crop_zombie_limb_region(type_id: String, limb: String) -> Image:
	if limb == "leg":
		var matched := _crop_matching_walk_leg(type_id)
		if matched != null:
			return matched
		var authored := _authored_leg_gib_image(type_id)
		if authored != null:
			return authored
	var path := ZombieAnimationLibrary.sheet_path_for_type(type_id)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path)
	if sheet == null:
		return null
	var src: Image = sheet.get_image()
	if src == null:
		return null
	var meta: Dictionary = ZombieAnimationLibrary.sheet_meta(ZombieAnimationLibrary.set_for_type(type_id))
	var cell_w := int(meta.get("cell_width", 146))
	var cell_h := int(meta.get("cell_height", 128))
	var baseline := int(meta.get("baseline", cell_h - 8))
	var packed: Dictionary = meta.get("animations", {})
	var cropped: Image
	if limb == "arm":
		var idle: Dictionary = packed.get("idle", packed.get("walk_left", {}))
		var row := int(idle.get("row", 2))
		var col := int(idle.get("col", 0))
		var region := Rect2i(col * cell_w + int(cell_w * 0.5) + 2, row * cell_h + 46, 24, 46)
		region = region.intersection(Rect2i(0, 0, src.get_width(), src.get_height()))
		if region.size.x < 8 or region.size.y < 8:
			return null
		cropped = src.get_region(region)
	else:
		cropped = _crop_single_walk_leg(src, packed, cell_w, cell_h, baseline)
		if cropped == null:
			return null
	var vis: Dictionary = ZombieAnimationLibrary.visual_for_type(type_id)
	var tint: Color = vis.get("tint", Color.WHITE)
	if tint != Color.WHITE:
		_tint_image(cropped, tint)
	return cropped


static func _crop_matching_walk_leg(type_id: String) -> Image:
	## One jean + sneaker from this zombie's own walk stride, with a red hip
	## cap, laid on its side. The grey authored gib does not match the sheet.
	if ZombieAnimationLibrary.set_for_type(type_id) != "skinny":
		return null
	var path := ZombieAnimationLibrary.sheet_path_for_type(type_id)
	if path == "" or not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path)
	if sheet == null:
		return null
	var src: Image = sheet.get_image()
	if src == null:
		return null
	if src.is_compressed():
		src.decompress()
	if src.get_format() != Image.FORMAT_RGBA8:
		src.convert(Image.FORMAT_RGBA8)
	var meta: Dictionary = ZombieAnimationLibrary.sheet_meta("skinny")
	var cell_w := int(meta.get("cell_width", 146))
	var cell_h := int(meta.get("cell_height", 128))
	var packed: Dictionary = meta.get("animations", {})
	var walk: Dictionary = packed.get("walk_right", {})
	var row := int(walk.get("row", 1))
	var col := int(walk.get("col", 0)) + 2
	## Forward leg of walk_right frame 2: thigh, shin, one white sneaker.
	var region := Rect2i(col * cell_w + 68, row * cell_h + 74, 40, 48)
	region = region.intersection(Rect2i(0, 0, src.get_width(), src.get_height()))
	if region.size.x < 12 or region.size.y < 20:
		return null
	var cropped := src.get_region(region)
	_mask_to_largest_blob(cropped)
	if _opaque_pixel_count(cropped) < 80:
		return null
	var shoe := Vector2.ZERO
	var shoe_n := 0
	for y in range(cropped.get_height()):
		for x in range(cropped.get_width()):
			var px := cropped.get_pixel(x, y)
			if px.a < 0.2:
				continue
			if px.r > 0.70 and px.g > 0.62 and px.b > 0.58:
				shoe += Vector2(float(x), float(y))
				shoe_n += 1
	if shoe_n < 6:
		return null
	shoe /= float(shoe_n)
	var dmax := 0.0
	for y2 in range(cropped.get_height()):
		for x2 in range(cropped.get_width()):
			if cropped.get_pixel(x2, y2).a < 0.18:
				continue
			dmax = maxf(dmax, Vector2(float(x2), float(y2)).distance_to(shoe))
	var cap := Color(0.72, 0.07, 0.05, 1.0)
	var hip := Vector2.ZERO
	var hip_n := 0
	for y3 in range(cropped.get_height()):
		for x3 in range(cropped.get_width()):
			if cropped.get_pixel(x3, y3).a < 0.18:
				continue
			if Vector2(float(x3), float(y3)).distance_to(shoe) > dmax - 3.5:
				cropped.set_pixel(x3, y3, cap)
				hip += Vector2(float(x3), float(y3))
				hip_n += 1
	if hip_n < 2:
		return null
	hip /= float(hip_n)
	## Lay the jean on its side: shoe left, red cap at the cut on the right.
	cropped = _spin_leg_flat(cropped, shoe, hip)
	var used := cropped.get_used_rect()
	if used.size.x < 8 or used.size.y < 8:
		return null
	cropped = cropped.get_region(used)
	var long_ax := maxi(cropped.get_width(), cropped.get_height())
	if long_ax > 50:
		var fit := 50.0 / float(long_ax)
		cropped.resize(
			maxi(int(round(float(cropped.get_width()) * fit)), 8),
			maxi(int(round(float(cropped.get_height()) * fit)), 8),
			Image.INTERPOLATE_NEAREST
		)
		long_ax = maxi(cropped.get_width(), cropped.get_height())
	if long_ax < 28 or long_ax > 52:
		return null
	return cropped


static func _spin_leg_flat(src: Image, shoe: Vector2, hip: Vector2) -> Image:
	var dir := hip - shoe
	if dir.length() < 4.0:
		return src
	## Pull the bent stride toward the thigh-to-shoe line so it lies on the grass.
	var axis := dir.normalized()
	var pad := 6
	var flat := Image.create(src.get_width() + pad * 2, src.get_height() + pad * 2, false, Image.FORMAT_RGBA8)
	flat.fill(Color(0, 0, 0, 0))
	var factor := 0.72
	for y in range(src.get_height()):
		for x in range(src.get_width()):
			var px := src.get_pixel(x, y)
			if px.a < 0.18:
				continue
			var v := Vector2(float(x) + 0.5, float(y) + 0.5) - shoe
			var along := v.dot(axis)
			var perp := v - axis * along
			var np := shoe + axis * along + perp * factor + Vector2(float(pad), float(pad))
			var ix := int(round(np.x))
			var iy := int(round(np.y))
			if ix < 0 or iy < 0 or ix >= flat.get_width() or iy >= flat.get_height():
				continue
			flat.set_pixel(ix, iy, px)
	_mask_to_largest_blob(flat)
	var shoe2 := Vector2.ZERO
	var shoe_n := 0
	var hip2 := Vector2.ZERO
	var hip_n := 0
	for y2 in range(flat.get_height()):
		for x2 in range(flat.get_width()):
			var q := flat.get_pixel(x2, y2)
			if q.a < 0.18:
				continue
			if q.r > 0.66 and q.g > 0.55 and q.b > 0.52:
				shoe2 += Vector2(float(x2), float(y2))
				shoe_n += 1
			elif q.r > 0.55 and q.g < 0.22 and q.b < 0.22:
				hip2 += Vector2(float(x2), float(y2))
				hip_n += 1
	if shoe_n >= 3 and hip_n >= 1:
		src = flat
		shoe = shoe2 / float(shoe_n)
		hip = hip2 / float(hip_n)
		dir = hip - shoe
	var ang := -atan2(dir.y, dir.x)
	var c := cos(ang)
	var s := sin(ang)
	var w := src.get_width()
	var h := src.get_height()
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var min_x := 10000.0
	var min_y := 10000.0
	var max_x := -10000.0
	var max_y := -10000.0
	var corners: Array[Vector2] = [
		Vector2(0, 0), Vector2(w - 1, 0), Vector2(0, h - 1), Vector2(w - 1, h - 1),
	]
	for p in corners:
		var dx := p.x - cx
		var dy := p.y - cy
		var rx := cx + dx * c - dy * s
		var ry := cy + dx * s + dy * c
		min_x = minf(min_x, rx)
		min_y = minf(min_y, ry)
		max_x = maxf(max_x, rx)
		max_y = maxf(max_y, ry)
	var nw := int(ceil(max_x - min_x)) + 1
	var nh := int(ceil(max_y - min_y)) + 1
	var out := Image.create(maxi(nw, 1), maxi(nh, 1), false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var ci := c
	var si := -s
	for oy in range(out.get_height()):
		for ox in range(out.get_width()):
			var wx := float(ox) + min_x
			var wy := float(oy) + min_y
			var dx := wx - cx
			var dy := wy - cy
			var sx := cx + dx * ci - dy * si
			var sy := cy + dx * si + dy * ci
			var ix := int(round(sx))
			var iy := int(round(sy))
			if ix < 0 or iy < 0 or ix >= w or iy >= h:
				continue
			out.set_pixel(ox, oy, src.get_pixel(ix, iy))
	return out


static func _crop_single_walk_leg(src: Image, packed: Dictionary, cell_w: int, cell_h: int, baseline: int) -> Image:
	## Walk-stride cells split the shoes. Crop the planted +X boot/shin of
	## walk_right frame 1 (or walk_left fallback) and mask out any leftover
	## pixels of the second leg so the gib is strictly one foot.
	var walk: Dictionary = packed.get("walk_right", packed.get("walk_left", packed.get("idle", {})))
	var row := int(walk.get("row", 1))
	var col0 := int(walk.get("col", 0))
	var stride_col := col0 + 1
	var ox := stride_col * cell_w
	var oy := row * cell_h
	## Empirically the planted shoe of skinny walk_right f1 sits near x 69–86
	## of the 146px cell, y baseline-24. A 14×24 box holds one shin+boot.
	var region := Rect2i(ox + int(cell_w * 0.5) - 4, oy + baseline - 24, 14, 24)
	region = region.intersection(Rect2i(0, 0, src.get_width(), src.get_height()))
	if region.size.x < 8 or region.size.y < 8:
		return null
	var cropped := src.get_region(region)
	_mask_to_largest_blob(cropped)
	if _opaque_pixel_count(cropped) < 12:
		return null
	return cropped


static func _opaque_pixel_count(img: Image) -> int:
	if img == null:
		return 0
	var n := 0
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a >= 0.18:
				n += 1
	return n


static func _mask_to_largest_blob(img: Image) -> void:
	## 4-connected keep-largest so a second shoe that clipped the crop is dropped.
	if img == null:
		return
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	var best: Array[Vector2i] = []
	for y in range(h):
		for x in range(w):
			if seen[y * w + x] != 0:
				continue
			if img.get_pixel(x, y).a < 0.18:
				seen[y * w + x] = 1
				continue
			var stack: Array[Vector2i] = [Vector2i(x, y)]
			var blob: Array[Vector2i] = []
			seen[y * w + x] = 1
			while not stack.is_empty():
				var p: Vector2i = stack.pop_back()
				blob.append(p)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = p + d
					if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h:
						continue
					if seen[n.y * w + n.x] != 0:
						continue
					seen[n.y * w + n.x] = 1
					if img.get_pixel(n.x, n.y).a >= 0.18:
						stack.append(n)
			if blob.size() > best.size():
				best = blob
	if best.is_empty():
		return
	var keep := {}
	for p2 in best:
		keep[p2] = true
	for y2 in range(h):
		for x2 in range(w):
			if not keep.has(Vector2i(x2, y2)):
				var px := img.get_pixel(x2, y2)
				if px.a >= 0.05:
					img.set_pixel(x2, y2, Color(px.r, px.g, px.b, 0.0))


static func leg_texture_is_single_foot(tex: Texture2D) -> bool:
	if tex == null:
		return false
	var img: Image = tex.get_image()
	if img == null:
		return false
	var h := img.get_height()
	var w := img.get_width()
	var ground := Rect2i(0, maxi(0, h - 8), w, mini(8, h))
	return ZombieWounds._opaque_x_clusters(img, ground) <= 1 and _opaque_pixel_count(img) >= 12


static func _procedural_arm_for_type(type_id: String) -> Image:
	var img := Image.create(22, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var vis: Dictionary = ZombieAnimationLibrary.visual_for_type(type_id)
	var tint: Color = vis.get("tint", Color.WHITE)
	var skin := Color(0.42, 0.48, 0.36) * tint
	var skin_d := Color(0.28, 0.32, 0.22) * tint
	_rect(img, 6, 8, 10, 16, skin)
	_rect(img, 7, 22, 8, 12, skin_d)
	_rect(img, 8, 32, 7, 6, skin)
	_rect(img, 4, 0, 14, 10, Color(0.55, 0.08, 0.06, 1))
	return img


static func _procedural_leg_for_type(type_id: String) -> Image:
	var img := Image.create(22, 28, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var vis: Dictionary = ZombieAnimationLibrary.visual_for_type(type_id)
	var tint: Color = vis.get("tint", Color.WHITE)
	var pants := Color(0.22, 0.24, 0.18) * tint
	var skin := Color(0.38, 0.42, 0.30) * tint
	var boot := Color(0.14, 0.12, 0.10) * tint
	_rect(img, 6, 2, 10, 8, Color(0.50, 0.08, 0.06, 1))
	_rect(img, 7, 4, 8, 5, Color(0.22, 0.04, 0.03, 1))
	_rect(img, 6, 8, 10, 12, pants)
	_rect(img, 7, 18, 8, 6, skin)
	_rect(img, 6, 22, 10, 5, boot)
	return img


static func _tint_image(img: Image, tint: Color) -> void:
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var p := img.get_pixel(x, y)
			if p.a < 0.08:
				continue
			img.set_pixel(x, y, Color(p.r * tint.r, p.g * tint.g, p.b * tint.b, p.a))


static func severed_arm_texture(type_id: String = "standard") -> Texture2D:
	return zombie_arm_texture(type_id)


static func arm_stump_texture() -> Texture2D:
	return anatomical_gore_texture("arm", 2)


static func leg_stump_texture() -> Texture2D:
	return anatomical_gore_texture("leg", 2)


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
	var img := Image.create(48, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var reach := 10 + frame * 4
	var fan := 2 + frame
	var core := Color(0.68, 0.07, 0.06, 0.97 - float(frame) * 0.07)
	var mid := Color(0.5, 0.05, 0.05, 0.85 - float(frame) * 0.07)
	var mist := Color(0.4, 0.04, 0.04, 0.5)
	_rect(img, 0, 10, reach, 4, core)
	_rect(img, 3, 8, reach - 1, 8, mid)
	_rect(img, 6, 6, maxi(reach - 6, 4), 12, mist)
	for k in range(4):
		var y: int = 5 + k * 4 + (frame % 2)
		var len: int = reach - 6 - k * 3
		if len > 4:
			_rect(img, 7 + k * 2, y, len, 2, Color(0.58, 0.06, 0.05, 0.78))
	_rect(img, reach - 4, 8 - fan, 6, 3 + fan * 2, Color(0.52, 0.05, 0.04, 0.6))
	_rect(img, 1, 9, 6, 6, Color(0.78, 0.1, 0.08, 0.98))
	_rect(img, reach - 8, 7, 5, 3, Color(0.45, 0.04, 0.04, 0.45))
	return ImageTexture.create_from_image(img)


static func blood_mist_texture() -> Texture2D:
	if _fx_cache.has("mist"):
		return _fx_cache["mist"]
	var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 11, 11, 14, 14, Color(0.58, 0.07, 0.06, 0.58))
	_rect(img, 8, 9, 20, 17, Color(0.44, 0.05, 0.05, 0.36))
	_rect(img, 5, 7, 26, 22, Color(0.32, 0.04, 0.04, 0.18))
	_rect(img, 12, 12, 10, 10, Color(0.74, 0.1, 0.08, 0.75))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["mist"] = tex
	return tex


static func blood_droplet_texture() -> Texture2D:
	if _fx_cache.has("droplet"):
		return _fx_cache["droplet"]
	var img := Image.create(6, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 2, 0, 2, 3, Color(0.68, 0.08, 0.06, 0.98))
	_rect(img, 1, 2, 4, 4, Color(0.52, 0.06, 0.05, 0.95))
	_rect(img, 2, 6, 2, 2, Color(0.38, 0.04, 0.04, 0.88))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["droplet"] = tex
	return tex


static func blood_ground_decal_texture() -> Texture2D:
	if _fx_cache.has("decal"):
		return _fx_cache["decal"]
	var img := Image.create(40, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 6, 5, 28, 7, Color(0.26, 0.03, 0.03, 0.92))
	_rect(img, 9, 3, 20, 10, Color(0.32, 0.04, 0.04, 0.8))
	_rect(img, 2, 6, 8, 5, Color(0.2, 0.02, 0.02, 0.72))
	_rect(img, 28, 5, 8, 6, Color(0.22, 0.03, 0.03, 0.68))
	_rect(img, 14, 1, 9, 4, Color(0.4, 0.05, 0.04, 0.58))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["decal"] = tex
	return tex


static func contact_shadow_texture() -> Texture2D:
	if _fx_cache.has("contact_shadow"):
		return _fx_cache["contact_shadow"]
	var img := Image.create(48, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(16):
		for x in range(48):
			var nx := (float(x) - 23.5) / 22.0
			var ny := (float(y) - 7.5) / 6.0
			var d := nx * nx + ny * ny
			if d > 1.0:
				continue
			var a := (1.0 - d) * 0.55
			img.set_pixel(x, y, Color(0.04, 0.03, 0.02, a))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["contact_shadow"] = tex
	return tex


static func _draw_m14(img: Image) -> void:
	## Wood-and-steel M14: traditional stock, hanging box mag, gas cylinder
	## over the barrel, birdcage flash hider. Grip pixel sits on the wrist
	## of the pistol-grip stock (x=20, y=24).
	var outline := Color(0.07, 0.05, 0.03, 1)
	var wood := Color(0.50, 0.30, 0.13, 1)
	var wood_d := Color(0.32, 0.17, 0.07, 1)
	var wood_h := Color(0.66, 0.42, 0.18, 1)
	var steel := Color(0.30, 0.32, 0.33, 1)
	var steel_h := Color(0.58, 0.60, 0.60, 1)
	var steel_d := Color(0.14, 0.15, 0.15, 1)
	var mag := Color(0.16, 0.16, 0.15, 1)
	var mag_h := Color(0.28, 0.29, 0.27, 1)
	# Recoil pad + wooden stock.
	_rect(img, 1, 12, 22, 20, outline)
	_rect(img, 2, 13, 6, 18, Color(0.16, 0.08, 0.05, 1))
	_rect(img, 7, 13, 14, 10, wood_d)
	_rect(img, 9, 14, 10, 3, wood_h)
	_rect(img, 10, 20, 12, 11, wood)
	_rect(img, 12, 22, 8, 3, wood_h)
	# Pistol-grip wrist (hand attach).
	_rect(img, 14, 20, 12, 13, outline)
	_rect(img, 15, 21, 10, 11, wood_d)
	_rect(img, 16, 22, 8, 3, wood_h)
	# Receiver / operating rod cover.
	_rect(img, 22, 7, 34, 14, outline)
	_rect(img, 23, 8, 32, 12, steel)
	_rect(img, 23, 8, 32, 3, steel_h)
	_rect(img, 28, 11, 20, 2, steel_d)
	for i in range(6):
		_rect(img, 30 + i * 3, 11, 1, 6, steel_d)
	# Rear sight / stripper-clip guide.
	_rect(img, 34, 3, 14, 6, outline)
	_rect(img, 35, 4, 12, 4, steel_d)
	_rect(img, 36, 4, 3, 4, steel_h)
	_rect(img, 44, 4, 3, 4, steel)
	# Trigger guard.
	_rect(img, 22, 18, 14, 8, outline)
	_rect(img, 23, 19, 12, 6, steel_d)
	_rect(img, 25, 20, 8, 4, Color(0, 0, 0, 0))
	_rect(img, 28, 19, 2, 5, steel)
	# 20-round box magazine — the M14 tell.
	_rect(img, 36, 18, 16, 15, outline)
	_rect(img, 37, 19, 14, 13, mag)
	_rect(img, 38, 20, 12, 2, mag_h)
	_rect(img, 39, 24, 10, 2, steel_d)
	_rect(img, 38, 28, 12, 3, Color(0.10, 0.10, 0.09, 1))
	# Wooden handguard under the gas cylinder.
	_rect(img, 54, 13, 30, 10, outline)
	_rect(img, 55, 14, 28, 8, wood)
	_rect(img, 57, 15, 24, 2, wood_h)
	_rect(img, 58, 19, 22, 2, wood_d)
	for i in range(5):
		_rect(img, 58 + i * 5, 16, 2, 4, wood_d)
	# Gas cylinder + piston (sits above the barrel).
	_rect(img, 54, 5, 28, 6, outline)
	_rect(img, 55, 6, 26, 4, steel)
	_rect(img, 56, 6, 24, 2, steel_h)
	_rect(img, 78, 5, 6, 6, steel_d)
	# Barrel + birdcage flash hider.
	_rect(img, 80, 8, 20, 7, outline)
	_rect(img, 81, 9, 18, 5, steel_d)
	_rect(img, 81, 9, 18, 2, steel)
	_rect(img, 96, 7, 7, 8, steel)
	_rect(img, 97, 8, 2, 6, Color(0.08, 0.08, 0.08, 1))
	_rect(img, 100, 8, 2, 6, Color(0.08, 0.08, 0.08, 1))
	_rect(img, 92, 7, 3, 3, steel_h)


static func _draw_assault_rifle(img: Image) -> void:
	var outline := Color(0.06, 0.07, 0.06, 1)
	var poly := Color(0.18, 0.22, 0.16, 1)
	var poly_h := Color(0.32, 0.38, 0.28, 1)
	var poly_d := Color(0.10, 0.12, 0.09, 1)
	var steel := Color(0.22, 0.24, 0.22, 1)
	var steel_h := Color(0.48, 0.5, 0.46, 1)
	var steel_d := Color(0.12, 0.13, 0.12, 1)
	var mag := Color(0.12, 0.14, 0.11, 1)
	# Collapsible stock.
	_rect(img, 1, 10, 18, 10, outline)
	_rect(img, 2, 11, 16, 3, poly_d)
	_rect(img, 2, 14, 5, 5, poly)
	_rect(img, 14, 12, 4, 6, steel)
	# Receiver.
	_rect(img, 16, 6, 38, 14, outline)
	_rect(img, 17, 7, 36, 12, poly)
	_rect(img, 17, 7, 36, 3, poly_h)
	_rect(img, 22, 10, 20, 2, steel_d)
	for i in range(7):
		_rect(img, 24 + i * 3, 10, 1, 5, steel_d)
	# Carry handle / rear sight.
	_rect(img, 28, 2, 22, 6, outline)
	_rect(img, 29, 3, 20, 4, steel_d)
	_rect(img, 30, 3, 4, 4, steel_h)
	_rect(img, 44, 3, 4, 4, steel)
	# Mag well + STANAG mag.
	_rect(img, 32, 18, 14, 12, outline)
	_rect(img, 33, 19, 12, 10, mag)
	_rect(img, 35, 20, 8, 2, steel_h)
	_rect(img, 34, 25, 10, 3, poly_d)
	# Pistol grip + trigger.
	_rect(img, 18, 16, 14, 13, outline)
	_rect(img, 19, 17, 12, 4, poly_h)
	_rect(img, 20, 20, 11, 4, poly)
	_rect(img, 21, 24, 10, 4, poly_d)
	_rect(img, 22, 18, 8, 6, outline)
	_rect(img, 24, 19, 5, 4, Color(0, 0, 0, 0))
	_rect(img, 26, 18, 2, 5, steel)
	# Handguard + barrel + flash hider.
	_rect(img, 52, 7, 26, 10, outline)
	_rect(img, 53, 8, 24, 8, poly_d)
	_rect(img, 54, 9, 18, 2, steel_h)
	for i in range(5):
		_rect(img, 56 + i * 4, 11, 2, 4, steel_d)
	_rect(img, 76, 8, 16, 6, outline)
	_rect(img, 77, 9, 14, 4, steel_d)
	_rect(img, 88, 8, 6, 6, steel)
	_rect(img, 90, 9, 4, 4, Color(0.08, 0.08, 0.07, 1))
	_rect(img, 64, 6, 4, 3, steel_h)


static func _draw_shotgun(img: Image) -> void:
	var outline := Color(0.08, 0.05, 0.03, 1)
	var wood := Color(0.46, 0.28, 0.12, 1)
	var wood_d := Color(0.3, 0.16, 0.07, 1)
	var wood_h := Color(0.62, 0.4, 0.18, 1)
	var steel := Color(0.28, 0.3, 0.32, 1)
	var steel_h := Color(0.58, 0.6, 0.62, 1)
	var steel_d := Color(0.14, 0.14, 0.16, 1)
	var brass := Color(0.62, 0.46, 0.18, 1)
	# Stock silhouette.
	_rect(img, 1, 12, 24, 18, outline)
	_rect(img, 2, 13, 10, 16, wood_d)
	_rect(img, 2, 13, 3, 16, Color(0.16, 0.08, 0.05, 1))
	_rect(img, 10, 13, 14, 8, wood)
	_rect(img, 12, 15, 10, 3, wood_h)
	_rect(img, 12, 20, 12, 9, wood_d)
	# Receiver / trigger.
	_rect(img, 22, 10, 22, 14, outline)
	_rect(img, 24, 11, 18, 8, steel)
	_rect(img, 24, 11, 18, 2, steel_h)
	_rect(img, 26, 18, 12, 8, outline)
	_rect(img, 27, 19, 10, 6, steel_d)
	_rect(img, 29, 20, 6, 4, Color(0, 0, 0, 0))
	_rect(img, 31, 19, 2, 5, steel)
	# Pump forend.
	_rect(img, 42, 14, 28, 12, outline)
	_rect(img, 44, 15, 24, 10, wood)
	_rect(img, 46, 16, 20, 3, wood_h)
	_rect(img, 46, 21, 18, 3, wood_d)
	for i in range(5):
		_rect(img, 47 + i * 4, 17, 2, 6, wood_d)
	# Dual barrel / bead.
	_rect(img, 44, 8, 60, 8, outline)
	_rect(img, 46, 9, 56, 3, steel_d)
	_rect(img, 46, 12, 56, 3, steel)
	_rect(img, 100, 8, 7, 8, steel_d)
	_rect(img, 102, 10, 4, 4, Color(0.06, 0.06, 0.07, 1))
	_rect(img, 96, 7, 3, 3, brass)
	_rect(img, 70, 8, 2, 2, steel_h)


static func _draw_double_barrel(img: Image) -> void:
	## Side-by-side coach gun fallback if the illustrated plate is missing.
	var outline := Color(0.07, 0.04, 0.02, 1)
	var wood := Color(0.50, 0.30, 0.12, 1)
	var wood_d := Color(0.32, 0.16, 0.06, 1)
	var wood_h := Color(0.68, 0.44, 0.18, 1)
	var steel := Color(0.34, 0.36, 0.38, 1)
	var steel_h := Color(0.66, 0.68, 0.70, 1)
	var steel_d := Color(0.16, 0.16, 0.18, 1)
	var brass := Color(0.70, 0.52, 0.20, 1)
	_rect(img, 1, 14, 22, 18, outline)
	_rect(img, 2, 15, 8, 16, wood_d)
	_rect(img, 2, 15, 3, 16, Color(0.18, 0.08, 0.04, 1))
	_rect(img, 8, 15, 14, 8, wood)
	_rect(img, 10, 17, 10, 3, wood_h)
	_rect(img, 10, 22, 12, 9, wood_d)
	_rect(img, 4, 26, 10, 5, wood)
	_rect(img, 20, 11, 20, 16, outline)
	_rect(img, 22, 12, 16, 9, steel)
	_rect(img, 22, 12, 16, 2, steel_h)
	_rect(img, 24, 20, 10, 6, steel_d)
	_rect(img, 26, 21, 6, 4, Color(0, 0, 0, 0))
	_rect(img, 28, 20, 2, 5, steel)
	_rect(img, 36, 14, 5, 8, brass)
	_rect(img, 37, 16, 3, 4, Color(0.42, 0.28, 0.10, 1))
	_rect(img, 38, 16, 18, 10, outline)
	_rect(img, 39, 17, 16, 8, wood)
	_rect(img, 41, 18, 12, 2, wood_h)
	_rect(img, 41, 22, 10, 2, wood_d)
	_rect(img, 40, 7, 56, 12, outline)
	_rect(img, 42, 8, 52, 4, steel_d)
	_rect(img, 42, 13, 52, 4, steel)
	_rect(img, 42, 12, 52, 1, steel_h)
	_rect(img, 90, 7, 8, 12, steel_d)
	_rect(img, 92, 9, 3, 3, Color(0.05, 0.05, 0.06, 1))
	_rect(img, 92, 14, 3, 3, Color(0.05, 0.05, 0.06, 1))
	_rect(img, 86, 6, 3, 3, brass)
	_rect(img, 62, 7, 2, 2, steel_h)
	_rect(img, 62, 16, 2, 2, steel_h)


static func _draw_uzi(img: Image) -> void:
	## Fallback stub if the chroma-keyed plate is missing. Production overlay
	## is art/weapons/uzi.png from tools/extract_uzi_sprite.py.
	var outline := Color(0.06, 0.06, 0.07, 1)
	var steel := Color(0.28, 0.30, 0.32, 1)
	var steel_h := Color(0.62, 0.64, 0.66, 1)
	var steel_d := Color(0.14, 0.15, 0.16, 1)
	var poly := Color(0.18, 0.18, 0.19, 1)
	var mag := Color(0.16, 0.16, 0.17, 1)
	var mag_h := Color(0.32, 0.32, 0.34, 1)
	# Folded-stock stub — one-handed, stock collapsed against the receiver.
	_rect(img, 1, 10, 8, 8, outline)
	_rect(img, 2, 11, 6, 3, steel_d)
	_rect(img, 2, 14, 3, 3, poly)
	# Boxy open-bolt receiver.
	_rect(img, 8, 6, 32, 14, outline)
	_rect(img, 9, 7, 30, 12, steel)
	_rect(img, 9, 7, 30, 3, steel_h)
	_rect(img, 11, 11, 20, 2, steel_d)
	for i in range(7):
		_rect(img, 12 + i * 3, 10, 1, 6, steel_d)
	# Top charging handle / rear sight.
	_rect(img, 12, 4, 8, 4, outline)
	_rect(img, 13, 5, 6, 3, steel_d)
	_rect(img, 14, 4, 3, 2, steel_h)
	_rect(img, 34, 5, 4, 3, steel_h)
	# Mag well is the grip (the Uzi tell) — palm seats here.
	_rect(img, 14, 18, 14, 12, outline)
	_rect(img, 15, 19, 12, 10, mag)
	_rect(img, 16, 20, 10, 2, mag_h)
	_rect(img, 16, 24, 10, 2, steel_d)
	_rect(img, 17, 27, 8, 2, mag.darkened(0.15))
	# Trigger in front of the mag.
	_rect(img, 26, 17, 10, 8, outline)
	_rect(img, 27, 18, 8, 6, steel_d)
	_rect(img, 29, 19, 4, 4, Color(0, 0, 0, 0))
	_rect(img, 30, 18, 2, 5, steel)
	# Short barrel + compensator ports.
	_rect(img, 38, 8, 18, 8, outline)
	_rect(img, 39, 9, 16, 6, steel_d)
	_rect(img, 39, 9, 16, 2, steel)
	_rect(img, 48, 8, 3, 2, Color(0.08, 0.08, 0.09, 1))
	_rect(img, 52, 8, 3, 2, Color(0.08, 0.08, 0.09, 1))
	_rect(img, 56, 9, 6, 5, steel)
	_rect(img, 58, 10, 4, 3, Color(0.08, 0.08, 0.09, 1))
	_rect(img, 42, 7, 3, 2, steel_h)


static func _draw_mp5(img: Image) -> void:
	var outline := Color(0.06, 0.06, 0.07, 1)
	var steel := Color(0.22, 0.24, 0.26, 1)
	var steel_h := Color(0.5, 0.52, 0.54, 1)
	var steel_d := Color(0.12, 0.13, 0.14, 1)
	var poly := Color(0.16, 0.16, 0.17, 1)
	var mag := Color(0.14, 0.14, 0.15, 1)
	# Collapsible stock.
	_rect(img, 1, 10, 16, 8, outline)
	_rect(img, 2, 11, 14, 3, steel_d)
	_rect(img, 2, 14, 4, 5, poly)
	_rect(img, 12, 12, 4, 5, steel)
	# Receiver.
	_rect(img, 16, 6, 36, 14, outline)
	_rect(img, 17, 7, 34, 12, steel)
	_rect(img, 17, 7, 34, 3, steel_h)
	_rect(img, 20, 10, 18, 2, steel_d)
	for i in range(6):
		_rect(img, 22 + i * 3, 10, 1, 5, steel_d)
	# Mag well + hanging mag.
	_rect(img, 30, 18, 14, 10, outline)
	_rect(img, 31, 19, 12, 8, mag)
	_rect(img, 33, 20, 8, 2, steel_h)
	_rect(img, 32, 24, 10, 3, steel_d)
	# Trigger.
	_rect(img, 24, 17, 10, 7, outline)
	_rect(img, 25, 18, 8, 5, steel_d)
	_rect(img, 27, 19, 4, 3, Color(0, 0, 0, 0))
	_rect(img, 28, 18, 2, 4, steel)
	# Handguard + barrel.
	_rect(img, 50, 7, 22, 10, outline)
	_rect(img, 51, 8, 20, 8, poly)
	_rect(img, 52, 9, 16, 2, steel_h)
	_rect(img, 70, 8, 12, 6, outline)
	_rect(img, 71, 9, 10, 4, steel_d)
	_rect(img, 78, 8, 4, 6, steel)
	_rect(img, 80, 9, 3, 3, Color(0.08, 0.08, 0.09, 1))
	_rect(img, 62, 6, 4, 3, steel_h)


static func _draw_revolver(img: Image) -> void:
	var outline := Color(0.07, 0.05, 0.04, 1)
	var steel := Color(0.38, 0.32, 0.24, 1)
	var steel_h := Color(0.7, 0.62, 0.42, 1)
	var steel_d := Color(0.22, 0.18, 0.12, 1)
	var grip := Color(0.36, 0.2, 0.1, 1)
	var grip_h := Color(0.52, 0.32, 0.16, 1)
	# Grip.
	_rect(img, 2, 12, 16, 17, outline)
	_rect(img, 3, 13, 13, 4, grip_h)
	_rect(img, 4, 16, 12, 5, grip)
	_rect(img, 5, 20, 11, 5, grip.darkened(0.1))
	_rect(img, 6, 24, 9, 4, grip.darkened(0.18))
	_rect(img, 5, 15, 2, 10, grip_h)
	# Frame / trigger.
	_rect(img, 14, 10, 18, 12, outline)
	_rect(img, 16, 16, 12, 9, outline)
	_rect(img, 17, 17, 10, 7, Color(0.12, 0.1, 0.08, 1))
	_rect(img, 19, 18, 6, 5, Color(0, 0, 0, 0))
	_rect(img, 21, 17, 2, 6, steel_d)
	# Cylinder — the tell.
	_rect(img, 20, 6, 18, 14, outline)
	_rect(img, 22, 7, 14, 12, steel)
	_rect(img, 24, 8, 10, 10, steel_d)
	_rect(img, 26, 10, 6, 6, steel_h)
	_rect(img, 23, 9, 3, 3, Color(0.1, 0.08, 0.06, 1))
	_rect(img, 33, 9, 3, 3, Color(0.1, 0.08, 0.06, 1))
	_rect(img, 23, 15, 3, 3, Color(0.1, 0.08, 0.06, 1))
	_rect(img, 33, 15, 3, 3, Color(0.1, 0.08, 0.06, 1))
	_rect(img, 28, 7, 3, 2, steel_h)
	# Barrel + front sight.
	_rect(img, 36, 8, 20, 8, outline)
	_rect(img, 37, 9, 17, 6, steel_d)
	_rect(img, 37, 9, 17, 2, steel)
	_rect(img, 50, 7, 4, 4, steel_h)
	_rect(img, 52, 10, 3, 3, Color(0.08, 0.07, 0.05, 1))
	# Hammer.
	_rect(img, 16, 5, 6, 5, outline)
	_rect(img, 17, 6, 4, 4, steel_d)
	_rect(img, 18, 5, 3, 2, steel_h)


static func _draw_chainsaw(img: Image, buzzing: bool) -> void:
	var outline := Color(0.08, 0.06, 0.04, 1)
	var body := Color(0.78, 0.42, 0.1, 1)
	var body_d := Color(0.52, 0.24, 0.06, 1)
	var body_h := Color(0.92, 0.58, 0.18, 1)
	var bar := Color(0.22, 0.22, 0.24, 1)
	var bar_d := Color(0.12, 0.12, 0.13, 1)
	var tooth := Color(0.55, 0.56, 0.58, 1) if not buzzing else Color(0.78, 0.8, 0.84, 1)
	var tooth_d := Color(0.32, 0.18, 0.08, 1)
	var handle := Color(0.14, 0.14, 0.15, 1)
	# Rear handle / grip.
	_rect(img, 2, 16, 16, 14, outline)
	_rect(img, 3, 17, 14, 12, handle)
	_rect(img, 5, 19, 10, 3, Color(0.28, 0.28, 0.3, 1))
	# Engine housing.
	_rect(img, 14, 8, 28, 20, outline)
	_rect(img, 15, 9, 26, 18, body)
	_rect(img, 15, 9, 26, 5, body_h)
	_rect(img, 16, 20, 22, 6, body_d)
	_rect(img, 18, 11, 8, 6, Color(0.1, 0.1, 0.11, 1))
	_rect(img, 20, 12, 4, 4, Color(0.2, 0.22, 0.24, 1))
	# Front wrap handle.
	_rect(img, 22, 4, 22, 6, outline)
	_rect(img, 23, 5, 20, 4, handle)
	_rect(img, 40, 6, 4, 8, handle)
	# Guide bar.
	var bar_x := 42
	_rect(img, bar_x, 10, 48, 10, outline)
	_rect(img, bar_x + 1, 11, 46, 8, bar)
	_rect(img, bar_x + 2, 13, 42, 4, bar_d)
	_rect(img, 86, 12, 5, 6, bar_d)
	# Chain teeth — offset when buzzing.
	var shift := 2 if buzzing else 0
	for i in range(10):
		var tx: int = bar_x + 3 + ((i * 4 + shift) % 40)
		_rect(img, tx, 10, 3, 2, tooth)
		_rect(img, tx + 1, 18, 3, 2, tooth_d)
	if buzzing:
		_rect(img, 48, 8, 4, 2, Color(1.0, 0.92, 0.45, 0.85))
		_rect(img, 62, 20, 3, 2, Color(1.0, 0.78, 0.2, 0.7))
		_rect(img, 74, 9, 3, 2, Color(0.95, 0.95, 0.9, 0.55))


static func _draw_crossbow(img: Image, draw_t: float = 1.0, nocked: bool = true, crank_frame: int = 3) -> void:
	var outline := Color(0.10, 0.06, 0.03, 1)
	var wood := Color(0.50, 0.30, 0.12, 1)
	var wood_h := Color(0.68, 0.44, 0.18, 1)
	var wood_d := Color(0.32, 0.18, 0.07, 1)
	var steel := Color(0.42, 0.44, 0.46, 1)
	var steel_h := Color(0.68, 0.70, 0.72, 1)
	var steel_d := Color(0.18, 0.19, 0.20, 1)
	var string_c := Color(0.82, 0.78, 0.70, 1)
	var brass := Color(0.62, 0.46, 0.18, 1)
	# Stock / tiller.
	_rect(img, 2, 10, 48, 12, outline)
	_rect(img, 3, 11, 46, 10, wood)
	_rect(img, 3, 11, 46, 3, wood_h)
	_rect(img, 6, 16, 38, 3, wood_d)
	# Pistol grip at the attach point.
	_rect(img, 12, 18, 16, 15, outline)
	_rect(img, 13, 19, 14, 4, wood_h)
	_rect(img, 14, 22, 13, 5, wood)
	_rect(img, 15, 26, 12, 5, wood_d)
	# Trigger / lock.
	_rect(img, 22, 16, 12, 10, outline)
	_rect(img, 23, 17, 10, 8, steel_d)
	_rect(img, 25, 18, 6, 5, Color(0, 0, 0, 0))
	_rect(img, 27, 17, 2, 6, steel)
	# Rail.
	_rect(img, 28, 8, 52, 6, outline)
	_rect(img, 29, 9, 50, 4, steel_d)
	_rect(img, 30, 9, 48, 2, steel)
	# Nut where the string seats when drawn.
	var nut_x := 36
	_rect(img, nut_x, 7, 6, 8, brass)
	_rect(img, nut_x + 1, 8, 4, 3, steel_h)
	# Prod / bow limbs.
	_rect(img, 70, 1, 8, 32, outline)
	_rect(img, 71, 2, 6, 30, steel)
	_rect(img, 72, 3, 4, 6, steel_h)
	_rect(img, 72, 25, 4, 6, steel_h)
	_rect(img, 68, 0, 14, 4, steel_d)
	_rect(img, 68, 30, 14, 4, steel_d)
	# Stirrup.
	_rect(img, 90, 10, 12, 8, outline)
	_rect(img, 91, 11, 10, 2, steel)
	_rect(img, 91, 15, 10, 2, steel)
	_rect(img, 98, 11, 3, 6, steel_d)
	# String: rest near the prod, wound back to the nut.
	var string_x := int(lerpf(78.0, float(nut_x + 2), clampf(draw_t, 0.0, 1.0)))
	_rect(img, string_x, 3, 2, 28, string_c)
	_rect(img, mini(string_x, 74), 3, maxi(2, 76 - mini(string_x, 74)), 1, string_c)
	_rect(img, mini(string_x, 74), 30, maxi(2, 76 - mini(string_x, 74)), 1, string_c)
	# Windlass / crank — rotates through the reload clip.
	var crank_x := 40 + (crank_frame % 2) * 2
	var crank_y := 20 + (1 if crank_frame >= 2 else 0)
	_rect(img, 38, 18, 10, 6, outline)
	_rect(img, 39, 19, 8, 4, steel_d)
	_rect(img, crank_x, crank_y, 8, 2, steel_h)
	_rect(img, crank_x + 6, crank_y - 1, 3, 4, brass)
	# Nocked bolt on the rail when cocked.
	if nocked and draw_t > 0.72:
		_rect(img, 40, 8, 56, 3, Color(0.46, 0.28, 0.12, 1))
		_rect(img, 42, 8, 40, 1, Color(0.64, 0.42, 0.18, 1))
		_rect(img, 90, 7, 8, 5, steel)
		_rect(img, 94, 8, 6, 3, steel_h)
		_rect(img, 40, 7, 5, 5, Color(0.62, 0.22, 0.12, 1))
		_rect(img, 41, 6, 3, 2, Color(0.78, 0.32, 0.16, 1))
		_rect(img, 41, 11, 3, 2, Color(0.48, 0.14, 0.08, 1))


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


static func _draw_luger(img: Image) -> void:
	## Toggle-lock P08: steep angled grip, slender barrel, raised knuckle.
	var outline := Color(0.05, 0.05, 0.06, 1)
	var steel := Color(0.28, 0.32, 0.36, 1)
	var steel_h := Color(0.62, 0.68, 0.72, 1)
	var steel_d := Color(0.14, 0.16, 0.18, 1)
	var blue := Color(0.18, 0.22, 0.28, 1)
	var grip := Color(0.38, 0.22, 0.10, 1)
	var grip_h := Color(0.55, 0.34, 0.16, 1)
	var grip_d := Color(0.24, 0.13, 0.06, 1)
	# Steep walnut grip — the P08 tell, dropping away from the frame.
	_rect(img, 2, 15, 12, 16, outline)
	_rect(img, 3, 16, 5, 4, grip_h)
	_rect(img, 4, 19, 7, 5, grip)
	_rect(img, 5, 23, 8, 4, grip_d)
	_rect(img, 6, 26, 7, 4, grip.darkened(0.12))
	_rect(img, 4, 17, 2, 11, grip_h)
	_rect(img, 8, 21, 1, 7, grip_d)
	# Mag floorplate peeking from the grip heel.
	_rect(img, 6, 30, 7, 2, steel_d)
	# Frame / trigger guard.
	_rect(img, 12, 12, 16, 10, outline)
	_rect(img, 14, 18, 12, 8, outline)
	_rect(img, 15, 19, 10, 6, Color(0.10, 0.11, 0.13, 1))
	_rect(img, 17, 20, 6, 4, Color(0, 0, 0, 0))
	_rect(img, 19, 19, 2, 5, steel_d)
	# Toggle-lock knuckle — raised joint behind the barrel.
	_rect(img, 16, 2, 16, 12, outline)
	_rect(img, 17, 3, 14, 10, blue)
	_rect(img, 18, 3, 12, 3, steel_h)
	_rect(img, 20, 6, 8, 5, steel)
	_rect(img, 22, 7, 4, 3, steel_d)
	_rect(img, 24, 4, 3, 2, steel_h)
	# Receiver / rear sight.
	_rect(img, 12, 6, 8, 8, outline)
	_rect(img, 13, 7, 6, 6, steel_d)
	_rect(img, 14, 6, 4, 2, steel_h)
	# Slender barrel + front sight (mass sits forward of the toggle).
	_rect(img, 30, 7, 33, 8, outline)
	_rect(img, 31, 8, 31, 3, steel_h)
	_rect(img, 31, 11, 31, 3, steel_d)
	_rect(img, 48, 8, 14, 2, steel_h)
	_rect(img, 58, 8, 5, 5, blue)
	_rect(img, 61, 6, 3, 3, steel_h)
	_rect(img, 62, 9, 2, 3, Color(0.08, 0.08, 0.09, 1))
	# Ejection port under the toggle.
	_rect(img, 26, 10, 6, 3, Color(0.08, 0.08, 0.09, 1))


static func _draw_pistol(img: Image, reload_frame: int = -1) -> void:
	var outline := Color(0.07, 0.06, 0.05, 1)
	var steel := Color(0.42, 0.44, 0.48, 1)
	var steel_d := Color(0.22, 0.23, 0.26, 1)
	var steel_h := Color(0.72, 0.74, 0.78, 1)
	var slide := Color(0.36, 0.38, 0.42, 1)
	var grip := Color(0.32, 0.2, 0.12, 1)
	var grip_h := Color(0.46, 0.3, 0.16, 1)
	var guard := Color(0.16, 0.16, 0.18, 1)
	var slide_dx := 0
	if reload_frame == 3:
		slide_dx = -8
	# Outline silhouette.
	_rect(img, 9 + slide_dx, 3, 38, 12, outline)
	_rect(img, 44, 6, 11, 8, outline)
	_rect(img, 3, 11, 16, 16, outline)
	_rect(img, 13, 12, 14, 12, outline)
	# Metallic slide with rear serrations and top highlight.
	_rect(img, 10 + slide_dx, 4, 36, 10, slide)
	_rect(img, 10 + slide_dx, 4, 36, 3, steel_h)
	_rect(img, 10 + slide_dx, 12, 36, 2, steel_d)
	for i in range(6):
		_rect(img, 12 + slide_dx + i * 2, 6, 1, 6, steel_d)
	# Barrel + front sight.
	_rect(img, 45, 7, 9, 6, steel_d)
	_rect(img, 45, 7, 9, 2, steel)
	_rect(img, 51, 5, 3, 3, steel_h)
	_rect(img, 52, 8, 2, 3, Color(0.1, 0.1, 0.12, 1))
	if reload_frame == 3:
		_rect(img, 38, 8, 8, 4, steel_h)
	# Rear sight.
	_rect(img, 12 + slide_dx, 3, 5, 3, steel_d)
	_rect(img, 13 + slide_dx, 3, 3, 2, steel_h)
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
	# Reload beats: empty well, dropping mag, inserting mag.
	if reload_frame == 0 or reload_frame == 1:
		_rect(img, 7, 16, 8, 10, Color(0.08, 0.06, 0.05, 1))
		var mag_y := 22 if reload_frame == 0 else 26
		var mag_x := 6 if reload_frame == 0 else 10
		_rect(img, mag_x, mag_y, 6, 8, steel_d)
		_rect(img, mag_x + 1, mag_y + 6, 4, 2, steel)
	elif reload_frame == 2:
		_rect(img, 6, 20, 7, 8, steel_d)
		_rect(img, 7, 26, 5, 2, steel_h)


static func _draw_mosin_nagant(img: Image) -> void:
	## Classic 91/30: long wooden stock, hex receiver, straight bolt, iron
	## sights only — no optic tube, no glass.
	var outline := Color(0.07, 0.04, 0.02, 1)
	var wood := Color(0.50, 0.30, 0.13, 1)
	var wood_d := Color(0.34, 0.18, 0.07, 1)
	var wood_h := Color(0.66, 0.42, 0.18, 1)
	var steel := Color(0.28, 0.28, 0.26, 1)
	var steel_h := Color(0.58, 0.56, 0.50, 1)
	var steel_d := Color(0.14, 0.13, 0.12, 1)
	# Full-length stock silhouette + forend.
	_rect(img, 1, 12, 34, 18, outline)
	_rect(img, 28, 10, 44, 14, outline)
	_rect(img, 68, 12, 40, 12, outline)
	# Recoil pad + warm walnut butt.
	_rect(img, 1, 13, 4, 16, Color(0.16, 0.08, 0.05, 1))
	_rect(img, 5, 13, 16, 16, wood_d)
	_rect(img, 7, 14, 12, 3, wood_h)
	_rect(img, 18, 12, 16, 12, wood)
	_rect(img, 20, 18, 14, 11, wood_d)
	_rect(img, 22, 20, 10, 8, wood)
	# Hexagonal receiver (not a scoped rail).
	_rect(img, 32, 9, 26, 9, steel)
	_rect(img, 32, 9, 26, 2, steel_h)
	_rect(img, 34, 11, 22, 2, steel_d)
	_rect(img, 36, 16, 18, 2, steel)
	# Straight bolt handle, folded back along the stock — not a scope.
	_rect(img, 46, 6, 3, 5, steel_d)
	_rect(img, 47, 5, 8, 3, steel_h)
	_rect(img, 53, 5, 3, 3, steel)
	# Rear notch iron sight (tiny, sits ON the receiver, not above it).
	_rect(img, 38, 7, 6, 2, steel_d)
	_rect(img, 39, 6, 1, 2, steel_h)
	_rect(img, 42, 6, 1, 2, steel_h)
	# Trigger guard + trigger.
	_rect(img, 30, 17, 12, 8, outline)
	_rect(img, 31, 18, 10, 6, steel_d)
	_rect(img, 33, 19, 6, 4, Color(0, 0, 0, 0))
	_rect(img, 35, 18, 2, 5, steel)
	# Forend wood wrapping the barrel (Mosin barrel-through-stock).
	_rect(img, 56, 13, 42, 9, wood)
	_rect(img, 58, 14, 34, 2, wood_h)
	_rect(img, 62, 18, 28, 3, wood_d)
	_rect(img, 70, 16, 2, 5, steel_d)
	# Extra-long thin barrel + front post sight. No optic.
	_rect(img, 56, 9, 64, 4, steel_d)
	_rect(img, 56, 9, 64, 2, steel)
	_rect(img, 116, 8, 6, 5, steel_d)
	_rect(img, 118, 10, 3, 2, Color(0.08, 0.08, 0.08, 1))
	_rect(img, 118, 6, 2, 3, steel_h)
	# Sling swivel under the forend.
	_rect(img, 64, 21, 4, 2, steel_d)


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


static func _blend_px(img: Image, x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	if c.a <= 0.001:
		return
	var dst := img.get_pixel(x, y)
	var a := clampf(c.a, 0.0, 1.0)
	var out := Color(
		dst.r * (1.0 - a) + c.r * a,
		dst.g * (1.0 - a) + c.g * a,
		dst.b * (1.0 - a) + c.b * a,
		minf(1.0, dst.a + a)
	)
	img.set_pixel(x, y, out)


static func _disk(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	var x0 := int(floor(cx - rx - 1.0))
	var x1 := int(ceil(cx + rx + 1.0))
	var y0 := int(floor(cy - ry - 1.0))
	var y1 := int(ceil(cy + ry + 1.0))
	var erase := c.a <= 0.001
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var nx := (float(x) + 0.5 - cx) / maxf(rx, 0.5)
			var ny := (float(y) + 0.5 - cy) / maxf(ry, 0.5)
			var d := nx * nx + ny * ny
			if d > 1.18:
				continue
			if erase:
				if d <= 1.0 and x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
					img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var edge := clampf((1.12 - d) / 0.22, 0.0, 1.0)
			var dirt := 0.90 + 0.10 * float((x * 11 + y * 5) % 7) / 7.0
			_blend_px(img, x, y, Color(c.r * dirt, c.g * dirt, c.b * dirt, c.a * edge))


static func _draw_grenade(img: Image) -> void:
	## MK2 pineapple. Khaki/rust iron — never chroma-green (g must not lead r/b).
	var outline := Color(0.08, 0.06, 0.04, 1)
	var iron := Color(0.34, 0.30, 0.18, 1)
	var iron_d := Color(0.20, 0.17, 0.10, 1)
	var iron_h := Color(0.48, 0.42, 0.28, 1)
	var rust := Color(0.42, 0.24, 0.12, 1)
	var brass := Color(0.62, 0.48, 0.22, 1)
	var brass_h := Color(0.78, 0.64, 0.34, 1)
	var steel := Color(0.38, 0.38, 0.40, 1)
	var steel_d := Color(0.18, 0.18, 0.20, 1)
	# Silhouette + body.
	_disk(img, 32, 50, 20, 24, outline)
	_disk(img, 32, 50, 18, 22, iron)
	_disk(img, 28, 44, 8, 10, iron_h)
	_disk(img, 38, 56, 7, 8, iron_d)
	_disk(img, 24, 58, 6, 6, rust)
	# Cast-iron segments (horizontal + vertical grooves).
	for row in range(5):
		var yy := 36 + row * 7
		_rect(img, 16, yy, 32, 1, iron_d)
		_rect(img, 18, yy + 1, 28, 1, Color(0.16, 0.13, 0.08, 0.55))
	for col in range(5):
		var xx := 18 + col * 6
		_rect(img, xx, 36, 1, 32, iron_d.darkened(0.08))
	# Shoulder / neck.
	_rect(img, 24, 24, 16, 10, outline)
	_rect(img, 25, 25, 14, 8, iron_d)
	_rect(img, 27, 26, 10, 4, iron_h)
	# Fuze well + filler plug.
	_rect(img, 28, 16, 8, 12, outline)
	_rect(img, 29, 17, 6, 10, brass)
	_rect(img, 30, 18, 4, 3, brass_h)
	_rect(img, 31, 21, 2, 4, steel_d)
	# Spoon / safety lever down the right flank.
	_rect(img, 36, 14, 10, 4, outline)
	_rect(img, 37, 15, 8, 3, steel)
	_rect(img, 42, 18, 5, 22, outline)
	_rect(img, 43, 19, 3, 20, steel)
	_rect(img, 44, 20, 1, 16, steel.lightened(0.18))
	_rect(img, 43, 38, 4, 4, steel_d)
	# Pull ring and pin.
	_rect(img, 18, 14, 10, 8, outline)
	_rect(img, 19, 15, 8, 6, Color(0, 0, 0, 0))
	_rect(img, 20, 16, 6, 4, Color(0, 0, 0, 0))
	_rect(img, 19, 15, 8, 1, steel)
	_rect(img, 19, 20, 8, 1, steel)
	_rect(img, 19, 15, 1, 6, steel)
	_rect(img, 26, 15, 1, 6, steel)
	_rect(img, 27, 17, 4, 2, steel_d)
	# Specular nick on a segment so it reads at LINEAR scale.
	_rect(img, 22, 42, 3, 2, iron_h)
	_rect(img, 40, 48, 2, 2, Color(0.58, 0.50, 0.32, 1))


static func grenade_spark_texture() -> Texture2D:
	if _fx_cache.has("grenade_spark"):
		return _fx_cache["grenade_spark"]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disk(img, 6, 6, 4.5, 4.5, Color(1.0, 0.72, 0.22, 0.95))
	_disk(img, 6, 6, 2.2, 2.2, Color(1.0, 0.94, 0.62, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["grenade_spark"] = tex
	return tex


static func blast_core_texture() -> Texture2D:
	if _fx_cache.has("blast_core"):
		return _fx_cache["blast_core"]
	var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disk(img, 48, 48, 36, 34, Color(0.95, 0.28, 0.08, 0.95))
	_disk(img, 44, 42, 24, 22, Color(1.0, 0.62, 0.16, 0.95))
	_disk(img, 46, 44, 12, 11, Color(1.0, 0.92, 0.55, 1.0))
	_rect(img, 18, 30, 8, 18, Color(0.85, 0.22, 0.08, 0.7))
	_rect(img, 70, 38, 10, 16, Color(0.9, 0.32, 0.1, 0.65))
	_rect(img, 40, 16, 10, 12, Color(1.0, 0.55, 0.14, 0.7))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blast_core"] = tex
	return tex


static func blast_ring_texture() -> Texture2D:
	if _fx_cache.has("blast_ring"):
		return _fx_cache["blast_ring"]
	var img := Image.create(120, 120, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disk(img, 60, 60, 52, 48, Color(0.92, 0.38, 0.10, 0.55))
	_disk(img, 60, 60, 34, 32, Color(0, 0, 0, 0))
	_rect(img, 8, 52, 14, 8, Color(0.85, 0.28, 0.08, 0.45))
	_rect(img, 98, 56, 16, 7, Color(0.9, 0.34, 0.1, 0.4))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blast_ring"] = tex
	return tex


static func blast_flash_texture() -> Texture2D:
	if _fx_cache.has("blast_flash"):
		return _fx_cache["blast_flash"]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disk(img, 32, 32, 28, 28, Color(1.0, 0.92, 0.62, 0.55))
	_disk(img, 32, 32, 14, 14, Color(1.0, 0.98, 0.85, 0.85))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blast_flash"] = tex
	return tex


static func blast_smoke_texture() -> Texture2D:
	if _fx_cache.has("blast_smoke"):
		return _fx_cache["blast_smoke"]
	var img := Image.create(48, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disk(img, 24, 22, 18, 14, Color(0.32, 0.28, 0.24, 0.8))
	_disk(img, 16, 18, 10, 9, Color(0.22, 0.20, 0.18, 0.7))
	_disk(img, 32, 20, 11, 8, Color(0.38, 0.34, 0.28, 0.65))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blast_smoke"] = tex
	return tex


static func blast_scorch_texture() -> Texture2D:
	if _fx_cache.has("blast_scorch"):
		return _fx_cache["blast_scorch"]
	var img := Image.create(96, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disk(img, 48, 24, 42, 18, Color(0.12, 0.08, 0.06, 0.9))
	_disk(img, 40, 22, 16, 8, Color(0.22, 0.12, 0.08, 0.7))
	_disk(img, 58, 26, 12, 6, Color(0.18, 0.10, 0.07, 0.55))
	_rect(img, 20, 20, 8, 3, Color(0.16, 0.10, 0.07, 0.5))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blast_scorch"] = tex
	return tex


static func blast_ember_texture() -> Texture2D:
	if _fx_cache.has("blast_ember"):
		return _fx_cache["blast_ember"]
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 2, 2, 4, 4, Color(1.0, 0.45, 0.12, 1))
	_rect(img, 3, 3, 2, 2, Color(1.0, 0.85, 0.4, 1))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blast_ember"] = tex
	return tex


static func blast_dust_texture() -> Texture2D:
	if _fx_cache.has("blast_dust"):
		return _fx_cache["blast_dust"]
	var img := Image.create(28, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disk(img, 14, 8, 12, 5, Color(0.50, 0.42, 0.28, 0.7))
	_disk(img, 8, 7, 6, 4, Color(0.42, 0.36, 0.24, 0.55))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blast_dust"] = tex
	return tex


static func blast_blood_spray_texture() -> Texture2D:
	if _fx_cache.has("blast_blood"):
		return _fx_cache["blast_blood"]
	var img := Image.create(16, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_rect(img, 2, 4, 10, 4, Color(0.55, 0.08, 0.06, 1))
	_rect(img, 8, 2, 5, 3, Color(0.42, 0.06, 0.05, 1))
	_rect(img, 4, 7, 3, 3, Color(0.32, 0.04, 0.04, 1))
	var tex := ImageTexture.create_from_image(img)
	_fx_cache["blast_blood"] = tex
	return tex
