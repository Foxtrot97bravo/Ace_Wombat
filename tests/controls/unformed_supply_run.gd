## A control for the supply tests: a supply run that leaves when it's due
## without waiting for its escorts to form up around it.
extends "res://sim/pilots/supply_run.gd"


func formed(world: RefCounted) -> bool:
	return true
