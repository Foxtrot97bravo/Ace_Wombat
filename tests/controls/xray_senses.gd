## Control for the Stage 15 psychic-reactions test: senses whose eyes see
## every jet in the sky, at any range, through terrain, cloud, the sun's glare
## and the canopy's blind spots. A pilot flying on them reacts to what no
## pilot could have seen, and the test must catch it.
extends "res://sim/pilots/ai/senses.gd"


func _eyes_see(_eye: Vector3, _back: Quaternion, _point: Vector3, _spot_m: float, _in_sight: bool, _now: int, _vignette: float) -> bool:
	return true
