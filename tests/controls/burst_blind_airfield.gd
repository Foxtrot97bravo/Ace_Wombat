## A control for the bases tests: a flight line that never notices bursts on
## it, so craters and deck hits never close it.
extends "res://sim/pilots/airfield.gd"


func _on_it(world: RefCounted, end: Dictionary, at: Vector3) -> bool:
	return false
