class_name BlastSystem
extends RefCounted

## Shared explosive pulse for grenades, landmines, and any future charges.
## Distance falloff, knockback impulse, screen shake, and VFX live here so
## every blast kills with the same 2D ragdoll language.

const DEFAULT_DAMAGE := 120.0
const DEFAULT_RADIUS := 168.0
const DEFAULT_KNOCKBACK := 380.0
const MIN_DAMAGE_FACTOR := 0.28
const HEAVY_STAGGER_HP_FRAC := 0.38
const GROUP_GRENADES := "grenades"
const GROUP_BLASTS := "blast_fx"

## Type mass used to scale launch distance. Heavier walkers travel less.
const MASS := {
	"standard": 1.0,
	"armed": 1.08,
	"armored": 1.28,
	"riot_police": 1.34,
	"fat": 1.58,
	"heavy": 1.86,
	"runner": 0.92,
	"sprinter": 0.92,
	"brute": 1.86,
	"walker": 1.0,
	"tank": 1.86,
}


static func mass_for(type_id: String) -> float:
	return float(MASS.get(type_id, 1.0))


static func damage_at(distance: float, radius: float, damage: float) -> float:
	if radius <= 1.0:
		return damage if distance <= 1.0 else 0.0
	if distance > radius:
		return 0.0
	var t := clampf(distance / radius, 0.0, 1.0)
	return damage * lerpf(1.0, MIN_DAMAGE_FACTOR, t * t)


static func impulse_at(origin: Vector2, pos: Vector2, radius: float, knockback: float, mass: float) -> Vector2:
	var delta := pos - origin
	var dist := delta.length()
	if dist > radius or knockback <= 0.01:
		return Vector2.ZERO
	var dir := delta / maxf(dist, 4.0)
	if dir.length_squared() < 0.0001:
		dir = Vector2(-1.0, -0.15)
	var t := clampf(dist / maxf(radius, 1.0), 0.0, 1.0)
	var mag := knockback * lerpf(1.0, 0.22, t) / maxf(mass, 0.45)
	## Upward kick so 2D corpses leave the pavement instead of sliding.
	return Vector2(dir.x * mag, dir.y * mag * 0.35)


static func height_kick(impulse: Vector2, mass: float) -> float:
	var lateral := absf(impulse.x) + absf(impulse.y) * 0.4
	return clampf(220.0 + lateral * 0.55, 160.0, 560.0) / maxf(mass, 0.45)


static func spin_for(impulse: Vector2, mass: float) -> float:
	var s := (6.4 + absf(impulse.x) * 0.012) / maxf(mass, 0.45)
	return s if impulse.x >= 0.0 else -s


static func combat_host(tree: SceneTree) -> Node:
	if tree == null:
		return null
	for n in tree.get_nodes_in_group("players"):
		var p: Node = n.get_parent() if n else null
		while p:
			if p.has_method("spawn_test_zombie"):
				return p
			p = p.get_parent()
		if n and n.get_parent():
			return n.get_parent()
	for n in tree.get_nodes_in_group("zombies"):
		if n and n.get_parent():
			return n.get_parent()
	return tree.current_scene


static func spawn_feedback(tree: SceneTree, origin: Vector2, radius: float, shake: bool = true) -> void:
	if tree == null:
		return
	ExplosionFx.spawn(tree, origin, radius)
	if shake:
		ThreatCamera.add_shake(tree, clampf(radius / 140.0, 0.55, 1.6), 0.38)
	AudioDirector.play("grenade_explode")


static func apply_explosion(
	tree: SceneTree,
	origin: Vector2,
	damage: float,
	radius: float,
	knockback: float = DEFAULT_KNOCKBACK,
	spawn_fx: bool = true,
	shake: bool = true
) -> Dictionary:
	var hits: Array = []
	var killed := 0
	if tree == null:
		return {"hits": hits, "killed": 0, "origin": origin, "radius": radius}
	if spawn_fx:
		spawn_feedback(tree, origin, radius, shake)
	for z in tree.get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z):
			continue
		if not (z is Node2D):
			continue
		var pos: Vector2 = (z as Node2D).global_position
		var dist := pos.distance_to(origin)
		if dist > radius:
			continue
		var amount := damage_at(dist, radius, damage)
		if amount <= 0.01:
			continue
		var type_id := str(z.get("type_id")) if "type_id" in z else "standard"
		var impulse := impulse_at(origin, pos, radius, knockback, mass_for(type_id))
		var hvel := height_kick(impulse, mass_for(type_id))
		var spin := spin_for(impulse, mass_for(type_id))
		var died := false
		if z.has_method("apply_blast"):
			died = bool(z.apply_blast(origin, amount, impulse, hvel, spin))
		elif z.has_method("apply_trap_damage"):
			z.apply_trap_damage(amount)
			died = "alive" in z and not bool(z.get("alive"))
		hits.append({"zombie": z, "damage": amount, "dist": dist, "died": died})
		if died:
			killed += 1
	return {"hits": hits, "killed": killed, "origin": origin, "radius": radius, "damage": damage}


static func grenade_stats(weapon: WeaponData = null) -> Dictionary:
	var base := {
		"damage": DEFAULT_DAMAGE,
		"radius": DEFAULT_RADIUS,
		"knockback": DEFAULT_KNOCKBACK,
		"fuse": 1.35,
		"throw_speed": 440.0,
		"bounce": 0.46,
		"min_air": 0.16,
	}
	if weapon != null:
		base["damage"] = weapon.blast_damage if weapon.blast_damage > 0.01 else weapon.damage
		base["radius"] = weapon.blast_radius if weapon.blast_radius > 0.01 else DEFAULT_RADIUS
		base["knockback"] = weapon.knockback if weapon.knockback > 0.01 else DEFAULT_KNOCKBACK
		base["fuse"] = weapon.fuse_seconds if weapon.fuse_seconds > 0.01 else 1.35
		base["throw_speed"] = weapon.throw_speed if weapon.throw_speed > 0.01 else 440.0
		base["bounce"] = weapon.bounce_restitution if weapon.bounce_restitution > 0.01 else 0.46
		base["min_air"] = weapon.min_air_seconds if weapon.min_air_seconds > 0.01 else 0.16
	var up: Dictionary = GameState.grenade_upgrades if GameState else {}
	var payload := clampi(int(up.get("payload", 0)), 0, 2)
	var fuse_b := clampi(int(up.get("fuse", 0)), 0, 2)
	var throw_b := clampi(int(up.get("throw", 0)), 0, 2)
	base["damage"] = float(base["damage"]) * (1.0 + 0.24 * float(payload))
	base["radius"] = float(base["radius"]) * (1.0 + 0.16 * float(payload))
	base["fuse"] = maxf(0.85, float(base["fuse"]) - 0.20 * float(fuse_b))
	base["throw_speed"] = float(base["throw_speed"]) * (1.0 + 0.18 * float(throw_b))
	return base
