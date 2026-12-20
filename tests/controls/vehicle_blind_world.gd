## A control for the vehicle strike test: a world whose bombs and rockets
## pass through vehicles, as if they weren't there.
extends "res://sim/sim_world.gd"


func _bomb_end(bomb: RefCounted, from: Vector3, solid_top: float) -> Variant:
	var keep: Array = vehicles
	vehicles = []
	var end: Variant = super._bomb_end(bomb, from, solid_top)
	vehicles = keep
	return end
