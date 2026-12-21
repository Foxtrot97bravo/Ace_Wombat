## A control for the Stage 9 line-of-sight gate, never used in the game: a
## radar lock that ignores terrain. The test must catch it.
extends "res://sim/sim_world.gd"


func clear_sight(_a: Vector3, _b: Vector3) -> bool:
	return true
