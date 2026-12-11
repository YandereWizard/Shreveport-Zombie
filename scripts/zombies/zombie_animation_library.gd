class_name ZombieAnimationLibrary
extends RefCounted

## Master animation table shared by every zombie type.
## Sprite sets (skinny today, bulky/fat later) plug in a sheet + JSON that
## uses these exact state names and frame counts. State-machine logic lives
## in ZombieAnimStateMachine and is not duplicated per type.

const DEFAULT_SET := "skinny"

const SKINNY_SHEET := "res://assets/sprites/zombies/skinny_zombie_sheet.png"
const SKINNY_META := "res://assets/sprites/zombies/skinny_zombie_sheet.json"

## Playback scale applied by ZombieAnimStateMachine on top of clip fps.
const WALK_SPEED_SCALE := 0.8
const RUN_SPEED_SCALE := 1.15

## Compact spec. Directional clips expand to *_left / *_right.
## `run` reuses `walk` sheet rows when a sprite set has no dedicated run strip.
const SPEC := {
	"walk": {"frames": 6, "fps": 8.0, "loop": true, "directional": true},
	"run": {"frames": 6, "fps": 13.0, "loop": true, "directional": true, "source": "walk"},
	"idle": {"frames": 4, "fps": 4.0, "loop": true, "flip": true},
	"attack": {"frames": 4, "fps": 10.0, "loop": false, "directional": true, "one_shot": true},
	"injured_torso": {"frames": 4, "fps": 6.0, "loop": true, "flip": true},
	"injured_arm": {"frames": 4, "fps": 6.0, "loop": true, "flip": true},
	"injured_leg": {"frames": 4, "fps": 6.0, "loop": true, "flip": true},
	"hit_recoil": {"frames": 4, "fps": 12.0, "loop": false, "one_shot": true, "flip": true},
	"hit_body": {"frames": 4, "fps": 12.0, "loop": false, "directional": true, "one_shot": true},
	"hit_head": {"frames": 4, "fps": 12.0, "loop": false, "directional": true, "one_shot": true},
	"death": {"frames": 6, "fps": 8.0, "loop": false, "one_shot": true, "flip": true, "aliases": ["fall"]},
}

static var _sets: Dictionary = {}
static var _cache: Dictionary = {}
static var _meta_cache: Dictionary = {}
static var _inited: bool = false


static func _ensure() -> void:
	if _inited:
		return
	_inited = true
	register_set("skinny", SKINNY_SHEET, SKINNY_META)


static func register_set(set_id: String, sheet_path: String, meta_path: String) -> void:
	_sets[set_id] = {
		"id": set_id,
		"sheet": sheet_path,
		"meta": meta_path,
	}
	_cache.erase(set_id)
	_meta_cache.erase(set_id)


static func unregister_set(set_id: String) -> void:
	_sets.erase(set_id)
	_cache.erase(set_id)
	_meta_cache.erase(set_id)


static func has_set(set_id: String) -> bool:
	_ensure()
	return _sets.has(set_id)


static func has_sheet(set_id: String) -> bool:
	_ensure()
	return _sets.has(set_id)


static func set_for_type(type_id: String) -> String:
	_ensure()
	if _sets.has(type_id):
		return type_id
	if type_id == "standard" or type_id == "skinny":
		return DEFAULT_SET
	return type_id


static func animation_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for key in SPEC.keys():
		var spec: Dictionary = SPEC[key]
		if bool(spec.get("directional", false)):
			names.append("%s_left" % key)
			names.append("%s_right" % key)
		else:
			names.append(str(key))
		for alias in spec.get("aliases", []):
			names.append(str(alias))
	return names


static func spec_for(anim: String) -> Dictionary:
	if SPEC.has(anim):
		return SPEC[anim]
	if anim.ends_with("_left"):
		return SPEC.get(anim.substr(0, anim.length() - 5), {})
	if anim.ends_with("_right"):
		return SPEC.get(anim.substr(0, anim.length() - 6), {})
	for key in SPEC.keys():
		var spec: Dictionary = SPEC[key]
		if str(anim) in spec.get("aliases", []):
			return spec
	return {}


