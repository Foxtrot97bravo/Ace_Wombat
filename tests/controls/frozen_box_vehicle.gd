## A control for the vehicle strike test: a vehicle whose box is struck where
## it ended the tick, as if it had stood there all tick.
extends "res://sim/bodies/vehicle.gd"


func first_hit(a: Vector3, b: Vector3) -> float:
	return enters(local(a), local(b))
