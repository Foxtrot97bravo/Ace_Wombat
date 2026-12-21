## A control for the ammunition test: a world whose supply trucks hand over
## ammunition to vehicles 50 m away.
extends "res://sim/sim_world.gd"


func _resupply() -> void:
	var numbers: Dictionary = _resupply_numbers.duplicate(true)
	numbers.reach_m = 50.0
	Resupply.step(self, numbers)
