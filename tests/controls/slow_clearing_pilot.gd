## A control for the Stage 5 gate, never used in the game: a pilot whose
## vision takes three seconds to clear. The vignette test must catch it.
extends "res://sim/bodies/pilot_g.gd"


func configure(data: Dictionary) -> void:
	super(data)
	clear_s = 3.0
