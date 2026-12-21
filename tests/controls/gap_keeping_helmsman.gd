## A control for the helmsman tests: a helmsman keeping station on a moving
## guide that only matches the guide's speed, so a gap it starts with it
## keeps.
extends "res://sim/pilots/helmsman.gd"


func _station_speed(guide_speed: float, behind: float) -> float:
	return clampf(guide_speed, 0.0, speed)
