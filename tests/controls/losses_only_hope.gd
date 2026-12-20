## A control for the Breaking on hope test: a unit that breaks on its losses
## alone, at its 30 to 40 percent, deaf and blind to everything its crews
## see and hear.
extends "res://sim/pilots/hope.gd"


func update(tick: int, members: Array, sights: Array, looked: bool) -> bool:
	for sight in sights:
		sight.heard.clear()
		sight.cheered.clear()
	if broken:
		return false
	lost = 0
	for member in members:
		if member.wrecked:
			lost += 1
	if lost >= ceili(break_share * strength - 1e-6):
		broken = true
		broke_tick = tick
		lost_at_break = lost
		return true
	return false
