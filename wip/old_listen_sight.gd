## Scratch (Operation Poseidon's wip/): a crew's sight that listens the way
## sight.gd did before its landings were sorted by place and side (as of
## ed6b59e): every landing, one by one. The listening probe runs it beside
## the new one to check they hear and see exactly the same.
extends "res://sim/pilots/sight.gd"


func _listen(world: RefCounted, vehicle: RefCounted, side: int) -> void:
	var landings: Array = landings_of(world)
	if landings.is_empty():
		return
	var here: Vector3 = vehicle.centre()
	for landing in landings:
		var at: Vector3 = landing[2]
		if landing[5] == side:
			if landing[4] == "jet" and strike_m > 0.0:
				for seen in contacts.values():
					if seen.kind == "vehicle" and seen.in_sight and seen.get("spotted", false) \
							and not seen.get("wrecked", false) and seen.at.distance_to(at) <= strike_m:
						cheered.append({"key": landing[0], "kind": landing[1]})
						break
			continue
		var d: float = here.distance_to(at)
		if d <= hear_m:
			heard.append({"key": landing[0], "kind": landing[1], "at": at, "d": d, "by": landing[3], "by_kind": landing[4]})
