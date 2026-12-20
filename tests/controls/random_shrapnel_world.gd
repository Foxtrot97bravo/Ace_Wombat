## A control for the Stage 10 Bombs test, never used in the game: a world
## whose bomb blasts throw random shrapnel. Each truck takes its distance's
## damage times a random share from 0.5 to 1.5. The test must catch it.
extends "res://sim/sim_world.gd"


func _bomb_blast(bomb: RefCounted, end: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([bomb.id, tick])
	var handed: Dictionary = {}
	for k in trucks.size():
		var amount: float = bomb.type.direct_hit if k == end.truck \
				else BombBlast.at_distance(bomb.type, BombBlast.truck_distance(trucks[k], end.at, bomb.type.up_share))
		amount *= rng.randf_range(0.5, 1.5)
		if amount > 0.0:
			trucks[k].take_hit(amount)
			handed[k] = amount
	return {"trucks": handed, "jets": {}}
