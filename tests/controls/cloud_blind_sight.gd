## A control for the sight test: a crew that sees through cloud and fog, only
## the ground and distance standing in the way.
extends "res://sim/pilots/sight.gd"


func sees(world: RefCounted, eyes: Vector3, at: Vector3, length: float, visibility: float) -> bool:
	return eyes.distance_to(at) <= reach(length) and world.terrain.first_hit(eyes, at) < 0.0 \
			and world.structures.first_hit(eyes, at, 0.0) < 0.0
