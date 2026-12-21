## Scratch (Operation Poseidon's wip/): a column that times its parts into
## the profiling world's `spent`: its gunners (_lay_guns, the gunners as they
## are) under "gunners", and its drivers' march, hold, run, the trucks
## bringing up ammunition and the crews taking cover. The hold runs inside
## the march, and the trucks inside the hold, so those overlap. Its crews'
## sights time their looks (profiling_war_sight.gd).
extends "res://sim/pilots/column.gd"

const ProfilingWorld = preload("res://wip/profiling_world.gd")
const ProfilingWarSight = preload("res://wip/profiling_war_sight.gd")


## Forms as a column does, then swaps each crew's sight for one that times
## itself, carrying over what forming set.
func form(members: Array, points: Array, data: Dictionary, sight_numbers: Dictionary = {}, column_side: int = 0) -> void:
	super.form(members, points, data, sight_numbers, column_side)
	for i in sights.size():
		var timed: RefCounted = ProfilingWarSight.new()
		timed.optics = sights[i].optics
		timed.reaction = sights[i].reaction
		timed.unit = sights[i].unit
		timed.phase = sights[i].phase
		sights[i] = timed


func _lay_guns(drives: Array) -> void:
	var t0: int = Time.get_ticks_usec()
	super._lay_guns(drives)
	ProfilingWorld.spent["gunners"] = ProfilingWorld.spent.get("gunners", 0) + Time.get_ticks_usec() - t0


func _march() -> Array:
	var t0: int = Time.get_ticks_usec()
	var out: Array = super._march()
	ProfilingWorld.spent["march"] = ProfilingWorld.spent.get("march", 0) + Time.get_ticks_usec() - t0
	return out


func _hold() -> Array:
	var t0: int = Time.get_ticks_usec()
	var out: Array = super._hold()
	ProfilingWorld.spent["hold"] = ProfilingWorld.spent.get("hold", 0) + Time.get_ticks_usec() - t0
	return out


func _run() -> Array:
	var t0: int = Time.get_ticks_usec()
	var out: Array = super._run()
	ProfilingWorld.spent["run"] = ProfilingWorld.spent.get("run", 0) + Time.get_ticks_usec() - t0
	return out


func _bring_up_ammunition() -> void:
	var t0: int = Time.get_ticks_usec()
	super._bring_up_ammunition()
	ProfilingWorld.spent["trucks"] = ProfilingWorld.spent.get("trucks", 0) + Time.get_ticks_usec() - t0


func _take_cover(drives: Array) -> void:
	var t0: int = Time.get_ticks_usec()
	super._take_cover(drives)
	ProfilingWorld.spent["cover"] = ProfilingWorld.spent.get("cover", 0) + Time.get_ticks_usec() - t0


func look(world: RefCounted) -> void:
	var t0: int = Time.get_ticks_usec()
	super.look(world)
	ProfilingWorld.spent["column look"] = ProfilingWorld.spent.get("column look", 0) + Time.get_ticks_usec() - t0
