## A control for the Stage 11 gate, never used in the game: a jet killed on a
## timer. Its first hit starts a 2 s clock and it dies when the clock runs
## out, however many hits follow; hits do nothing else. The time-to-kill test
## must catch it.
extends "res://sim/bodies/jet.gd"

const KILL_TICKS: int = 240

var _since_hit: int = -1


func take_hit(_part: int, _damage: float) -> void:
	if _since_hit < 0:
		_since_hit = 0


func step(inputs: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	super(inputs, offset, dt, world)
	if _since_hit >= 0:
		_since_hit += 1
		if _since_hit >= KILL_TICKS:
			killed = true