static func frame_count(anim: String) -> int:
	return int(spec_for(anim).get("frames", 0))


static func is_one_shot(anim: String) -> bool:
	return bool(spec_for(anim).get("one_shot", false))


static func uses_flip(anim: String) -> bool:
	return bool(spec_for(anim).get("flip", false))


static func one_shot_duration(anim: String) -> float:
	var spec := spec_for(anim)
	var fps := maxf(float(spec.get("fps", 10.0)), 0.01)
	return float(spec.get("frames", 1)) / fps


static func sheet_meta(set_id: String) -> Dictionary:
	_ensure()
	if _meta_cache.has(set_id):
		return _meta_cache[set_id]
	if not _sets.has(set_id):
		return {}
	var path := str(_sets[set_id].get("meta", ""))
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	_meta_cache[set_id] = parsed
	return parsed


static func sprite_frames_for(set_id: String) -> SpriteFrames:
	_ensure()
	var resolved := set_id
	if set_id == "standard":
		resolved = DEFAULT_SET
	if _cache.has(resolved):
		return _cache[resolved]
	var frames: SpriteFrames
	if _sets.has(resolved):
		frames = _from_sheet(resolved)
	else:
		frames = procedural_frames(resolved)
	_cache[resolved] = frames
	return frames


static func procedural_frames(kind: String) -> SpriteFrames:
	var sf := SpriteFrames.new()
	_fill_empty_animations(sf)
	for anim in animation_names():
		var spec := spec_for(anim)
		var n := int(spec.get("frames", 1))
		for i in range(n):
			sf.add_frame(anim, SpriteFactory.zombie_texture(kind, i))
	return sf


static func _from_sheet(set_id: String) -> SpriteFrames:
	var meta := sheet_meta(set_id)
	var sheet: Texture2D = load(str(_sets[set_id].get("sheet", SKINNY_SHEET)))
	var sf := SpriteFrames.new()
	_fill_empty_animations(sf)
	if sheet == null or meta.is_empty():
		return sf
	var cell_w := int(meta.get("cell_width", 146))
	var cell_h := int(meta.get("cell_height", 128))
	var packed: Dictionary = meta.get("animations", {})
	for anim in animation_names():
		var entry: Dictionary = packed.get(anim, packed.get(str(spec_for(anim).get("alias_src", "")), {}))
		if entry.is_empty() and anim == "fall":
			entry = packed.get("death", {})
		if entry.is_empty():
			entry = _source_sheet_entry(anim, packed)
		if entry.is_empty():
			continue
		var row := int(entry.get("row", 0))
		var col0 := int(entry.get("col", 0))
		var n := int(entry.get("frames", frame_count(anim)))
		for i in range(n):
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.filter_clip = true
			atlas.region = Rect2(float((col0 + i) * cell_w), float(row * cell_h), float(cell_w), float(cell_h))
			sf.add_frame(anim, atlas)
	return sf


static func _source_sheet_entry(anim: String, packed: Dictionary) -> Dictionary:
	var source := str(spec_for(anim).get("source", ""))
	if source == "":
		return {}
	if anim.ends_with("_left"):
		return packed.get("%s_left" % source, packed.get(source, {}))
	if anim.ends_with("_right"):
		return packed.get("%s_right" % source, packed.get(source, {}))
	return packed.get(source, {})


static func _fill_empty_animations(sf: SpriteFrames) -> void:
	for anim in animation_names():
		if not sf.has_animation(anim):
			sf.add_animation(anim)
		var spec := spec_for(anim)
		sf.set_animation_speed(anim, float(spec.get("fps", 8.0)))
		sf.set_animation_loop(anim, bool(spec.get("loop", true)))
