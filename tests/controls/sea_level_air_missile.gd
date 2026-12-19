## A control for the Stage 7 gate, never used in the game: a missile that
## loses speed as if it were in sea-level air at every height, so thin air up
## high never helps it. The launch-matters test must catch it.
extends "res://sim/bodies/missile.gd"


func air_factor(_altitude: float) -> float:
	return 1.0
