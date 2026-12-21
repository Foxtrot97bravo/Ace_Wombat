## A control for the Stage 9 sun gate, never used in the game: a world whose
## heat-seekers never see the sun. The test must catch it.
extends "res://sim/sim_world.gd"


func sun_heat(_way: Vector3) -> float:
	return -1.0
