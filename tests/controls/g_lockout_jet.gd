## A control for the Stage 5 gate, never used in the game: a jet whose stick
## goes soft as the pilot's G meter fills, the classic stamina lockout. The
## no-lockout test must catch it.
extends "res://sim/bodies/jet.gd"


func step(inputs: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	var weakened := inputs.duplicate()
	var grip: float = 1.0 - 0.5 * pilot.strain()
	weakened[offset] *= grip
	weakened[offset + 1] *= grip
	super(weakened, offset, dt, world)
