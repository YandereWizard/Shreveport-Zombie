class_name BarricadeSystem
extends RefCounted

## Last Stand layout: campaign maps have zombies approach from the left, a
## tall vertical N-segment barricade on the far right, and survivors behind it.
## Dual-lane test maps add a matching wall that faces the right-hand spawn.
## First segment to 0 HP opens a localized gap; zombies steer through that lane.

const SECTION_COUNT := 6
const SECTION_MAX_HP := 100.0
const SECTION_WIDTH := 52.0
const PLAYFIELD_WIDTH := 1280.0
const PLAYFIELD_HEIGHT := 720.0
const PLAYABLE_TOP := 72.0
const PLAYABLE_BOTTOM := 656.0
const SECTION_HEIGHT := (PLAYABLE_BOTTOM - PLAYABLE_TOP) / 6.0
const BARRICADE_X := 1008.0
const CURB_X := 360.0
const HOUSE_X := 1108.0
const BODY_WIDTH_PX := 24.0
## Fallback lane width (Map 1). Per-map override lives on LocationData.
const DEFENSE_LANE_BODY_WIDTHS := 5.5
const DEFENSE_MIN_X := 1044.0
const DEFENSE_MAX_X := DEFENSE_MIN_X + DEFENSE_LANE_BODY_WIDTHS * BODY_WIDTH_PX
const DEFENSE_SPAWN_X := DEFENSE_MIN_X + DEFENSE_LANE_BODY_WIDTHS * BODY_WIDTH_PX * 0.5
const ZOMBIE_SPAWN_X := 56.0
## Illustrated wall thickness in X (75–95 px band vs identity standing).
const BARRICADE_VISUAL_WIDTH := 86.0
## Shoot-over ridge height (waist-to-chest vs identity standing).
const BARRICADE_MIDDLE_PROP_HEIGHT := 54.0
## Taller crate anchors at the north/south ends.
const BARRICADE_END_PROP_HEIGHT := 62.0
## Section slice fills the lane; overlap jams neighbors so no empty Y-gaps.
const BARRICADE_VISUAL_HEIGHT := 190.0
const BARRICADE_VISUAL_OVERLAP := 18.0
## Illustrated wall is one continuous sprite; no furniture-pile stagger.
const BARRICADE_STAGGER_X := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
## Natural 3/4 perspective slant baked into the illustrated plate.
const BARRICADE_SLANT_DEG := 7.0
## Normalized X of the zombie-facing plank edge in the illustrated PNG.
const BARRICADE_FRONT_U := 0.258


static func kit_for(location_id: String = "") -> BarricadeKit:
	var kid := "residential"
	if Catalog:
		var loc_id := location_id
		if loc_id == "" and GameState:
			loc_id = str(GameState.location_id)
		var loc: LocationData = Catalog.get_location(loc_id) if loc_id != "" else null
		if loc and str(loc.barricade_kit_id) != "":
			kid = loc.barricade_kit_id
		var k: BarricadeKit = Catalog.get_barricade_kit(kid)
		if k:
			return k
	return BarricadeKit.fallback_residential()


static func section_stagger_x(index: int, kit: BarricadeKit = null) -> float:
	var k: BarricadeKit = kit if kit else kit_for()
	if k:
		return k.stagger_at(index)
	var xs: Array = BARRICADE_STAGGER_X
	return float(xs[posmod(index, xs.size())])


static func front_offset_x(tex_width: float, scale: float, kit: BarricadeKit = null, approach_dir: float = 1.0) -> float:
	## Put the illustrated plank face on the zombie-facing collision edge.
	## approach_dir +1 = zombies from the left (campaign default); -1 from the right.
	var k: BarricadeKit = kit if kit else kit_for()
	var fu := k.front_u if k else BARRICADE_FRONT_U
	var vis_w := tex_width * absf(scale)
	if approach_dir < 0.0:
		return SECTION_WIDTH * 0.5 - vis_w * (0.5 - fu)
	return vis_w * (0.5 - fu) - SECTION_WIDTH * 0.5


