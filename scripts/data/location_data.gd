class_name LocationData
extends Resource

@export var id: String = "residential"
@export var display_name: String = "Residential House"
@export var description: String = ""
@export var barricade_ids: PackedStringArray = PackedStringArray(["front"])
@export var lane_count: int = 6
@export var ground_y: float = 656.0
@export var player_min_x: float = 1044.0
@export var player_max_x: float = 1176.0
@export var player_min_y: float = 88.0
@export var player_max_y: float = 640.0
@export var breach_min_x: float = 40.0
@export var breach_max_x: float = 1256.0
@export var barricade_x: float = 1008.0
## Walkable defender zone width in character body-widths (~24 px). Airline Dr.
## (Map 1) keeps this generous so players can move behind the wall; cramped
## 4–7 strips are for leftover Highland layouts only.
@export var defense_lane_body_widths: float = 8.5
## Illustrated barricade kit id (see data/barricade_kits/). Maps swap sprite
## sets; they do not fork Barricade / BarricadeSystem.
@export var barricade_kit_id: String = "residential"
## Full-plate dusk scene (padded). Empty uses the Highland neighborhood plate.
@export var scene_path: String = ""
## Optional night-defense caption. Empty uses the Highland default.
@export var map_label: String = ""
## Solid walkable combat lane. Zombies spawn and steer inside this rect so
## they never walk on water, sky, railings, or distant scenery.
@export var walkable_min_x: float = 56.0
@export var walkable_max_x: float = 980.0
@export var walkable_min_y: float = 96.0
@export var walkable_max_y: float = 640.0
@export var zombie_spawn_x: float = 56.0
## Extra character draw scale for this map. 1.0 keeps the shared rig.
## Residential House uses ~2.28 so actors read at 75–85% of the porch door.
@export var character_scale: float = 1.0
## Optional Last Stand layer plates (native 1280×720). Empty = derive from scene.
@export var far_bg_path: String = ""
@export var ground_path: String = ""
@export var structure_path: String = ""
## Dual-approach test maps: zombies walk in from both sides toward a
## center hold. Existing campaign maps leave this false.
@export var dual_lanes: bool = false
@export var left_barricade_x: float = 340.0
@export var right_barricade_x: float = 940.0
@export var right_zombie_spawn_x: float = 1224.0
## Wave split: "alternate" (even/odd spawn index) or "ratio".
@export var spawn_split: String = "alternate"
@export var left_spawn_weight: float = 0.5
## Sandbox / debug maps. Campaign pickers leave these off; location_select
## and the main menu list them additively by scanning Catalog.
@export var sandbox: bool = false
## 1280×720 plate placed 1:1 (no ART_MARGIN stretch, no Highland house overlay).
@export var native_plate: bool = false
## Per-location camera. 1.0 / 0.86 / playfield-center matches the global
## ThreatCamera defaults so Airline Dr. and other maps stay unchanged.
@export var camera_zoom: float = 1.0
@export var camera_wide_zoom: float = 0.86
@export var camera_center: Vector2 = Vector2(640.0, 360.0)
## Approach weave amplitude in world px. 22 matches BarricadeSystem.WEAVE_AMP.
@export var weave_amp: float = 22.0
## Spawn scatter box (x full range, y peak-to-peak), matching the historical
## `randf()*jitter.x` / `(randf()-0.5)*jitter.y` formula.
@export var spawn_jitter: Vector2 = Vector2(18.0, 10.0)
## Extra world-X offset per lane at the wall so zombies do not stack.
@export var wall_stagger_px: float = 0.0
## Grass Field side wall: far end is this many px west of the near end.
@export var wall_diagonal_px: float = 0.0
## Optional wall band. Negative top keeps BarricadeSystem.layout_for() hardcoded.
@export var wall_top: float = -1.0
@export var wall_section_h: float = 0.0
## Trap grid origin. (0,0) keeps TrapSystem.ORIGIN.
@export var trap_origin: Vector2 = Vector2.ZERO
## Trap HUD screen Y. 0 keeps the existing 268 / casino-72 logic.
@export var trap_hud_y: float = 0.0
## Raise the night loadout bar this many screen pixels (HUD overlap with south lane).
@export var hud_lift_px: float = 0.0
## Extra draw multipliers on top of character_scale. 1.0 leaves Airline Dr. etc. alone.
@export var survivor_scale: float = 1.0
@export var zombie_scale: float = 1.0
@export var dog_scale: float = 1.0
## Weapon overlay extras keyed by weapon id (pistol, hunting_rifle, shotgun, …).
@export var weapon_scale: Dictionary = {}
## Trap sprite extras keyed by type id (bear_trap, barbed_wire, landmine).
@export var trap_scale: Dictionary = {}
## Muzzle flash / projectile / blood extra. Airline Dr. stays 1.0.
@export var fx_scale: float = 1.0
## Name labels + zombie HP bars (world-space UI, not character sheets).
@export var overlay_scale: float = 1.0
## Leg/arm gib draw extra on top of actor_mul. 1.0 leaves PR #65 art as-is.
@export var gib_scale: float = 1.0
## Uniform illustrated-wall extra. 1.0 leaves Airline Dr. / casino kits alone.
@export var barrier_scale: float = 1.0
## Grass Field: stack upright side-view segments instead of the 3/4 palisade.
@export var barrier_side_view: bool = false
## Hide the mid-field weapon flavor line ("Reliable 9mm...").
@export var hide_weapon_flavor: bool = false
## Contact-shadow alpha/size extra. 1.0 is Airline Dr.
@export var shadow_strength: float = 1.0
## If >= 0, HP bar sits this many px above the crown instead of 8× map scale.
@export var hp_bar_gap_px: float = -1.0
## If > 0, HP bar world Y is clamped so north bars stay under the title chip.
@export var hp_bar_min_world_y: float = 0.0
## If > 0, AUTO-FIRE button X. 0 keeps the default 820.
@export var hud_auto_fire_x: float = 0.0
## If > 0, AUTO-FIRE button Y. 0 keeps the default 616.
@export var hud_auto_fire_y: float = 0.0
## Extra world-X per spawn lane so a packed wave is not one column.
@export var spawn_lane_x_step: float = 0.0
## Collapse the trap placement strip during NIGHT (it is locked anyway).
@export var hide_trap_hud_at_night: bool = false

