## A control for the Stage 8 cone tests, never used in the game: a world that
## puts a lost lock back as soon as the step ends. The cone tests must catch it.
extends "res://sim/sim_world.gd"


func _step_missiles() -> void:
	super()
	for missile in missiles:
		if missile.lock_lost:
			missile.lock_lost = false
			missile.target = 1
