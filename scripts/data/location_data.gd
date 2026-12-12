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
## Walkable defender strip width in character body-widths (~24 px). Map 1
## stays in the 4–7 band; wider yards set a larger value.
@export var defense_lane_body_widths: float = 5.5
## Illustrated barricade kit id (see data/barricade_kits/). Maps swap sprite
## sets; they do not fork Barricade / BarricadeSystem.
@export var barricade_kit_id: String = "residential"
## Full-plate dusk scene (padded). Empty uses the Highland neighborhood plate.
@export var scene_path: String = ""
## Optional night-defense caption. Empty uses the Highland default.
@export var map_label: String = ""

const BODY_WIDTH_PX := 24.0


func defense_lane_width_px() -> float:
	return maxf(0.0, defense_lane_body_widths) * BODY_WIDTH_PX


func resolved_player_max_x() -> float:
	if defense_lane_body_widths > 0.01:
		return player_min_x + defense_lane_width_px()
	return player_max_x


func defense_spawn_x() -> float:
	return player_min_x + defense_lane_width_px() * 0.5
