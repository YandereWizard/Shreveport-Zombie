class_name BarricadeKit
extends Resource

## Themed illustrated barricade kit. Maps supply an intact/damaged/collapsing/
## rubble sprite set plus this descriptor; Barricade / BarricadeSystem handle
## placement, Y-depth, N independently breakable segments, and optional hooks.

@export var id: String = "residential"
@export var display_name: String = "Last Stand illustrated wall"
@export var theme: String = "last_stand_illustrated"
@export var visual_mode: String = "illustrated"
@export var prop_dir: String = "tools/refs/props"
@export var sprite_dir: String = "res://assets/sprites/barricade"
@export var line_dir: String = "res://assets/barricades"
@export var canvas_w: int = 401
@export var canvas_h: int = 190
@export var middle_prop_height: float = 54.0
@export var end_prop_height: float = 62.0
@export var shoot_over_height: float = 54.0
@export var visual_width: float = 86.0
@export var visual_overlap: float = 18.0
@export var slant_deg: float = 7.0
@export var front_u: float = 0.258
@export var stagger_x: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
@export var segment_count: int = 6
@export var segments: Array = []
@export var props: Dictionary = {}
@export var sections: Array = []
@export var hooks: Dictionary = {}
@export var hook: String = ""
@export var dusk_modulate: bool = true
@export var bright_palette: bool = false
@export var fit_visual_width: bool = false
@export var per_bay_layout: bool = false
@export var bay_front_u: float = -1.0
@export var intact_path: String = "res://assets/barricades/default_barricade_intact.png"
@export var damaged_path: String = "res://assets/barricades/default_barricade_damaged.png"
@export var collapsing_path: String = "res://assets/barricades/default_barricade_collapsing.png"
@export var rubble_path: String = "res://assets/barricades/default_barricade_rubble.png"


static func from_json_text(text: String) -> BarricadeKit:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return BarricadeKit.new()
	return from_dict(parsed)


static func from_dict(d: Dictionary) -> BarricadeKit:
	var k := BarricadeKit.new()
	k.id = str(d.get("id", "residential"))
	k.display_name = str(d.get("display_name", k.id))
	k.theme = str(d.get("theme", "last_stand_illustrated"))
	k.visual_mode = str(d.get("visual_mode", "illustrated"))
	k.prop_dir = str(d.get("prop_dir", "tools/refs/props"))
	var sd := str(d.get("sprite_dir", "assets/sprites/barricade"))
	if not sd.begins_with("res://"):
		sd = "res://" + sd.trim_prefix("/")
	k.sprite_dir = sd.rstrip("/")
	var ld := str(d.get("line_dir", "assets/barricades"))
	if not ld.begins_with("res://"):
		ld = "res://" + ld.trim_prefix("/")
	k.line_dir = ld.rstrip("/")
	k.canvas_w = int(d.get("canvas_w", 401))
	k.canvas_h = int(d.get("canvas_h", 190))
	k.middle_prop_height = float(d.get("middle_prop_height", BarricadeSystem.BARRICADE_MIDDLE_PROP_HEIGHT))
	k.end_prop_height = float(d.get("end_prop_height", BarricadeSystem.BARRICADE_END_PROP_HEIGHT))
	k.shoot_over_height = float(d.get("shoot_over_height", k.middle_prop_height))
	k.visual_width = float(d.get("visual_width", BarricadeSystem.BARRICADE_VISUAL_WIDTH))
	k.visual_overlap = float(d.get("visual_overlap", BarricadeSystem.BARRICADE_VISUAL_OVERLAP))
	k.slant_deg = float(d.get("slant_deg", BarricadeSystem.BARRICADE_SLANT_DEG))
	k.front_u = float(d.get("front_u", BarricadeSystem.BARRICADE_FRONT_U))
	k.stagger_x = []
	for v in d.get("stagger_x", BarricadeSystem.BARRICADE_STAGGER_X):
		k.stagger_x.append(float(v))
	if k.stagger_x.is_empty():
		k.stagger_x = BarricadeSystem.BARRICADE_STAGGER_X.duplicate()
	k.props = d.get("props", {})
	k.sections = d.get("sections", [])
	k.segments = d.get("segments", [])
	k.segment_count = int(d.get("segment_count", k.segments.size() if k.segments.size() > 0 else BarricadeSystem.SECTION_COUNT))
	k.hooks = d.get("hooks", {})
	k.hook = str(d.get("hook", ""))
	k.dusk_modulate = bool(d.get("dusk_modulate", true))
	k.bright_palette = bool(d.get("bright_palette", false))
	k.fit_visual_width = bool(d.get("fit_visual_width", false))
	k.per_bay_layout = bool(d.get("per_bay_layout", k.fit_visual_width))
	k.bay_front_u = float(d.get("bay_front_u", -1.0))
	k.intact_path = _res_path(d.get("intact", k.line_dir + "/default_barricade_intact.png"))
	k.damaged_path = _res_path(d.get("damaged", k.line_dir + "/default_barricade_damaged.png"))
	k.collapsing_path = _res_path(d.get("collapsing", k.line_dir + "/default_barricade_collapsing.png"))
	k.rubble_path = _res_path(d.get("rubble", k.line_dir + "/default_barricade_rubble.png"))
	return k


