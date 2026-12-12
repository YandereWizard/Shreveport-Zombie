class_name SurvivorPosts
extends RefCounted

## Defensive slots, follow spacing, and locomotion thresholds shared by
## rescued NPCs, the pre-night setup screen, and tests.

const FOLLOW_SETTLE := 44.0
const FOLLOW_RUN := 98.0
const FOLLOW_SPACING := 30.0
const FOLLOW_BACK := 22.0
const FOLLOW_WALK_SPEED := 168.0
const FOLLOW_RUN_SPEED := 248.0
const RETREAT_SPEED := 36.0
const HOLD_RETURN_SPEED := 110.0
const THREAT_RANGE := 52.0
const SHOOT_RANGE := 560.0
const MELEE_THREAT := 40.0
const SPREAD_DEGREES := 3.6
const HOLD_X := BarricadeSystem.DEFENSE_MIN_X + 36.0
const RETREAT_MAX_X := BarricadeSystem.DEFENSE_MAX_X - 16.0


static func lane_min_x(location_id: String = "") -> float:
	var loc: LocationData = Catalog.get_location(location_id if location_id != "" else GameState.location_id) if Catalog else null
	return loc.player_min_x if loc else BarricadeSystem.DEFENSE_MIN_X


static func lane_max_x(location_id: String = "") -> float:
	var loc: LocationData = Catalog.get_location(location_id if location_id != "" else GameState.location_id) if Catalog else null
	return loc.resolved_player_max_x() if loc else BarricadeSystem.DEFENSE_MAX_X


static func slots_for(location_id: String = "") -> Array:
	var loc_id := location_id if location_id != "" else GameState.location_id
	var slots: Array = []
	var loc: LocationData = Catalog.get_location(loc_id) if Catalog else null
	var bids: PackedStringArray = loc.barricade_ids if loc else PackedStringArray(["front"])
	for b in range(bids.size()):
		var bid := str(bids[b])
		var lay: Dictionary = BarricadeSystem.layout_for(loc_id, bid)
		var top := float(lay.get("top", BarricadeSystem.PLAYABLE_TOP))
		var sh := float(lay.get("section_h", BarricadeSystem.SECTION_HEIGHT))
		for i in range(BarricadeSystem.SECTION_COUNT):
			var sid := "%s_%d" % [bid, i]
			slots.append({
				"id": sid,
				"label": "%s · Lane %d" % [bid.capitalize(), i + 1],
				"barricade": bid,
				"lane": i,
				"pos": Vector2(lane_min_x(loc_id) + 36.0, BarricadeSystem.section_center_y(i, top, sh)),
				"facing": -1.0,
			})
	## Keep the original "front" post as an alias of the second lane so
	## existing assign_survivor("dee", "front") tests still resolve.
	if not slots.is_empty():
		var front: Dictionary = (slots[mini(1, slots.size() - 1)] as Dictionary).duplicate(true)
		front["id"] = "front"
		front["label"] = "Front porch"
		slots.append(front)
	return slots


static func slot_by_id(post_id: String, location_id: String = "") -> Dictionary:
	if post_id == "":
		return {}
	for s in slots_for(location_id):
		if str(s.get("id")) == post_id:
			return s
	return {}


static func default_slot_id(index: int, location_id: String = "") -> String:
	var slots: Array = []
	for s in slots_for(location_id):
		if str(s.get("id")) == "front":
			continue
		slots.append(s)
	if slots.is_empty():
		return "front"
	var rec: Dictionary = slots[posmod(index, slots.size())]
	return str(rec.get("id", "front"))


static func follow_offset(index: int, facing: float = -1.0) -> Vector2:
	var behind := -facing
	if absf(behind) < 0.01:
		behind = 1.0
	var row := index / 2
	var col := index % 2
	var y_sign := -1.0 if (index % 2) == 0 else 1.0
	return Vector2(
		behind * (FOLLOW_BACK + float(col) * 18.0 + float(row) * FOLLOW_SPACING),
		y_sign * (12.0 + float(row) * 20.0)
	)


static func follow_target(leader: Vector2, index: int, facing: float = -1.0) -> Vector2:
	var t: Vector2 = leader + follow_offset(index, facing)
	t.x = clampf(t.x, lane_min_x(), lane_max_x() - 16.0)
	t.y = clampf(t.y, BarricadeSystem.PLAYABLE_TOP + 12.0, BarricadeSystem.PLAYABLE_BOTTOM - 12.0)
	return t


static func locomotion_for_distance(distance: float) -> Dictionary:
	if distance <= FOLLOW_SETTLE:
		return {"moving": false, "running": false, "state": SurvivorAnimationLibrary.IDLE}
	if distance >= FOLLOW_RUN:
		return {"moving": true, "running": true, "state": SurvivorAnimationLibrary.RUN}
	return {"moving": true, "running": false, "state": SurvivorAnimationLibrary.WALK}


static func follow_speed(running: bool) -> float:
	return FOLLOW_RUN_SPEED if running else FOLLOW_WALK_SPEED
