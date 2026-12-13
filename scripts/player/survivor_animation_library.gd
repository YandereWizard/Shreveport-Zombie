class_name SurvivorAnimationLibrary
extends RefCounted

## Master animation table shared by every playable survivor.
## Sprite sets (Caleb today, Characters #2–#4 later) plug in a 6×12
## sheet (7-row masters still fall back cleanly). Three weapon categories swap on the same rig:
##   large_weapon  — shotgun, assault_rifle, hunting_rifle, mp5, crossbow
##   small_weapon  — pistol, revolver, uzi (one-handed), luger_p08
##   melee_weapon  — baseball_bat, chainsaw
## Walk / run / hurt / death are ONE shared unarmed set (no baked guns).
## Overlay SpriteFactory guns are the only per-weapon visual.
## State-machine logic lives in SurvivorAnimStateMachine.

const IDLE := "idle"
const WALK := "walk"
const RUN := "run"
const ATTACK := "attack"
const FIRE := "fire"
const RELOAD := "reload"
const HIT := "hit"
const HURT := "hurt"
const DEATH := "death"
const FOLLOWING := "following"
const RESCUED := "rescued"

const LARGE_WEAPON := "large_weapon"
const SMALL_WEAPON := "small_weapon"
const MELEE_WEAPON := "melee_weapon"

const CATEGORIES := [LARGE_WEAPON, SMALL_WEAPON, MELEE_WEAPON]

const CATEGORY_PREFIX := {
	LARGE_WEAPON: "large",
	SMALL_WEAPON: "small",
	MELEE_WEAPON: "melee",
}

const LOGICAL_STATES := [IDLE, WALK, RUN, ATTACK, RELOAD, HIT, DEATH, FOLLOWING]

const ALIASES := {
	FIRE: ATTACK,
	HURT: HIT,
	RESCUED: FOLLOWING,
	RUN: WALK,
}

