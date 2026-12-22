## A control for the cover and column tests: a wave that stays on the road
## when it sets up or digs in and never takes cover.
extends "res://sim/pilots/column.gd"


func _take_places(at: float) -> void:
	super._take_places(at)
	for driver in drivers:
		driver.lane = 0.0


func _dig_in() -> void:
	super._dig_in()
	for i in drivers.size():
		drivers[i].lane = 0.0


func _take_cover(drives: Array) -> void:
	for drive in drives:
		drive.buttons &= ~(DriveInput.COVER | DriveInput.DIG)
