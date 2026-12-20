## A control for the vehicle tests: a vehicle with no rolling resistance and
## no drag, held to its top speed by a speed cap instead. The cap is set to
## the speed rolling and drag would have balanced its power at, so it ends up
## just as fast, but it gets there the wrong way.
extends "res://sim/bodies/vehicle.gd"

var cap: float = INF


func forces(at_speed: float, input: RefCounted, on: Dictionary, normal: Vector3, ahead: Vector3, height: float) -> Vector2:
	var f: Vector2 = super.forces(at_speed, input, on, normal, ahead, height)
	var air: float = 0.5 * Atmosphere.density(height) * drag_area * at_speed * absf(at_speed)
	var brakes: float = input.brake * float(on["grip"]) * mass * SimConstants.GRAVITY * normal.y
	return Vector2(f.x + air, brakes)


func next_speed(v: float, input: RefCounted, on: Dictionary, normal: Vector3, ahead: Vector3, height: float, dt: float) -> float:
	return clampf(super.next_speed(v, input, on, normal, ahead, height, dt), -cap, cap)