## Preferred clips: large_idle / large_attack / large_reload, small_*, melee_*,
## plus shared unarmed walk / run / hurt / death. Remaining names are aliases.
const CLIP_SPEC := {
	"large_idle": {"frames": 4, "fps": 6.0, "loop": true, "row": 0, "logical": IDLE, "category": LARGE_WEAPON},
	"idle": {"frames": 4, "fps": 6.0, "loop": true, "row": 0, "logical": IDLE, "category": LARGE_WEAPON, "source": "large_idle"},
	"walk": {"frames": 6, "fps": 10.0, "loop": true, "row": 1, "logical": WALK, "shared": true},
	"large_walk": {"frames": 6, "fps": 10.0, "loop": true, "row": 1, "logical": WALK, "category": LARGE_WEAPON, "source": "walk"},
	"small_walk": {"frames": 6, "fps": 10.0, "loop": true, "row": 1, "logical": WALK, "category": SMALL_WEAPON, "source": "walk"},
	"melee_walk": {"frames": 6, "fps": 10.0, "loop": true, "row": 1, "logical": WALK, "category": MELEE_WEAPON, "source": "walk"},
	## Playable characters have no separate run clip — sprint still moves
	## faster, but locomotion always plays the walk frames.
	"run": {"frames": 6, "fps": 10.0, "loop": true, "row": 1, "logical": WALK, "shared": true, "source": "walk"},
	"large_run": {"frames": 6, "fps": 10.0, "loop": true, "row": 1, "logical": WALK, "category": LARGE_WEAPON, "source": "walk"},
	"small_run": {"frames": 6, "fps": 10.0, "loop": true, "row": 1, "logical": WALK, "category": SMALL_WEAPON, "source": "walk"},
	"melee_run": {"frames": 6, "fps": 10.0, "loop": true, "row": 1, "logical": WALK, "category": MELEE_WEAPON, "source": "walk"},
	"large_attack": {"frames": 4, "fps": 14.0, "loop": false, "one_shot": true, "row": 3, "logical": ATTACK, "category": LARGE_WEAPON},
	"fire": {"frames": 4, "fps": 14.0, "loop": false, "one_shot": true, "row": 3, "logical": ATTACK, "category": LARGE_WEAPON, "source": "large_attack"},
	"attack": {"frames": 4, "fps": 14.0, "loop": false, "one_shot": true, "row": 3, "logical": ATTACK, "category": LARGE_WEAPON, "source": "large_attack"},
	"large_fire": {"frames": 4, "fps": 14.0, "loop": false, "one_shot": true, "row": 3, "logical": ATTACK, "category": LARGE_WEAPON, "source": "large_attack"},
	"large_reload": {"frames": 4, "fps": 8.0, "loop": false, "one_shot": true, "row": 4, "logical": RELOAD, "category": LARGE_WEAPON},
	"reload": {"frames": 4, "fps": 8.0, "loop": false, "one_shot": true, "row": 4, "logical": RELOAD, "category": LARGE_WEAPON, "source": "large_reload"},
	## Bolt-cycle reuses the large attack row at a slower fps so Mosin
	## cycling is distinct from a semi-auto muzzle twitch.
	"large_bolt": {"frames": 4, "fps": 5.0, "loop": false, "one_shot": true, "row": 3, "logical": ATTACK, "category": LARGE_WEAPON, "source": "large_attack"},
	## Stripper-clip reload is the large reload row played slower.
	## Name keeps "reload" so gunless-body tests still match the shared clip family.
	"large_reload_clip": {"frames": 4, "fps": 3.5, "loop": false, "one_shot": true, "row": 4, "logical": RELOAD, "category": LARGE_WEAPON, "source": "large_reload"},
	"hurt": {"frames": 3, "fps": 10.0, "loop": false, "one_shot": true, "row": 5, "logical": HIT, "shared": true},
	"hit": {"frames": 3, "fps": 10.0, "loop": false, "one_shot": true, "row": 5, "logical": HIT, "shared": true, "source": "hurt"},
	"large_hit": {"frames": 3, "fps": 10.0, "loop": false, "one_shot": true, "row": 5, "logical": HIT, "category": LARGE_WEAPON, "source": "hurt"},
	"small_hit": {"frames": 3, "fps": 10.0, "loop": false, "one_shot": true, "row": 5, "logical": HIT, "category": SMALL_WEAPON, "source": "hurt"},
	"melee_hit": {"frames": 3, "fps": 10.0, "loop": false, "one_shot": true, "row": 5, "logical": HIT, "category": MELEE_WEAPON, "source": "hurt"},
	"large_hurt": {"frames": 3, "fps": 10.0, "loop": false, "one_shot": true, "row": 5, "logical": HIT, "category": LARGE_WEAPON, "source": "hurt"},
	"small_hurt": {"frames": 3, "fps": 10.0, "loop": false, "one_shot": true, "row": 5, "logical": HIT, "category": SMALL_WEAPON, "source": "hurt"},
	"melee_hurt": {"frames": 3, "fps": 10.0, "loop": false, "one_shot": true, "row": 5, "logical": HIT, "category": MELEE_WEAPON, "source": "hurt"},
	"death": {"frames": 5, "fps": 8.0, "loop": false, "one_shot": true, "row": 6, "logical": DEATH, "shared": true},
	"large_death": {"frames": 5, "fps": 8.0, "loop": false, "one_shot": true, "row": 6, "logical": DEATH, "category": LARGE_WEAPON, "source": "death"},
	"small_death": {"frames": 5, "fps": 8.0, "loop": false, "one_shot": true, "row": 6, "logical": DEATH, "category": SMALL_WEAPON, "source": "death"},
	"melee_death": {"frames": 5, "fps": 8.0, "loop": false, "one_shot": true, "row": 6, "logical": DEATH, "category": MELEE_WEAPON, "source": "death"},
	"small_idle": {"frames": 4, "fps": 6.0, "loop": true, "row": 7, "min_rows": 12, "fallback": "idle", "logical": IDLE, "category": SMALL_WEAPON},
	"small_attack": {"frames": 4, "fps": 14.0, "loop": false, "one_shot": true, "row": 8, "min_rows": 12, "fallback": "attack", "logical": ATTACK, "category": SMALL_WEAPON},
	"small_fire": {"frames": 4, "fps": 14.0, "loop": false, "one_shot": true, "row": 8, "min_rows": 12, "fallback": "fire", "logical": ATTACK, "category": SMALL_WEAPON, "source": "small_attack"},
	"small_reload": {"frames": 4, "fps": 8.0, "loop": false, "one_shot": true, "row": 9, "min_rows": 12, "fallback": "reload", "logical": RELOAD, "category": SMALL_WEAPON},
	"melee_idle": {"frames": 4, "fps": 6.0, "loop": true, "row": 10, "min_rows": 12, "fallback": "idle", "logical": IDLE, "category": MELEE_WEAPON},
	"melee_attack": {"frames": 5, "fps": 14.0, "loop": false, "one_shot": true, "row": 11, "min_rows": 12, "fallback": "attack", "logical": ATTACK, "category": MELEE_WEAPON},
	"melee_fire": {"frames": 5, "fps": 14.0, "loop": false, "one_shot": true, "row": 11, "min_rows": 12, "fallback": "fire", "logical": ATTACK, "category": MELEE_WEAPON, "source": "melee_attack"},
	"following": {"frames": 4, "fps": 6.0, "loop": true, "row": 0, "logical": FOLLOWING, "shared": true, "source": "idle"},
	"rescued": {"frames": 4, "fps": 6.0, "loop": true, "row": 0, "logical": FOLLOWING, "shared": true, "source": "idle"},
}

