## Scratch (Operation Poseidon's wip/): what the crews' looking costs in a big
## fight, part by part. Puts waves a side along the canyon road facing each
## other across 400 m, jets overhead, and a number of gun rounds landing
## among the vehicles each tick; runs every crew's look for some ticks, then
## times the parts of every line of sight they checked on its own.
## Run: godot --headless --path . --script res://wip/look_probe.gd -- [waves a side] [landings a tick] [jets a side] [ticks]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const ProfilingSight = preload("res://wip/profiling_sight.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var waves_a_side: int = int(args[0]) if args.size() > 0 else 4
	var landings: int = int(args[1]) if args.size() > 1 else 30
	var jets_a_side: int = int(args[2]) if args.size() > 2 else 8
	var ticks: int = int(args[3]) if args.size() > 3 else 48
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sight_numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var line: Array = RoadDriver.line_of(map.roads.canyon_road.points)
	var road: RefCounted = RoadDriver.new()
	road.route = line[0]
	road._along = line[1]
	var middle: float = road.length() / 2.0
	var units: Array = []
	for side in 2:
		var away: float = 1.0 if side == 0 else -1.0
		var d: float = middle + away * 200.0
		for w in waves_a_side:
			var members: Array = []
			for n in march.wave.size():
				var p: Vector2 = road.point_at(d)
				var heading: float = road.heading_at(d) + (PI if side == 0 else 0.0)
				p += Vector2(cos(heading), sin(heading)) * (9.0 if n % 2 == 0 else -9.0)
				var k: int = world.add_vehicle(march.wave[n], p.x, p.y, heading, side)
				members.append(world.vehicles[k])
				d += away * 30.0
			d += away * 100.0
			units.append([members, side])
	var crews: Array = []
	for u in units.size():
		var members: Array = units[u][0]
		var offset: int = (7 * u + 3 * units[u][1]) % Sight.LOOK_TICKS
		for i in members.size():
			var sight: RefCounted = ProfilingSight.new()
			sight.configure(members[i].id, sight_numbers)
			sight.unit = members
			sight.phase = (offset + (i * Sight.LOOK_TICKS) / members.size()) % Sight.LOOK_TICKS
			sight.hear_m = float(hope.near_m)
			sight.strike_m = float(hope.strike_m)
			crews.append([sight, members[i], units[u][1]])
	var sides := PackedInt32Array()
	var over: Vector2 = road.point_at(middle)
	for i in 2 * jets_a_side:
		var jet: RefCounted = JetFactory.create("light_fighter")
		var at := Vector3(over.x + (i - jets_a_side) * 400.0, 0.0, over.y + (i % 4) * 500.0 - 1000.0)
		at.y = world.terrain.height_at(at.x, at.z) + 1200.0 + 100.0 * i
		jet.place(at, Vector3(220.0, 0.0, 0.0), Quaternion.IDENTITY)
		world.add_jet(jet)
		sides.append(i % 2)
	world.jet_sides = sides
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	ProfilingSight.spent = {}
	var total: int = 0
	var looked: int = 0
	for tick in ticks:
		world.tick = tick
		world.rounds.ends = []
		for n in landings:
			var target: RefCounted = world.vehicles[rng.randi_range(0, world.vehicles.size() - 1)]
			var at: Vector3 = target.position + Vector3(rng.randf_range(-60.0, 60.0), 0.0, rng.randf_range(-60.0, 60.0))
			var shooter: int = rng.randi_range(0, world.jets.size() - 1) if rng.randf() < 0.5 \
					else SimWorld.vehicle_launcher(rng.randi_range(0, world.vehicles.size() - 1))
			world.rounds.ends.append({"id": tick * 1000 + n, "shooter": shooter, "how": Rounds.End.GROUND, "at": at,
				"share": 0.5, "tick": tick})
		var t0: int = Time.get_ticks_usec()
		for c in crews:
			if c[0].look(world, c[1], c[2]):
				looked += 1
		total += Time.get_ticks_usec() - t0
		for c in crews:
			c[0].heard.clear()
			c[0].cheered.clear()
	var listening: float = ProfilingSight.spent.get("listening", 0) / 1000.0 / ticks
	var friends: float = ProfilingSight.spent.get("friends", 0) / 1000.0 / ticks
	var all: float = total / 1000.0 / ticks
	print("%d vehicles, %d jets, %d landings a tick: looking %.3f ms a tick (%.1f looks a tick) = listening %.3f, friends %.3f, enemies %.3f" % [
		world.vehicles.size(), world.jets.size(), landings, all, float(looked) / ticks, listening, friends, all - listening - friends])
	var lines: Array = ProfilingSight.lines
	var near: Array = []
	var jets_near: int = 0
	for l in lines:
		if (l[0] as Vector3).distance_to(l[1]) <= l[2]:
			near.append(l)
			if l[3]:
				jets_near += 1
	print("%d lines a tick (%d to jets), %d a tick within reach (%d to jets)" % [lines.size() / ticks,
		lines.filter(func(l: Array) -> bool: return l[3]).size() / ticks, near.size() / ticks, jets_near / ticks])
	ProfilingSight.record = false
	var parts: Array = [
		["the distance", func(l: Array) -> void: (l[0] as Vector3).distance_to(l[1]) <= l[2]],
		["terrain", func(l: Array) -> void: world.terrain.first_hit(l[0], l[1])],
		["structures", func(l: Array) -> void: world.structures.first_hit(l[0], l[1], 0.0)],
		["cloud and smoke", func(l: Array) -> void: world.sight_through(l[0], l[1], 0)],
		["clear_line", func(l: Array) -> void: Sight.clear_line(world, l[0], l[1], 0)],
	]
	for part in parts:
		var f: Callable = part[1]
		var t1: int = Time.get_ticks_usec()
		for l in near:
			f.call(l)
		var each: float = float(Time.get_ticks_usec() - t1) / maxi(near.size(), 1)
		print("  %s: %.2f us a line, %.3f ms a tick" % [part[0], each, each * near.size() / ticks / 1000.0])
	quit()
