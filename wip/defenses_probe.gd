## Scratch (Operation Poseidon's wip/): the land side's defenses on the Front
## Line map against one enemy jet, a light fighter flown by a drone pilot
## straight and level from far out in the west at the airbase. Prints when a
## raid is first seen (by the radar or by eye) and how far out the jet was,
## when each armed site first fired, and the rounds that hit it. With "noradar"
## the radar is wrecked first.
## Run: godot --headless --path . --script res://wip/defenses_probe.gd -- [height m] [offset m] [noradar]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const Defenses = preload("res://sim/pilots/defenses.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var height: float = float(args[0]) if args.size() > 0 else 1500.0
	var offset: float = float(args[1]) if args.size() > 1 else 300.0
	var no_radar: bool = args.has("noradar")
	var world: RefCounted = TestWorlds.front_line()
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/defenses.json")
	var defenses: RefCounted = Defenses.new().configure(world, numbers.front_line, 0, DataFiles.load_json("res://data/ground/sights.json"),
			float(numbers.raid_over_s))
	if no_radar:
		for k in defenses.radars:
			world.vehicles[k].take_hit(INF)
	var speed: float = 220.0
	var jet: RefCounted = JetFactory.create("light_fighter")
	jet.place(Vector3(-16500.0, height, offset), Vector3(speed, 0.0, 0.0), Quaternion(Vector3.UP, -PI * 0.5))
	jet.core_spool = 0.8
	world.add_jet(jet)
	jet.measure(world)
	world.jet_sides = PackedInt32Array([1])
	var pilot: RefCounted = DronePilot.new()
	pilot.altitude = height
	pilot.speed = speed
	pilot.heading = PI * 0.5
	pilot.start(DronePilot.Move.STRAIGHT)
	var radar_at: Vector3 = world.vehicles[defenses.radars[0]].position if not defenses.radars.is_empty() else Vector3.ZERO
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var first_fired: Dictionary = {}
	var hits: Dictionary = {}
	var called: int = -1
	var started: int = Time.get_ticks_msec()
	for t in 160 * 120:
		defenses.look(world)
		if called < 0 and defenses.scramble_called() >= 0:
			called = defenses.scramble_called()
			print("%.1f s: raid seen %s, the jet %.1f km from the radar, %.1f km from the airbase core" % [t / 120.0,
				"by the radar" if defenses.raid_by_radar else "by eye", jet.position.distance_to(radar_at) / 1000.0,
				Vector2(jet.position.x, jet.position.z).distance_to(Vector2(8800.0, 0.0)) / 1000.0])
		defenses.control(drives)
		world.step([pilot.fly(jet)], drives)
		for k in defenses.crews:
			var site: RefCounted = world.vehicles[k]
			if site.rounds_fired > 0 and not first_fired.has(k):
				first_fired[k] = t
				print("%.1f s: %s %d at (%.0f, %.0f) first fired, the jet %.1f km off" % [t / 120.0, site.id, k, site.ground_x, site.ground_z,
					jet.position.distance_to(site.position) / 1000.0])
		for end in world.rounds.ends:
			if end.get("jet", -1) == 0:
				var by: int = -2 - int(end.shooter)
				hits[by] = hits.get(by, 0) + 1
		if jet.crashed or jet.position.x > 16000.0:
			break
	var fired: Array = []
	for k in defenses.crews:
		fired.append("%s %d: %d rounds" % [world.vehicles[k].id, k, world.vehicles[k].rounds_fired])
	print("hits on the jet by site: %s; fired: %s; the jet %s; ran in %.0f s" % [hits, ", ".join(fired),
		"crashed" if jet.crashed else "flew on", (Time.get_ticks_msec() - started) / 1000.0])
	quit()
