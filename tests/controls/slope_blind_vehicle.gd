## A control for the vehicle tests: a vehicle whose engine, brakes and
## rolling resistance work as if the ground were level, so slopes neither
## slow it nor speed it up.
extends "res://sim/bodies/vehicle.gd"


func forces(at_speed: float, input: RefCounted, on: Dictionary, normal: Vector3, ahead: Vector3, height: float) -> Vector2:
	return super.forces(at_speed, input, on, Vector3.UP, Vector3(ahead.x, 0.0, ahead.z).normalized(), height)
