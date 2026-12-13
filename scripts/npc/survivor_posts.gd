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
## Assign consecutive survivors to far-apart bays so 2.28× Airline Dr.
## bodies (and Casino 1.38×) never idle on the same porch pixel.
const HOLD_LANE_ORDER := [2, 4, 1, 3, 0, 5]


static func _loc_id(location_id: String = "") -> String:
	if location_id != "":
		return location_id
	return str(GameState.location_id) if GameState else ""


static func _location(location_id: String = "") -> LocationData:
	if Catalog == null:
		return null
	return Catalog.get_location(_loc_id(location_id))


static func lane_min_x(location_id: String = "") -> float:
	var loc: LocationData = _location(location_id)
	return loc.player_min_x if loc else BarricadeSystem.DEFENSE_MIN_X


static func lane_max_x(location_id: String = "") -> float:
	var loc: LocationData = _location(location_id)
	return loc.resolved_player_max_x() if loc else BarricadeSystem.DEFENSE_MAX_X


static func defender_min_y(location_id: String = "") -> float:
	var loc: LocationData = _location(location_id)
	return loc.player_min_y if loc else BarricadeSystem.PLAYABLE_TOP + 8.0


static func defender_max_y(location_id: String = "") -> float:
	var loc: LocationData = _location(location_id)
	return loc.player_max_y if loc else BarricadeSystem.PLAYABLE_BOTTOM - 8.0


static func crowd_scale(location_id: String = "") -> float:
	return maxf(1.0, PerspectiveScale.map_character_scale(_loc_id(location_id)))


static func rendered_standing(location_id: String = "") -> float:
	return ModelScale.HUMAN_STANDING_PX * crowd_scale(location_id)


static func min_pair_separation(location_id: String = "", crowd_size: int = 3) -> float:
	## World-space distance so idle sprites + name labels don't stack.
	## Porch height can be shorter than standing×2 (Airline Dr. 2.28), so
	## fit N actors across the yard and keep a torso-width floor.
	var stand := rendered_standing(location_id)
	var span := maxf(96.0, defender_max_y(location_id) - defender_min_y(location_id))
	var n := maxi(crowd_size, 2)
	var fit := span / float(n - 1) * 0.88
	return maxf(80.0, minf(stand * 0.70, fit))


static func lane_y_gap(location_id: String = "") -> float:
	return min_pair_separation(location_id, 3)


static func lane_x_stagger(location_id: String = "") -> float:
	return 16.0 + rendered_standing(location_id) * 0.32


static func min_x_separation(location_id: String = "") -> float:
	## Torso width at map scale — enough that name labels don't sit on a neighbor.
	return maxf(40.0, rendered_standing(location_id) * 0.34)


static func hold_x(lane: int, location_id: String = "") -> float:
	var loc_id := _loc_id(location_id)
	var min_x := lane_min_x(loc_id) + 4.0
	var max_x := lane_max_x(loc_id) - 4.0
	var n := maxi(BarricadeSystem.SECTION_COUNT - 1, 1)
	var t := float(posmod(lane, BarricadeSystem.SECTION_COUNT)) / float(n)
	return lerpf(min_x, max_x, t)


