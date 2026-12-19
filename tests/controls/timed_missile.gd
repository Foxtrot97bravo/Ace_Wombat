## A control for the Stage 7 gate, never used in the game: a missile with a
## hidden timer. After 20 s it ends itself and reports that it ran out of
## energy, the way timed arcade missiles vanish. The no-timers test must
## catch it.
extends "res://sim/bodies/missile.gd"

const LIFETIME_TICKS: int = 20 * 120


func out_of_energy() -> bool:
	return age >= LIFETIME_TICKS or super()
