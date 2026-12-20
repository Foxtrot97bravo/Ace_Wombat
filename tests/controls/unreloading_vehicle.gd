## A control for the gunnery test: a vehicle whose gun is loaded again the
## tick after it fires.
extends "res://sim/bodies/vehicle.gd"


func arm(numbers: Dictionary, type_index: int) -> void:
	super.arm(numbers, type_index)
	reload_ticks = 1
