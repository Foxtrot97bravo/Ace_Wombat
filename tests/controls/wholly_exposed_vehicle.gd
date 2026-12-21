## A control for the cover test: a vehicle in cover that a blast still
## reaches all of, as if no earth stood between them.
extends "res://sim/bodies/vehicle.gd"


func exposed_half() -> Vector3:
	return half


func exposed_local_at(point: Vector3, share: float) -> Vector3:
	return local_at(point, share)
