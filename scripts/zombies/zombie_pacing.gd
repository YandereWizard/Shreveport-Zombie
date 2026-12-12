class_name ZombiePacing
extends RefCounted

## Walk-to-run distance pacing plus a rare late-night sprinter roll.
## Deterministic helpers take explicit elapsed/duration/roll values so tests
## can pin thresholds without depending on the RNG.

## Horizontal (or nearest-player) distance at which a shambler breaks into a run.
const RUN_PROXIMITY_PX := 280.0
## Fraction of `data.move_speed` while shambling toward the wall.
const WALK_SPEED_MULT := 0.42
## Fraction of `data.move_speed` once running (or as a late-night sprinter).
const RUN_SPEED_MULT := 1.0
## Fraction of `data.move_speed` while permanently crawling after a leg knockdown.
## ~28 px/s at the standard 40 px base — slower than a full run, faster than
## the old 8 px/s shuffle so crawlers still close on the barricade.
const CRAWL_SPEED_MULT := 0.70
## Chance a zombie spawns already running, after the night-time gate.
const SPRINTER_CHANCE := 0.05
## Sprinters are disabled until this fraction of the night has elapsed.
const SPRINTER_NIGHT_FRACTION := 0.45


static func should_run_at_distance(distance_px: float, already_running: bool = false, is_sprinter: bool = false) -> bool:
	if is_sprinter or already_running:
		return true
	return distance_px <= RUN_PROXIMITY_PX


static func should_spawn_sprinter(night_elapsed: float, night_duration: float, roll: float) -> bool:
	if night_duration <= 0.0:
		return false
	if night_elapsed < sprinter_unlocks_at(night_duration):
		return false
	return roll < SPRINTER_CHANCE


static func sprinter_unlocks_at(night_duration: float) -> float:
	return maxf(night_duration, 0.0) * SPRINTER_NIGHT_FRACTION


static func move_speed(base_speed: float, is_running: bool) -> float:
	return base_speed * (RUN_SPEED_MULT if is_running else WALK_SPEED_MULT)


static func crawl_speed(base_speed: float) -> float:
	return base_speed * CRAWL_SPEED_MULT


static func threat_distance(origin: Vector2, barricade_x: float, player_pos: Vector2 = Vector2(INF, INF)) -> float:
	var to_wall := absf(origin.x - barricade_x)
	if not is_finite(player_pos.x) or not is_finite(player_pos.y):
		return to_wall
	return minf(to_wall, origin.distance_to(player_pos))
