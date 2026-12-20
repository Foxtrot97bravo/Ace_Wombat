## A control for the vehicle tests: a vehicle that rolls and grips on every
## surface as it does on a road, so open ground and sand don't slow it.
extends "res://sim/bodies/vehicle.gd"


func cover(surface: String) -> Dictionary:
	return ground_table["road"]
