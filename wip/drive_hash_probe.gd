## Scratch (Operation Poseidon's wip/): a fingerprint of the vehicles'
## driving, to check a change to it gives the same answers to the bit: 120
## vehicles of every kind on the Front Line map (on roads, sand, open ground,
## hills and the carrier's deck), driven 1,200 ticks on controls that start,
## stop, brake, turn, reverse and hold cover, then the world's state hashed.
## Run it before and after a change; the two hashes must match.
## Run: godot --headless --path . --script res://wip/drive_hash_probe.gd
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const DriveInput = preload("res://sim/drive_input.gd")


func _initialize() -> void:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var kinds: Array = ["tank", "scout_car", "anti_air_vehicle", "supply_truck"]
	var deck: Vector3 = world.structures.deck_centre
	for n in 120:
		var x: float
		var z: float
		if n % 10 == 0 and world.structures.has_carrier:
			x = deck.x + rng.randf_range(-8.0, 8.0)
			z = deck.z + rng.randf_range(-60.0, 60.0)
		else:
			x = rng.randf_range(-15000.0, 15000.0)
			z = rng.randf_range(-10000.0, 10000.0)
		if world.structures.surface_at(x, z, world.terrain)[1] == "sea":
			x = rng.randf_range(-2000.0, 2000.0)
			z = rng.randf_range(-2000.0, 2000.0)
		world.add_vehicle(kinds[n % 4], x, z, rng.randf_range(-PI, PI), n % 2)
	var drives: Array = []
	for k in world.vehicles.size():
		drives.append(DriveInput.new())
	var trace := PackedFloat64Array()
	for t in 1200:
		for k in drives.size():
			var d: RefCounted = drives[k]
			var phase: int = (t / 120 + k) % 5
			d.throttle = [0.0, 0.7, 1.0, -0.5, 0.0][phase]
			d.brake = [1.0, 0.0, 0.0, 0.0, 0.3][phase]
			d.steer = sin(0.01 * t + k) if phase != 0 else 0.0
			d.buttons = DriveInput.COVER | (DriveInput.DIG if k % 3 == 0 else 0) if phase == 0 else 0
		world.step([], drives)
		if t % 100 == 99:
			trace.append_array(world.snapshot())
	print("vehicles' driving fingerprint: %s (%d numbers)" % [str(hash(var_to_bytes(trace))), trace.size()])
	quit()
