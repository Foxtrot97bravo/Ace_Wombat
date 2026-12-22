## A control for the infantry test: a wave whose squads never get off their
## vehicles when it sets up.
extends "res://sim/pilots/column.gd"


func _squad_sets_up(k: int) -> void:
	if squads[k].riding >= 0:
		leaders[k].stay()
		leaders[k].held = 0
		return
	super._squad_sets_up(k)
