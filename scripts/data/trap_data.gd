class_name TrapData
extends Resource

## Catalog entry for a placeable night-defense trap.
## Groundwork only: type id, readable name, and trigger knobs.

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var hotkey: String = ""
@export var snag: bool = false
@export var snag_duration: float = 0.0
@export var snag_damage: float = 0.0
@export var slow_mult: float = 1.0
@export var slow_linger: float = 0.0
@export var durability: int = 1
@export var explosive: bool = false
@export var explode_damage: float = 0.0
@export var splash_damage: float = 0.0
@export var blast_radius: float = 0.0
@export var one_shot: bool = true
