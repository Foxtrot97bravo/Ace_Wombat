## Scratch (Operation Poseidon's wip/): a column that times its parts into
## the profiling world's `spent`: its gunners (_lay_guns, the gunners as they
## are) under "gunners", and its drivers' march, hold, run, the trucks
## bringing up ammunition and the crews taking cover. The hold runs inside
## the march, and the trucks inside the hold, so those overlap. Its crews'
## sights time their looks (profiling_war_sight.gd).
extends "res://sim/pilots/column.gd"

const ProfilingWorld = preload("res://wip/profiling_world.gd")
const ProfilingLine = preload("res://wip/profiling_line.gd")
const ProfilingWarSight = preload("res://wip/profiling_war_sight.gd")


## Forms as a column does, then swaps each crew's sight for one that times
## itself, carrying over what forming set.
func form(members: Array, points: Array, data: Dictionary, sight_numbers: Dictionary = {}, column_side: int = 0) -> void:
	super.form(members, points, data, sight_numbers, column_side)
	var timed_line: RefCounted = ProfilingLine.new()
	timed_line.follow_line([_line.route, _line._along, _line._turns], vehicles[0])
	_line = timed_line
	for i in sights.size():
		var timed: RefCounted = ProfilingWarSight.new()
		timed.optics = sights[i].optics
		timed.reaction = sights[i].reaction
		timed.unit = sights[i].unit
		timed.phase = sights[i].phase
		sights[i] = timed


## column.gd's _lay_guns (as of d407570), with each gunner's controls timed
## by its vehicle's kind ("gunners: tank" and so on), the most one gunner
## took ("one gunner's most") and how many took over a millisecond ("gunners
## over 1 ms").
func _lay_guns(drives: Array) -> void:
	var t0: int = Time.get_ticks_usec()
	if gunners.is_empty():
		return
	var fight: bool = fighting()
	for i in vehicles.size():
		if gunners[i] == null:
			continue
		if fight and not vehicles[i].wrecked:
			var a: int = Time.get_ticks_usec()
			ProfilingWorld.gunning = true
			gunners[i].control(ticks, drives[i])
			ProfilingWorld.gunning = false
			var took: int = Time.get_ticks_usec() - a
			if vehicles[i].id == "anti_air_vehicle" and (took > 1000 or (ticks + i) % 24 == 0):
				var jets_seen: int = 0
				var vehicles_seen: int = 0
				for key in sights[i].contacts:
					var c: Dictionary = sights[i].contacts[key]
					if c.get("in_sight", false):
						if c.kind == "jet":
							jets_seen += 1
						else:
							vehicles_seen += 1
				ProfilingWorld.anti_air_calls.append([took, jets_seen, vehicles_seen, took > 1000])
				a = Time.get_ticks_usec() - took
			var key: String = "gunners: " + String(vehicles[i].id)
			ProfilingWorld.spent[key] = ProfilingWorld.spent.get(key, 0) + took
			ProfilingWorld.spent["one gunner's most"] = maxi(ProfilingWorld.spent.get("one gunner's most", 0), took)
			if took > 1000:
				ProfilingWorld.spent["gunners over 1 ms"] = ProfilingWorld.spent.get("gunners over 1 ms", 0) + 1
		else:
			drives[i].traverse = 0.0
			drives[i].elevate = 0.0
			drives[i].buttons &= ~DriveInput.FIRE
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
