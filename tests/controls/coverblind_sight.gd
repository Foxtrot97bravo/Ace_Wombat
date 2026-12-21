## A control for the cover test: a crew who see a vehicle in cover as far
## as one in the open.
extends "res://sim/pilots/sight.gd"


func shown(other: RefCounted) -> float:
	return 2.0 * other.half.z
