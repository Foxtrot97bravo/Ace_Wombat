## A control for the Stage 10 bombs-strike-trucks test, never used in the
## game: a world whose bombs fall through trucks to the ground. The test must
## catch it.
extends "res://sim/sim_world.gd"


func _bomb_end(bomb: RefCounted, from: Vector3, solid_top: float) -> Variant:
	var parked: Array = trucks
	trucks = []
	var end: Variant = super(bomb, from, solid_top)
	trucks = parked
	return end
