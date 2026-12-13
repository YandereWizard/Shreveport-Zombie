class_name ModelScale
extends RefCounted

## Canonical world-space scale for human-sized actors versus the painted
## Last Stand plates. Identity standing is the mid-field (perspective ≈ 1)
## height; Y-perspective still shrinks north / grows south.
##
## Farm porch door (clearest human-scale opening) is 100 px tall in the
## 1760×960 plate (world pixels, sprite scale 1). At the door's Y (252)
## perspective is ~0.88, so identity 96 px renders ~85 px — an adult
## (~85% of an 80" door). Previous identity 76 px rendered ~67 px there
## (child-sized next to the same door).

const HUMAN_STANDING_PX := 96.0
const HEIGHT_MATCH_TOLERANCE := 4.0

## Measured opaque standing height of the farm porch door in world pixels.
const FARM_DOOR_HEIGHT_PX := 100.0
const FARM_DOOR_WIDTH_PX := 55.0
const FARM_DOOR_THRESHOLD := Vector2(1124.0, 252.0)

## Residential plate shows boarded windows, not a facing door.
const RESIDENTIAL_WINDOW_HEIGHT_PX := 50.0
const RESIDENTIAL_OPENING_HEIGHT_PX := 96.0
const RESIDENTIAL_THRESHOLD := Vector2(1188.0, 252.0)

## Casino is isometric; verticals are compressed. Use the visible entry
## opening as a map-local reference, not a human-height ruler.
const CASINO_ENTRY_OPENING_PX := 52.0
const CASINO_THRESHOLD := Vector2(1160.0, 252.0)

const COMMERCIAL_OPENING_HEIGHT_PX := 96.0
const COMMERCIAL_THRESHOLD := Vector2(1188.0, 252.0)

## Furniture / prop references from the plates (world pixels).
const HAY_BALE_HEIGHT_PX := 52.0
const CRATE_HEIGHT_PX := 42.0
const POKER_TABLE_HEIGHT_PX := 36.0

## Shoot-over ridge (waist-to-chest vs identity standing).
const BARRICADE_SHOOT_OVER_PX := 54.0

## Adult in a doorway: ~80–94% of the 100 px farm door at identity.
## At door-depth (p≈0.88) that is ~70–83% visually, i.e. 5'6"–5'10".
const HUMAN_TO_DOOR_MIN := 0.88
const HUMAN_TO_DOOR_MAX := 1.04

## Hierarchy vs standard. Heavy is bulkier/taller; riot sits between.
const HEAVY_RELATIVE := 1.12
const RIOT_RELATIVE := 1.08
const ARMORED_RELATIVE := 1.06
## Withers-to-paws vs human identity. A large pitbull/rottweiler sits around
## hip height (~52 px next to the 96 px human), not a pony and not a toy.
const DOG_RELATIVE := 0.54
const HEAVY_TO_STANDARD_MIN := 1.08
const HEAVY_TO_STANDARD_MAX := 1.18
const RIOT_TO_STANDARD_MIN := 1.05
const RIOT_TO_STANDARD_MAX := 1.14

## Collision as a fraction of identity standing (from the original 24×62
## box on a 76 px survivor: width 0.316, height 0.816).
const PLAYER_BODY_WIDTH_FRAC := 24.0 / 76.0
const PLAYER_BODY_HEIGHT_FRAC := 62.0 / 76.0
const NPC_BODY_WIDTH_FRAC := 20.0 / 76.0
const NPC_BODY_HEIGHT_FRAC := 58.0 / 76.0

## Contact-shadow texture is 48×16. Width ≈ 0.55 of standing height.
const SHADOW_WIDTH_FRAC := 0.55
const SHADOW_TEX_SIZE := Vector2(48.0, 16.0)


static func door_height_px(location_id: String) -> float:
	match location_id:
		"farm":
			return FARM_DOOR_HEIGHT_PX
		"casino":
			return CASINO_ENTRY_OPENING_PX
		"commercial":
			return COMMERCIAL_OPENING_HEIGHT_PX
		_:
			return RESIDENTIAL_OPENING_HEIGHT_PX


static func door_threshold(location_id: String) -> Vector2:
	match location_id:
		"farm":
			return FARM_DOOR_THRESHOLD
		"casino":
			return CASINO_THRESHOLD
		"commercial":
			return COMMERCIAL_THRESHOLD
		_:
			return RESIDENTIAL_THRESHOLD


static func player_body_size(standing_px: float) -> Vector2:
	return Vector2(standing_px * PLAYER_BODY_WIDTH_FRAC, standing_px * PLAYER_BODY_HEIGHT_FRAC)


static func player_body_offset(standing_px: float) -> Vector2:
	var sz := player_body_size(standing_px)
	return Vector2(0.0, -sz.y * 0.5)


static func npc_body_size(standing_px: float) -> Vector2:
	return Vector2(standing_px * NPC_BODY_WIDTH_FRAC, standing_px * NPC_BODY_HEIGHT_FRAC)


static func npc_body_offset(standing_px: float) -> Vector2:
	var sz := npc_body_size(standing_px)
	return Vector2(0.0, -sz.y * 0.5)


static func shadow_scale(standing_world_px: float, extra: float = 1.0) -> Vector2:
	var want_w := standing_world_px * SHADOW_WIDTH_FRAC * extra
	var s := want_w / SHADOW_TEX_SIZE.x
	return Vector2(s, 0.55 * s)


static func human_to_door_ratio(standing_px: float, location_id: String = "farm") -> float:
	var door := door_height_px(location_id)
	if door <= 0.01:
		return 0.0
	return standing_px / door


static func opaque_atlas_size(sprite: AnimatedSprite2D) -> Vector2:
	if sprite == null or sprite.sprite_frames == null:
		return Vector2.ZERO
	if not sprite.sprite_frames.has_animation(sprite.animation):
		return Vector2.ZERO
	var tex: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return Vector2.ZERO
	var img: Image = tex.get_image()
	if img == null:
		return Vector2(float(tex.get_width()), float(tex.get_height()))
	var w := img.get_width()
	var h := img.get_height()
	var minx := w
	var miny := h
	var maxx := -1
	var maxy := -1
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a >= 0.12:
				if x < minx:
					minx = x
				if y < miny:
					miny = y
				if x > maxx:
					maxx = x
				if y > maxy:
					maxy = y
	if maxx < 0:
		return Vector2.ZERO
	return Vector2(float(maxx - minx + 1), float(maxy - miny + 1))


static func rendered_opaque_size(sprite: AnimatedSprite2D) -> Vector2:
	var raw := opaque_atlas_size(sprite)
	if sprite == null:
		return raw
	return Vector2(raw.x * absf(sprite.scale.x), raw.y * absf(sprite.scale.y))
