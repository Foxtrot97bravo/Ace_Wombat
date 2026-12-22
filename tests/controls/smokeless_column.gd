## A control for the falling-back test: a wave whose crews never throw their
## smoke.
extends "res://sim/pilots/column.gd"


func _throw_smoke(drives: Array) -> void:
	for i in vehicles.size():
		drives[i].buttons &= ~DriveInput.SMOKE
