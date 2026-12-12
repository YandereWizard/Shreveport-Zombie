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
## Bolt-action rifles cycle the bolt after each shot (slow cadence, distinct anim/SFX).
@export var bolt_action: bool = false
## Seconds the bolt-cycle animation/SFX occupies. 0 = derive from fire interval.
@export var bolt_cycle_seconds: float = 0.0
## Extra zombies the round can pass through after the first hit (0 = stop on impact).
@export var pierce_count: int = 0
## 0–1 fraction of damage that leaks through helmets / vests.
@export var armor_pierce: float = 0.0
## True when the round ignores riot/body armor plates entirely.
@export var ignore_body_armor: bool = false
## Close-range bayonet thrust reach. 0 = no bayonet.
@export var bayonet_range: float = 0.0
@export var bayonet_damage: float = 0.0


func is_continuous_melee() -> bool:
	return is_melee and continuous_melee


func shots_per_second() -> float:
	if is_melee:
		return 1.0 / max(swing_seconds, 0.05)
	return rounds_per_minute / 60.0


func fire_interval() -> float:
	return 1.0 / max(shots_per_second(), 0.01)


func is_bolt_action() -> bool:
	return bolt_action and not is_melee


func bolt_cycle_time() -> float:
	if not is_bolt_action():
		return 0.0
	if bolt_cycle_seconds > 0.01:
		return bolt_cycle_seconds
	return fire_interval() * 0.75


func has_bayonet() -> bool:
	return bayonet_range > 0.5 and bayonet_damage > 0.0
