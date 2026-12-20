## A control for the Stage 10 rocket tests, never used in the game: a jet whose
## release button lets go of the next store whatever it is, so with rocket
## pods on the wings it drops a full pod before the bomb. The test must catch
## it.
extends "res://sim/bodies/jet.gd"


func _release_next_store() -> void:
	for i in loads.size():
		if loads[i] >= 0:
			release_store(i)
			return
