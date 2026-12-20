## A control for the gunnery test: a gunner that keeps firing at a target its
## crew has lost sight of, where it remembers it.
extends "res://sim/pilots/gunner.gd"


func engages(seen: Dictionary) -> bool:
	return seen.kind == hunts
