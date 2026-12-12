class_name BarricadeKit
extends Resource

## Themed prop-kit for the shared Last Stand barricade. Maps supply cutout
## props + this descriptor; Barricade / BarricadeSystem do the layering,
## Y-depth, damage stages, and optional per-prop hooks.

@export var id: String = "residential"
@export var display_name: String = "Household furniture"
@export var theme: String = "household"
@export var prop_dir: String = "tools/refs/props"
@export var sprite_dir: String = "res://assets/sprites/barricade"
@export var canvas_w: int = 176
@export var canvas_h: int = 190
@export var middle_prop_height: float = 54.0
@export var end_prop_height: float = 84.0
@export var visual_width: float = 176.0
@export var visual_overlap: float = 44.0
@export var stagger_x: Array = [-8.0, 10.0, -6.0, 12.0]
@export var props: Dictionary = {}
@export var sections: Array = []
@export var hooks: Dictionary = {}


static func from_json_text(text: String) -> BarricadeKit:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return BarricadeKit.new()
	return from_dict(parsed)


static func from_dict(d: Dictionary) -> BarricadeKit:
	var k := BarricadeKit.new()
	k.id = str(d.get("id", "residential"))
	k.display_name = str(d.get("display_name", k.id))
	k.theme = str(d.get("theme", "household"))
	k.prop_dir = str(d.get("prop_dir", "tools/refs/props"))
	var sd := str(d.get("sprite_dir", "assets/sprites/barricade"))
	if not sd.begins_with("res://"):
		sd = "res://" + sd.trim_prefix("/")
	k.sprite_dir = sd.rstrip("/")
	k.canvas_w = int(d.get("canvas_w", 176))
	k.canvas_h = int(d.get("canvas_h", 190))
	k.middle_prop_height = float(d.get("middle_prop_height", BarricadeSystem.BARRICADE_MIDDLE_PROP_HEIGHT))
	k.end_prop_height = float(d.get("end_prop_height", BarricadeSystem.BARRICADE_END_PROP_HEIGHT))
	k.visual_width = float(d.get("visual_width", BarricadeSystem.BARRICADE_VISUAL_WIDTH))
	k.visual_overlap = float(d.get("visual_overlap", BarricadeSystem.BARRICADE_VISUAL_OVERLAP))
	k.stagger_x = []
	for v in d.get("stagger_x", BarricadeSystem.BARRICADE_STAGGER_X):
		k.stagger_x.append(float(v))
	if k.stagger_x.is_empty():
		k.stagger_x = BarricadeSystem.BARRICADE_STAGGER_X.duplicate()
	k.props = d.get("props", {})
	k.sections = d.get("sections", [])
	k.hooks = d.get("hooks", {})
	return k


static func fallback_residential() -> BarricadeKit:
	var k := BarricadeKit.new()
	k.id = "residential"
	k.display_name = "Household furniture"
	k.theme = "household"
	return k


func stagger_at(index: int) -> float:
	if stagger_x.is_empty():
		return 0.0
	return float(stagger_x[posmod(index, stagger_x.size())])


func placements_for_section(index: int) -> Array:
	if sections.is_empty():
		return []
	var i := posmod(index, sections.size())
	var row: Variant = sections[i]
	if typeof(row) != TYPE_ARRAY:
		return []
	return row


func section_sprite_path(section_index: int, stage: int) -> String:
	var i := posmod(section_index, BarricadeSystem.SECTION_COUNT)
	if stage <= 0:
		return "%s/section_%d_rubble.png" % [sprite_dir, i]
	return "%s/section_%d_stage_%d.png" % [sprite_dir, i, clampi(stage, 1, 3)]


func all_section_sprite_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	for i in range(BarricadeSystem.SECTION_COUNT):
		for stage in range(1, 4):
			paths.append(section_sprite_path(i, stage))
		paths.append(section_sprite_path(i, 0))
	return paths


func has_slot(kind: String) -> bool:
	for row in sections:
		if typeof(row) != TYPE_ARRAY:
			continue
		for p in row:
			if typeof(p) == TYPE_DICTIONARY and str(p.get("slot", "")) == kind:
				return true
	return false


func shoot_over_heights() -> Array:
	var hs: Array = []
	for row in sections:
		if typeof(row) != TYPE_ARRAY:
			continue
		for p in row:
			if typeof(p) != TYPE_DICTIONARY:
				continue
			if str(p.get("slot", "shoot_over")) == "shoot_over":
				hs.append(float(p.get("h", middle_prop_height)))
	return hs


func hook_ids_in_layout() -> PackedStringArray:
	var ids := PackedStringArray()
	for row in sections:
		if typeof(row) != TYPE_ARRAY:
			continue
		for p in row:
			if typeof(p) != TYPE_DICTIONARY:
				continue
			var h := str(p.get("hook", ""))
			if h != "" and not ids.has(h):
				ids.append(h)
	return ids
