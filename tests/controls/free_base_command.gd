## A control for the tickets test: a base that never pays for anything.
extends "res://sim/pilots/base_command.gd"


func spend(amount: int) -> bool:
	return true
