class_name ZombieAnimationLibrary
extends RefCounted

## Master animation table shared by every zombie type.
## Sprite sets (skinny, heavy, fat, riot, zombie_dog) plug in a sheet + JSON that
## uses these exact state names and frame counts. State-machine logic lives
## in ZombieAnimStateMachine and is not duplicated per type.

const DEFAULT_SET := "skinny"

const SKINNY_SHEET := "res://assets/sprites/zombies/skinny_zombie_sheet.png"
const SKINNY_META := "res://assets/sprites/zombies/skinny_zombie_sheet.json"
const HEAVY_SHEET := "res://assets/sprites/zombies/heavy_zombie_sheet.png"
const HEAVY_META := "res://assets/sprites/zombies/heavy_zombie_sheet.json"
const FAT_SHEET := "res://assets/sprites/zombies/fat_zombie_sheet.png"
const FAT_META := "res://assets/sprites/zombies/fat_zombie_sheet.json"
const RIOT_SHEET := "res://assets/sprites/zombies/riot_police_sheet.png"
const RIOT_META := "res://assets/sprites/zombies/riot_police_sheet.json"
const RIOT_BARE_SHEET := "res://assets/sprites/zombies/riot_police_bare_sheet.png"
const RIOT_BARE_META := "res://assets/sprites/zombies/riot_police_bare_sheet.json"
const HOODIE_SKINNY_SHEET := "res://assets/sprites/zombies/hoodie_skinny_zombie_sheet.png"
const HOODIE_SKINNY_META := "res://assets/sprites/zombies/hoodie_skinny_zombie_sheet.json"
const RIOT_SET := "riot_police"
const RIOT_BARE_SET := "riot_police_bare"
const DOG_SHEET := "res://assets/sprites/zombies/zombie_dog_sheet.png"
const DOG_META := "res://assets/sprites/zombies/zombie_dog_sheet.json"
const DOG_SET := "zombie_dog"
const HOODIE_SKINNY_SET := "hoodie_skinny"

## On-screen standing height. Matches Caleb / rescued survivors.
const TARGET_STANDING_PX := ModelScale.HUMAN_STANDING_PX
const HEIGHT_MATCH_TOLERANCE := ModelScale.HEIGHT_MATCH_TOLERANCE

const CRAWL_CLIPS := [
	"crawl_left", "crawl_right", "crawl_attack_left", "crawl_attack_right", "crawl_death",
]

## Combat archetypes without their own sheet reuse the updated skinny set.
## Never fall back to the old procedural placeholder for these ids.
const TYPE_ALIASES := {
	"standard": DEFAULT_SET,
	"default": DEFAULT_SET,
	"skinny": DEFAULT_SET,
	"walker": DEFAULT_SET,
	"armored": DEFAULT_SET,
	"armed": DEFAULT_SET,
	"runner": DEFAULT_SET,
	"sprinter": DEFAULT_SET,
	"brute": DEFAULT_SET,
	"spitter": DEFAULT_SET,
	"tank": "heavy",
	"tanky": "heavy",
	"riot_police": RIOT_SET,
	"zombie_dog": DOG_SET,
	"dog": DOG_SET,
	"hound": DOG_SET,
	"hellhound": DOG_SET,
	"hoodie": HOODIE_SKINNY_SET,
	"hoodie_skinny": HOODIE_SKINNY_SET,
	"skinny_hoodie": HOODIE_SKINNY_SET,
}

