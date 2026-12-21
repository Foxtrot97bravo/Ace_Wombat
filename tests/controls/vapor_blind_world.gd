## A control for the Stage 12 vapor test, never used in the game: a world
## whose heat-seekers ignore cloud. sight_through always returns 1, so a
## storm cell does not shorten their range. The vapor test must catch it.
extends "res://sim/sim_world.gd"


func sight_through(_a: Vector3, _b: Vector3, _at_tick: int) -> float:
	return 1.0
