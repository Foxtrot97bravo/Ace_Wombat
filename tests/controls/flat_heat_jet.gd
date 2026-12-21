## A control for the Stage 9 heat gate, never used in the game: a jet whose
## heat ignores throttle and afterburner. The test must catch it.
extends "res://sim/bodies/jet.gd"


func heat() -> float:
	return 0.5
