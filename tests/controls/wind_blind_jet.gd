## A control for the Stage 12 gate, never used in the game: a jet whose
## aerodynamics forget the wind and fly on its ground speed, as if the air
## stood still. The wind test must catch it.
extends "res://sim/bodies/jet.gd"


func _read_air(world: RefCounted) -> void:
	super(world)
	_wind = Vector3.ZERO
	wind = Vector3.ZERO
