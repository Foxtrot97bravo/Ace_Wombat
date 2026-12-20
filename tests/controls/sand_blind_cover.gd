## A control for the Front Line ground test: ground cover that doesn't know
## where the sand is.
extends "res://sim/world/ground_cover.gd"


func on_sand(x: float, z: float) -> bool:
	return false
