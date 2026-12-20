## A control for the Breaking on hope test: a unit with its hope but without
## the True Star's break at 30 to 40 percent losses, so it fights on as long
## as its hope lasts.
extends "res://sim/pilots/hope.gd"


func configure(hope_numbers: Dictionary, unit_seed: int, members: Array) -> RefCounted:
	super.configure(hope_numbers, unit_seed, members)
	break_share = 2.0
	return self
