## A control for the infantry test: a wave whose line moves up without
## waiting for its squads.
extends "res://sim/pilots/column.gd"


func _bound_squads(next: float, stall: int) -> bool:
	super._bound_squads(next, stall)
	return true
