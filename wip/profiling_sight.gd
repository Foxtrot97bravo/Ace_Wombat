## Scratch (Operation Poseidon's wip/): a crew's sight that counts what its
## looks cost: every line it checks (eyes to what it looks at) goes in
## `lines`, and the time in its listening, its looks for enemies and friends
## in `spent` (microseconds).
extends "res://sim/pilots/sight.gd"

static var lines: Array = []
static var spent: Dictionary = {}
static var record: bool = true


func sees(world: RefCounted, eyes: Vector3, at: Vector3, length: float, visibility: float) -> bool:
	if record:
		lines.append([eyes, at, minf(reach(length), visibility), length == FIGHTER_SIZE_M])
	return super.sees(world, eyes, at, length, visibility)


func _listen(world: RefCounted, vehicle: RefCounted, side: int) -> void:
	var t0: int = Time.get_ticks_usec()
	super._listen(world, vehicle, side)
	spent["listening"] = spent.get("listening", 0) + Time.get_ticks_usec() - t0


func _look_for_friends(world: RefCounted, vehicle: RefCounted, side: int, eyes: Vector3, visibility: float) -> void:
	var t0: int = Time.get_ticks_usec()
	super._look_for_friends(world, vehicle, side, eyes, visibility)
	spent["friends"] = spent.get("friends", 0) + Time.get_ticks_usec() - t0
