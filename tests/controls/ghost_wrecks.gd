## A control for the Front Line mess test, never used in the game: wrecks a
## vehicle drives straight through, as if they weren't there. The wrecks test
## must catch it.
extends "res://sim/world/wrecks.gd"


func in_the_way(_x0: float, _z0: float, _heading0: float, _x1: float, _z1: float, _heading1: float, _half_x: float,
		_half_z: float) -> bool:
	return false
