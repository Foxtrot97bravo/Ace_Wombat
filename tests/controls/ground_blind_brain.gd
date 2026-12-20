## Control for the Stage 15 no-dumb-deaths test: a brain that flies its
## maneuvers with no thought for the ground under them.
extends "res://sim/pilots/ai/brain.gd"


func _keep_clear_of_ground(_own: RefCounted, cmd: RefCounted, _now: int) -> RefCounted:
	return cmd
