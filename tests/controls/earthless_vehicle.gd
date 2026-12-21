## A control for the cover test: a vehicle that takes cover but has no earth
## around it, so whatever reaches its box strikes it.
extends "res://sim/bodies/vehicle.gd"


func strikes_earth(a: Vector3, b: Vector3, t: float) -> bool:
	return false
