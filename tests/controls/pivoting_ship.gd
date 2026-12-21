## A control for the ship tests: a ship whose rudder turns it at the rate it
## would at its top speed, whatever its speed, so it turns standing still and
## sails a tighter circle slower.
extends "res://sim/bodies/ship.gd"

var top_speed: float = 1.0


func configure(ship_id: String, data: Dictionary) -> RefCounted:
	super.configure(ship_id, data)
	top_speed = float(data["top_speed_kn"]) * KNOT
	return self


func rudder_turn(rudder: float, v: float) -> float:
	return rudder * top_speed / turn_radius


func drive(flat: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	super.drive(flat, offset, dt, world)
	if speed == 0.0 and not wrecked:
		heading = wrapf(heading + rudder_turn(controls.steer, 0.0) * dt, -PI, PI)
