## Scratch (Operation Poseidon's wip/): a crew's sight that times its looks
## into the profiling world's `spent`, for the war probe: the whole look under
## "crews' looks" (the listening every tick and the looks out every 24), and
## within it "listening". It changes nothing of the look itself, so its crews
## still look natively when handed the view.
extends "res://sim/pilots/sight.gd"

const ProfilingWorld = preload("res://wip/profiling_world.gd")


func look(world: RefCounted, vehicle: RefCounted, side: int) -> bool:
	var t0: int = Time.get_ticks_usec()
	var looked: bool = super.look(world, vehicle, side)
	ProfilingWorld.spent["crews' looks"] = ProfilingWorld.spent.get("crews' looks", 0) + Time.get_ticks_usec() - t0
	return looked


func _listen(world: RefCounted, vehicle: RefCounted, side: int) -> void:
	var t0: int = Time.get_ticks_usec()
	super._listen(world, vehicle, side)
	ProfilingWorld.spent["listening"] = ProfilingWorld.spent.get("listening", 0) + Time.get_ticks_usec() - t0
