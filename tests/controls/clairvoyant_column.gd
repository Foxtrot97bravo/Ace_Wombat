## A control for the column sight test: a column that reads where every
## enemy vehicle is straight from the world, not through its crews' sights.
extends "res://sim/pilots/column.gd"


func look(world: RefCounted) -> void:
	for k in world.vehicles.size():
		if world.vehicle_sides[k] >= 0 and world.vehicle_sides[k] != side:
			var at: Vector3 = world.vehicles[k].position
			report_contact(_line._project(Vector2(at.x, at.z), 0, _line.route.size() - 1))