static func segment_frac(index: int, kit: BarricadeKit = null) -> Vector2:
	var k: BarricadeKit = kit if kit else kit_for()
	var n := SECTION_COUNT
	if k and k.segments.size() > 0:
		n = k.segments.size()
		var i := clampi(index, 0, n - 1)
		var d: Variant = k.segments[i]
		if typeof(d) == TYPE_DICTIONARY:
			return Vector2(float(d.get("y0", float(i) / n)), float(d.get("y1", float(i + 1) / n)))
	var i2 := clampi(index, 0, n - 1)
	return Vector2(float(i2) / float(n), float(i2 + 1) / float(n))


static func section_band_height(index: int, height: float = SECTION_HEIGHT, kit: BarricadeKit = null) -> float:
	var f := segment_frac(index, kit)
	return height * float(SECTION_COUNT) * maxf(0.04, f.y - f.x)


## Zombie CharacterBody2D body is 22px wide (half 11). Combined with SECTION_WIDTH/2
## the solid box face sits ~37px left of BARRICADE_X. Melee range must be at
## least that far out, or move_and_slide pins them in "approach" forever.
const ZOMBIE_BODY_HALF := 12.0
const APPROACH_STOP := 40.0
## Approach used to zero X within 4px of stop_x (= attack_standoff). That stall
## sits just outside in_melee_range(), so they never swung. Cover it.
const MELEE_REACH_SLACK := 8.0
const GAP_PASS_X := 14.0
const SWITCH_EVERY_PX := 130.0
const WEAVE_AMP := 22.0
const CAMERA_CENTER := Vector2(PLAYFIELD_WIDTH * 0.5, PLAYFIELD_HEIGHT * 0.5)
## Test Lanes dual-approach yard. Player holds the center; walls face out.
const TEST_LANES_LEFT_X := 340.0
const TEST_LANES_RIGHT_X := 940.0
const TEST_LANES_LEFT_SPAWN_X := 56.0
const TEST_LANES_RIGHT_SPAWN_X := 1224.0
const TEST_LANES_TOP := 368.0
const TEST_LANES_SECTION_H := 46.0
## Visual damage stages from the four hand-illustrated plates (hp / max_hp).
## 1 = 100% drawn (>60%), 2 = 60% drawn (30%..60%], 3 = 30% drawn (>0%..30%], 0 = rubble.
const STAGE_HIGH := 0.60
const STAGE_MID := 0.30


static func damage_stage_for_ratio(ratio: float) -> int:
	if ratio <= 0.0:
		return 0
	if ratio <= STAGE_MID:
		return 3
	if ratio <= STAGE_HIGH:
		return 2
	return 1


static func section_stage_from_hp(hp: float, max_hp: float = SECTION_MAX_HP) -> int:
	return damage_stage_for_ratio(hp / maxf(max_hp, 0.0001))


static func section_sprite_path(section_index: int, stage: int, kit: BarricadeKit = null) -> String:
	var k: BarricadeKit = kit if kit else kit_for()
	if k:
		return k.section_sprite_path(section_index, stage)
	var i := posmod(section_index, SECTION_COUNT)
	if stage <= 0:
		return "res://assets/sprites/barricade/section_%d_rubble.png" % i
	return "res://assets/sprites/barricade/section_%d_stage_%d.png" % [i, clampi(stage, 1, 3)]


static func all_section_sprite_paths() -> PackedStringArray:
	var paths := PackedStringArray()
	var seen: Dictionary = {}
	var kits: Array = []
	if Catalog:
		for v in Catalog.barricade_kits.values():
			kits.append(v)
	if kits.is_empty():
		kits.append(kit_for("residential"))
	for k in kits:
		if k == null:
			continue
		for p in k.all_section_sprite_paths():
			if seen.has(p):
				continue
			seen[p] = true
			paths.append(p)
	return paths


static func make_line(id: String) -> Dictionary:
	var sections: Array = []
	for i in range(SECTION_COUNT):
		sections.append(make_section(id, i))
	return {
		"id": id,
		"hp": SECTION_MAX_HP,
		"max_hp": SECTION_MAX_HP,
		"breached": false,
		"gap_index": -1,
		"all_destroyed": false,
		"sections": sections,
	}


