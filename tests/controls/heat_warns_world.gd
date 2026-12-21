## A control for the Stage 9 warning gates, never used in the game: a world
## where a heat-seeker warns like a radar missile. The tests must catch it.
extends "res://sim/sim_world.gd"


func _warns(_missile: RefCounted, _jet: RefCounted) -> bool:
	return true


func _launch_warns(_type: RefCounted, _jet: RefCounted) -> bool:
	return true