const SMALL_WEAPON_IDS := ["pistol", "revolver", "handgun", "uzi", "luger_p08", "luger", "grenade"]
const LARGE_WEAPON_IDS := ["hunting_rifle", "shotgun", "assault_rifle", "rifle", "carbine", "mp5", "crossbow", "mosin_nagant", "mosin", "m14", "double_barrel"]
const MELEE_WEAPON_IDS := ["baseball_bat", "bat", "crowbar", "machete", "melee", "chainsaw"]

static var _cache: Dictionary = {}
static var _meta_cache: Dictionary = {}


static func animation_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for key in CLIP_SPEC.keys():
		names.append(str(key))
	return names


static func logical_states() -> Array:
	return LOGICAL_STATES.duplicate()


static func weapon_categories() -> Array:
	return CATEGORIES.duplicate()


static func canonicalize(anim: String) -> String:
	if ALIASES.has(anim):
		return str(ALIASES[anim])
	var spec: Dictionary = CLIP_SPEC.get(anim, {})
	if not spec.is_empty():
		return str(spec.get("logical", anim))
	if anim.begins_with("large_") or anim.begins_with("small_") or anim.begins_with("melee_"):
		var rest := anim.get_slice("_", 1)
		return canonicalize(rest)
	return anim


static func logical_state(anim: String) -> String:
	return canonicalize(anim)


static func resolve_category(category: String) -> String:
	if category in CATEGORIES:
		return category
	match category:
		"large", "rifle", "shotgun", "carbine", "mp5", "m14":
			return LARGE_WEAPON
		"small", "pistol", "handgun", "uzi":
			return SMALL_WEAPON
		"melee", "bat", "crowbar", "machete", "chainsaw":
			return MELEE_WEAPON
		_:
			return LARGE_WEAPON


static func category_prefix(category: String) -> String:
	return str(CATEGORY_PREFIX.get(resolve_category(category), "large"))


static func category_has_reload(category: String) -> bool:
	return resolve_category(category) != MELEE_WEAPON


static func category_for_weapon(weapon: WeaponData) -> String:
	if weapon == null:
		return SMALL_WEAPON
	return category_for_weapon_id(weapon.id, weapon.is_melee)


static func category_for_weapon_id(weapon_id: String, is_melee: bool = false) -> String:
	var id := weapon_id.to_lower()
	if is_melee or id in MELEE_WEAPON_IDS:
		return MELEE_WEAPON
	if id in SMALL_WEAPON_IDS:
		return SMALL_WEAPON
	if id in LARGE_WEAPON_IDS:
		return LARGE_WEAPON
	if id.contains("bat") or id.contains("crow") or id.contains("machete") or id.contains("melee") or id.contains("chainsaw") or id.contains("saw"):
		return MELEE_WEAPON
	if id.contains("pistol") or id.contains("revolver") or id.contains("handgun") or id.contains("uzi") or id.contains("luger"):
		return SMALL_WEAPON
	if id.contains("rifle") or id.contains("shot") or id.contains("carbine") or id.contains("mp5") or id.contains("smg") or id.contains("crossbow") or id.contains("bow"):
		return LARGE_WEAPON
	return LARGE_WEAPON


static func spec_for(anim: String) -> Dictionary:
	if CLIP_SPEC.has(anim):
		return CLIP_SPEC[anim]
	var logical := canonicalize(anim)
	if CLIP_SPEC.has(logical):
		return CLIP_SPEC[logical]
	return {}


