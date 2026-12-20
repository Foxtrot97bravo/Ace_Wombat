## A control for the Stage 10 bombs-fall test, never used in the game: a bomb
## the wind doesn't carry. The test must catch it in a wind.
extends "res://sim/bodies/bomb.gd"


func wind_here(_world: RefCounted) -> Vector3:
	return Vector3.ZERO
