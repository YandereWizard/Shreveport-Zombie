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
## Extra spread/recoil degrees added per consecutive shot in a burst.
@export var recoil_climb: float = 0.0
@export var instant_headshot: bool = false
@export var projectile_speed: float = 900.0
## Distance (px) where damage-over-distance begins. Negative = derive from weapon class.
@export var falloff_start: float = -1.0
## Damage multiplier at max_range. Negative = derive from weapon class. 1.0 = no falloff.
@export var min_damage_factor: float = -1.0
## Zombies a single projectile can hit. 1 = stop on first body (firearms). 2+ = pierce.
@export var pierce_count: int = 1
## Bolt flavor for the crossbow tree: "", "broadhead", "incendiary", "explosive".
@export var bolt_kind: String = ""
@export var splash_radius: float = 0.0
@export var splash_factor: float = 0.55
@export var burn_damage: float = 0.0
@export var is_throwable: bool = false
@export var fuse_seconds: float = 1.35
@export var blast_radius: float = 168.0
@export var blast_damage: float = 120.0
@export var throw_speed: float = 440.0
@export var bounce_restitution: float = 0.46
@export var min_air_seconds: float = 0.16
@export var bolt_action: bool = false
@export var bolt_cycle_seconds: float = 0.0
@export var armor_pierce: float = 0.0
@export var ignore_body_armor: bool = false
@export var bayonet_range: float = 0.0
@export var bayonet_damage: float = 0.0
@export var crit_chance: float = 0.0
@export var crit_multiplier: float = 1.75
@export var stagger_seconds: float = 0.0
@export var shells_per_shot: int = 1


func is_bolt_weapon() -> bool:
	return id == "crossbow" or bolt_kind != ""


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
