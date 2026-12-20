## A control for the sight test: a crew that sees any distance along a clear
## line, however small the target.
extends "res://sim/pilots/sight.gd"


func sees(world: RefCounted, eyes: Vector3, at: Vector3, length: float, visibility: float) -> bool:
	return clear_line(world, eyes, at, world.tick)
