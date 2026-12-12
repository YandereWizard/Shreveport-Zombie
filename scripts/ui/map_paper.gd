extends Control
## Black-and-white printed street-map ink for the Highland / Line Ave scavenge view.

const PAPER := Color("F2F1EC")
const PAPER_SHADE := Color("EAE8E1")
const ROAD := Color("F8F7F3")
const INK := Color("1C1C1C")
const INK_SOFT := Color("3A3A38")
const INK_FAINT := Color(0.28, 0.28, 0.26, 0.22)
const PARK := Color("E4E2DA")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER, true)
	_grain()
	_folds()
	_park(Rect2(12, 12, 200, 68))
	_park(Rect2(230, 12, 300, 68))
	_water(Rect2(12, 568, 936, 44))
	_parcels()
	_street(Rect2(0, 84, 960, 30), true)
	_street(Rect2(0, 268, 960, 26), true)
	_street(Rect2(0, 452, 960, 20), false)
	_street(Rect2(556, 0, 36, 568), true)
	_street(Rect2(180, 84, 16, 388), false)
	_street(Rect2(376, 84, 16, 388), false)
	_street(Rect2(792, 268, 14, 204), false)
	_neatline()
	_compass(Vector2(size.x - 78, 486))
	_scale_bar(Vector2(620, 528))


func _grain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1847
	for i in range(1600):
		var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		var a := rng.randf_range(0.035, 0.09)
		draw_rect(Rect2(p, Vector2(1, 1)), Color(0.12, 0.12, 0.11, a), true)


func _folds() -> void:
	draw_line(Vector2(8, 210), Vector2(size.x - 8, 218), Color(0.2, 0.2, 0.18, 0.08), 1.0)
	draw_line(Vector2(318, 8), Vector2(326, size.y - 8), Color(0.2, 0.2, 0.18, 0.07), 1.0)


func _parcels() -> void:
	var col := Color(0.18, 0.18, 0.16, 0.16)
	var x := 16.0
	while x < size.x - 16.0:
		draw_line(Vector2(x, 12), Vector2(x, 560), col, 1.0)
		x += 24.0
	var y := 16.0
	while y < 560.0:
		draw_line(Vector2(12, y), Vector2(size.x - 12, y), col, 1.0)
		y += 24.0


func _park(rect: Rect2) -> void:
	draw_rect(rect, PARK, true)
	draw_rect(rect, INK_SOFT, false, 1.0)
	_hatch(rect, 7.0, Color(0.18, 0.18, 0.16, 0.28))


func _water(rect: Rect2) -> void:
	draw_rect(rect, PAPER_SHADE, true)
	draw_rect(rect, INK_SOFT, false, 1.0)
	var y := rect.position.y + 6.0
	while y < rect.end.y - 4.0:
		var x := rect.position.x + 8.0
		while x < rect.end.x - 10.0:
			draw_line(Vector2(x, y), Vector2(x + 10.0, y), Color(0.2, 0.2, 0.2, 0.35), 1.0)
			x += 18.0
		y += 7.0


func _hatch(rect: Rect2, spacing: float, color: Color) -> void:
	var min_x := rect.position.x
	var max_x := rect.end.x
	var min_y := rect.position.y
	var max_y := rect.end.y
	var start := min_x - (max_y - min_y)
	var t := start
	while t < max_x:
		var a := Vector2(t, min_y)
		var b := Vector2(t + (max_y - min_y), max_y)
		var clipped := _clip_seg(a, b, rect)
		if clipped.size() == 2:
			draw_line(clipped[0], clipped[1], color, 1.0)
		t += spacing


func _clip_seg(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var pts: Array[Vector2] = []
	var steps := 24
	for i in range(steps + 1):
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		if r.has_point(p):
			pts.append(p)
	if pts.size() < 2:
		return []
	return [pts[0], pts[pts.size() - 1]]


func _street(rect: Rect2, main: bool) -> void:
	draw_rect(rect, ROAD, true)
	var w := 2.2 if main else 1.15
	draw_rect(rect, INK, false, w)
	if main:
		var inner := rect.grow(-3.5)
		if inner.size.x > 6.0 and inner.size.y > 6.0:
			draw_rect(inner, INK_SOFT, false, 1.0)
		if rect.size.x >= rect.size.y:
			var y := rect.position.y + rect.size.y * 0.5
			draw_dashed_line(
				Vector2(rect.position.x + 10, y),
				Vector2(rect.end.x - 10, y),
				Color(0.22, 0.22, 0.2, 0.7),
				1.0,
				7.0
			)
		else:
			var x := rect.position.x + rect.size.x * 0.5
			draw_dashed_line(
				Vector2(x, rect.position.y + 10),
				Vector2(x, rect.end.y - 10),
				Color(0.22, 0.22, 0.2, 0.7),
				1.0,
				7.0
			)


func _neatline() -> void:
	draw_rect(Rect2(3, 3, size.x - 6, size.y - 6), INK, false, 1.6)
	draw_rect(Rect2(7, 7, size.x - 14, size.y - 14), INK, false, 0.7)


func _compass(origin: Vector2) -> void:
	var r := 22.0
	draw_circle(origin, r + 4.0, PAPER)
	draw_arc(origin, r + 2.0, 0.0, TAU, 32, INK, 1.2, true)
	draw_colored_polygon(
		PackedVector2Array([origin + Vector2(0, -r), origin + Vector2(4, 2), origin + Vector2(0, -6)]),
		INK
	)
	draw_colored_polygon(
		PackedVector2Array([origin + Vector2(0, r), origin + Vector2(-4, -2), origin + Vector2(0, 6)]),
		INK_SOFT
	)
	draw_colored_polygon(
		PackedVector2Array([origin + Vector2(r, 0), origin + Vector2(-2, 4), origin + Vector2(6, 0)]),
		INK_SOFT
	)
	draw_colored_polygon(
		PackedVector2Array([origin + Vector2(-r, 0), origin + Vector2(2, -4), origin + Vector2(-6, 0)]),
		INK_SOFT
	)
	draw_circle(origin, 2.2, INK)
	draw_string(
		ThemeDB.fallback_font,
		origin + Vector2(-4, -r - 6),
		"N",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		11,
		INK
	)


func _scale_bar(origin: Vector2) -> void:
	var w := 120.0
	draw_rect(Rect2(origin + Vector2(-4, -14), Vector2(w + 18, 32)), Color(PAPER, 0.92), true)
	draw_line(origin, origin + Vector2(w, 0), INK, 1.6)
	draw_line(origin + Vector2(0, -5), origin + Vector2(0, 5), INK, 1.4)
	draw_line(origin + Vector2(w * 0.5, -4), origin + Vector2(w * 0.5, 4), INK, 1.1)
	draw_line(origin + Vector2(w, -5), origin + Vector2(w, 5), INK, 1.4)
	draw_string(ThemeDB.fallback_font, origin + Vector2(-2, 16), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
	draw_string(ThemeDB.fallback_font, origin + Vector2(w - 28, 16), "200 yd", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, INK)
