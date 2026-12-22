## A control for the Breaking on hope test: a wave whose hope never runs out,
## deaf and blind to everything its crews see and hear, and without the True
## Star's break at 30 to 40 percent losses, so nothing ever breaks it: it
## fights on to its last vehicle.
extends "res://sim/pilots/hope.gd"


func update(tick: int, members: Array, sights: Array, looked: bool) -> bool:
	for sight in sights:
		sight.heard.clear()
		sight.cheered.clear()
	lost = 0
	for member in members:
		if member.wrecked:
			lost += 1
	return false
