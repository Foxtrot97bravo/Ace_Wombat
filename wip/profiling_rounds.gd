## Scratch (Operation Poseidon's wip/): rounds that time their step into the
## profiling world's `spent`.
extends "res://sim/bodies/rounds.gd"

const ProfilingWorld = preload("res://wip/profiling_world.gd")


func step(world: RefCounted, from_positions: PackedVector3Array, from_orientations: Array) -> void:
	var t0: int = Time.get_ticks_usec()
	super.step(world, from_positions, from_orientations)
	ProfilingWorld.spent["rounds"] = ProfilingWorld.spent.get("rounds", 0) + Time.get_ticks_usec() - t0
