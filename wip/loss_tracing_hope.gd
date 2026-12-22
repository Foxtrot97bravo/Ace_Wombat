## Scratch (Operation Poseidon's wip/): hope that prints each of the first
## unit's losses as they come: when, which member, its kind, and how far into
## cover it was. For the hope probe.
extends "res://wip/tracing_hope.gd"

var _gone: Dictionary = {}


func _count_losses(tick: int, members: Array) -> void:
	if unit_number <= 1:
		for i in members.size():
			if members[i].wrecked and not _gone.has(i):
				_gone[i] = true
				print("    unit %d lost %s %d at %.1f s (cover %.2f, broken %s)" % [unit_number, members[i].id, i,
					tick / 120.0, members[i].covered, broken])
	super._count_losses(tick, members)
