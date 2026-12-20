## A control for the Stage 10 strikes test, never used in the game: a world
## whose bombs and rockets burst on the jet they strike but forget which part
## they struck, so it takes only the blast, not the direct hit. The test must
## catch it.
extends "res://sim/sim_world.gd"


func _bomb_blast(bomb: RefCounted, end: Dictionary) -> Dictionary:
	var forgetful: Dictionary = end.duplicate()
	forgetful["jet"] = -1
	forgetful["part"] = -1
	return super(bomb, forgetful)
