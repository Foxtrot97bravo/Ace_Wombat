## A control for the helmsman tests: a helmsman that never takes the way off
## its ship at a still station: it stops pushing and lets it coast.
extends "res://sim/pilots/helmsman.gd"


func _hold_still(ship: RefCounted, v: float) -> void:
	drive.steer = 0.0
	drive.throttle = 0.0
