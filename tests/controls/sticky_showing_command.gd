## A control for the naval gunfire tests: a base command whose troops, once
## they've shown the ships a target, keep it shown for its whole time,
## whether or not they still see it.
extends "res://sim/pilots/base_command.gd"


func _troops_see(key: String) -> Dictionary:
	return fleet.shown[key].seen
