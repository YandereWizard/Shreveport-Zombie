class_name ThreatCamera
extends Camera2D

## Subtle zoom-out when living zombies close on the barricade or players.
## Does not follow the player walking toward the house.
## Rest / wide zoom and center are per-location so a sandbox map can frame
## larger characters without changing Airline Dr.

const BASE_ZOOM := 1.0
const WIDE_ZOOM := 0.86
const CLOSE_DIST := 200.0
const FAR_DIST := 480.0
const ZOOM_SPEED := 2.6
const SHAKE_GROUP := "threat_cameras"

var shake_time: float = 0.0
var shake_amp: float = 0.0
var _rest_pos: Vector2 = Vector2.ZERO
var base_zoom: float = BASE_ZOOM
var wide_zoom: float = WIDE_ZOOM


func _ready() -> void:
	apply_location_settings()
	enabled = true
	make_current()
	zoom = Vector2(base_zoom, base_zoom)
	add_to_group(SHAKE_GROUP)


func apply_location_settings(location_id: String = "") -> void:
	var loc: LocationData = _location(location_id)
	if loc:
		base_zoom = loc.resolved_camera_zoom()
		wide_zoom = loc.resolved_camera_wide_zoom()
		position = loc.resolved_camera_center()
	else:
		base_zoom = BASE_ZOOM
		wide_zoom = WIDE_ZOOM
		position = BarricadeSystem.CAMERA_CENTER
	_rest_pos = position


func _location(location_id: String = "") -> LocationData:
	if Catalog == null:
		return null
	var lid := location_id
	if lid == "" and GameState:
		lid = str(GameState.location_id)
	if lid == "":
		return null
	return Catalog.get_location(lid)


func _process(delta: float) -> void:
	var target := current_target_zoom()
	var z := lerpf(zoom.x, target, clampf(ZOOM_SPEED * delta, 0.0, 1.0))
	zoom = Vector2(z, z)
	if shake_time > 0.0:
		shake_time = maxf(0.0, shake_time - delta)
		var mag := shake_amp * clampf(shake_time / 0.38, 0.0, 1.0)
		offset = Vector2(randf_range(-mag, mag), randf_range(-mag, mag) * 0.55)
		if shake_time <= 0.0:
			offset = Vector2.ZERO
			shake_amp = 0.0


func punch_shake(amp: float = 1.0, duration: float = 0.38) -> void:
	shake_amp = maxf(shake_amp, amp * 10.0)
	shake_time = maxf(shake_time, duration)


static func add_shake(tree: SceneTree, amp: float = 1.0, duration: float = 0.38) -> void:
	if tree == null:
		return
	for n in tree.get_nodes_in_group(SHAKE_GROUP):
		if n is ThreatCamera:
			(n as ThreatCamera).punch_shake(amp, duration)
		elif n is Camera2D:
			(n as Camera2D).offset = Vector2(randf_range(-6, 6), randf_range(-4, 4))


func current_target_zoom() -> float:
	if not is_inside_tree():
		return base_zoom
	return target_zoom_for_distance(min_threat_distance(get_tree()), base_zoom, wide_zoom)


static func target_zoom_for_distance(dist: float, base_zoom: float = BASE_ZOOM, wide_zoom: float = WIDE_ZOOM) -> float:
	if not is_finite(dist) or dist >= FAR_DIST:
		return base_zoom
	if dist <= CLOSE_DIST:
		return wide_zoom
	var u := (dist - CLOSE_DIST) / (FAR_DIST - CLOSE_DIST)
	return lerpf(wide_zoom, base_zoom, clampf(u, 0.0, 1.0))


static func min_threat_distance(tree: SceneTree) -> float:
	if tree == null:
		return INF
	var best := INF
	var walls: Array = []
	for n in tree.get_nodes_in_group("barricades"):
		if n is Node2D:
			walls.append((n as Node2D).global_position.x)
	if walls.is_empty():
		var bx := BarricadeSystem.BARRICADE_X
		if Catalog and GameState:
			var loc: LocationData = Catalog.get_location(str(GameState.location_id))
			if loc and loc.barricade_x > 1.0:
				bx = loc.barricade_x
		walls.append(bx)
	var players: Array = []
	for p in tree.get_nodes_in_group("players"):
		if p is Node2D:
			players.append(p)
	for z in tree.get_nodes_in_group("zombies"):
		if not (z is Node2D):
			continue
		if "alive" in z and not bool(z.get("alive")):
			continue
		if "dying" in z and bool(z.get("dying")):
			continue
		var pos: Vector2 = (z as Node2D).global_position
		var d := INF
		for bx in walls:
			d = minf(d, absf(pos.x - float(bx)))
		for p in players:
			d = minf(d, pos.distance_to((p as Node2D).global_position))
		if d < best:
			best = d
	return best


static func compute_target_zoom(tree: SceneTree) -> float:
	var base := BASE_ZOOM
	var wide := WIDE_ZOOM
	if Catalog and GameState:
		var loc: LocationData = Catalog.get_location(str(GameState.location_id))
		if loc:
			base = loc.resolved_camera_zoom()
			wide = loc.resolved_camera_wide_zoom()
	return target_zoom_for_distance(min_threat_distance(tree), base, wide)