static func make_section(line_id: String, index: int) -> Dictionary:
	return {
		"id": "%s_%d" % [line_id, index],
		"index": index,
		"hp": SECTION_MAX_HP,
		"max_hp": SECTION_MAX_HP,
		"breached": false,
	}


static func ensure_sections(line: Dictionary) -> Dictionary:
	if line.is_empty():
		return make_line("front")
	if not line.has("sections") or not (line.sections is Array) or line.sections.size() != SECTION_COUNT:
		var rebuilt := make_line(str(line.get("id", "front")))
		var pct := 100.0
		if float(line.get("max_hp", 0.0)) > 0.0:
			pct = 100.0 * float(line.get("hp", 0.0)) / float(line.max_hp)
		set_all_pct(rebuilt, pct)
		if line.get("breached", false) or pct <= 0.0:
			damage_section(rebuilt, 0, SECTION_MAX_HP)
		line.clear()
		for k in rebuilt.keys():
			line[k] = rebuilt[k]
	return refresh(line)


static func refresh(line: Dictionary) -> Dictionary:
	var total := 0.0
	var gap := -1
	var any_breach := false
	var all_breach := true
	var sections: Array = line.get("sections", [])
	for s in sections:
		total += float(s.get("hp", 0.0))
		if bool(s.get("breached", false)) or float(s.get("hp", 0.0)) <= 0.0:
			s["breached"] = true
			s["hp"] = 0.0
			any_breach = true
			if gap < 0:
				gap = int(s.get("index", 0))
		else:
			all_breach = false
	var count: float = maxf(float(sections.size()), 1.0)
	line["hp"] = total / count
	line["max_hp"] = SECTION_MAX_HP
	line["breached"] = any_breach
	line["gap_index"] = gap
	line["all_destroyed"] = all_breach and sections.size() > 0
	return line


static func section_at(line: Dictionary, index: int) -> Dictionary:
	ensure_sections(line)
	var sections: Array = line.sections
	if index < 0 or index >= sections.size():
		return {}
	return sections[index]


static func damage_section(line: Dictionary, index: int, amount: float) -> Dictionary:
	ensure_sections(line)
	var s: Dictionary = section_at(line, index)
	if s.is_empty():
		return {"ok": false, "reason": "bad_section"}
	var before_gap: int = int(line.get("gap_index", -1))
	var already: bool = bool(s.get("breached", false))
	s.hp = maxf(0.0, float(s.hp) - amount)
	if s.hp <= 0.0 and not already:
		s.breached = true
	line.sections[index] = s
	refresh(line)
	var just_gap := before_gap < 0 and int(line.gap_index) >= 0
	return {
		"ok": true,
		"id": line.id,
		"section": index,
		"section_hp": float(s.hp),
		"hp": float(line.hp),
		"pct": average_pct(line),
		"visual": CombatResolver.visual_barricade_state(average_pct(line)),
		"breached": bool(line.breached),
		"just_breached": just_gap,
		"gap_index": int(line.gap_index),
		"all_destroyed": bool(line.all_destroyed),
	}


static func damage_line(line: Dictionary, amount: float) -> Dictionary:
	ensure_sections(line)
	var remain := amount
	var last := {}
	for i in range(SECTION_COUNT):
		if remain <= 0.0:
			break
		var s: Dictionary = section_at(line, i)
		if s.is_empty() or bool(s.get("breached", false)):
			continue
		var take: float = minf(remain, float(s.hp))
		last = damage_section(line, i, take)
		remain -= take
	if last.is_empty():
		refresh(line)
		last = {
			"ok": true,
			"id": line.get("id", ""),
			"hp": float(line.hp),
			"pct": average_pct(line),
			"visual": CombatResolver.visual_barricade_state(average_pct(line)),
			"breached": bool(line.breached),
			"just_breached": false,
			"gap_index": int(line.get("gap_index", -1)),
			"all_destroyed": bool(line.get("all_destroyed", false)),
		}
	return last


static func set_all_pct(line: Dictionary, pct: float) -> Dictionary:
	ensure_sections(line)
	var p := clampf(pct, 0.0, 100.0)
	for i in range(line.sections.size()):
		var s: Dictionary = line.sections[i]
		s.hp = p * float(s.max_hp) / 100.0
		s.breached = s.hp <= 0.0
		line.sections[i] = s
	return refresh(line)


