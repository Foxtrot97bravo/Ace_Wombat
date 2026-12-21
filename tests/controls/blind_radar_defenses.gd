## A control for the bases tests: defenses whose radar sees nothing, so a
## raid is seen only when a crew around the base sees it.
extends "res://sim/pilots/defenses.gd"


func radar_sees(world: RefCounted, k: int) -> bool:
	return false
