## A control for the ammunition test: a vehicle that doesn't keep what's left
## of its load in its state, so a rewind starts it full.
extends "res://sim/bodies/vehicle.gd"


func read_state(src: PackedFloat64Array, offset: int) -> int:
	var next: int = super.read_state(src, offset)
	ammo = load_full
	return next