static func set_section_pct(line: Dictionary, index: int, pct: float) -> Dictionary:
	ensure_sections(line)
	var s: Dictionary = section_at(line, index)
	if s.is_empty():
		return line
	s.hp = clampf(pct, 0.0, 100.0) * float(s.max_hp) / 100.0
	s.breached = s.hp <= 0.0
	line.sections[index] = s
	return refresh(line)


static func repair_line(line: Dictionary, hp_amount: float) -> Dictionary:
	ensure_sections(line)
	var remain := hp_amount
	while remain > 0.0:
		var worst := -1
		var worst_hp := SECTION_MAX_HP + 1.0
		for i in range(line.sections.size()):
			var s: Dictionary = line.sections[i]
			if float(s.hp) < worst_hp:
				worst_hp = float(s.hp)
				worst = i
		if worst < 0 or worst_hp >= SECTION_MAX_HP:
			break
		var s2: Dictionary = line.sections[worst]
		var room: float = float(s2.max_hp) - float(s2.hp)
		var take: float = minf(remain, room)
		s2.hp = float(s2.hp) + take
		if s2.hp > 0.0:
			s2.breached = false
		line.sections[worst] = s2
		remain -= take
		if take <= 0.0:
			break
	return refresh(line)


static func average_pct(line: Dictionary) -> float:
	ensure_sections(line)
	return 100.0 * float(line.hp) / maxf(float(line.max_hp), 1.0)


static func has_gap(line: Dictionary) -> bool:
	ensure_sections(line)
	return int(line.get("gap_index", -1)) >= 0


static func first_broken_index(line: Dictionary) -> int:
	ensure_sections(line)
	return int(line.get("gap_index", -1))


static func intact_section_for(line: Dictionary, preferred: int) -> int:
	ensure_sections(line)
	var n: int = line.sections.size()
	if n <= 0:
		return -1
	var start := posmod(preferred, n)
	for i in range(n):
		var idx := posmod(start + i, n)
		if not bool(line.sections[idx].get("breached", false)):
			return idx
	return -1


static func playable_span() -> float:
	return PLAYABLE_BOTTOM - PLAYABLE_TOP


static func is_dual_lane(location_id: String) -> bool:
	if location_id == "test_lanes":
		return true
	if Catalog:
		var loc: LocationData = Catalog.get_location(location_id)
		if loc:
			return loc.is_dual_lane()
	return false


static func approach_dir_for(location_id: String, barricade_id: String) -> float:
	if is_dual_lane(location_id) and (barricade_id == "right" or barricade_id == "east"):
		return -1.0
	return 1.0


static func pick_spawn_barricade(location_id: String, bids: PackedStringArray, spawn_index: int, lane: int) -> String:
	if bids.is_empty():
		return "front"
	if is_dual_lane(location_id) and bids.size() >= 2:
		var mode := "alternate"
		var left_w := 0.5
		if Catalog:
			var loc: LocationData = Catalog.get_location(location_id)
			if loc:
				mode = str(loc.spawn_split)
				left_w = loc.left_spawn_weight
		if mode == "ratio":
			var w := clampf(left_w, 0.0, 1.0)
			var t := float(posmod(spawn_index, 100)) / 100.0
			return str(bids[0]) if t < w else str(bids[1])
		return str(bids[posmod(spawn_index, 2)])
	return str(bids[posmod(lane, bids.size())])


static func _layout_payload(
	location_id: String,
	barricade_id: String,
	top: float,
	section_h: float,
	x: float,
	approach_dir: float = 1.0,
	spawn_x: float = -1.0
) -> Dictionary:
	return {
		"top": top,
		"section_h": section_h,
		"x": x,
		"location_id": location_id,
		"barricade_id": barricade_id,
		"approach_dir": approach_dir,
		"spawn_x": spawn_x,
	}


