## Scratch (Operation Poseidon's wip/): a crew's sight that times its looks
## into the profiling world's `spent`, for the war probe: the whole look under
## "crews' looks" (the listening every tick and the looks out every 24), and
## within it "listening"; and every list of its spotted contacts it makes
## ("spotted lists", how many under "spotted lists made", and those made
## while a gunner works under "spotted lists for gunners"). It changes
## nothing of the look itself, so its crews still look natively when handed
## the view.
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


func spotted() -> Array:
	var t0: int = Time.get_ticks_usec()
	var out: Array = super.spotted()
	var took: int = Time.get_ticks_usec() - t0
	ProfilingWorld.spent["spotted lists"] = ProfilingWorld.spent.get("spotted lists", 0) + took
	ProfilingWorld.spent["spotted lists made"] = ProfilingWorld.spent.get("spotted lists made", 0) + 1
	if ProfilingWorld.gunning:
		ProfilingWorld.spent["spotted lists for gunners"] = ProfilingWorld.spent.get("spotted lists for gunners", 0) + took
	return out
