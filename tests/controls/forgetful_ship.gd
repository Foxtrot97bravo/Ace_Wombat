## A control for the ship replay test: a ship that doesn't keep its speed in
## its state, so a rewind starts it from a standstill.
extends "res://sim/bodies/ship.gd"


func write_state(out: PackedFloat64Array) -> void:
	var moving: float = speed
	speed = 0.0
	super.write_state(out)
	speed = moving