static func layout_for(location_id: String, barricade_id: String) -> Dictionary:
	var span := playable_span()
	if location_id == "commercial":
		var half := span * 0.5
		var top := PLAYABLE_TOP
		if barricade_id == "alley":
			top = PLAYABLE_TOP + half
		return _layout_payload(location_id, barricade_id, top, half / float(SECTION_COUNT), BARRICADE_X, 1.0)
	if location_id == "test_lanes":
		var bid := barricade_id
		if bid == "front" or bid == "":
			bid = "left"
		var dir := approach_dir_for(location_id, bid)
		var dual_x := TEST_LANES_RIGHT_X if bid == "right" else TEST_LANES_LEFT_X
		var dual_spawn := TEST_LANES_RIGHT_SPAWN_X if dir < 0.0 else TEST_LANES_LEFT_SPAWN_X
		if Catalog:
			var loc: LocationData = Catalog.get_location(location_id)
			if loc:
				if loc.left_barricade_x > 1.0:
					dual_x = loc.right_barricade_x if bid == "right" else loc.left_barricade_x
				if loc.right_zombie_spawn_x > 1.0 and dir < 0.0:
					dual_spawn = loc.right_zombie_spawn_x
				elif loc.zombie_spawn_x > 1.0 and dir > 0.0:
					dual_spawn = loc.zombie_spawn_x
		return _layout_payload(location_id, bid, TEST_LANES_TOP, TEST_LANES_SECTION_H, dual_x, dir, dual_spawn)
	var wall_x := BARRICADE_X
	var top := PLAYABLE_TOP
	var section_h := span / float(SECTION_COUNT)
	var loc: LocationData = Catalog.get_location(location_id) if Catalog and location_id != "" else null
	if loc and loc.has_custom_wall_band():
		wall_x = loc.barricade_x if loc.barricade_x > 1.0 else BARRICADE_X
		top = loc.wall_top
		section_h = loc.wall_section_h if loc.wall_section_h > 0.01 else span / float(SECTION_COUNT)
	elif location_id == "casino":
		## Eye-level valet drop-off: chest-high wall across the curb, left of
		## the porte-cochère pillars and luggage cart, on the driveway.
		wall_x = 708.0
		top = 392.0
		section_h = 42.0
	elif location_id == "residential":
		## Sit the generic wall between the open grassy approach and the
		## generous porch/yard. Compress the six bays into the grass band
		## strictly below the chain-link so lane-0 feet never sit on the fence.
		wall_x = BARRICADE_X
		top = 388.0
		section_h = 44.0
	return _layout_payload(location_id, barricade_id, top, section_h, wall_x, 1.0)


static func section_local_y(index: int, top: float = PLAYABLE_TOP, height: float = SECTION_HEIGHT) -> float:
	## Index 0 at the top of the line, stacked downward. Uses kit bay fractions.
	var span := height * float(SECTION_COUNT)
	var f := segment_frac(index)
	return top + span * 0.5 * (f.x + f.y)


static func section_center_y(index: int, top: float = PLAYABLE_TOP, height: float = SECTION_HEIGHT) -> float:
	return section_local_y(index, top, height)


static func gap_world_y(gap_index: int, top: float = PLAYABLE_TOP, height: float = SECTION_HEIGHT) -> float:
	return section_center_y(gap_index, top, height)


static func lane_count() -> int:
	return SECTION_COUNT


static func intact_indices(line: Dictionary) -> Array:
	ensure_sections(line)
	var out: Array = []
	var sections: Array = line.get("sections", [])
	for i in range(sections.size()):
		if not bool(sections[i].get("breached", false)):
			out.append(i)
	return out


## Periodic lane pick: weave across intact sections while closing in.
## A broken section forces every zombie onto that gap lane.
static func approach_lane(pos_x: float, barricade_x: float, assigned_section: int, line: Dictionary, seed: int = 0) -> int:
	ensure_sections(line)
	var gap := first_broken_index(line)
	if gap >= 0:
		return gap
	var intact: Array = intact_indices(line)
	if intact.is_empty():
		return posmod(assigned_section, SECTION_COUNT)
	var remaining := absf(barricade_x - pos_x)
	var phase := int(floor(remaining / SWITCH_EVERY_PX))
	return int(intact[posmod(assigned_section + phase + seed, intact.size())])


static func weave_amp_for(location_id: String = "") -> float:
	var loc: LocationData = null
	if Catalog:
		var lid := location_id
		if lid == "" and GameState:
			lid = str(GameState.location_id)
		loc = Catalog.get_location(lid) if lid != "" else null
	if loc:
		return loc.resolved_weave_amp()
	return WEAVE_AMP


