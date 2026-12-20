## A control for the waves test: a wave whose fight is never over, so once
## set up it neither digs in nor drives on.
extends "res://sim/pilots/column.gd"


func _fight_over() -> bool:
	return false
