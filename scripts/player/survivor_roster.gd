class_name SurvivorRoster
extends RefCounted

## Playable-character registry used by SurvivorAnimationLibrary.
## Every survivor shares one animation + aim-arm + weapon overlay pipeline.
## Adding a character is an art swap: same 6×12 sheet layout, same clips,
## same 96×56 arm PNGs (pivot 90,27 / palm 8,28), `inherits: survivor_1`.
## No per-character overlay hacks — only sheet path, arm_prefix, palette.
## Until dedicated illustrated plates land, Mike / Dee / Roland inherit The
## Convict's packed template (same sheet pixels, distinct files + prefixes).

const DEFAULT_ID := "survivor_1"

const SHEET := "res://assets/sprites/survivors/survivor_base_sheet.png"
const META := "res://assets/sprites/survivors/metadata.json"

## On-screen standing height in pixels (identity / mid-field). Matches the
## standard zombie and reads as an adult vs the 100 px farm porch door.
const TARGET_STANDING_PX := ModelScale.HUMAN_STANDING_PX

## Canonical profile table. Add a new id + sheet here (or call register())
## for Characters #2, #3, #4. `inherits` copies cell/anchor layout from another
## profile so a palette-swap character does not re-specify every field.
const CHARACTER_PROFILES := {
	"survivor_1": {
		"id": "survivor_1",
		"display_name": "Caleb",
		"title": "Playable Character #1",
		"bio": "Default survivor. Left-facing, three weapon-category rigs.",
		"sheet": SHEET,
		"meta": META,
		"canonical_facing": "left",
		"cell_width": 160,
		"cell_height": 160,
		"columns": 6,
		"rows": 12,
		"ground_y_px": 148,
		"foot_anchor_x_px": 90,
		"muzzle_anchor_px": [34, 60],
		"character_height_px": 136,
		"target_standing_px": TARGET_STANDING_PX,
		"tint": Color(1, 1, 1, 1),
		"scale": 1.0,
		"arm_prefix": "caleb",
		"default_weapon_category": "small_weapon",
	},
	## Playable character #2. Same 12-row clip layout; inherits Convict art
	## until a dedicated illustrated Mike plate lands.
	"big_mike": {
		"id": "big_mike",
		"display_name": "Big Mike",
		"title": "Playable Character #2",
		"bio": "Neighborhood tough. Broader frame (roster scale 1.05), same illustrated rig.",
		"sheet": "res://assets/sprites/survivors/survivor_mike_sheet.png",
		"meta": META,
		"inherits": "survivor_1",
		"canonical_facing": "left",
		"tint": Color(1, 1, 1, 1),
		"scale": 1.05,
		"arm_prefix": "mike",
		"npc": false,
		"default_weapon_category": "small_weapon",
	},
	## Rescued NPCs reuse the same 12-row clip layout via dedicated sheet
	## files (drop-in illustrated plates later). They inherit The Convict
	## template for now — no palette-shift hacks on the illustrated master.
	"rescued_dee": {
		"id": "rescued_dee",
		"display_name": "Dee",
		"title": "Rescued Survivor",
		"bio": "Night-shift nurse. Inherits the shared illustrated survivor template.",
		"sheet": "res://assets/sprites/survivors/survivor_dee_sheet.png",
		"meta": META,
		"inherits": "survivor_1",
		"canonical_facing": "left",
		"tint": Color(1, 1, 1, 1),
		"scale": 1.0,
		"arm_prefix": "dee",
		"npc": true,
		"default_weapon_category": "small_weapon",
	},
	"rescued_roland": {
		"id": "rescued_roland",
		"display_name": "Roland",
		"title": "Rescued Survivor",
		"bio": "Retired millwright. Inherits the shared illustrated survivor template.",
		"sheet": "res://assets/sprites/survivors/survivor_roland_sheet.png",
		"meta": META,
		"inherits": "survivor_1",
		"canonical_facing": "left",
		"tint": Color(1, 1, 1, 1),
		"scale": 1.0,
		"arm_prefix": "roland",
		"npc": true,
		"default_weapon_category": "large_weapon",
	},
}

