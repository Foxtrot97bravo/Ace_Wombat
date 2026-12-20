## A control for the Stage 11 gate, never used in the game: tracers drawn as
## straight lines from the muzzle along each round's first velocity, the way
## laser-beam tracers are often drawn. They ignore drop and drag, so they
## don't lie on the rounds' true paths. The tracer test must catch it.
extends "res://game/test_range/tracer_paths.gd"

const LENGTH_S: float = 4.0


func update(world: RefCounted) -> void:
	var rounds: RefCounted = world.rounds
	for end in rounds.ends:
		ended[end.id] = end.tick
	for i in rounds.count():
		var id: int = rounds.ids[i]
		if not paths.has(id):
			var start: Vector3 = rounds.positions[i]
			paths[id] = PackedVector3Array([start, start + rounds.velocities[i] * LENGTH_S])
