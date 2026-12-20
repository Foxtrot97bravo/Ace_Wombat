## Control for the Stage 15 human-limits test: a brain that points the gun
## along the gunsight's true solution, worked out from the world itself at
## once, and never wanders off any line it means to fly. Its aim while firing
## is tighter than any human's, and the test must catch it.
extends "res://sim/pilots/ai/brain.gd"

const Gunsight = preload("res://sim/bodies/gunsight.gd")

var cheat_world: RefCounted


func _wandered(aim: Vector3) -> Vector3:
	return aim


func _sight_aim(seen: RefCounted, now: int) -> Array:
	var aimed: Array = super._sight_aim(seen, now)
	if cheat_world == null or seen.hud_target < 0 or seen.hud_target >= cheat_world.jets.size():
		return aimed
	var solved: Dictionary = Gunsight.solve(cheat_world, cheat_world.jets[index], cheat_world.jets[seen.hud_target])
	if solved["valid"]:
		aimed[0] = solved["aim"]
	return aimed