## Subtle scale/tint so Wave 2+ archetypes read as variants of the same rig.
## `scale` is relative to TARGET_STANDING_PX so the default zombie matches Caleb.
const TYPE_VISUAL := {
	"standard": {"scale": 1.0, "tint": Color(1, 1, 1, 1)},
	"default": {"scale": 1.0, "tint": Color(1, 1, 1, 1)},
	"skinny": {"scale": 0.97, "tint": Color(0.82, 0.92, 0.74, 1)},
	"walker": {"scale": 1.0, "tint": Color(0.94, 0.96, 0.88, 1)},
	"armored": {"scale": ModelScale.ARMORED_RELATIVE, "tint": Color(0.72, 0.76, 0.84, 1)},
	"armed": {"scale": 1.0, "tint": Color(0.92, 0.82, 0.70, 1)},
	"runner": {"scale": 0.94, "tint": Color(0.84, 0.90, 0.76, 1)},
	"sprinter": {"scale": 0.94, "tint": Color(0.84, 0.90, 0.76, 1)},
	"brute": {"scale": 1.12, "tint": Color(0.78, 0.70, 0.62, 1)},
	"spitter": {"scale": 0.96, "tint": Color(0.70, 0.88, 0.62, 1)},
	"fat": {"scale": 1.12, "tint": Color(1, 1, 1, 1)},
	"heavy": {"scale": ModelScale.HEAVY_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"tank": {"scale": ModelScale.HEAVY_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"tanky": {"scale": ModelScale.HEAVY_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"riot_police": {"scale": ModelScale.RIOT_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"riot_police_bare": {"scale": ModelScale.RIOT_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"zombie_dog": {"scale": ModelScale.DOG_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"dog": {"scale": ModelScale.DOG_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"hound": {"scale": ModelScale.DOG_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"hellhound": {"scale": ModelScale.DOG_RELATIVE, "tint": Color(1, 1, 1, 1)},
	"hoodie": {"scale": 1.0, "tint": Color(1, 1, 1, 1)},
	"hoodie_skinny": {"scale": 1.0, "tint": Color(1, 1, 1, 1)},
	"skinny_hoodie": {"scale": 1.0, "tint": Color(1, 1, 1, 1)},
}

## Playback scale applied by ZombieAnimStateMachine on top of clip fps.
const WALK_SPEED_SCALE := 0.8
const RUN_SPEED_SCALE := 1.15
const CRAWL_SPEED_SCALE := 0.7

## Compact spec. Directional clips expand to *_left / *_right.
## `run` reuses `walk` sheet rows when a sprite set has no dedicated run strip.
## Crawl clips live on sheet rows 14+; standing row indices 0–13 stay fixed.
const SPEC := {
	"walk": {"frames": 6, "fps": 8.0, "loop": true, "directional": true},
	"run": {"frames": 6, "fps": 13.0, "loop": true, "directional": true, "source": "walk"},
	"idle": {"frames": 4, "fps": 4.0, "loop": true, "flip": true},
	"attack": {"frames": 4, "fps": 10.0, "loop": false, "directional": true, "one_shot": true},
	"injured_torso": {"frames": 4, "fps": 6.0, "loop": true, "flip": true},
	"injured_arm": {"frames": 4, "fps": 6.0, "loop": true, "flip": true},
	"injured_leg": {"frames": 4, "fps": 6.0, "loop": true, "flip": true},
	## Authored one-armed walk (bloody stump) from injured_arm row.
	"walk_one_arm": {"frames": 4, "fps": 8.0, "loop": true, "flip": true, "source": "injured_arm"},
	"run_one_arm": {"frames": 4, "fps": 13.0, "loop": true, "flip": true, "source": "injured_arm"},
	"idle_one_arm": {"frames": 4, "fps": 4.0, "loop": true, "flip": true, "source": "injured_arm"},
	"attack_one_arm": {"frames": 4, "fps": 10.0, "loop": false, "directional": true, "one_shot": true, "flip": true, "source": "injured_arm"},
	"hit_recoil": {"frames": 4, "fps": 12.0, "loop": false, "one_shot": true, "flip": true},
	"hit_body": {"frames": 4, "fps": 12.0, "loop": false, "directional": true, "one_shot": true},
	"hit_head": {"frames": 4, "fps": 12.0, "loop": false, "directional": true, "one_shot": true},
	"death": {"frames": 6, "fps": 8.0, "loop": false, "one_shot": true, "flip": true, "aliases": ["fall"]},
	"headshot_death": {"frames": 6, "fps": 8.0, "loop": false, "one_shot": true, "flip": true},
	"headshot_death_partial": {"frames": 6, "fps": 8.0, "loop": false, "one_shot": true, "flip": true},
	"leg_stun": {"frames": 4, "fps": 12.0, "loop": false, "one_shot": true, "flip": true},
	"fall_down": {"frames": 6, "fps": 10.0, "loop": false, "one_shot": true, "flip": true},
	"crawl": {"frames": 6, "fps": 6.0, "loop": true, "directional": true},
	"crawl_attack": {"frames": 4, "fps": 8.0, "loop": false, "directional": true, "one_shot": true},
	"crawl_death": {"frames": 6, "fps": 8.0, "loop": false, "one_shot": true, "flip": true},
	"bark": {"frames": 4, "fps": 10.0, "loop": false, "directional": true, "one_shot": true},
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
	register_set("heavy", HEAVY_SHEET, HEAVY_META)
	register_set("fat", FAT_SHEET, FAT_META)
	register_set(RIOT_SET, RIOT_SHEET, RIOT_META)
	register_set(RIOT_BARE_SET, RIOT_BARE_SHEET, RIOT_BARE_META)
	register_set(DOG_SET, DOG_SHEET, DOG_META)
	register_set(HOODIE_SKINNY_SET, HOODIE_SKINNY_SHEET, HOODIE_SKINNY_META)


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
	var id := type_id.to_lower()
	if _sets.has(id):
		return id
	if _sets.has(type_id):
		return type_id
	var mapped := str(TYPE_ALIASES.get(id, DEFAULT_SET))
	if _sets.has(mapped):
		return mapped
	return DEFAULT_SET


static func set_for_helmet_state(type_id: String, wearing_helmet: bool) -> String:
	if type_id.to_lower() == "riot_police":
		_ensure()
		if wearing_helmet and has_set(RIOT_SET):
			return RIOT_SET
		if has_set(RIOT_BARE_SET):
			return RIOT_BARE_SET
		if has_set(RIOT_SET):
			return RIOT_SET
	return set_for_type(type_id)


static func visual_for_type(type_id: String) -> Dictionary:
	var id := type_id.to_lower()
	if TYPE_VISUAL.has(id):
		return TYPE_VISUAL[id]
	return {"scale": 1.0, "tint": Color.WHITE}


static func variant_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	var seen: Dictionary = {}
	for key in TYPE_VISUAL.keys():
		var id := str(key)
		if seen.has(id):
			continue
		seen[id] = true
		ids.append(id)
	return ids


static func sheet_standing_px(set_id: String = DEFAULT_SET) -> float:
	var meta := sheet_meta(set_id if set_id != "" else DEFAULT_SET)
	return float(meta.get("target_standing", 96.0))


static func world_scale_for(type_id: String) -> float:
	var vis := visual_for_type(type_id)
	var extra := float(vis.get("scale", 1.0))
	var sheet_h := sheet_standing_px(set_for_type(type_id))
	if sheet_h <= 0.01:
		return extra
	return (TARGET_STANDING_PX / sheet_h) * extra


static func standing_height_px(type_id: String) -> float:
	return TARGET_STANDING_PX * float(visual_for_type(type_id).get("scale", 1.0))


static func has_crawl_clips(frames: SpriteFrames) -> bool:
	if frames == null:
		return false
	for clip in CRAWL_CLIPS:
		if not frames.has_animation(clip) or frames.get_frame_count(clip) <= 0:
			return false
	return true


static func sheet_path_for_type(type_id: String) -> String:
	_ensure()
	var set_id := set_for_type(type_id)
	if _sets.has(set_id):
		return str(_sets[set_id].get("sheet", SKINNY_SHEET))
	return SKINNY_SHEET


static func frames_use_updated_sheet(frames: SpriteFrames, anim: String = "walk_right") -> bool:
	if frames == null or not frames.has_animation(anim):
		return false
	if frames.get_frame_count(anim) <= 0:
		return false
	var tex: Texture2D = frames.get_frame_texture(anim, 0)
	if not (tex is AtlasTexture):
		return false
	var atlas: Texture2D = (tex as AtlasTexture).atlas
	if atlas == null:
		return false
	var path := str(atlas.resource_path)
	if path.contains("art/zombies/"):
		return false
	return (
		path.contains("skinny_zombie_sheet")
		or path.contains("hoodie_skinny_zombie_sheet")
		or path.contains("heavy_zombie_sheet")
		or path.contains("fat_zombie_sheet")
		or path.contains("riot_police")
		or path.contains("zombie_dog_sheet")
		or path.contains("assets/sprites/zombies")
		or path == ""
	)


static func is_quadruped(type_id: String) -> bool:
	return set_for_type(type_id) == DOG_SET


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


static func is_death_clip(anim: String) -> bool:
	return (
		anim == "death"
		or anim == "fall"
		or anim == "crawl_death"
		or anim == "headshot_death"
		or anim == "headshot_death_partial"
	)


static func is_standing_headshot_clip(anim: String) -> bool:
	return anim == "headshot_death" or anim == "headshot_death_partial"


static func headshot_death_clip(high_overkill: bool) -> String:
	return "headshot_death" if high_overkill else "headshot_death_partial"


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
	var resolved := set_for_type(set_id)
	if not _sets.has(resolved):
		resolved = DEFAULT_SET
	if _cache.has(resolved):
		return _cache[resolved]
	var frames: SpriteFrames = _from_sheet(resolved)
	if frames == null or not frames.has_animation("walk_right") or frames.get_frame_count("walk_right") <= 0:
		## Missing sheet: still the updated skinny set, never the old placeholder.
		frames = _from_sheet(DEFAULT_SET)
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
	_ensure_one_arm_clips(sf)
	_ensure_crawl_clips(sf, set_id)
	return sf


static func _ensure_one_arm_clips(sf: SpriteFrames) -> void:
	_copy_clip_frames(sf, "injured_arm", "walk_one_arm")
	_copy_clip_frames(sf, "injured_arm", "run_one_arm")
	_copy_clip_frames(sf, "injured_arm", "idle_one_arm")
	_copy_clip_frames(sf, "injured_arm", "attack_one_arm_left")
	_copy_clip_frames(sf, "injured_arm", "attack_one_arm_right")


static func _ensure_crawl_clips(sf: SpriteFrames, set_id: String) -> void:
	if has_crawl_clips(sf):
		return
	if set_id == DEFAULT_SET:
		return
	var src: SpriteFrames = sprite_frames_for(DEFAULT_SET)
	if src == null or src == sf:
		return
	for clip in CRAWL_CLIPS:
		_copy_clip_frames_from(src, sf, str(clip))


static func _copy_clip_frames_from(src: SpriteFrames, dst: SpriteFrames, anim: String) -> void:
	if src == null or dst == null:
		return
	if not src.has_animation(anim) or src.get_frame_count(anim) <= 0:
		return
	if not dst.has_animation(anim):
		dst.add_animation(anim)
	if dst.get_frame_count(anim) > 0:
		return
	var spec := spec_for(anim)
	dst.set_animation_speed(anim, float(spec.get("fps", src.get_animation_speed(anim))))
	dst.set_animation_loop(anim, bool(spec.get("loop", src.get_animation_loop(anim))))
	for i in range(src.get_frame_count(anim)):
		dst.add_frame(anim, src.get_frame_texture(anim, i))


static func _copy_clip_frames(sf: SpriteFrames, src: String, dst: String) -> void:
	if sf == null or not sf.has_animation(src):
		return
	if not sf.has_animation(dst):
		sf.add_animation(dst)
	if sf.get_frame_count(dst) > 0:
		return
	if sf.get_frame_count(src) <= 0:
		return
	var spec := spec_for(dst)
	sf.set_animation_speed(dst, float(spec.get("fps", sf.get_animation_speed(src))))
	sf.set_animation_loop(dst, bool(spec.get("loop", sf.get_animation_loop(src))))
	for i in range(sf.get_frame_count(src)):
		sf.add_frame(dst, sf.get_frame_texture(src, i))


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
