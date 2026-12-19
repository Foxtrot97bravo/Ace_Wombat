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


## Random dogfight flying that stays airborne, recorded. The scripted test
## pilot flies random turns, climbs and dives through the same controls a
## player uses; under 1,500 m above the ground it levels the wings and climbs
## until it's back above 2,500 m. Replays of the recording fly the same path
## open-loop.
static func airborne_flight(jets: int, ticks: int, seed_value: int) -> RefCounted:
	var TestWorlds: GDScript = load("res://tests/test_worlds.gd")
	var TestPilot: GDScript = load("res://tests/test_pilot.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var world: RefCounted = TestWorlds.jets(jets)
	var recording: RefCounted = InputRecording.new(jets)
	var pilots: Array = []
	var recovering: Array[bool] = []
	var next_change := PackedInt32Array()
	for j in jets:
		pilots.append(TestPilot.new(world.jets[j]))
		recovering.append(false)
		next_change.append(0)
	var inputs: Array = []
	inputs.resize(jets)
	for t in ticks:
		for j in jets:
			var jet: RefCounted = world.jets[j]
			var pilot: RefCounted = pilots[j]
			var clearance: float = jet.position.y - world.terrain.height_at(jet.position.x, jet.position.z)
			var was: bool = recovering[j]
			if clearance < 1500.0:
				recovering[j] = true
			elif clearance > 2500.0:
				recovering[j] = false
			if recovering[j] and not was:
				pilot.path(deg_to_rad(20.0))
				pilot.throttle = 1.0
			elif not recovering[j] and (was or t >= next_change[j]):
				next_change[j] = t + rng.randi_range(240, 720)
				pilot.throttle = rng.randf_range(0.6, 1.0)
				if rng.randf() < 0.5:
					pilot.level_turn(rng.randf_range(2.0, 6.0), 1.0 if rng.randf() < 0.5 else -1.0)
				else:
					pilot.path(deg_to_rad(rng.randf_range(-20.0, 25.0)), deg_to_rad(rng.randf_range(-60.0, 60.0)))
			inputs[j] = pilot.fly(jet, world)
		recording.append_flat(world.step(inputs))
	return recording
