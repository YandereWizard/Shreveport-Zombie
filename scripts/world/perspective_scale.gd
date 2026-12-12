class_name PerspectiveScale
extends RefCounted

## Y-depth scale for the Last Stand 3/4 view. Characters farther north
## (smaller Y, top of the playable field) draw smaller; south / foreground
## (larger Y) draw larger. Positions stay in world pixels so ENet pose
## sync does not send scale — both peers derive it from Y.
const FAR := 0.76
const NEAR := 1.24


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


static func combined(base_scale: float, y: float) -> float:
	return base_scale * at_y(y)