static func frame_count(anim: String) -> int:
	return int(spec_for(anim).get("frames", 0))


static func is_one_shot(anim: String) -> bool:
	var spec := spec_for(anim)
	if spec.is_empty():
		return false
	return bool(spec.get("one_shot", false)) or not bool(spec.get("loop", true))


static func one_shot_duration(anim: String) -> float:
	var spec := spec_for(anim)
	var fps := maxf(float(spec.get("fps", 10.0)), 0.01)
	return float(spec.get("frames", 1)) / fps


static func preferred_clip_for_weapon(weapon_id: String, category: String, logical: String) -> String:
	var state := canonicalize(logical)
	var id := weapon_id.to_lower()
	if id == "mosin_nagant" or id.contains("mosin"):
		if state == ATTACK and CLIP_SPEC.has("large_bolt"):
			return "large_bolt"
		if state == RELOAD and CLIP_SPEC.has("large_reload_clip"):
			return "large_reload_clip"
	return preferred_clip(category, logical)


static func preferred_clip(category: String, logical: String) -> String:
	var cat := resolve_category(category)
	var state := canonicalize(logical)
	var prefix := category_prefix(cat)
	if state == WALK or state == RUN or state == HIT or state == DEATH:
		var prefixed := "%s_%s" % [prefix, state]
		if CLIP_SPEC.has(prefixed):
			return prefixed
		if CLIP_SPEC.has(state):
			return state
		if state == HIT and CLIP_SPEC.has(HURT):
			return HURT
	var named := "%s_%s" % [prefix, state]
	if CLIP_SPEC.has(named):
		return named
	if state == ATTACK:
		var fire_name := "%s_fire" % prefix
		if CLIP_SPEC.has(fire_name):
			return fire_name
	if CLIP_SPEC.has(state):
		return state
	if state == ATTACK:
		return FIRE
	if state == HIT:
		return HURT
	return state


static func resolve_clip(category: String, logical: String, frames: SpriteFrames = null) -> String:
	var cat := resolve_category(category)
	var state := canonicalize(logical)
	var prefix := category_prefix(cat)
	var candidates: PackedStringArray = PackedStringArray([
		"%s_%s" % [prefix, state],
		"%s_fire" % prefix if state == ATTACK else "",
		"%s_hurt" % prefix if state == HIT else "",
		state,
		FIRE if state == ATTACK else "",
		HURT if state == HIT else "",
		"large_%s" % state,
		WALK if state == WALK else "",
		RUN if state == RUN else "",
		DEATH if state == DEATH else "",
		IDLE,
	])
	if frames == null:
		return preferred_clip(cat, state)
	for c in candidates:
		if c == "":
			continue
		if frames.has_animation(c) and frames.get_frame_count(c) > 0:
			return c
	return preferred_clip(cat, state)


static func profile_for(character_id: String) -> Dictionary:
	return SurvivorRoster.profile_for(character_id)


static func register_profile(character_id: String, profile: Dictionary) -> void:
	SurvivorRoster.register(character_id, profile)
	invalidate(character_id)


static func unregister_profile(character_id: String) -> void:
	SurvivorRoster.unregister(character_id)
	invalidate(character_id)


static func has_profile(character_id: String) -> bool:
	return SurvivorRoster.has_profile(character_id)


static func invalidate(character_id: String = "") -> void:
	if character_id == "":
		_cache.clear()
		_meta_cache.clear()
		return
	var id := SurvivorRoster.resolve_id(character_id)
	var drop: Array = []
	for key in _cache.keys():
		if str(key).contains(id) or str(key).contains(character_id):
			drop.append(key)
	for key in drop:
		_cache.erase(key)
	_meta_cache.erase(id)
	_meta_cache.erase(character_id)


static func sheet_meta(character_id: String) -> Dictionary:
	var profile := profile_for(character_id)
	var id := str(profile.get("id", SurvivorRoster.DEFAULT_ID))
	if _meta_cache.has(id):
		return _meta_cache[id]
	var path := str(profile.get("meta", SurvivorRoster.META))
	var parsed: Dictionary = {}
	if path != "" and FileAccess.file_exists(path):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(raw) == TYPE_DICTIONARY:
			parsed = raw
	parsed = _normalize_meta(parsed, profile)
	_meta_cache[id] = parsed
	return parsed


