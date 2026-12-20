## A control for the Stage 10 strikes test, never used in the game: a world
## whose bombs and rockets fly straight through jets, as they did before they
## could strike them. The test must catch it.
extends "res://sim/sim_world.gd"


func _jet_strike(_bomb: RefCounted, _from: Vector3, _to: Vector3) -> Vector3:
	return Vector3(-1.0, -1.0, -1.0)
