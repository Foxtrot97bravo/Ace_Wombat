## A control for the gunnery replay test: a vehicle that doesn't keep its
## turret's turn in its state, so a rewind starts it facing front.
extends "res://sim/bodies/vehicle.gd"


func read_state(src: PackedFloat64Array, offset: int) -> int:
	var next: int = super.read_state(src, offset)
	turret = 0.0
	return next
