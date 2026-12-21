## A control for the ship tests: a ship the water doesn't hold back once its
## engines stop, so it never slows: it coasts on as if on ice.
extends "res://sim/bodies/ship.gd"


func sail_speed(v: float, throttle: float, dt: float) -> float:
	if throttle == 0.0:
		return v
	return super.sail_speed(v, throttle, dt)
