## A control for the infantry test: a hope blind to infantry, counting
## neither its own men lost nor enemy squads seen running.
extends "res://sim/pilots/hope.gd"


func configure(hope_numbers: Dictionary, unit_seed: int, members: Array) -> RefCounted:
	super.configure(hope_numbers, unit_seed, members)
	man_share = 0.0
	return self


func _see_runners(members: Array, seen: Dictionary) -> void:
	var vehicles_only: Dictionary = {}
	for key in seen:
		if seen[key].kind != "squad":
			vehicles_only[key] = seen[key]
	super._see_runners(members, vehicles_only)