static func world_scale_for(character_id: String) -> float:
	var profile := profile_for(character_id)
	var height := float(profile.get("character_height_px", 136.0))
	var target := float(profile.get("target_standing_px", SurvivorRoster.TARGET_STANDING_PX))
	var extra := float(profile.get("scale", 1.0))
	if height <= 0.01:
		return extra
	return (target / height) * extra


static func standing_height_px(character_id: String) -> float:
	var profile := profile_for(character_id)
	return float(profile.get("character_height_px", 136.0)) * world_scale_for(character_id)


static func ground_offset(character_id: String, facing_left: bool = true, scale: float = -1.0) -> Vector2:
	var meta := sheet_meta(character_id)
	var s := scale if scale > 0.0 else world_scale_for(character_id)
	var cw := float(meta.get("cell_width", 160))
	var ch := float(meta.get("cell_height", 160))
	var foot_x := float(meta.get("foot_anchor_x_px", cw * 0.5))
	var ground_y := float(meta.get("ground_y_px", ch))
	var dx := (foot_x - cw * 0.5) * s
	var dy := (ground_y - ch * 0.5) * s
	if facing_left:
		return Vector2(-dx, -dy)
	return Vector2(dx, -dy)


const HIP_Y_PX := 78
const KICK_ZONE := Rect2(0, 48, 58, 30)
const ARM_TEXTURES := {
	SMALL_WEAPON: "res://assets/sprites/survivors/caleb_arm_small.png",
	LARGE_WEAPON: "res://assets/sprites/survivors/caleb_arm_large.png",
	MELEE_WEAPON: "res://assets/sprites/survivors/caleb_arm_melee.png",
}
const ARM_SEGMENT_TEXTURES := {
	"upper": "res://assets/sprites/survivors/caleb_arm_upper.png",
	"forearm": "res://assets/sprites/survivors/caleb_arm_forearm.png",
	"hand": "res://assets/sprites/survivors/caleb_arm_hand.png",
}
const ARM_PIVOT_PX := Vector2(90, 27)
const ARM_TEX_SIZE := Vector2(96, 56)
const ARM_PALM_PX := Vector2(8, 28)
## Far (off) socket relative to the near shoulder in left-facing cell space.
## Positive X is toward the back of the tank top. Kept modest so the
## support palm can still IK onto a rifle forend without a rubber-arm stretch.
const FAR_SHOULDER_DELTA_PX := Vector2(5, 5)
## Human-arm thickness relative to the 160px body cell. ShoulderPivot still
## carries the actor world scale (~2.28× on Airline Dr.). Weapons are a
## sibling of the overlay and use actor_scale only — never this factor —
## so shrinking the sleeve does not bury the pistol. Future characters
## swap the 6×12 sheet + three 96×56 arm PNGs; same pivot / palm. The
## illustrated left-pointing arm fills the 96×56 (sleeve on the right at
## the pivot, fist on the left at the palm).
const ARM_OVERLAY_SCALE := 0.64
const ARM_OVERLAY_SCALE_MIN := 0.56
const ARM_OVERLAY_SCALE_MAX := 0.65


static func overlay_arm_scale(body_scale: float) -> float:
	return body_scale * ARM_OVERLAY_SCALE


static func uses_aim_arms(logical: String) -> bool:
	var state := canonicalize(logical)
	## Overlay sleeve + equipped gun cover idle / walk / run / fire / reload /
	## melee swing and NPC follow. Body rows are gunless; hurt / death hide it.
	return state == IDLE or state == WALK or state == RUN or state == ATTACK or state == RELOAD or state == FOLLOWING


static func shoulder_px(character_id: String, category: String = SMALL_WEAPON, clip: String = "", frame: int = 0) -> Vector2:
	var meta := sheet_meta(character_id)
	var cat := resolve_category(category)
	var key := "%s_shoulder_anchor_px" % category_prefix(cat)
	var fallback := _pair_to_vec2(meta.get(key, meta.get("shoulder_anchor_px", [96, 43])), Vector2(96, 43))
	if clip == "":
		return fallback
	var list_key := "walk_shoulder_anchor_px" if _clip_uses_walk_shoulder(clip) else "idle_shoulder_anchor_px"
	return _frame_shoulder(meta.get(list_key, []), frame, fallback)


