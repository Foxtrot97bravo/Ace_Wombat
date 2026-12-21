## A control for the landing tests: a fleet that puts a sunk craft's load
## ashore with the rest of its wave, as if it had beached.
extends "res://sim/pilots/fleet.gd"


func _loads_ashore(landing: Dictionary) -> Array:
	var kinds: Array = []
	for load in landing.loads:
		kinds += load
	return kinds
