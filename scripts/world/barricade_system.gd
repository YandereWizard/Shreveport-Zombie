class_name BarricadeSystem
extends RefCounted

## Four independent box sections per barricade line. First section to 0 HP
## opens a gap; zombies path through that gap toward the players.

const SECTION_COUNT := 4
const SECTION_MAX_HP := 100.0
const SECTION_WIDTH := 74.0
const SECTION_HEIGHT := 24.0
const APPROACH_STOP := 18.0
const GAP_PASS_X := 10.0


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


static func section_local_y(index: int) -> float:
	## Stacked bottom-to-top; index 0 sits on the ground.
	return -SECTION_HEIGHT * (0.5 + float(index))


static func gap_world_y(ground_y: float, gap_index: int) -> float:
	return ground_y + section_local_y(gap_index)


## Deterministic zombie intent used by AI and unit tests.
## action: approach | attack | enter_gap | pursue
static func plan_zombie_move(pos: Vector2, line: Dictionary, barricade_x: float, player_pos: Vector2, assigned_section: int, ground_y: float) -> Dictionary:
	ensure_sections(line)
	var gap := first_broken_index(line)
	if gap >= 0:
		var gap_y := gap_world_y(ground_y, gap)
		if pos.x > barricade_x - GAP_PASS_X:
			return {
				"action": "enter_gap",
				"section": gap,
				"target_x": barricade_x - 40.0,
				"target_y": gap_y,
				"pass_collision": true,
			}
		return {
			"action": "pursue",
			"section": gap,
			"target_x": player_pos.x,
			"target_y": player_pos.y,
			"pass_collision": true,
		}
	var attack_i := intact_section_for(line, assigned_section)
	if pos.x > barricade_x + APPROACH_STOP:
		return {
			"action": "approach",
			"section": attack_i,
			"target_x": barricade_x + APPROACH_STOP,
			"target_y": pos.y,
			"pass_collision": false,
		}
	return {
		"action": "attack",
		"section": attack_i,
		"target_x": pos.x,
		"target_y": pos.y,
		"pass_collision": false,
	}
