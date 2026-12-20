## A control for the vehicle replay test: a vehicle that doesn't keep its
## speed in its state, so a rewind starts it from a standstill.
extends "res://sim/bodies/vehicle.gd"


func write_state(out: PackedFloat64Array) -> void:
	var moving: float = speed
	speed = 0.0
	super.write_state(out)
	speed = moving
