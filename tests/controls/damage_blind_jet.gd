## A control for the Stage 9 burning-jet gate, never used in the game: a jet
## whose heat ignores damage. The test must catch it.
extends "res://sim/bodies/jet.gd"


func heat() -> float:
	return 0.2 + core_spool * 0.5 + afterburner * 1.5
