## A control for the regrouping test: a base whose next wave leaves behind
## whatever of its beaten waves got home.
extends "res://sim/pilots/base_command.gd"


func _gather_home(_r: int) -> Array:
	return [[], []]
