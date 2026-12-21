## A control for the Stage 8 lead test, never used in the game: a missile that
## steers for where the target is, not where it is going. The lead test must
## catch it.
extends "res://sim/bodies/missile.gd"


func lead_point(jet: RefCounted, _speed: float) -> Vector3:
	return jet.position