static func weave_offset(pos_x: float, seed: int, amp: float = -1.0) -> float:
	var a := amp if amp >= 0.0 else weave_amp_for()
	return sin(pos_x * 0.045 + float(seed) * 1.7) * a


static func attack_standoff() -> float:
	## Ideal stop distance from barricade center (box face + body radius).
	return maxf(APPROACH_STOP, SECTION_WIDTH * 0.5 + ZOMBIE_BODY_HALF + 2.0)


static func melee_reach() -> float:
	## Live melee trigger distance. Wider than attack_standoff so a 4px
	## approach deadzone or sub-pixel slide still counts as a swing.
	return attack_standoff() + MELEE_REACH_SLACK


static func in_melee_range(pos_x: float, barricade_x: float, approach_dir: float = 1.0, extra_standoff: float = 0.0) -> bool:
	## True once the zombie has closed to melee on the approach side.
	## +1 (campaign default): pos_x >= barricade_x - reach.
	## -1 (right-hand lane): pos_x <= barricade_x + reach.
	var dir := 1.0 if approach_dir >= 0.0 else -1.0
	return dir * (barricade_x - pos_x) <= melee_reach() + maxf(0.0, extra_standoff)


static func section_index_at_y(y: float, top: float = PLAYABLE_TOP, height: float = SECTION_HEIGHT) -> int:
	if height <= 0.001:
		return 0
	var span := height * float(SECTION_COUNT)
	var t := clampf((y - top) / maxf(span, 0.001), 0.0, 0.999)
	for i in range(SECTION_COUNT):
		var f := segment_frac(i)
		if t < f.y:
			return i
	return SECTION_COUNT - 1


static func melee_section_for(pos: Vector2, line: Dictionary, assigned_section: int, top: float = PLAYABLE_TOP, height: float = SECTION_HEIGHT) -> int:
	## Hit the intact box the zombie is actually standing in front of.
	ensure_sections(line)
	var at_y := section_index_at_y(pos.y, top, height)
	var from_y := intact_section_for(line, at_y)
	if from_y >= 0:
		return from_y
	return intact_section_for(line, assigned_section)


static func player_spawn(index: int) -> Vector2:
	var loc: LocationData = Catalog.get_location(GameState.location_id) if Catalog else null
	var loc_id := str(GameState.location_id) if GameState else ""
	var spawn_x := loc.defense_spawn_x() if loc else DEFENSE_SPAWN_X
	var max_x := loc.resolved_player_max_x() if loc else DEFENSE_MAX_X
	var min_y := loc.player_min_y if loc else PLAYABLE_TOP + 8.0
	var max_y := loc.player_max_y if loc else PLAYABLE_BOTTOM - 8.0
	var y_gap := SurvivorPosts.lane_y_gap(loc_id)
	var x_gap := SurvivorPosts.lane_x_stagger(loc_id)
	var mid := 0.5 * (min_y + max_y)
	## Casino: bias south of mid so P1 never stands on the north awning.
	if loc_id == "casino":
		mid = clampf(mid + 8.0, min_y + 24.0, max_y - 8.0)
	## P1 sits in the middle of the yard so rescued NPCs can take the
	## north/south hold bays without stacking on the player.
	var y0 := clampf(mid, min_y + 12.0, max_y - 12.0)
	var y1 := clampf(mid + y_gap, min_y + 12.0, max_y - 12.0)
	if index % 2 == 0:
		return Vector2(spawn_x, y0)
	return Vector2(minf(spawn_x + x_gap, max_x - 8.0), y1)


static func zombie_spawn(location_id: String, barricade_id: String, lane: int) -> Vector2:
	var lay := layout_for(location_id, barricade_id)
	var idx := posmod(lane, SECTION_COUNT)
	var loc: LocationData = Catalog.get_location(location_id) if Catalog else null
	var spawn_x := ZOMBIE_SPAWN_X
	if float(lay.get("spawn_x", -1.0)) > 1.0:
		spawn_x = float(lay.spawn_x)
	elif loc and loc.zombie_spawn_x > 1.0:
		spawn_x = loc.zombie_spawn_x
	var pos := Vector2(spawn_x, section_center_y(idx, float(lay.top), float(lay.section_h)))
	return clamp_walkable(pos, location_id)


