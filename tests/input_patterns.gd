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


## Smooth random flying like `random_flight`, by a scripted pilot who never
## lets the jet get low: under 1,500 m above the ground it levels the wings,
## goes to full throttle and climbs, until it's back above 2,500 m. The pilot
## flies through the same controls a player uses. Returns the recording, so
## replays fly the same airborne path open-loop.
static func airborne_flight(jets: int, ticks: int, seed_value: int) -> RefCounted:
	var TestWorlds: GDScript = load("res://tests/test_worlds.gd")
	var world: RefCounted = TestWorlds.jets(jets)
	var wander: RefCounted = random_flight(jets, ticks, seed_value)
	var recording: RefCounted = InputRecording.new(jets)
	var recovering: Array[bool] = []
	recovering.resize(jets)
	recovering.fill(false)
	for t in ticks:
		var flat: PackedFloat32Array = wander.flat_at(t)
		for j in jets:
			var jet: RefCounted = world.jets[j]
			var clearance: float = jet.position.y - world.terrain.height_at(jet.position.x, jet.position.z)
			if clearance < 1500.0:
				recovering[j] = true
			elif clearance > 2500.0 and jet.velocity.y > 0.0:
				recovering[j] = false
			if not recovering[j]:
				continue
			var up: Vector3 = jet.orientation * Vector3.UP
			var right: Vector3 = jet.orientation * Vector3.RIGHT
			var bank: float = atan2(-right.y, up.y)
			var o: int = j * SimInput.FIELDS
			flat[o] = 1.0 if absf(bank) < deg_to_rad(60.0) else 0.2
			flat[o + 1] = clampf(-bank * 1.5, -1.0, 1.0)
			flat[o + 2] = 0.0
			flat[o + 3] = 1.0
		world.step_flat(flat)
		recording.append_flat(flat)
	return recording