static func _pair_to_vec2(raw: Variant, fallback: Vector2) -> Vector2:
	if typeof(raw) == TYPE_VECTOR2:
		return raw
	if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return fallback


static func _frame_shoulder(list: Variant, frame: int, fallback: Vector2) -> Vector2:
	if typeof(list) != TYPE_ARRAY:
		return fallback
	var arr: Array = list
	if arr.is_empty():
		return fallback
	var i := clampi(frame, 0, arr.size() - 1)
	return _pair_to_vec2(arr[i], fallback)


static func _clip_uses_walk_shoulder(clip: String) -> bool:
	var n := clip.to_lower()
	return n.contains("walk") or n.contains("run") or n.contains("reload")


static func shoulder_offset(character_id: String, facing_left: bool = true, scale: float = -1.0, category: String = SMALL_WEAPON, clip: String = "", frame: int = 0) -> Vector2:
	var meta := sheet_meta(character_id)
	var s := scale if scale > 0.0 else world_scale_for(character_id)
	var cw := float(meta.get("cell_width", 160))
	var ch := float(meta.get("cell_height", 160))
	var shoulder := shoulder_px(character_id, category, clip, frame)
	var foot_x := float(meta.get("foot_anchor_x_px", 90.0))
	var ground_y := float(meta.get("ground_y_px", 148.0))
	var mx := (shoulder.x - foot_x) * s
	var my := (shoulder.y - ground_y) * s
	if facing_left:
		return Vector2(mx, my)
	return Vector2(-mx, my)


static func far_shoulder_px(character_id: String, category: String = SMALL_WEAPON, clip: String = "", frame: int = 0) -> Vector2:
	return shoulder_px(character_id, category, clip, frame) + FAR_SHOULDER_DELTA_PX


static func far_shoulder_offset(character_id: String, facing_left: bool = true, scale: float = -1.0, category: String = SMALL_WEAPON, clip: String = "", frame: int = 0) -> Vector2:
	var meta := sheet_meta(character_id)
	var s := scale if scale > 0.0 else world_scale_for(character_id)
	var far := far_shoulder_px(character_id, category, clip, frame)
	var foot_x := float(meta.get("foot_anchor_x_px", 90.0))
	var ground_y := float(meta.get("ground_y_px", 148.0))
	var mx := (far.x - foot_x) * s
	var my := (far.y - ground_y) * s
	if facing_left:
		return Vector2(mx, my)
	return Vector2(-mx, my)


static func arm_reach_px(character_id: String) -> float:
	var meta := sheet_meta(character_id)
	return float(meta.get("arm_reach_px", 46.0))


static func arm_texture_path(category: String, character_id: String = "") -> String:
	var cat := resolve_category(category)
	if character_id != "":
		var rec := profile_for(character_id)
		var arms: Variant = rec.get("arm_textures", {})
		if typeof(arms) == TYPE_DICTIONARY and (arms as Dictionary).has(cat):
			return str((arms as Dictionary)[cat])
		var prefix := str(rec.get("arm_prefix", ""))
		if prefix != "" and prefix != "caleb":
			var prefixed := "res://assets/sprites/survivors/%s_arm_%s.png" % [prefix, category_prefix(cat)]
			if ResourceLoader.exists(prefixed):
				return prefixed
	return str(ARM_TEXTURES.get(cat, ARM_TEXTURES[SMALL_WEAPON]))


static func arm_texture(category: String, character_id: String = "") -> Texture2D:
	var path := arm_texture_path(category, character_id)
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


static func arm_segment_path(part: String) -> String:
	return str(ARM_SEGMENT_TEXTURES.get(part, ""))


static func arm_segment_texture(part: String) -> Texture2D:
	var path := arm_segment_path(part)
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


static func arm_sprite_offset() -> Vector2:
	return ARM_TEX_SIZE * 0.5 - ARM_PIVOT_PX


static func arm_rotation_for_aim(aim_angle: float) -> float:
	## Left-pointing arm texture. Rotation 0 aims left (PI).
	return aim_angle - PI


static func reload_weapon_hidden(progress: float) -> bool:
	return progress > 0.12 and progress < 0.82