static func location_walkable(location_id: String = "") -> Rect2:
	var loc: LocationData = null
	if Catalog:
		var lid := location_id
		if lid == "" and GameState:
			lid = str(GameState.location_id)
		loc = Catalog.get_location(lid) if lid != "" else null
	if loc:
		return loc.walkable_rect()
	return Rect2(40.0, PLAYABLE_TOP + 8.0, BARRICADE_X - 80.0, playable_span() - 16.0)


static func clamp_walkable(pos: Vector2, location_id: String = "") -> Vector2:
	var loc: LocationData = null
	if Catalog:
		var lid := location_id
		if lid == "" and GameState:
			lid = str(GameState.location_id)
		loc = Catalog.get_location(lid) if lid != "" else null
	if loc:
		return loc.clamp_walkable(pos)
	var r := location_walkable(location_id)
	return Vector2(
		clampf(pos.x, r.position.x, r.position.x + r.size.x),
		clampf(pos.y, r.position.y, r.position.y + r.size.y)
	)


## Deterministic zombie intent used by AI and unit tests.
## action: approach | attack | enter_gap | pursue
## Campaign maps advance left → right (approach_dir +1). Dual-lane right
## walls use approach_dir -1. Lane-switching happens during approach.
static func plan_zombie_move(pos: Vector2, line: Dictionary, barricade_x: float, player_pos: Vector2, assigned_section: int, ground_y: float = PLAYABLE_BOTTOM, opts: Dictionary = {}) -> Dictionary:
	ensure_sections(line)
	var top := float(opts.get("top", PLAYABLE_TOP))
	var sh := float(opts.get("section_h", SECTION_HEIGHT))
	var seed := int(opts.get("seed", assigned_section))
	var dir := float(opts.get("approach_dir", 1.0))
	if absf(dir) < 0.01:
		dir = 1.0
	dir = signf(dir)
	var gap := first_broken_index(line)
	if gap >= 0:
		var gap_y := section_center_y(gap, top, sh)
		var pass_x := barricade_x + dir * GAP_PASS_X
		if dir * (pos.x - pass_x) < 0.0:
			return {
				"action": "enter_gap",
				"section": gap,
				"target_x": barricade_x + dir * 48.0,
				"target_y": gap_y,
				"pass_collision": true,
				"approach_dir": dir,
			}
		return {
			"action": "pursue",
			"section": gap,
			"target_x": player_pos.x,
			"target_y": player_pos.y,
			"pass_collision": true,
			"approach_dir": dir,
		}
	var attack_i := melee_section_for(pos, line, assigned_section, top, sh)
	var loc_id := str(opts.get("location_id", ""))
	if loc_id == "" and GameState:
		loc_id = str(GameState.location_id)
	var loc: LocationData = Catalog.get_location(loc_id) if Catalog and loc_id != "" else null
	var wall_stagger := loc.wall_stagger_px if loc else 0.0
	var lane_i := approach_lane(pos.x, barricade_x, assigned_section, line, seed)
	var stagger := float(lane_i) * wall_stagger
	if loc and loc.barrier_side_view and loc.wall_diagonal_px > 1.0:
		stagger = -loc.side_lane_offset(lane_i)
	var stop_x: float = barricade_x - dir * (attack_standoff() + stagger)
	if not in_melee_range(pos.x, barricade_x, dir, stagger):
		var ty := section_center_y(lane_i, top, sh) + weave_offset(pos.x, seed, weave_amp_for(loc_id))
		ty = clamp_walkable(Vector2(pos.x, ty), loc_id).y
		return {
			"action": "approach",
			"section": lane_i,
			"target_x": stop_x,
			"target_y": ty,
			"pass_collision": false,
			"approach_dir": dir,
		}
	return {
		"action": "attack",
		"section": attack_i,
		"target_x": pos.x,
		"target_y": section_center_y(attack_i if attack_i >= 0 else 0, top, sh),
		"pass_collision": false,
		"approach_dir": dir,
	}
