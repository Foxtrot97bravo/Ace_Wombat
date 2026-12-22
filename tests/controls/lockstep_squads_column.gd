## A control for the infantry test: a wave whose squads move up two at a
## time, both squads of a pair running for the next line at once, with no
## closing up first.
extends "res://sim/pilots/column.gd"


func _bound_squads(next: float, stall: int) -> bool:
	var all_up: bool = true
	for pair in squad_pairs:
		pair.closing = false
		for k in [pair.front, pair.rear]:
			if k < 0 or not _in_the_line(k):
				continue
			_squad_to(k, next)
			if not _squad_up(k) and ticks - int(pair.gained) < stall:
				all_up = false
	return all_up
