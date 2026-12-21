## A control for the Stage 9 flare gates, never used in the game: a world
## whose heat-seekers never see a flare. The tests must catch it.
extends "res://sim/sim_world.gd"


func _hottest_flare(_missile: RefCounted, _way: Vector3) -> int:
	return -1
