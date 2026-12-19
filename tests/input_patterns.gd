## Seeded input patterns for gate tests.
extends RefCounted

const InputRecording = preload("res://sim/input_recording.gd")
const SimInput = preload("res://sim/sim_input.gd")


## Smooth, seeded random stick and throttle work, like a pilot throwing the jet around.
static func random_flight(jets: int, ticks: int, seed_value: int) -> RefCounted:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var recording: RefCounted = InputRecording.new(jets)
	var width: int = jets * SimInput.FIELDS
	var current := PackedFloat64Array()
	current.resize(width)
	var target := PackedFloat64Array()
	target.resize(width)
	var next_change := PackedInt32Array()
	next_change.resize(jets)
	var flat := PackedFloat32Array()
	flat.resize(width)
	for t in ticks:
		for j in jets:
			var o: int = j * SimInput.FIELDS
			if t >= next_change[j]:
				target[o] = rng.randf_range(-1.0, 1.0)
				target[o + 1] = rng.randf_range(-1.0, 1.0)
				target[o + 2] = rng.randf_range(-0.5, 0.5)
				target[o + 3] = rng.randf_range(0.3, 1.0)
				next_change[j] = t + rng.randi_range(36, 180)
			for f in 4:
				current[o + f] += (target[o + f] - current[o + f]) * 0.08
				flat[o + f] = current[o + f]
			flat[o + 4] = 0.0
		recording.append_flat(flat)
	return recording
