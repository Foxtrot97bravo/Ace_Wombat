## A control for the Stage 13 gate, never used in the game: a killcam that
## puts the burst where it last saw the killing missile, instead of where the
## sim says it went off. The killcam test must catch it.
extends "res://game/killcam.gd"


func build(history: RefCounted, make_world: Callable, victim_index: int, death: int) -> RefCounted:
	super.build(history, make_world, victim_index, death)
	if cause == Cause.MISSILE and missile_path.size() >= 2:
		fuse_at = missile_path[missile_path.size() - 2]
		missile_path[missile_path.size() - 1] = fuse_at
	return self
