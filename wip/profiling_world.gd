## Scratch (Operation Poseidon's wip/): a world that times the parts of its
## step it can reach: the missiles, the falling bodies (bombs, rockets and
## shells, and their blasts), the resupply. The war probe reads `spent` each
## tick (microseconds) and clears it.
extends "res://sim/sim_world.gd"

static var spent: Dictionary = {}


static func clear() -> void:
	spent = {"missiles": 0, "falling": 0, "resupply": 0, "rounds": 0}


func _step_missiles() -> void:
	var t0: int = Time.get_ticks_usec()
	super._step_missiles()
	spent["missiles"] = spent.get("missiles", 0) + Time.get_ticks_usec() - t0


func _step_falling(bodies: Array, ends: Array) -> Array:
	var t0: int = Time.get_ticks_usec()
	var out: Array = super._step_falling(bodies, ends)
	spent["falling"] = spent.get("falling", 0) + Time.get_ticks_usec() - t0
	return out


func _resupply() -> void:
	var t0: int = Time.get_ticks_usec()
	super._resupply()
	spent["resupply"] = spent.get("resupply", 0) + Time.get_ticks_usec() - t0
