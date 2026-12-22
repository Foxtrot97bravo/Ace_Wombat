## A control for the Pulling back pays gate: a wave that pulls back only once
## its hope is all but gone (LATE_HOPE), as good as holding until it breaks.
extends "res://sim/pilots/column.gd"

const LATE_HOPE: float = 0.05


func _beaten() -> bool:
	return hope.hope <= LATE_HOPE and super._beaten()
