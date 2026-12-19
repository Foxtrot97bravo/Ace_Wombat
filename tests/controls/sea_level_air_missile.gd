## A control for the Stage 7 gate, never used in the game: a missile that
## flies in sea-level air at every height, so its drag and lift ignore how
## thin the air gets up high. The launch-matters test must catch it.
extends "res://sim/bodies/missile.gd"


func air_at(altitude: float) -> Vector2:
	return Vector2(1.225, super(altitude).y)
