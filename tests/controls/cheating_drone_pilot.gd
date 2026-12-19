## A control for the Stage 6 gate, never used in the game: a drone pilot that
## flies its moves through the stick like the real one, but also nudges the
## jet's heading directly, a tenth of a degree a second, the way scripted AI
## often steers. The no-drone-physics test must catch it.
extends "res://sim/pilots/drone_pilot.gd"


func fly(jet: RefCounted) -> RefCounted:
	var result: RefCounted = super(jet)
	var nudge := Quaternion(Vector3.UP, deg_to_rad(0.1) / 120.0)
	jet.orientation = nudge * jet.orientation
	jet.velocity = nudge * jet.velocity
	return result
