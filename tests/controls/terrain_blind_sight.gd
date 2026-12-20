## A control for the sight test: a crew that sees through the ground, as if
## nothing but distance and the weather stood in the way.
extends "res://sim/pilots/sight.gd"


func sees(world: RefCounted, eyes: Vector3, at: Vector3, length: float, visibility: float) -> bool:
	return eyes.distance_to(at) <= minf(reach(length), visibility) and world.sight_through(eyes, at, world.tick) >= SEE_THROUGH
