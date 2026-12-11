class_name LocationData
extends Resource

@export var id: String = "residential"
@export var display_name: String = "Residential House"
@export var description: String = ""
@export var barricade_ids: PackedStringArray = PackedStringArray(["front"])
@export var lane_count: int = 1
@export var ground_y: float = 560.0
@export var player_min_x: float = 80.0
@export var player_max_x: float = 520.0
@export var breach_max_x: float = 1180.0