const BODY_WIDTH_PX := 24.0
const DEFAULT_CAMERA_CENTER := Vector2(640.0, 360.0)


func resolved_camera_center() -> Vector2:
	if camera_center == Vector2.ZERO:
		return DEFAULT_CAMERA_CENTER
	return camera_center


func resolved_camera_zoom() -> float:
	return camera_zoom if camera_zoom > 0.01 else 1.0


func resolved_camera_wide_zoom() -> float:
	var wide := camera_wide_zoom if camera_wide_zoom > 0.01 else 0.86
	var base := resolved_camera_zoom()
	## Wide is a zoom-out when threats close; never zoom in past the rest pose.
	return minf(wide, base)


func resolved_weave_amp() -> float:
	return weave_amp if weave_amp > 0.01 else 22.0


func spawn_jitter_offset() -> Vector2:
	var jx := maxf(0.0, spawn_jitter.x)
	var jy := maxf(0.0, spawn_jitter.y)
	return Vector2(randf() * jx, (randf() - 0.5) * jy)


func has_custom_wall_band() -> bool:
	return wall_top >= 0.0


func side_lane_offset(index: int) -> float:
	## Local X of a side-view lane relative to barricade_x. Near lane is 0.
	## Far lane is -wall_diagonal_px (west), so the wall recedes on a diagonal.
	if not barrier_side_view or wall_diagonal_px <= 1.0:
		return 0.0
	var n := maxi(BarricadeSystem.SECTION_COUNT - 1, 1)
	var t := clampf(float(index) / float(n), 0.0, 1.0)
	return -wall_diagonal_px * (1.0 - t)


func defense_lane_width_px() -> float:
	return maxf(0.0, defense_lane_body_widths) * BODY_WIDTH_PX


func resolved_player_max_x() -> float:
	if defense_lane_body_widths > 0.01:
		return player_min_x + defense_lane_width_px()
	return player_max_x


func defense_spawn_x() -> float:
	return player_min_x + defense_lane_width_px() * 0.5


func walkable_rect() -> Rect2:
	var x0 := minf(walkable_min_x, walkable_max_x)
	var y0 := minf(walkable_min_y, walkable_max_y)
	return Rect2(x0, y0, absf(walkable_max_x - walkable_min_x), absf(walkable_max_y - walkable_min_y))


func clamp_walkable(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, walkable_min_x, walkable_max_x),
		clampf(pos.y, walkable_min_y, walkable_max_y)
	)


func clamp_movement(pos: Vector2) -> Vector2:
	## Y stays on the solid deck / street. X may pass a breached bay into
	## the defender lane so zombies can walk through a gap.
	return Vector2(
		clampf(pos.x, walkable_min_x, maxf(walkable_max_x, breach_max_x)),
		clampf(pos.y, walkable_min_y, walkable_max_y)
	)


func actor_scale_mul(kind: String) -> float:
	match kind:
		"survivor", "player", "convict", "human":
			return survivor_scale if survivor_scale > 0.01 else 1.0
		"dog", "zombie_dog":
			return dog_scale if dog_scale > 0.01 else 1.0
		_:
			return zombie_scale if zombie_scale > 0.01 else 1.0


func weapon_scale_mul(weapon_id: String) -> float:
	if weapon_scale.has(weapon_id):
		return maxf(0.01, float(weapon_scale[weapon_id]))
	return 1.0


func trap_scale_mul(trap_id: String) -> float:
	if trap_scale.has(trap_id):
		return maxf(0.01, float(trap_scale[trap_id]))
	return 1.0


func fx_scale_mul() -> float:
	return fx_scale if fx_scale > 0.01 else 1.0


func overlay_scale_mul() -> float:
	return overlay_scale if overlay_scale > 0.01 else 1.0


func gib_scale_mul() -> float:
	return gib_scale if gib_scale > 0.01 else 1.0


func barrier_scale_mul() -> float:
	return barrier_scale if barrier_scale > 0.01 else 1.0


func walkable_contains(pos: Vector2, pad: float = 0.0) -> bool:
	return Rect2(
		walkable_min_x + pad,
		walkable_min_y + pad,
		maxf(1.0, walkable_max_x - walkable_min_x - pad * 2.0),
		maxf(1.0, walkable_max_y - walkable_min_y - pad * 2.0)
	).has_point(pos)


func is_dual_lane() -> bool:
	if dual_lanes:
		return true
	return barricade_ids.has("left") and barricade_ids.has("right")
