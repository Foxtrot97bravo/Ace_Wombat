## A control for the cover test: a vehicle that takes its cover at once, on
## any ground, road included, and keeps it when it drives off.
extends "res://sim/bodies/vehicle.gd"


func _take_cover(surface: String, turn: float, dt: float) -> void:
	if cover_numbers.is_empty() or not (controls.buttons & DriveInput.COVER):
		return
	var deepest: bool = bool(controls.buttons & DriveInput.DIG)
	covered = float(cover_numbers.dug_in_share if deepest else cover_numbers.hull_down_share)
