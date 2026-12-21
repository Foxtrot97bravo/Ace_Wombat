## A control for the landing tests: a fleet that sends every landing into the
## lanes nearest the beach exit at once, whoever holds them, so two craft can
## share a lane.
extends "res://sim/pilots/fleet.gd"


func _free_block(count: int) -> int:
	var exit_z: float = float(beach.exit[1])
	var best: int = 0
	var best_off: float = INF
	for b in lanes_z.size() - count + 1:
		var off: float = absf(0.5 * (lanes_z[b] + lanes_z[b + count - 1]) - exit_z)
		if off < best_off:
			best = b
			best_off = off
	return best
