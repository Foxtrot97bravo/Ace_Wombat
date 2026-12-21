## A control for the ship tests: a ship with no water drag, held to its top
## speed by a speed cap instead. The cap is set to the speed the drag would
## have balanced its power at, so it ends up just as fast, but it gets there
## the wrong way.
extends "res://sim/bodies/ship.gd"

var cap: float = INF


func configure(ship_id: String, data: Dictionary) -> RefCounted:
	super.configure(ship_id, data)
	cap = float(data["top_speed_kn"]) * KNOT
	water_drag = 0.0
	return self


func sail_speed(v: float, throttle: float, dt: float) -> float:
	return clampf(super.sail_speed(v, throttle, dt), -cap, cap)
