extends Control
## Hand-drawn cross-out over a depleted building footprint.

const INK := Color(0.18, 0.18, 0.17, 0.78)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	_stroke(Vector2(5, 6), Vector2(size.x - 6, size.y - 5), 0)
	_stroke(Vector2(size.x - 6, 5), Vector2(6, size.y - 6), 1)


func _stroke(a: Vector2, b: Vector2, salt: int) -> void:
	var pts := PackedVector2Array()
	var steps := 10
	for i in range(steps + 1):
		var u := float(i) / float(steps)
		var p: Vector2 = a.lerp(b, u)
		p += Vector2(
			sin(u * 9.0 + salt) * 1.4,
			cos(u * 7.0 + salt * 2.0) * 1.1
		)
		pts.append(p)
	draw_polyline(pts, INK, 1.7, true)
