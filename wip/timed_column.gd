## Scratch (Operation Poseidon's wip/): a column that times its own parts, for
## the platoon probe.
extends "res://sim/pilots/column.gd"

static var lead_us: int = 0
static var march_us: int = 0
static var guns_us: int = 0


func _lead_squads() -> void:
	var t: int = Time.get_ticks_usec()
	super._lead_squads()
	lead_us += Time.get_ticks_usec() - t


func _march() -> Array:
	var t: int = Time.get_ticks_usec()
	var out: Array = super._march()
	march_us += Time.get_ticks_usec() - t
	return out


func _lay_guns(drives: Array) -> void:
	var t: int = Time.get_ticks_usec()
	super._lay_guns(drives)
	guns_us += Time.get_ticks_usec() - t
