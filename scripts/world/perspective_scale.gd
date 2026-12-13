class_name PerspectiveScale
extends RefCounted

## Y-depth scale for the Last Stand 3/4 view. Characters farther north
## (smaller Y, top of the playable field) draw smaller; south / foreground
## (larger Y) draw larger. Positions stay in world pixels so ENet pose
## sync does not send scale — both peers derive it from Y.
const FAR := 0.76
const NEAR := 1.24
## Map-scoped actor scale. Residential House needs ~2.2× so survivors
## read at 75–85% of the porch door; other maps stay near 1.0–1.22.
const MAP_SCALE_MIN := 0.7
const MAP_SCALE_MAX := 2.8


static func t_at_y(y: float) -> float:
	return clampf(
		inverse_lerp(BarricadeSystem.PLAYABLE_TOP, BarricadeSystem.PLAYABLE_BOTTOM, y),
		0.0,
		1.0
	)


static func at_y(y: float) -> float:
	## Off the playable field (unit tests, menus) keep identity scale so
	## hitboxes and sprites match the unprojected sheet metrics.
	if y < BarricadeSystem.PLAYABLE_TOP - 0.5 or y > BarricadeSystem.PLAYABLE_BOTTOM + 0.5:
		return 1.0
	return lerpf(FAR, NEAR, t_at_y(y))


static func combined(base_scale: float, y: float, location_id: String = "") -> float:
	return base_scale * at_y(y) * map_character_scale(location_id)


static func current_location(location_id: String = "") -> LocationData:
	var loc_id := location_id
	if loc_id == "" and GameState:
		loc_id = str(GameState.location_id)
	if Catalog == null or loc_id == "":
		return null
	return Catalog.get_location(loc_id)


static func actor_kind_for(id: String) -> String:
	var key := id.to_lower()
	match key:
		"convict", "survivor_1", "caleb", "big_mike", "mike", "rescued_dee", "dee", "rescued_roland", "roland", "kay", "tasha", "june", "calvin", "player", "human", "survivor":
			return "survivor"
		"zombie_dog", "dog", "hound", "hellhound":
			return "dog"
		_:
			return "zombie"


static func actor_mul(kind_or_id: String, location_id: String = "") -> float:
	var loc := current_location(location_id)
	if loc == null:
		return 1.0
	return loc.actor_scale_mul(actor_kind_for(kind_or_id))


static func weapon_mul(weapon_id: String, location_id: String = "") -> float:
	var loc := current_location(location_id)
	if loc == null:
		return 1.0
	return loc.weapon_scale_mul(weapon_id)


static func trap_mul(trap_id: String, location_id: String = "") -> float:
	var loc := current_location(location_id)
	if loc == null:
		return 1.0
	return loc.trap_scale_mul(trap_id)


static func fx_mul(location_id: String = "") -> float:
	var loc := current_location(location_id)
	if loc == null:
		return 1.0
	return loc.fx_scale_mul()


static func overlay_mul(location_id: String = "") -> float:
	var loc := current_location(location_id)
	if loc == null:
		return 1.0
	return loc.overlay_scale_mul()


static func gib_mul(location_id: String = "") -> float:
	var loc := current_location(location_id)
	if loc == null:
		return 1.0
	return loc.gib_scale_mul()


static func barrier_mul(location_id: String = "") -> float:
	var loc := current_location(location_id)
	if loc == null:
		return 1.0
	return loc.barrier_scale_mul()


static func barrier_side_view(location_id: String = "") -> bool:
	var loc := current_location(location_id)
	return loc != null and loc.barrier_side_view


static func map_character_scale(location_id: String = "") -> float:
	## Shared rig scale only — never touches animation PNG sheets.
	var loc_id := location_id
	if loc_id == "" and GameState:
		loc_id = str(GameState.location_id)
	if Catalog == null or loc_id == "":
		return 1.0
	var loc: LocationData = Catalog.get_location(loc_id)
	if loc == null:
		return 1.0
	return clampf(float(loc.character_scale), MAP_SCALE_MIN, MAP_SCALE_MAX)
