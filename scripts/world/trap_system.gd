class_name TrapSystem
extends RefCounted

## 5-row × 4-column trap grid in the zombie-spawn / street-approach lane.
## Zombies walk left → right; columns are approach-depth, rows are lanes.

const ROWS := 5
const COLS := 4
const CELL_COUNT := 20
const CELL_WIDTH := 148.0
## Fit five rows into the Airline Dr. grass band below the chain-link.
const CELL_HEIGHT := 52.0
## Just east of ZOMBIE_SPAWN_X (56) and well west of the porch wall (1008).
## Y sits on the open yard (walkable_min_y ≈ 388), not the sky/fence.
const ORIGIN := Vector2(96.0, 388.0)

const BEAR_TRAP := "bear_trap"
const BARBED_WIRE := "barbed_wire"
const LANDMINE := "landmine"
const TYPE_IDS := ["bear_trap", "barbed_wire", "landmine"]

const STATE_ARMED := "armed"
const STATE_TRIGGERED := "triggered"
const STATE_SPENT := "spent"

const SNAG_DURATION := 3.5
const SNAG_DAMAGE := 18.0
const WIRE_SPEED_MULT := 0.5
const WIRE_LINGER := 0.8
const WIRE_USES := 6
const MINE_DAMAGE := 80.0
const MINE_SPLASH := 42.0
const MINE_RADIUS := 78.0
## Drawn size vs the 64×40 source. 2.35 filled a whole cell; ~0.92 sits
## next to identity standing without swallowing the 148×110 tile.
const DISPLAY_SCALE := 0.92
const TEX_SIZE := Vector2(64, 40)
const BEAR_TRIGGER_RADIUS := 28.0
const WIRE_TRIGGER_RADIUS := 40.0
const MINE_TRIGGER_RADIUS := 30.0

const STARTER_COUNTS := {
	"bear_trap": 2,
	"barbed_wire": 2,
	"landmine": 2,
}

const HOTKEYS := {
	"bear_trap": "B",
	"barbed_wire": "V",
	"landmine": "M",
}


static func cell_count() -> int:
	return CELL_COUNT


static func cell_index(row: int, col: int) -> int:
	if row < 0 or row >= ROWS or col < 0 or col >= COLS:
		return -1
	return row * COLS + col


static func row_of(index: int) -> int:
	if index < 0:
		return -1
	return int(index / COLS)


static func col_of(index: int) -> int:
	if index < 0:
		return -1
	return int(index % COLS)


static func is_valid_cell(index: int) -> bool:
	return index >= 0 and index < CELL_COUNT


static func origin_for(location_id: String = "") -> Vector2:
	var loc: LocationData = null
	if Catalog:
		var lid := location_id
		if lid == "" and GameState:
			lid = str(GameState.location_id)
		loc = Catalog.get_location(lid) if lid != "" else null
	if loc and loc.trap_origin != Vector2.ZERO:
		return loc.trap_origin
	return ORIGIN


static func cell_rect(index: int, location_id: String = "") -> Rect2:
	if not is_valid_cell(index):
		return Rect2()
	var origin := origin_for(location_id)
	var row := row_of(index)
	var col := col_of(index)
	return Rect2(
		origin.x + float(col) * CELL_WIDTH,
		origin.y + float(row) * CELL_HEIGHT,
		CELL_WIDTH,
		CELL_HEIGHT
	)


static func cell_center(index: int, location_id: String = "") -> Vector2:
	return cell_rect(index, location_id).get_center()


static func grid_bounds(location_id: String = "") -> Rect2:
	return Rect2(origin_for(location_id), Vector2(float(COLS) * CELL_WIDTH, float(ROWS) * CELL_HEIGHT))


static func cell_at(world: Vector2, location_id: String = "") -> int:
	var local := world - origin_for(location_id)
	if local.x < 0.0 or local.y < 0.0:
		return -1
	var col := int(floor(local.x / CELL_WIDTH))
	var row := int(floor(local.y / CELL_HEIGHT))
	return cell_index(row, col)


static func is_in_spawn_approach(world: Vector2) -> bool:
	return grid_bounds().has_point(world)


static func cell_in_spawn_area(index: int) -> bool:
	if not is_valid_cell(index):
		return false
	var c := cell_center(index)
	return c.x > BarricadeSystem.ZOMBIE_SPAWN_X - 80.0 and c.x < BarricadeSystem.BARRICADE_X - 200.0


static func all_cell_centers() -> Array:
	var out: Array = []
	for i in range(CELL_COUNT):
		out.append(cell_center(i))
	return out


static func type_ids() -> Array:
	return ["bear_trap", "barbed_wire", "landmine"]


static func display_scale() -> float:
	return DISPLAY_SCALE


static func display_scale_for(type_id: String = "", location_id: String = "") -> float:
	return DISPLAY_SCALE * PerspectiveScale.trap_mul(type_id, location_id)


static func visual_size(_type_id: String = "") -> Vector2:
	return TEX_SIZE * DISPLAY_SCALE


