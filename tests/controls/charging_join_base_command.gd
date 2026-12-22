## A control for the Pulling back pays gate: a base that pays again, a ticket
## for each vehicle and each squad, for whatever of a wave that fell back
## joins its next wave, where they meet on the road or at home.
extends "res://tests/controls/charging_base_command.gd"


func _merge(world: RefCounted, h: int, c: int) -> void:
	var held: RefCounted = columns[h]
	var joining: int = 0
	for body in held.vehicles + held.squads:
		if not body.wrecked and not held.handed.has(body):
			joining += 1
	if tickets >= 0:
		tickets = maxi(tickets - joining, 0)
	super._merge(world, h, c)
