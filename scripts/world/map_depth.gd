class_name MapDepth
extends RefCounted

## Last Stand back-to-front depth stack. Every playable map places nodes
## into these bands so far scenery never sits on the combat lane, and the
## defender-side building never slides under the horizon/river/fields.
##
##   0 Far background  — sky, distant horizon, signature environment
##   1 Midground       — walkable ground + the edge that bounds it
##   2 Y-sorted play   — actors and barricades (DepthSort 10..4000)
##   3 Foreground      — playable building / facade on the defender side
##   4 HUD             — CanvasLayer, never a world sprite

const FAR_SKY := -40
const FAR_HORIZON := -36
const FAR_FEATURE := -32
const MID_GROUND := -20
const MID_EDGE := -18
const MID_SCENE := -16
const FOREGROUND := 6

const LAYER_FAR_SKY := "far_sky"
const LAYER_FAR_HORIZON := "far_horizon"
const LAYER_FAR_FEATURE := "far_feature"
const LAYER_MID_GROUND := "mid_ground"
const LAYER_MID_EDGE := "mid_edge"
const LAYER_MID_SCENE := "mid_scene"
const LAYER_FOREGROUND := "foreground"


static func z_for(layer: String) -> int:
	match layer:
		LAYER_FAR_SKY:
			return FAR_SKY
		LAYER_FAR_HORIZON:
			return FAR_HORIZON
		LAYER_FAR_FEATURE:
			return FAR_FEATURE
		LAYER_MID_GROUND:
			return MID_GROUND
		LAYER_MID_EDGE:
			return MID_EDGE
		LAYER_MID_SCENE:
			return MID_SCENE
		LAYER_FOREGROUND:
			return FOREGROUND
	return MID_SCENE


static func is_far_background(z: int) -> bool:
	return z <= FAR_FEATURE


static func is_midground(z: int) -> bool:
	return z >= MID_GROUND and z <= MID_SCENE


static func is_foreground_structure(z: int) -> bool:
	return z >= FOREGROUND and z < DepthSort.MIN_Z


static func stack_is_strict(far_z: int, ground_z: int, actor_z: int, structure_z: int) -> bool:
	## far-background < playable ground < Y-sorted actors ; structure sits
	## in front of the ground/environment and behind the HUD. Actors may
	## draw in front of the building so the defense lane stays readable.
	if not (far_z < ground_z):
		return false
	if not (ground_z < structure_z):
		return false
	if not (structure_z < DepthSort.MIN_Z):
		return false
	if actor_z < DepthSort.MIN_Z:
		return false
	return true
