## A control for the falling-back test: a wave that finds no spot to fall
## back to, and so goes home.
extends "res://sim/pilots/column.gd"


func _fall_back_spot() -> float:
	return -INF
