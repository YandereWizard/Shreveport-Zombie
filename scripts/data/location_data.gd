class_name LocationData
extends Resource

@export var id: String = "residential"
@export var display_name: String = "Residential House"
@export var description: String = ""
@export var barricade_ids: PackedStringArray = PackedStringArray(["front"])
@export var lane_count: int = 6
@export var ground_y: float = 656.0
@export var player_min_x: float = 1044.0
@export var player_max_x: float = 1176.0
@export var player_min_y: float = 88.0
@export var player_max_y: float = 640.0
@export var breach_min_x: float = 40.0
@export var breach_max_x: float = 1256.0
@export var barricade_x: float = 1008.0
## Walkable defender zone width in character body-widths (~24 px). Airline Dr.
## (Map 1) keeps this generous so players can move behind the wall; cramped
## 4–7 strips are for leftover Highland layouts only.
@export var defense_lane_body_widths: float = 8.5
## Illustrated barricade kit id (see data/barricade_kits/). Maps swap sprite
## sets; they do not fork Barricade / BarricadeSystem.
@export var barricade_kit_id: String = "residential"
## Full-plate dusk scene (padded). Empty uses the Highland neighborhood plate.
@export var scene_path: String = ""
## Optional night-defense caption. Empty uses the Highland default.
@export var map_label: String = ""
## Solid walkable combat lane. Zombies spawn and steer inside this rect so
## they never walk on water, sky, railings, or distant scenery.
@export var walkable_min_x: float = 56.0
@export var walkable_max_x: float = 980.0
@export var walkable_min_y: float = 96.0
@export var walkable_max_y: float = 640.0
@export var zombie_spawn_x: float = 56.0
## Extra character draw scale for this map. 1.0 keeps the shared rig.
## Residential House uses ~2.28 so actors read at 75–85% of the porch door.
@export var character_scale: float = 1.0
## Optional Last Stand layer plates (native 1280×720). Empty = derive from scene.
@export var far_bg_path: String = ""
@export var ground_path: String = ""
@export var structure_path: String = ""
## Dual-approach test maps: zombies walk in from both sides toward a
## center hold. Existing campaign maps leave this false.
@export var dual_lanes: bool = false
@export var left_barricade_x: float = 340.0
@export var right_barricade_x: float = 940.0
@export var right_zombie_spawn_x: float = 1224.0
## Wave split: "alternate" (even/odd spawn index) or "ratio".
@export var spawn_split: String = "alternate"
@export var left_spawn_weight: float = 0.5
## Idle ThreatCamera zoom. 1.0 is the shared Last Stand framing.
@export var camera_zoom: float = 1.0

const BODY_WIDTH_PX := 24.0


func defense_lane_width_px() -> float:
	return maxf(0.0, defense_lane_body_widths) * BODY_WIDTH_PX


func resolved_player_max_x() -> float:
	if defense_lane_body_widths > 0.01:
		return player_min_x + defense_lane_width_px()
	return player_max_x


func defense_spawn_x() -> float:
	return player_min_x + defense_lane_width_px() * 0.5


func walkable_rect() -> Rect2:
	var x0 := minf(walkable_min_x, walkable_max_x)
	var y0 := minf(walkable_min_y, walkable_max_y)
	return Rect2(x0, y0, absf(walkable_max_x - walkable_min_x), absf(walkable_max_y - walkable_min_y))


func clamp_walkable(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, walkable_min_x, walkable_max_x),
		clampf(pos.y, walkable_min_y, walkable_max_y)
	)


func clamp_movement(pos: Vector2) -> Vector2:
	## Y stays on the solid deck / street. X may pass a breached bay into
	## the defender lane so zombies can walk through a gap.
	return Vector2(
		clampf(pos.x, walkable_min_x, maxf(walkable_max_x, breach_max_x)),
		clampf(pos.y, walkable_min_y, walkable_max_y)
	)


func walkable_contains(pos: Vector2, pad: float = 0.0) -> bool:
	return Rect2(
		walkable_min_x + pad,
		walkable_min_y + pad,
		maxf(1.0, walkable_max_x - walkable_min_x - pad * 2.0),
		maxf(1.0, walkable_max_y - walkable_min_y - pad * 2.0)
	).has_point(pos)


func is_dual_lane() -> bool:
	if dual_lanes:
		return true
	return barricade_ids.has("left") and barricade_ids.has("right")
