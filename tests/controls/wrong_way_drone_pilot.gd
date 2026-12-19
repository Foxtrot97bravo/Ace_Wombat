## A control for the Stage 6 gate, never used in the game: a drone pilot that
## defends like the real one but breaks away from the threat instead of into
## it. The reactive-moves test must catch it.
extends "res://sim/pilots/drone_pilot.gd"


func _defence(jet: RefCounted, dt: float) -> int:
	var was_breaking: bool = _breaking
	var chosen: int = super(jet, dt)
	if chosen == Move.BREAK and not was_breaking:
		_break_direction = -_break_direction
	return chosen
