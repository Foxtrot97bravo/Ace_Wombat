## Scratch (Operation Poseidon's wip/): a column's route line that times every
## nearest point it finds along itself into the profiling world's `spent`
## ("nearest along"), for the war probe. It changes nothing of the finding,
## so it still finds them natively.
extends "res://sim/pilots/road_driver.gd"

const ProfilingWorld = preload("res://wip/profiling_world.gd")


func nearest_along(p: Vector2) -> float:
	var t0: int = Time.get_ticks_usec()
	var out: float = super.nearest_along(p)
	ProfilingWorld.spent["nearest along"] = ProfilingWorld.spent.get("nearest along", 0) + Time.get_ticks_usec() - t0
	return out
