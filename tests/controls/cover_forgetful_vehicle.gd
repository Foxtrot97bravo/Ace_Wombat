## A control for the cover test: a vehicle that doesn't keep its cover in its
## state, so a rewind starts it in the open.
extends "res://sim/bodies/vehicle.gd"


func read_state(src: PackedFloat64Array, offset: int) -> int:
	var next: int = super.read_state(src, offset)
	covered = 0.0
	return next