static func reload_weapon_tilt(progress: float) -> float:
	var p := clampf(progress, 0.0, 1.0)
	var dip := 0.0
	if p < 0.35:
		dip = p / 0.35
	elif p < 0.7:
		dip = 1.0
	else:
		dip = 1.0 - (p - 0.7) / 0.3
	return dip * 0.85


static func muzzle_offset(character_id: String, facing_left: bool = true, scale: float = -1.0) -> Vector2:
	var meta := sheet_meta(character_id)
	var s := scale if scale > 0.0 else world_scale_for(character_id)
	var muzzle: Vector2 = _muzzle_px(meta)
	var foot_x := float(meta.get("foot_anchor_x_px", 90.0))
	var ground_y := float(meta.get("ground_y_px", 148.0))
	var mx := (muzzle.x - foot_x) * s
	var my := (muzzle.y - ground_y) * s
	if facing_left:
		return Vector2(mx, my)
	return Vector2(-mx, my)


static func sprite_frames_for(character_id: String) -> SpriteFrames:
	var profile := profile_for(character_id)
	var sheet_path := str(profile.get("sheet", SurvivorRoster.SHEET))
	var tex: Texture2D = null
	if ResourceLoader.exists(sheet_path):
		tex = load(sheet_path) as Texture2D
	if tex == null:
		return procedural_frames(character_id)
	return build_sprite_frames(tex, profile)


## Data-driven builder. Any future character (or AI survivor) passes its own
## sheet + optional config (palette/tint/scale/cell size) and reuses the same
## idle/walk/run/attack/reload/hit/death definitions for all three weapon
## categories without duplicating clip logic.
static func build_sprite_frames(sheet_texture: Texture2D, config: Dictionary = {}) -> SpriteFrames:
	var cache_key := _cache_key(sheet_texture, config)
	if _cache.has(cache_key):
		return _cache[cache_key]
	var sf := SpriteFrames.new()
	_fill_empty_animations(sf)
	if sheet_texture == null:
		_cache[cache_key] = sf
		return sf
	var meta := _config_meta(config)
	var cell_w := int(meta.get("cell_width", 160))
	var cell_h := int(meta.get("cell_height", 160))
	var sheet_rows := _sheet_rows(sheet_texture, cell_h, int(meta.get("rows", 7)))
	var tint: Color = _tint_from(config)
	var atlas_source: Texture2D = sheet_texture
	if tint != Color.WHITE and tint.a > 0.0:
		var tinted := _tinted_texture(sheet_texture, tint)
		if tinted != null:
			atlas_source = tinted
	var packed: Dictionary = meta.get("animations", {})
	for anim in CLIP_SPEC.keys():
		var spec: Dictionary = CLIP_SPEC[anim]
		var entry: Dictionary = packed.get(anim, {})
		if entry.is_empty() and spec.has("source"):
			entry = packed.get(str(spec.get("source")), {})
		var min_rows := int(spec.get("min_rows", 1))
		var use_fallback := sheet_rows < min_rows
		var src_name := str(spec.get("fallback", spec.get("source", "")))
		if use_fallback and src_name != "" and packed.has(src_name):
			entry = packed.get(src_name, entry)
		var row := int(entry.get("row", spec.get("row", 0)))
		if use_fallback and src_name != "" and CLIP_SPEC.has(src_name):
			row = int((CLIP_SPEC[src_name] as Dictionary).get("row", row))
			if packed.has(src_name):
				row = int((packed[src_name] as Dictionary).get("row", row))
		if row < 0 or row >= sheet_rows:
			if src_name != "" and CLIP_SPEC.has(src_name):
				row = int((CLIP_SPEC[src_name] as Dictionary).get("row", 0))
			else:
				continue
		var col0 := int(entry.get("col", spec.get("col", 0)))
		var n := int(entry.get("frames", spec.get("frames", 1)))
		for i in range(n):
			var atlas := AtlasTexture.new()
			atlas.atlas = atlas_source
			atlas.filter_clip = true
			atlas.region = Rect2(
				float((col0 + i) * cell_w),
				float(row * cell_h),
				float(cell_w),
				float(cell_h)
			)
			sf.add_frame(anim, atlas)
	_cache[cache_key] = sf
	return sf


static func procedural_frames(character_id: String = "survivor_1") -> SpriteFrames:
	var sf := SpriteFrames.new()
	_fill_empty_animations(sf)
	for anim in CLIP_SPEC.keys():
		var n := frame_count(anim)
		for i in range(n):
			sf.add_frame(anim, SpriteFactory.character_texture(character_id, i))
	return sf