static func slots_for(location_id: String = "") -> Array:
	var loc_id := _loc_id(location_id)
	var slots: Array = []
	var loc: LocationData = _location(loc_id)
	var bids: PackedStringArray = loc.barricade_ids if loc else PackedStringArray(["front"])
	for b in range(bids.size()):
		var bid := str(bids[b])
		var lay: Dictionary = BarricadeSystem.layout_for(loc_id, bid)
		var top := float(lay.get("top", BarricadeSystem.PLAYABLE_TOP))
		var sh := float(lay.get("section_h", BarricadeSystem.SECTION_HEIGHT))
		for i in range(BarricadeSystem.SECTION_COUNT):
			var sid := "%s_%d" % [bid, i]
			var face := -float(lay.get("approach_dir", 1.0))
			if absf(face) < 0.01:
				face = -1.0
			var hx := hold_x(i, loc_id)
			if loc and loc.is_dual_lane():
				if bid == "left" or bid == "west":
					hx = lane_min_x(loc_id) + 28.0
				elif bid == "right" or bid == "east":
					hx = lane_max_x(loc_id) - 28.0
			slots.append({
				"id": sid,
				"label": "%s · Lane %d" % [bid.capitalize(), i + 1],
				"barricade": bid,
				"lane": i,
				"pos": Vector2(hx, BarricadeSystem.section_center_y(i, top, sh)),
				"facing": face,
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
	var loc_id := _loc_id(location_id)
	var slots: Array = []
	for s in slots_for(loc_id):
		if str(s.get("id")) == "front":
			continue
		slots.append(s)
	if slots.is_empty():
		return "front"
	var lane := int(HOLD_LANE_ORDER[posmod(index, HOLD_LANE_ORDER.size())])
	var want_bar := str((slots[0] as Dictionary).get("barricade", "front"))
	for s in slots:
		if int(s.get("lane", -1)) == lane and str(s.get("barricade", "front")) == want_bar:
			return str(s.get("id"))
	var rec: Dictionary = slots[posmod(index, slots.size())]
	return str(rec.get("id", "front"))


static func follow_offset(index: int, facing: float = -1.0, location_id: String = "") -> Vector2:
	var behind := -facing
	if absf(behind) < 0.01:
		behind = 1.0
	var row := index / 2
	var col := index % 2
	var y_sign := -1.0 if (index % 2) == 0 else 1.0
	var y_gap := lane_y_gap(location_id)
	var xs := maxf(lane_x_stagger(location_id), min_x_separation(location_id))
	return Vector2(
		behind * (xs * 1.05 + float(col) * xs * 0.55 + float(row) * xs * 0.40),
		y_sign * (y_gap * (0.92 + float(row) * 0.55))
	)


static func follow_target(leader: Vector2, index: int, facing: float = -1.0, location_id: String = "") -> Vector2:
	var loc_id := _loc_id(location_id)
	var min_x := lane_min_x(loc_id) + 8.0
	var max_x := lane_max_x(loc_id) - 16.0
	var min_y := defender_min_y(loc_id) + 8.0
	var max_y := defender_max_y(loc_id) - 8.0
	var min_dx := min_x_separation(loc_id)
	var min_d := min_pair_separation(loc_id, 3)
	## Walk into the open porch, never off the map onto the leader.
	var x_dir := 1.0 if leader.x <= (min_x + max_x) * 0.5 else -1.0
	var y_dir := -1.0 if (index % 2) == 0 else 1.0
	var dx := maxf(min_dx, min_d)
	var t := Vector2(leader.x + x_dir * dx, leader.y + y_dir * min_d)
	t.x = clampf(t.x, min_x, max_x)
	t.y = clampf(t.y, min_y, max_y)
	if absf(t.x - leader.x) < min_dx - 1.0:
		t.x = clampf(leader.x + x_dir * min_dx, min_x, max_x)
	if t.distance_to(leader) < min_d or absf(t.x - leader.x) < min_dx - 1.0:
		y_dir = -y_dir
		t.y = clampf(leader.y + y_dir * min_d, min_y, max_y)
	if t.distance_to(leader) < min_d:
		t = Vector2(
			clampf(leader.x + x_dir * min_d, min_x, max_x),
			clampf(leader.y + y_dir * min_d, min_y, max_y)
		)
	return t


static func follow_settle_distance(location_id: String = "") -> float:
	return clampf(lane_y_gap(location_id) * 0.14, 14.0, 28.0)


static func follow_run_distance(location_id: String = "") -> float:
	return maxf(FOLLOW_RUN, lane_y_gap(location_id) * 1.15)


static func locomotion_for_distance(distance: float, location_id: String = "") -> Dictionary:
	if distance <= follow_settle_distance(location_id):
		return {"moving": false, "running": false, "state": SurvivorAnimationLibrary.IDLE}
	if distance >= follow_run_distance(location_id):
		return {"moving": true, "running": true, "state": SurvivorAnimationLibrary.RUN}
	return {"moving": true, "running": false, "state": SurvivorAnimationLibrary.WALK}


static func follow_speed(running: bool) -> float:
	return FOLLOW_RUN_SPEED if running else FOLLOW_WALK_SPEED


static func separate_crowd(points: Array, location_id: String = "") -> Array:
	var loc_id := _loc_id(location_id)
	var min_d := min_pair_separation(loc_id, points.size())
	var min_dx := min_x_separation(loc_id)
	var min_dy := maxf(48.0, minf(rendered_standing(loc_id) * 0.48, (defender_max_y(loc_id) - defender_min_y(loc_id)) * 0.34))
	var min_x := lane_min_x(loc_id) + 8.0
	var max_x := lane_max_x(loc_id) - 8.0
	var min_y := defender_min_y(loc_id) + 8.0
	var max_y := defender_max_y(loc_id) - 8.0
	var out: Array = []
	for p in points:
		out.append(p as Vector2)
	if out.size() < 2:
		return out
	var y_push := lane_y_gap(loc_id)
	var x_push := lane_x_stagger(loc_id)
	for _iter in range(16):
		var moved := false
		for a in range(out.size()):
			for b in range(a + 1, out.size()):
				var pa: Vector2 = out[a]
				var pb: Vector2 = out[b]
				var delta: Vector2 = pb - pa
				var mag := delta.length()
				if mag < 0.8:
					delta = Vector2(x_push, y_push if (a % 2) == 0 else -y_push)
					mag = delta.length()
				var ax := absf(delta.x)
				var ay := absf(delta.y)
				var boxed := ax < min_dx and ay < min_dy
				if mag >= min_d and not boxed:
					continue
				var n := delta / mag
				## Split on both axes so 2.28× sprites don't pile on one porch post.
				## Near the left shelf there is no X room — bias the split onto Y.
				var x_room := mini(pa.x, pb.x) - min_x > min_dx * 0.6 or max_x - maxf(pa.x, pb.x) > min_dx * 0.6
				if ax < min_dx and not x_room:
					n = Vector2(0.12 * (1.0 if pb.x >= pa.x else -1.0), 1.0 if pb.y >= pa.y else -1.0).normalized()
				elif ax < min_dx:
					n = Vector2(1.0 if pb.x >= pa.x else -1.0, n.y * 0.45).normalized()
				elif absf(n.y) < 0.42:
					n = Vector2(n.x * 0.35, 1.0 if pb.y >= pa.y else -1.0).normalized()
				var need := maxf(min_d - mag, min_dx - ax) * 0.55
				out[a] = pa - n * need
				out[b] = pb + n * need
				moved = true
		for k in range(out.size()):
			var q: Vector2 = out[k]
			q.x = clampf(q.x, min_x, max_x)
			q.y = clampf(q.y, min_y, max_y)
			out[k] = q
		if not moved:
			break
	## Hard-assign porch posts. X is a shallow shelf, so each body gets its
	## own Y lane and a staggered X so 2.28× sprites never share a pixel.
	for i in range(out.size()):
		var t := 0.0 if out.size() <= 1 else float(i) / float(out.size() - 1)
		var q := Vector2(
			clampf(min_x + 18.0 + float(i) * min_dx * 1.12, min_x, max_x),
			clampf(lerpf(min_y + 12.0, max_y - 12.0, t), min_y, max_y)
		)
		out[i] = q
	return out
