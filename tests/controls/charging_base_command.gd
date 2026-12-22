## A control for the regrouping test: a base that pays again, a ticket for
## each vehicle and each squad, for whatever of its beaten waves got home and
## rides out with its next wave.
extends "res://sim/pilots/base_command.gd"


func _gather_home(r: int) -> Array:
	var home: Array = super._gather_home(r)
	if tickets >= 0:
		tickets = maxi(tickets - home[0].size() - home[1].size(), 0)
	return home
