## A control for the Stage 8 replay test, never used in the game: a missile
## that does not keep its lock in the saved state. The replay test must catch
## it on the rewind.
extends "res://sim/bodies/missile.gd"


func write_state(out: PackedFloat64Array) -> void:
	var saved_target: int = target
	var saved_lost: bool = lock_lost
	target = -1
	lock_lost = false
	super(out)
	target = saved_target
	lock_lost = saved_lost
