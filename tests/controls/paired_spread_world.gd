## A control for the Stage 10 rocket spread test, never used in the game: a
## world whose rockets draw their spread from the tick they're fired on, so
## both rockets of a pair leave turned exactly alike. The test must catch it.
extends "res://sim/sim_world.gd"


func _rocket_spread(type: RefCounted, _rocket_id: int) -> Vector2:
	if type.dispersion <= 0.0:
		return Vector2.ZERO
	return Rocket.spread(tick, type.dispersion)
