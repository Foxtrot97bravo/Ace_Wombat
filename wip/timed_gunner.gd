## Scratch (Operation Poseidon's wip/): a gunner that times its controls, for
## the platoon probe (the gunner itself is used as it is).
extends "res://sim/pilots/gunner.gd"

static var control_us: int = 0
static var calls: int = 0


func control(tick: int, drive: RefCounted) -> void:
	var t: int = Time.get_ticks_usec()
	super.control(tick, drive)
	control_us += Time.get_ticks_usec() - t
	calls += 1