static func visual_fits_cell(type_id: String = "") -> bool:
	var sz := visual_size(type_id)
	return sz.x <= CELL_WIDTH * 0.55 and sz.y <= CELL_HEIGHT * 0.85


static func trigger_radius(type_id: String) -> float:
	match type_id:
		BEAR_TRAP:
			return BEAR_TRIGGER_RADIUS
		BARBED_WIRE:
			return WIRE_TRIGGER_RADIUS
		LANDMINE:
			return MINE_TRIGGER_RADIUS
		_:
			return BEAR_TRIGGER_RADIUS


static func is_trap_type(id: String) -> bool:
	return id in TYPE_IDS


static func display_name(id: String) -> String:
	match id:
		BEAR_TRAP:
			return "Bear Trap"
		BARBED_WIRE:
			return "Barbed Wire"
		LANDMINE:
			return "Landmine"
		_:
			return id.capitalize()


static func definition(id: String) -> Dictionary:
	match id:
		BEAR_TRAP:
			return {
				"id": BEAR_TRAP,
				"display_name": "Bear Trap",
				"description": "Steel jaws. Snags the first zombie that steps in.",
				"hotkey": str(HOTKEYS[BEAR_TRAP]),
				"snag": true,
				"snag_duration": SNAG_DURATION,
				"snag_damage": SNAG_DAMAGE,
				"slow_mult": 1.0,
				"slow_linger": 0.0,
				"durability": 1,
				"explosive": false,
				"explode_damage": 0.0,
				"splash_damage": 0.0,
				"blast_radius": 0.0,
				"one_shot": true,
			}
		BARBED_WIRE:
			return {
				"id": BARBED_WIRE,
				"display_name": "Barbed Wire",
				"description": "Coiled wire. Slows anything that pushes through.",
				"hotkey": str(HOTKEYS[BARBED_WIRE]),
				"snag": false,
				"snag_duration": 0.0,
				"snag_damage": 0.0,
				"slow_mult": WIRE_SPEED_MULT,
				"slow_linger": WIRE_LINGER,
				"durability": WIRE_USES,
				"explosive": false,
				"explode_damage": 0.0,
				"splash_damage": 0.0,
				"blast_radius": 0.0,
				"one_shot": false,
			}
		LANDMINE:
			return {
				"id": LANDMINE,
				"display_name": "Landmine",
				"description": "Buried disc. Heavy blast, gone after it pops.",
				"hotkey": str(HOTKEYS[LANDMINE]),
				"snag": false,
				"snag_duration": 0.0,
				"snag_damage": 0.0,
				"slow_mult": 1.0,
				"slow_linger": 0.0,
				"durability": 1,
				"explosive": true,
				"explode_damage": MINE_DAMAGE,
				"splash_damage": MINE_SPLASH,
				"blast_radius": MINE_RADIUS,
				"one_shot": true,
			}
	return {}


static func starter_inventory() -> Dictionary:
	return {
		BEAR_TRAP: int(STARTER_COUNTS[BEAR_TRAP]),
		BARBED_WIRE: int(STARTER_COUNTS[BARBED_WIRE]),
		LANDMINE: int(STARTER_COUNTS[LANDMINE]),
	}


static func empty_occupancy() -> Dictionary:
	return {}


static func make_record(uid: int, type_id: String, cell: int) -> Dictionary:
	var def := definition(type_id)
	return {
		"uid": uid,
		"type": type_id,
		"cell": cell,
		"row": row_of(cell),
		"col": col_of(cell),
		"state": STATE_ARMED,
		"durability": int(def.get("durability", 1)),
		"one_shot": bool(def.get("one_shot", true)),
		"touched": [],
	}


static func is_occupied(placed: Dictionary, cell: int) -> bool:
	if not is_valid_cell(cell):
		return false
	var rec: Variant = placed.get(str(cell), placed.get(cell, null))
	if rec == null:
		return false
	if rec is Dictionary:
		return str(rec.get("state", "")) != ""
	return true


static func record_at(placed: Dictionary, cell: int) -> Dictionary:
	var rec: Variant = placed.get(str(cell), placed.get(cell, null))
	if rec is Dictionary:
		return rec
	return {}


static func can_place(placed: Dictionary, inventory: Dictionary, type_id: String, cell: int) -> Dictionary:
	if not is_trap_type(type_id):
		return {"ok": false, "reason": "unknown_type"}
	if not is_valid_cell(cell):
		return {"ok": false, "reason": "bad_cell"}
	if is_occupied(placed, cell):
		return {"ok": false, "reason": "occupied"}
	if int(inventory.get(type_id, 0)) <= 0:
		return {"ok": false, "reason": "no_inventory"}
	return {"ok": true, "reason": "ok"}


static func cells_in_radius(origin_cell: int, radius: float) -> Array:
	var out: Array = []
	var origin := cell_center(origin_cell)
	for i in range(CELL_COUNT):
		if origin.distance_to(cell_center(i)) <= radius + 0.01:
			out.append(i)
	return out


