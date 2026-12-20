## A control for the gunnery replay test: a vehicle that doesn't keep its
## turret's turn in its state, so a rewind starts it facing front.
extends "res://sim/bodies/vehicle.gd"


func write_state(out: PackedFloat64Array) -> void:
	var turned: float = turret
	turret = 0.0
	super.write_state(out)
	turret = turned
