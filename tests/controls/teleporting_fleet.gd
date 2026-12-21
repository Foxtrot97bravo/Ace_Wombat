## A control for the landing tests: a fleet that puts each wave ashore the
## tick it embarks, before any of its craft has reached the beach.
extends "res://sim/pilots/fleet.gd"


func come_ashore(world: RefCounted) -> Array:
	var ashore: Array = []
	for landing in landings:
		if landing.done or not landing.sent:
			continue
		landing.done = true
		var kinds: Array = []
		for load in landing.loads:
			kinds += load
		var lanes: Array = []
		for c in landing.craft:
			lanes.append(craft_lane[c])
		ashore.append({"road": landing.road, "level": landing.level, "kinds": kinds,
			"ashore": ashore_line(lanes[lanes.size() - 1], lanes[0])})
	return ashore
