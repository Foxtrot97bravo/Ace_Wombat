## A control for the bases tests: a match that ends on a clock, after two
## hours, whether or not a base has fallen.
extends "res://sim/pilots/match.gd"

const ENDS_AFTER_TICKS: int = 2 * 3600 * 120


func update(world: RefCounted) -> bool:
	if not over and world.tick >= ENDS_AFTER_TICKS:
		over = true
		ended_at = world.tick
		return true
	return super.update(world)
