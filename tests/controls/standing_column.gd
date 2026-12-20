## A control for the Breaking on hope test: a column whose break changes
## nothing. Broken, it holds its place and fights on, as if nobody had told
## its crews.
extends "res://sim/pilots/column.gd"


func _run_home() -> void:
	broken = true


func fighting() -> bool:
	return true


func control() -> Array:
	var was: bool = broken
	broken = false
	var drives: Array = super.control()
	broken = was
	return drives
