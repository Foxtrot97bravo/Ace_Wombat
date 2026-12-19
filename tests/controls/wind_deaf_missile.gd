## A control for the Stage 7 wind test, never used in the game: a missile deaf
## to the wind. It runs its rules on its velocity over the ground, as if the
## air were always still, so a crosswind never carries it. The wind test must
## catch it.
extends "res://sim/bodies/missile.gd"


func wind_here(_world: RefCounted) -> Vector3:
	return Vector3.ZERO
