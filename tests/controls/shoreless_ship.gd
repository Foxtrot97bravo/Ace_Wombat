## A control for the ship tests: a ship that never runs aground, so it sails
## on up the beach and over the land.
extends "res://sim/bodies/ship.gd"


func ashore(world: RefCounted, x: float, z: float, ahead: Vector3, v: float) -> bool:
	return false