## Pixel-art trap models (steel jaws / coiled wire / blinking mine disc).
static func trap_texture(type_id: String, state: String = STATE_ARMED, blink_on: bool = true) -> Texture2D:
	var img := Image.create(64, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match type_id:
		BEAR_TRAP:
			_draw_bear_trap(img, state == STATE_TRIGGERED or state == STATE_SPENT)
		BARBED_WIRE:
			_draw_barbed_wire(img, state == STATE_SPENT)
		LANDMINE:
			_draw_landmine(img, state != STATE_ARMED, blink_on)
		_:
			_px(img, 20, 12, 8, 8, Color(0.7, 0.7, 0.7, 1))
	return ImageTexture.create_from_image(img)


static func _px(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for iy in range(h):
		for ix in range(w):
			var px := x + ix
			var py := y + iy
			if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height():
				continue
			img.set_pixel(px, py, c)


static func _disc(img: Image, cx: int, cy: int, r: int, c: Color) -> void:
	var r2 := r * r
	for iy in range(cy - r, cy + r + 1):
		for ix in range(cx - r, cx + r + 1):
			var dx := ix - cx
			var dy := iy - cy
			if dx * dx + dy * dy <= r2:
				_px(img, ix, iy, 1, 1, c)


static func _draw_bear_trap(img: Image, snapped: bool) -> void:
	var steel := Color(0.82, 0.84, 0.88, 1)
	var steel_d := Color(0.38, 0.4, 0.45, 1)
	var rust := Color(0.48, 0.26, 0.14, 1)
	var tooth := Color(0.95, 0.96, 0.98, 1)
	# Oval base plate
	_px(img, 12, 22, 40, 10, steel_d)
	_px(img, 16, 24, 32, 6, rust.darkened(0.15))
	_px(img, 26, 21, 12, 4, steel)
	if snapped:
		_px(img, 18, 8, 28, 16, steel)
		_px(img, 22, 10, 20, 12, steel_d)
		for i in range(7):
			_px(img, 22 + i * 3, 6, 2, 5, tooth)
	else:
		# Open steel jaws left/right with teeth pointing in.
		_px(img, 4, 6, 16, 20, steel)
		_px(img, 44, 6, 16, 20, steel)
		_px(img, 7, 9, 10, 14, steel_d)
		_px(img, 47, 9, 10, 14, steel_d)
		for i in range(5):
			_px(img, 8 + i * 2, 3, 2, 5, tooth)
			_px(img, 46 + i * 2, 3, 2, 5, tooth)
		# Trigger pan
		_px(img, 26, 16, 12, 6, Color(0.62, 0.5, 0.28, 1))
		_px(img, 30, 18, 4, 3, Color(0.3, 0.22, 0.12, 1))


static func _draw_barbed_wire(img: Image, spent: bool) -> void:
	var wire := Color(0.72, 0.73, 0.68, 1) if not spent else Color(0.32, 0.3, 0.26, 1)
	var barb := Color(0.9, 0.9, 0.86, 1)
	var shadow := Color(0.18, 0.16, 0.14, 1)
	for coil in range(4):
		var y := 8 + coil * 7
		_px(img, 6, y + 1, 52, 4, shadow)
		_px(img, 4, y, 56, 3, wire)
		_px(img, 8, y - 2, 6, 6, wire)
		_px(img, 28, y - 2, 8, 6, wire)
		_px(img, 50, y - 2, 6, 6, wire)
		for b in range(7):
			var bx := 8 + b * 7
			_px(img, bx, y - 3, 2, 4, barb)
			_px(img, bx + 3, y + 2, 2, 4, barb)


static func _draw_landmine(img: Image, detonated: bool, blink_on: bool) -> void:
	## Round pressure-plate on the grass. Concentric discs only — no plus bars.
	var cx := 32
	var cy := 24
	if detonated:
		_disc(img, cx, cy, 14, Color(1.0, 0.72, 0.22, 0.9))
		_disc(img, cx, cy, 9, Color(1.0, 0.45, 0.12, 0.85))
		_disc(img, cx, cy, 4, Color(1.0, 0.9, 0.4, 0.7))
		return
	var olive := Color(0.32, 0.38, 0.18, 1)
	var olive_h := Color(0.48, 0.54, 0.26, 1)
	var rim := Color(0.10, 0.12, 0.07, 1)
	_disc(img, cx, cy + 2, 16, Color(0.06, 0.05, 0.03, 0.50))
	_disc(img, cx, cy, 15, rim)
	_disc(img, cx, cy, 13, olive)
	_disc(img, cx, cy - 1, 10, olive_h)
	_disc(img, cx, cy, 8, olive)
	_disc(img, cx, cy, 5, rim.lightened(0.15))
	_disc(img, cx, cy, 3, olive)
	var led := Color(0.95, 0.18, 0.10, 1) if blink_on else Color(0.28, 0.08, 0.06, 1)
	_disc(img, cx, cy, 2, led)
	if blink_on:
		_px(img, cx, cy, 1, 1, Color(1, 0.78, 0.40, 1))
