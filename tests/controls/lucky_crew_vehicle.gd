## A control for the bail-out test: a vehicle whose crew gets out even when
## one hit wrecks it outright.
extends "res://sim/bodies/vehicle.gd"


func take_hit(amount: float) -> void:
	var was: bool = wrecked
	super.take_hit(amount)
	if not was and wrecked and not abandoned and crew > 0:
		abandoned = true
		bail_pending = true
