## A control for the brake test: a vehicle whose brakes hold it still on any
## slope, however steep, once it has stopped.
extends "res://sim/bodies/vehicle.gd"


func next_speed(v: float, input: RefCounted, on: Dictionary, normal: Vector3, ahead: Vector3, height: float, dt: float) -> float:
	if v == 0.0 and input.brake > 0.0:
		return 0.0
	return super.next_speed(v, input, on, normal, ahead, height, dt)
