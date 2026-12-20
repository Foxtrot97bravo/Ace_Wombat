## A control for the Stage 10 strikes test, never used in the game: a world
## whose bombs and rockets can strike the jet that let them go. The test must
## catch it.
extends "res://sim/sim_world.gd"


func _jet_strike(bomb: RefCounted, from: Vector3, to: Vector3) -> Vector3:
	var launcher: int = bomb.launcher
	bomb.launcher = -1
	var out: Vector3 = super(bomb, from, to)
	bomb.launcher = launcher
	return out
