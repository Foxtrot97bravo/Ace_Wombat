## Scratch (Operation Poseidon's wip/): what a tick of gun rounds costs with
## a merge's worth in the air. Puts the war probe's 16 jets over the middle of
## the canyon road and a number of rounds around them, flying at them from
## every side, and times the rounds' step part by part: the whole step, the
## step with no jets to check, and the parts of one round's tick on their own.
## Run: godot --headless --path . --script res://wip/rounds_probe.gd -- [rounds] [ticks]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const GunType = preload("res://sim/bodies/gun_type.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 2200
	var ticks: int = int(args[1]) if args.size() > 1 else 20
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var line: Array = RoadDriver.line_of(map.roads.canyon_road.points)
	var road: RefCounted = RoadDriver.new()
	road.route = line[0]
	road._along = line[1]
	var over: Vector2 = road.point_at(road.length() / 2.0)
	var middle := Vector3(over.x, 0.0, over.y)
	middle.y = world.terrain.height_at(middle.x, middle.z) + 1800.0
	var sides := PackedInt32Array()
	for i in 16:
		var jet: RefCounted = JetFactory.create("light_fighter")
		var at: Vector3 = middle + Vector3((i % 4) * 600.0 - 900.0, (i / 4) * 150.0, (i / 4) * 500.0 - 750.0)
		jet.place(at, Vector3(220.0, 0.0, 0.0), Quaternion.IDENTITY)
		world.add_jet(jet)
		sides.append(i % 2)
	world.jet_sides = sides
	print("terrain top %.0f m, the merge at %.0f m" % [world.terrain.max_height, middle.y])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var gun: int = world.gun_type_index(world.gun_types[0].id) if world.gun_types.size() > 0 else 0
	for n in count:
		var shooter: int = rng.randi_range(0, 15)
		var target: Vector3 = world.jets[rng.randi_range(0, 15)].position
		var from: Vector3 = world.jets[shooter].position + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(50.0, 1500.0)
		var v: Vector3 = (target - from).normalized() * rng.randf_range(900.0, 1100.0)
		world.rounds.add(n + 1, shooter, gun, from, v)
	var froms := PackedVector3Array()
	var orientations: Array = []
	for jet in world.jets:
		froms.append(jet.position)
		orientations.append(jet.orientation)
	var saved: PackedFloat64Array = PackedFloat64Array()
	world.rounds.write_state(saved)
	var t0: int = Time.get_ticks_usec()
	for k in ticks:
		world.rounds.step(world, froms, orientations)
	var full: float = (Time.get_ticks_usec() - t0) / 1000.0 / ticks
	var left: int = world.rounds.count()
	world.rounds.read_state(saved, 0)
	var jets: Array = world.jets
	world.jets = []
	t0 = Time.get_ticks_usec()
	for k in ticks:
		world.rounds.step(world, PackedVector3Array(), [])
	var no_jets: float = (Time.get_ticks_usec() - t0) / 1000.0 / ticks
	world.jets = jets
	print("%d rounds (%d left after %d ticks): %.3f ms a tick, %.3f ms with no jets to check (%.2f us a round, %.2f us with no jets)" % [
		count, left, ticks, full, no_jets, full * 1000.0 / count, no_jets * 1000.0 / count])
	world.rounds.read_state(saved, 0)
	var type: RefCounted = world.gun_types[gun]
	var n2: int = world.rounds.count()
	t0 = Time.get_ticks_usec()
	for i in n2:
		GunType.flight_step(world.rounds.positions[i], world.rounds.velocities[i], Vector3.ZERO,
			Atmosphere.density(world.rounds.positions[i].y) / 1.225, type.drag_per_m, 1.0 / 120.0)
	print("  flight step and density: %.2f us a round" % [(Time.get_ticks_usec() - t0) / float(n2)])
	t0 = Time.get_ticks_usec()
	for i in n2:
		Atmosphere.density(world.rounds.positions[i].y)
	print("  density alone: %.2f us a round" % [(Time.get_ticks_usec() - t0) / float(n2)])
	quit()
