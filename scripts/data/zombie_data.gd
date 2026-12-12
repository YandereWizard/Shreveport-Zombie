class_name ZombieData
extends Resource

@export var id: String = "standard"
@export var display_name: String = "Standard Zombie"
@export var move_speed: float = 42.0
@export var max_hp: float = 90.0
@export var has_helmet: bool = false
@export var helmet_hp: float = 0.0
@export var helmet_absorb: float = 0.85
## Bulletproof vest: body/torso shots deal 0 damage (riot police).
@export var body_armor: bool = false
@export var is_armed: bool = false
@export var attack_damage: float = 8.0
@export var attack_interval: float = 1.15
@export var player_attack_damage: float = 12.0
@export var survivor_attack_damage: float = 22.0
@export var groan_interval_min: float = 2.4
@export var groan_interval_max: float = 5.5
@export var silhouette_color: Color = Color(0.22, 0.26, 0.18, 1)
@export var eye_color: Color = Color(0.62, 0.12, 0.08, 1)
