## A control for the gunnery test: a vehicle whose turret and gun swing
## fifty times as fast as they can.
extends "res://sim/bodies/vehicle.gd"


func _work_gun(dt: float) -> void:
	super._work_gun(dt * 50.0)
