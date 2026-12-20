## A control for the column test: a column that never notices its scouts are
## gone, so it marches on at full speed without feeling its way.
extends "res://sim/pilots/column.gd"


func scouts_lost() -> bool:
	return false