static func _fill_empty_animations(sf: SpriteFrames) -> void:
	for anim in CLIP_SPEC.keys():
		if not sf.has_animation(anim):
			sf.add_animation(anim)
		var spec: Dictionary = CLIP_SPEC[anim]
		sf.set_animation_speed(anim, float(spec.get("fps", 8.0)))
		sf.set_animation_loop(anim, bool(spec.get("loop", true)))


static func _cache_key(tex: Texture2D, config: Dictionary) -> String:
	var id := str(config.get("character_id", config.get("id", "")))
	var path := tex.resource_path if tex else "null"
	if path == "":
		path = str(tex.get_instance_id()) if tex else "null"
	var tint := str(config.get("tint", ""))
	var scale := str(config.get("scale", ""))
	return "%s|%s|%s|%s" % [path, id, tint, scale]


static func _config_meta(config: Dictionary) -> Dictionary:
	var id := str(config.get("id", config.get("character_id", SurvivorRoster.DEFAULT_ID)))
	var base := sheet_meta(id)
	if config.is_empty():
		return base
	var merged := base.duplicate(true)
	for key in ["cell_width", "cell_height", "columns", "rows", "ground_y_px", "foot_anchor_x_px", "muzzle_anchor_px", "character_height_px"]:
		if config.has(key):
			merged[key] = config[key]
	if config.has("animations") and typeof(config.animations) == TYPE_DICTIONARY:
		var packed: Dictionary = merged.get("animations", {})
		packed.merge(config.animations, true)
		merged["animations"] = packed
	return merged


static func _normalize_meta(raw: Dictionary, profile: Dictionary) -> Dictionary:
	var meta := raw.duplicate(true)
	for key in ["cell_width", "cell_height", "columns", "rows", "ground_y_px", "foot_anchor_x_px", "character_height_px", "muzzle_anchor_px"]:
		if profile.has(key) and not meta.has(key):
			meta[key] = profile[key]
	if not meta.has("cell_width"):
		meta["cell_width"] = 160
	if not meta.has("cell_height"):
		meta["cell_height"] = 160
	if not meta.has("ground_y_px"):
		meta["ground_y_px"] = 148
	if not meta.has("foot_anchor_x_px"):
		meta["foot_anchor_x_px"] = 90
	var packed: Dictionary = {}
	var anims: Variant = meta.get("animations", {})
	if typeof(anims) == TYPE_ARRAY:
		for item in anims:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var name := str(item.get("name", ""))
			if name == "":
				continue
			packed[name] = item
	elif typeof(anims) == TYPE_DICTIONARY:
		packed = anims
	for anim in CLIP_SPEC.keys():
		if not packed.has(anim):
			packed[anim] = (CLIP_SPEC[anim] as Dictionary).duplicate(true)
	meta["animations"] = packed
	return meta


static func _sheet_rows(tex: Texture2D, cell_h: int, fallback: int) -> int:
	if tex == null or cell_h <= 0:
		return maxi(fallback, 1)
	return maxi(int(tex.get_height()) / cell_h, 1)


static func _muzzle_px(meta: Dictionary) -> Vector2:
	var raw: Variant = meta.get("muzzle_anchor_px", [26, 38])
	if typeof(raw) == TYPE_VECTOR2:
		return raw
	if typeof(raw) == TYPE_ARRAY and (raw as Array).size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return Vector2(26, 38)


static func _tint_from(config: Dictionary) -> Color:
	var raw: Variant = config.get("tint", Color.WHITE)
	if typeof(raw) == TYPE_COLOR:
		return raw
	if typeof(raw) == TYPE_STRING and str(raw) != "":
		return Color(str(raw))
	return Color.WHITE


static func _tinted_texture(src: Texture2D, tint: Color) -> Texture2D:
	var img: Image = src.get_image()
	if img == null:
		return src
	if img.is_compressed():
		img.decompress()
	img = img.duplicate()
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var px := img.get_pixel(x, y)
			if px.a <= 0.0:
				continue
			img.set_pixel(x, y, Color(px.r * tint.r, px.g * tint.g, px.b * tint.b, px.a * tint.a))
	return ImageTexture.create_from_image(img)
