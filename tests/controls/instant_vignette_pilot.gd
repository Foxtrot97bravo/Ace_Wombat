## A control for the Stage 5 gate, never used in the game: a pilot whose
## vision narrows the moment the pull passes the onset G. The vignette test
## must catch it.
extends "res://sim/bodies/pilot_g.gd"


func configure(data: Dictionary) -> void:
	super(data)
	onset_s = 0.0
