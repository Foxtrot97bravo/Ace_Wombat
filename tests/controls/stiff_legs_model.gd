## Control for the model's moving parts: the gear legs never squeeze, so on
## the runway the wheels sink into it as far as the sim's struts close. The
## parts test must catch it.
extends "res://game/models/jet_model.gd"


func advance(jet: RefCounted, world: RefCounted) -> void:
	super.advance(jet, world)
	for strut in _struts:
		strut.squeeze = 0.0