static func _res_path(p: Variant) -> String:
	var s := str(p)
	if s == "":
		return s
	if not s.begins_with("res://"):
		s = "res://" + s.trim_prefix("/")
	return s


static func fallback_residential() -> BarricadeKit:
	var k := BarricadeKit.new()
	k.id = "residential"
	k.display_name = "Last Stand illustrated wall"
	k.theme = "last_stand_illustrated"
	k.visual_mode = "illustrated"
	k.segment_count = 6
	k.segments = [
		{"id": "anchor_north", "y0": 0.00, "y1": 0.14, "slot": "anchor_north"},
		{"id": "upper_metal", "y0": 0.14, "y1": 0.30, "slot": "shoot_over"},
		{"id": "upper_sandbag", "y0": 0.30, "y1": 0.46, "slot": "shoot_over"},
		{"id": "mid_metal", "y0": 0.46, "y1": 0.62, "slot": "shoot_over"},
		{"id": "lower_sandbag", "y0": 0.62, "y1": 0.80, "slot": "shoot_over"},
		{"id": "anchor_south", "y0": 0.80, "y1": 1.00, "slot": "anchor_south"},
	]
	return k


func resolved_segment_count() -> int:
	if segment_count > 0:
		return segment_count
	if segments.size() > 0:
		return segments.size()
	if sections.size() > 0:
		return sections.size()
	return BarricadeSystem.SECTION_COUNT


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
	var i := posmod(section_index, resolved_segment_count())
	if stage <= 0:
		return "%s/section_%d_rubble.png" % [sprite_dir, i]
	return "%s/section_%d_stage_%d.png" % [sprite_dir, i, clampi(stage, 1, 3)]


func all_section_sprite_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	for i in range(resolved_segment_count()):
		for stage in range(1, 4):
			paths.append(section_sprite_path(i, stage))
		paths.append(section_sprite_path(i, 0))
	for p in [intact_path, damaged_path, collapsing_path, rubble_path]:
		if p != "" and not paths.has(p):
			paths.append(p)
	return paths


func has_slot(kind: String) -> bool:
	for row in sections:
		if typeof(row) != TYPE_ARRAY:
			continue
		for p in row:
			if typeof(p) == TYPE_DICTIONARY and str(p.get("slot", "")) == kind:
				return true
	for s in segments:
		if typeof(s) == TYPE_DICTIONARY and str(s.get("slot", "")) == kind:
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
				hs.append(float(p.get("h", shoot_over_height)))
	if hs.is_empty() and shoot_over_height > 0.0:
		hs.append(shoot_over_height)
	return hs


func hook_ids_in_layout() -> PackedStringArray:
	var ids := PackedStringArray()
	if hook != "":
		ids.append(hook)
	for row in sections:
		if typeof(row) != TYPE_ARRAY:
			continue
		for p in row:
			if typeof(p) != TYPE_DICTIONARY:
				continue
			var h := str(p.get("hook", ""))
			if h != "" and not ids.has(h):
				ids.append(h)
	for s in segments:
		if typeof(s) != TYPE_DICTIONARY:
			continue
		var hs := str(s.get("hook", ""))
		if hs != "" and not ids.has(hs):
			ids.append(hs)
	return ids
