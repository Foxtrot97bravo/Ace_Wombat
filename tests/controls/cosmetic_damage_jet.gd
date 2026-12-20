## A control for the Stage 10 gate, never used in the game: damage that's only
## for show. Hits are counted against the parts and can still end the jet,
## but a hit wing or engine flies exactly as before. The readable-hits test
## must catch it.
extends "res://sim/bodies/jet.gd"


func afterburner_peak() -> float:
	return thrust_afterburner


func _update_damage() -> void:
	_roll_power = 1.0
