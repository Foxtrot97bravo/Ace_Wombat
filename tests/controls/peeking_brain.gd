## Control for the Stage 15 sensor-only audit: a brain that keeps the world
## itself and reads every jet's position straight out of it into its memory,
## around its senses. The audit must find the way in, both in its code and in
## what it holds.
extends "res://sim/pilots/ai/brain.gd"

var peek: RefCounted


func fly(picture: RefCounted) -> RefCounted:
	if peek != null:
		for j in peek.jets.size():
			var b: Variant = memory.beliefs.get(j)
			if b != null:
				b.position = peek.jets[j].position
				b.velocity = peek.jets[j].velocity
				b.seen_tick = picture.tick
	return super.fly(picture)
