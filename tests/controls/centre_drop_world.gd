## A control for the Stage 10 bombs-fall test, never used in the game: a
## world that lets its bombs go from the jet's centre at the jet's own
## velocity, not from the pylon with the jet's spin there. The test must
## catch it.
extends "res://sim/sim_world.gd"


func _drop_from(index: int, jet: RefCounted, _pylon: int, store_id: String) -> void:
	drop_bomb(bomb_type_index(store_id), index, jet.position, jet.velocity)
