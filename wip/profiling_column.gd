## Scratch (Operation Poseidon's wip/): a column that times its gunners'
## share of its controls (_lay_guns, the gunners as they are) into the
## profiling world's `spent`, under "gunners".
extends "res://sim/pilots/column.gd"

const ProfilingWorld = preload("res://wip/profiling_world.gd")


func _lay_guns(drives: Array) -> void:
	var t0: int = Time.get_ticks_usec()
	super._lay_guns(drives)
	ProfilingWorld.spent["gunners"] = ProfilingWorld.spent.get("gunners", 0) + Time.get_ticks_usec() - t0
