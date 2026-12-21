## A control for the ammunition test: a vehicle whose gun never runs dry.
extends "res://sim/bodies/vehicle.gd"


func arm(numbers: Dictionary, type_index: int) -> void:
	super.arm(numbers, type_index)
	load_full = -1
	ammo = -1
