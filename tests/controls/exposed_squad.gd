## A control for the infantry test: a squad whose men a blast kills as if
## they stood in the open whatever they do, and who stay bunched whatever
## order they're given.
extends "res://sim/bodies/squad.gd"


func exposure() -> float:
	return 1.0


func _walk(world: RefCounted, dt: float) -> void:
	super._walk(world, dt)
	spread = spread_close
