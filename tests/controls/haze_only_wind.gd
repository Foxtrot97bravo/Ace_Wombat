## A control for the Stage 12 gate, never used in the game: sight that fades
## with distance alone, the same everywhere, as plain distance fog does. Cloud
## hides nothing more than clear air. The cloud test must catch it.
extends "res://sim/air/wind_field.gd"


func sight(from: Vector3, to: Vector3, _tick: int) -> float:
	return exp(-3.912 * from.distance_to(to) / clear_visibility)
