class_name ThreatCamera
extends Camera2D

## Subtle zoom-out when living zombies close on the barricade or players.
## Does not follow the player walking toward the house.

const BASE_ZOOM := 1.0
const WIDE_ZOOM := 0.86
const CLOSE_DIST := 200.0
const FAR_DIST := 480.0
const ZOOM_SPEED := 2.6


func _ready() -> void:
	position = BarricadeSystem.CAMERA_CENTER
	enabled = true
	make_current()
	zoom = Vector2(BASE_ZOOM, BASE_ZOOM)


func _process(delta: float) -> void:
	var target := current_target_zoom()
	var z := lerpf(zoom.x, target, clampf(ZOOM_SPEED * delta, 0.0, 1.0))
	zoom = Vector2(z, z)


func current_target_zoom() -> float:
	return compute_target_zoom(get_tree()) if is_inside_tree() else BASE_ZOOM


static func target_zoom_for_distance(dist: float) -> float:
	if not is_finite(dist) or dist >= FAR_DIST:
		return BASE_ZOOM
	if dist <= CLOSE_DIST:
		return WIDE_ZOOM
	var u := (dist - CLOSE_DIST) / (FAR_DIST - CLOSE_DIST)
	return lerpf(WIDE_ZOOM, BASE_ZOOM, clampf(u, 0.0, 1.0))


static func min_threat_distance(tree: SceneTree) -> float:
	if tree == null:
		return INF
	var best := INF
	var bx := BarricadeSystem.BARRICADE_X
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
		var d: float = absf(pos.x - bx)
		for p in players:
			d = minf(d, pos.distance_to((p as Node2D).global_position))
		if d < best:
			best = d
	return best


static func compute_target_zoom(tree: SceneTree) -> float:
	return target_zoom_for_distance(min_threat_distance(tree))