## Lobby / Net character ids map onto a visual profile until those
## characters get dedicated sheets.
const ALIASES := {
	"survivor_1": "survivor_1",
	"caleb": "survivor_1",
	"convict": "survivor_1",
	"default": "survivor_1",
	"big_mike": "big_mike",
	"mike": "big_mike",
	"rescued_dee": "rescued_dee",
	"dee": "rescued_dee",
	"kay": "rescued_dee",
	"tasha": "rescued_dee",
	"june": "rescued_dee",
	"rescued_roland": "rescued_roland",
	"roland": "rescued_roland",
	"calvin": "rescued_roland",
}

## Reserved ids for upcoming playable survivors. Register a sheet with
## register("survivor_2", { "sheet": "...", "inherits": "survivor_1" }).
const FUTURE_SLOTS := ["survivor_2", "survivor_3", "survivor_4"]

static var _extra: Dictionary = {}
static var _alias_extra: Dictionary = {}


static func resolve_id(character_id: String) -> String:
	if _alias_extra.has(character_id):
		return str(_alias_extra[character_id])
	if ALIASES.has(character_id):
		return str(ALIASES[character_id])
	if CHARACTER_PROFILES.has(character_id) or _extra.has(character_id):
		return character_id
	return DEFAULT_ID


static func has_profile(character_id: String) -> bool:
	if CHARACTER_PROFILES.has(character_id) or _extra.has(character_id):
		return true
	if _alias_extra.has(character_id) or ALIASES.has(character_id):
		var id := resolve_id(character_id)
		return CHARACTER_PROFILES.has(id) or _extra.has(id)
	return false


static func profile_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for key in CHARACTER_PROFILES.keys():
		ids.append(str(key))
	for key in _extra.keys():
		if str(key) not in ids:
			ids.append(str(key))
	return ids


static func profile_for(character_id: String) -> Dictionary:
	var id := resolve_id(character_id)
	var overlay: Dictionary = {}
	if CHARACTER_PROFILES.has(id):
		overlay = (CHARACTER_PROFILES[id] as Dictionary).duplicate(true)
	if _extra.has(id):
		if overlay.is_empty():
			overlay = (_extra[id] as Dictionary).duplicate(true)
		else:
			overlay.merge(_extra[id], true)
	if overlay.is_empty():
		overlay = (CHARACTER_PROFILES[DEFAULT_ID] as Dictionary).duplicate(true)
	var parent := str(overlay.get("inherits", ""))
	if parent != "" and parent != id:
		var base := profile_for(parent)
		base.merge(overlay, true)
		base["id"] = id
		return base
	overlay["id"] = id
	return overlay


static func register(character_id: String, profile: Dictionary) -> void:
	var rec: Dictionary = profile.duplicate(true)
	rec["id"] = character_id
	_extra[character_id] = rec
	_alias_extra[character_id] = character_id


static func unregister(character_id: String) -> void:
	_extra.erase(character_id)
	_alias_extra.erase(character_id)


static func add_alias(character_id: String, profile_id: String) -> void:
	_alias_extra[character_id] = profile_id


static func npc_profile_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for key in profile_ids():
		var rec := profile_for(str(key))
		if bool(rec.get("npc", false)):
			ids.append(str(key))
	return ids


static func variant_for(survivor_id: String) -> String:
	var id := resolve_id(survivor_id)
	var rec := profile_for(id)
	if bool(rec.get("npc", false)):
		return id
	if ALIASES.has(survivor_id):
		var mapped := str(ALIASES[survivor_id])
		if mapped != DEFAULT_ID:
			return mapped
	return "rescued_dee"


static func is_playable(character_id: String) -> bool:
	return not bool(profile_for(character_id).get("npc", false))
