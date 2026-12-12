class_name BuildingData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var flavor: String = ""
@export var building_type: String = "building"
@export var loot_hint: String = "Supplies"
@export var danger_rating: int = 1
@export var min_duration: float = 15.0
@export var max_duration: float = 45.0
@export var hour_cost: int = 1
@export var survivor_chance: float = 0.18
@export var gun_chance: float = 0.18
@export var supplies_min: int = 4
@export var supplies_max: int = 8
@export var loot_weights: Dictionary = {}
@export var weapon_pool: PackedStringArray = PackedStringArray()
@export var trap_chance: float = 0.22
@export var trap_pool: PackedStringArray = PackedStringArray()
@export var map_position: Vector2 = Vector2.ZERO
