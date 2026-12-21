## A control for the landing tests: a fleet that puts a wave's vehicles ashore
## a metre up from the waterline, in front of their craft, where the sand is
## still wet.
extends "res://sim/pilots/fleet.gd"


func ashore_line(last_lane: int, lead_lane: int) -> Array:
	var line: Array = []
	var step: int = 1 if lead_lane >= last_lane else -1
	for lane in range(last_lane, lead_lane + step, step):
		line.append([lanes_shore[lane] + 1.0, lanes_z[lane]])
	if line.size() == 1:
		line.push_front([line[0][0], line[0][1] - step * float(landing_numbers.lane_m)])
	return line
