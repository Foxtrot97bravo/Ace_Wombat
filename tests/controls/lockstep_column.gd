## A control for the column test: a column whose pairs' two tanks move up
## together, neither covering the other.
extends "res://sim/pilots/column.gd"


func _bound() -> void:
	super._bound()
	for pair in pairs:
		if pair.rear >= 0 and not vehicles[pair.front].wrecked and not vehicles[pair.rear].wrecked:
			drivers[pair.rear].stop_at = drivers[pair.front].stop_at
