extends Control
## Imperfect multi-pass grease-pencil loop, like a circle drawn by hand on paper.

const GREASE := Color(0.66, 0.13, 0.12, 0.92)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 24


func _draw() -> void:
	var c := size * 0.5
	var rx := size.x * 0.47
	var ry := size.y * 0.46
	for pass_i in range(3):
		var pts := PackedVector2Array()
		var start := -0.22 - pass_i * 0.05
		var end := TAU + 0.42 + pass_i * 0.04
		var steps := 48
		for i in range(steps + 1):
			var u := float(i) / float(steps)
			var t := start + (end - start) * u
			var wobble := 1.0
			wobble += 0.045 * sin(t * 4.0 + pass_i * 1.7)
			wobble += 0.028 * sin(t * 9.0 + pass_i * 2.3)
			wobble += 0.016 * sin(t * 15.0 + float(i) * 0.2)
			var px := c.x + cos(t) * rx * wobble + float(pass_i - 1) * 0.9
			var py := c.y + sin(t) * ry * wobble * (1.0 + 0.03 * sin(t * 2.0)) + float(pass_i - 1) * 0.7
			pts.append(Vector2(px, py))
		draw_polyline(pts, GREASE, 2.35 - pass_i * 0.4, true)
