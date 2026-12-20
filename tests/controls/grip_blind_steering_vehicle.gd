## A control for the steering test: a vehicle that turns as tightly as its
## steering asks at any speed, as if its grip had no limit sideways.
extends "res://sim/bodies/vehicle.gd"


func turn_rate(steer: float, at_speed: float, on: Dictionary, normal: Vector3) -> float:
	if tracked:
		return steer * pivot_rate
	return at_speed * tan(steer * steer_max) / wheelbase
