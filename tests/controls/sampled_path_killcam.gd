## A control for the Stage 13 gate, never used in the game: a killcam that
## saves memory by keeping only every 4th point of the killing missile's path.
## The killcam test must catch it.
extends "res://game/killcam.gd"

const KEEP_EVERY: int = 4


func build(history: RefCounted, make_world: Callable, victim_index: int, death: int) -> RefCounted:
	super.build(history, make_world, victim_index, death)
	if cause == Cause.MISSILE:
		var kept := PackedVector3Array()
		for i in missile_path.size() - 1:
			if i % KEEP_EVERY == 0:
				kept.append(missile_path[i])
		kept.append(fuse_at)
		missile_path = kept
	return self
