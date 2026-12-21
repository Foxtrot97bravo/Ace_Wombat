## A control for the helmsman tests: a helmsman that sails for its route's
## end in a straight line from its start, never following the route between.
extends "res://sim/pilots/helmsman.gd"


func sail_route(points: Array, ship: RefCounted) -> void:
	super.sail_route([points[0], points[points.size() - 1]], ship)
