## A control for the waves test: a wave that always counts itself spent, so
## it digs in after every fight however fresh it is.
extends "res://sim/pilots/column.gd"


func _spent() -> bool:
	return true
