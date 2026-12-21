## A control for the ship tests: a ship with no box, so bombs falling on it
## pass through where its hull should be.
extends "res://sim/bodies/ship.gd"


func configure(ship_id: String, data: Dictionary) -> RefCounted:
	super.configure(ship_id, data)
	half = Vector3.ZERO
	return self
