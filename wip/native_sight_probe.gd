## Scratch (Operation Poseidon's wip/): checks the native looks against the
## GDScript ones before there's a test for it. Waves of both sides along the
## canyon road facing each other, a few vehicles on the carrier's deck, jets
## overhead (two crashed); every crew doubled, one looking through the
## native view and one in GDScript. They drive about, take cover, and some
## are wrecked as it runs; after every tick both crews' contacts and friends
## must be the same byte for byte, and their contacts kept in the same
## dictionaries (replaced and kept alike). Calm, then under a fog bank (the
## world's sight_through called back). Then times both.
## Run: godot --headless --path . --script res://wip/native_sight_probe.gd -- [waves a side] [ticks]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DriveInput = preload("res://sim/drive_input.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var waves_a_side: int = int(args[0]) if args.size() > 0 else 4
	var ticks: int = int(args[1]) if args.size() > 1 else 240
	for foggy in [false, true]:
		print(_run(waves_a_side, ticks, foggy))
	quit()


func _run(waves_a_side: int, ticks: int, foggy: bool) -> String:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var line: Array = RoadDriver.line_of(map.roads.canyon_road.points)
	var road: RefCounted = RoadDriver.new()
	road.route = line[0]
	road._along = line[1]
	var middle: float = road.length() / 2.0
	var over: Vector2 = road.point_at(middle)
	if foggy:
		var y: float = world.terrain.height_at(over.x, over.y)
		world.wind.configure_weather({"layers": [], "features": [{"type": "cloud_bank", "name": "fog",
			"centre_m": [over.x + 300.0, y + 150.0, over.y], "size_m": [1500.0, 400.0, 1500.0], "heading_deg": 30.0}]})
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
	# A few on the carrier's deck, of the airbase's enemy, looking over the hull.
	if world.structures.has_carrier:
		var deck: Vector3 = world.structures.deck_centre
		var members: Array = []
		for n in 4:
			var k: int = world.add_vehicle("tank", deck.x + (n - 1.5) * 6.0, deck.z + (n - 1.5) * 40.0, 0.0, 1)
			members.append(world.vehicles[k])
		units.append([members, 1])
	var crews: Array = []
	for u in units.size():
		var members: Array = units[u][0]
		for i in members.size():
			var pair: Array = []
			for which in 2:
				var sight: RefCounted = Sight.new().configure(members[i].id, numbers)
				sight.unit = members
				sight.phase = ((7 * u) + (i * Sight.LOOK_TICKS) / members.size()) % Sight.LOOK_TICKS
				sight.hear_m = float(hope.near_m)
				sight.strike_m = float(hope.strike_m)
				pair.append(sight)
			crews.append([pair[0], pair[1], members[i], units[u][1]])
	var sides := PackedInt32Array()
	for i in 16:
		var jet: RefCounted = JetFactory.create("light_fighter")
		var at := Vector3(over.x + (i - 8) * 400.0, 0.0, over.y + (i % 4) * 500.0 - 1000.0)
		at.y = world.terrain.height_at(at.x, at.z) + 300.0 + 120.0 * i
		jet.place(at, Vector3(220.0, 0.0, 0.0), Quaternion.IDENTITY)
		world.add_jet(jet)
		sides.append(i % 2)
		if i == 3 or i == 12:
			jet.crashed = true
	world.jet_sides = sides
	var drives: Array = []
	for k in world.vehicles.size():
		drives.append(DriveInput.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var differ: int = 0
	var first: String = ""
	var times := [0, 0]
	var replaced := [0, 0]
	var counts := [0, 0, 0]
	for t in ticks:
		var view: Object = Sight.view_of(world)
		for c in crews:
			var before: Array = [c[0].contacts.duplicate(), c[1].contacts.duplicate()]
			var a: int = Time.get_ticks_usec()
			c[0].view = view
			c[0].look(world, c[2], c[3])
			c[0].view = null
			var b: int = Time.get_ticks_usec()
			c[1].look(world, c[2], c[3])
			var e: int = Time.get_ticks_usec()
			times[0] += b - a
			times[1] += e - b
			var same: bool = var_to_bytes(c[0].contacts) == var_to_bytes(c[1].contacts) \
				and var_to_bytes(c[0].friends) == var_to_bytes(c[1].friends)
			for key in c[0].contacts:
				for which in 2:
					if before[which].has(key) and not is_same(before[which][key], c[which].contacts[key]):
						replaced[which] += 1
				var kept0: bool = before[0].has(key) and is_same(before[0][key], c[0].contacts[key])
				var kept1: bool = before[1].has(key) and c[1].contacts.has(key) and is_same(before[1][key], c[1].contacts[key])
				same = same and kept0 == kept1
			if not same:
				differ += 1
				if first.is_empty():
					first = "tick %d: %d and %d contacts, %d and %d friends" % [t, c[0].contacts.size(), c[1].contacts.size(),
						c[0].friends.size(), c[1].friends.size()]
			c[0].heard.clear()
			c[1].heard.clear()
			c[0].cheered.clear()
			c[1].cheered.clear()
		for c in crews:
			counts[0] += c[0].contacts.size()
			counts[1] += c[0].friends.size()
		# Drive about, take cover now and then, and wreck a few.
		for k in drives.size():
			var dr: RefCounted = drives[k]
			var phase: int = (t / 60 + k) % 4
			dr.throttle = [0.0, 0.6, 0.0, 0.4][phase]
			dr.brake = [1.0, 0.0, 1.0, 0.0][phase]
			dr.steer = sin(0.02 * t + k) * 0.5
			dr.buttons = DriveInput.COVER if phase == 2 else 0
		if t % 40 == 39:
			var victim: RefCounted = world.vehicles[rng.randi_range(0, world.vehicles.size() - 1)]
			victim.wrecked = true
			counts[2] += 1
		world.step([], drives)
	return "%s: %d crews, %d ticks, %d crew-ticks differ%s; %d and %d contacts replaced; contacts %d, friends %d crew-ticks, %d wrecked; looking natively %.3f ms a tick, in GDScript %.3f ms" % [
		"fog bank" if foggy else "clear air", crews.size(), ticks, differ, (" (first: " + first + ")") if differ > 0 else "",
		replaced[0], replaced[1], counts[0], counts[1], counts[2], times[0] / 1000.0 / ticks, times[1] / 1000.0 / ticks]
