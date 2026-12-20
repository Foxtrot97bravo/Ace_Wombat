## A control for the Stage 10 Bombs test, never used in the game: a world
## whose bomb blasts hurt only the one truck nearest the burst. The test must
## catch it.
extends "res://sim/sim_world.gd"


func _bomb_blast(bomb: RefCounted, end: Dictionary) -> Dictionary:
	var nearest: int = -1
	var least: float = INF
	for k in trucks.size():
		var d: float = 0.0 if k == end.truck else BombBlast.truck_distance(trucks[k], end.at, bomb.type.up_share)
		if d < least:
			least = d
			nearest = k
	if nearest < 0:
		return {"trucks": {}, "jets": {}}
	var amount: float = bomb.type.direct_hit if nearest == end.truck else BombBlast.at_distance(bomb.type, least)
	trucks[nearest].take_hit(amount)
	return {"trucks": {nearest: amount}, "jets": {}}
