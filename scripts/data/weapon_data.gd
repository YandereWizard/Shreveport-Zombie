class_name WeaponData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var damage: float = 18.0
@export var headshot_multiplier: float = 2.2
@export var rounds_per_minute: float = 180.0
@export var mag_size: int = 12
@export var reload_seconds: float = 1.2
@export var spread_degrees: float = 3.0
@export var pellet_count: int = 1
@export var is_melee: bool = false
@export var continuous_melee: bool = false
@export var melee_range: float = 0.0
@export var melee_arc_degrees: float = 80.0
@export var knockback: float = 0.0
@export var max_range: float = 900.0
@export var ammo_key: String = "ammo_pistol"
@export var tracer_color: Color = Color(1.0, 0.82, 0.35, 0.95)
@export var muzzle_size: float = 1.0
@export var swing_seconds: float = 0.55
@export var automatic: bool = false
@export var recoil_degrees: float = 0.0
@export var instant_headshot: bool = false
@export var projectile_speed: float = 900.0
## Distance (px) where damage-over-distance begins. Negative = derive from weapon class.
@export var falloff_start: float = -1.0
## Damage multiplier at max_range. Negative = derive from weapon class. 1.0 = no falloff.
@export var min_damage_factor: float = -1.0
## Cooked throwable (grenade). Uses mag + finite reserve, not hitscan.
@export var is_throwable: bool = false
@export var fuse_seconds: float = 1.35
@export var blast_radius: float = 168.0
@export var blast_damage: float = 120.0
@export var throw_speed: float = 440.0
@export var bounce_restitution: float = 0.46
@export var min_air_seconds: float = 0.16


func is_continuous_melee() -> bool:
	return is_melee and continuous_melee


func is_throwable_weapon() -> bool:
	return is_throwable or id == "grenade"


func uses_finite_reserve() -> bool:
	return is_throwable_weapon()


func shots_per_second() -> float:
	if is_melee:
		return 1.0 / max(swing_seconds, 0.05)
	return rounds_per_minute / 60.0


func fire_interval() -> float:
	return 1.0 / max(shots_per_second(), 0.01)
