## Scratch (Operation Poseidon's wip/): checks that crews hear and see fire
## land exactly as they did before their landings were sorted by place and
## side. Puts waves a side along the canyon road facing each other, jets
## overhead, and gun rounds, bombs and rockets landing among the vehicles
## each tick; every crew is doubled by one listening the old way
## (old_listen_sight.gd), and after every tick both must have heard and seen
## the same, in the same order. Then times both.
## Run: godot --headless --path . --script res://wip/listen_probe.gd -- [waves a side] [landings a tick] [ticks]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const OldListenSight = preload("res://wip/old_listen_sight.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var waves_a_side: int = int(args[0]) if args.size() > 0 else 4
	var landings: int = int(args[1]) if args.size() > 1 else 30
	var ticks: int = int(args[2]) if args.size() > 2 else 144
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
			var pair: Array = []
			for script in [Sight, OldListenSight]:
				var sight: RefCounted = script.new()
				sight.configure(members[i].id, sight_numbers)
				sight.unit = members
				sight.phase = (offset + (i * Sight.LOOK_TICKS) / members.size()) % Sight.LOOK_TICKS
				sight.hear_m = float(hope.near_m)
				sight.strike_m = float(hope.strike_m)
				pair.append(sight)
			crews.append([pair[0], pair[1], members[i], units[u][1]])
	var sides := PackedInt32Array()
	var over: Vector2 = road.point_at(middle)
	for i in 16:
		var jet: RefCounted = JetFactory.create("light_fighter")
		var at := Vector3(over.x + (i - 8) * 400.0, 0.0, over.y + (i % 4) * 500.0 - 1000.0)
		at.y = world.terrain.height_at(at.x, at.z) + 1200.0 + 100.0 * i
		jet.place(at, Vector3(220.0, 0.0, 0.0), Quaternion.IDENTITY)
		world.add_jet(jet)
		sides.append(i % 2)
	world.jet_sides = sides
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var times := [0, 0]
	var heard := [0, 0]
	var cheered := [0, 0]
	var differ: int = 0
	for tick in ticks:
		world.tick = tick
		world.rounds.ends = []
		world.bomb_ends.clear()
		world.rocket_ends.clear()
		for n in landings:
			var target: RefCounted = world.vehicles[rng.randi_range(0, world.vehicles.size() - 1)]
			var at: Vector3 = target.position + Vector3(rng.randf_range(-90.0, 90.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-90.0, 90.0))
			var roll: float = rng.randf()
			# A shooter: a jet, a vehicle, or (now and then) no one in the world.
			var shooter: int = rng.randi_range(0, world.jets.size() - 1) if roll < 0.5 \
					else (SimWorld.vehicle_launcher(rng.randi_range(0, world.vehicles.size() - 1)) if roll < 0.95 else 999)
			var end: Dictionary = {"id": tick * 1000 + n, "at": at, "share": 0.5, "tick": tick}
			match n % 10:
				0:
					end["launcher"] = shooter
					world.bomb_ends.append(end)
				1:
					end["launcher"] = shooter
					world.rocket_ends.append(end)
				_:
					end["shooter"] = shooter
					end["how"] = Rounds.End.GROUND if n % 10 != 2 else Rounds.End.SPENT
					world.rounds.ends.append(end)
		for which in 2:
			var t0: int = Time.get_ticks_usec()
			for c in crews:
				c[which].look(world, c[2], c[3])
			times[which] += Time.get_ticks_usec() - t0
		for c in crews:
			for which in 2:
				heard[which] += c[which].heard.size()
				cheered[which] += c[which].cheered.size()
			if not _same(c[0].heard, c[1].heard) or not _same(c[0].cheered, c[1].cheered):
				differ += 1
			for which in 2:
				c[which].heard.clear()
				c[which].cheered.clear()
	print("%d ticks, %d crews, %d landings a tick: %d crew-ticks differ; heard %d and %d, saw land %d and %d; looking %.3f ms a tick now, %.3f ms the old way" % [
		ticks, crews.size(), landings, differ, heard[0], heard[1], cheered[0], cheered[1],
		times[0] / 1000.0 / ticks, times[1] / 1000.0 / ticks])
	quit()


static func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		var x: Dictionary = a[i]
		var y: Dictionary = b[i]
		if x.size() != y.size():
			return false
		for key in x:
			if not y.has(key) or typeof(x[key]) != typeof(y[key]) or x[key] != y[key]:
				return false
	return true
