class_name DepthSort
extends RefCounted

## Y-as-depth for the Last Stand 3/4 view. Ground art stays on negative
## z-indexes; live entities and barricade sections share this positive band
## so a lower lane draws in front of an upper one.
const MIN_Z := 10
const MAX_Z := 4000


static func apply(n: Node2D, extra: int = 0) -> void:
	if n == null or not is_instance_valid(n):
		return
	n.z_index = clampi(int(round(n.global_position.y)) + extra, MIN_Z, MAX_Z)
