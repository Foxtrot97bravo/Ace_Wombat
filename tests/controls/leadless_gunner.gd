## A control for the gunnery test: a gunner that aims where the target is,
## not where it will be when the shot gets there.
extends "res://sim/pilots/gunner.gd"


func lead_for(seen: Dictionary) -> Vector3:
	return Vector3.ZERO
