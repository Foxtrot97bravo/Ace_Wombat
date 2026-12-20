## A control for the Front Line ground test: ground cover that doesn't know
## where the roads are.
extends "res://sim/world/ground_cover.gd"


func on_road(x: float, z: float) -> bool:
	return false
