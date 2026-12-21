## Scratch (Operation Poseidon's wip/): whether a long, memory-hungry piece of
## GDScript work between ticks slows the rest of the sim's tick, as the war's
## heavy ticks look (everything about twice as slow while the anti-air
## gunners search). 160 vehicles on the canyon road, driven by their road
## drivers; each tick's controls and step timed, alternately with nothing
## between ticks and with a stand-in for a gunner's search: `work_ms` of
## GDScript walking `megabytes` of numbers and making short-lived
## dictionaries.
## Run: godot --headless --path . --script res://wip/cache_probe.gd -- [ticks] [work_ms] [megabytes]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var ticks: int = int(args[0]) if args.size() > 0 else 1200
	var work_ms: float = float(args[1]) if args.size() > 1 else 25.0
	var megabytes: int = int(args[2]) if args.size() > 2 else 16
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var line: Array = RoadDriver.line_of(map.roads.canyon_road.points)
	var probe: RefCounted = RoadDriver.new()
	probe.route = line[0]
	probe._along = line[1]
	var middle: float = probe.length() / 2.0
	var drivers: Array = []
	var kinds: Array = ["tank", "tank", "anti_air_vehicle", "supply_truck", "scout_car"]
	for n in 160:
		var d: float = middle - 2400.0 + n * 30.0
		var p: Vector2 = probe.point_at(d)
		var heading: float = probe.heading_at(d)
		var off: float = [0.0, 9.0, -9.0, 25.0][n % 4]
		p += Vector2(cos(heading), sin(heading)) * off
		var k: int = world.add_vehicle(kinds[n % kinds.size()], p.x, p.y, heading, n % 2)
		var driver: RefCounted = RoadDriver.new()
		driver.follow_line(line, world.vehicles[k])
		driver.speed = 8.0
		driver.lane = off if n % 4 != 0 else 0.0
		drivers.append(driver)
	var big := PackedFloat64Array()
	big.resize(megabytes * 131072)
	var spent := [0, 0]
	var counted := [0, 0]
	var sink: float = 0.0
	for t in ticks:
		# Blocks of 60 ticks, alternately quiet and with the work between them.
		var busy: int = (t / 60) % 2
		if busy == 1:
			var until: int = Time.get_ticks_usec() + int(work_ms * 1000.0)
			var i: int = (t * 7919) % big.size()
			while Time.get_ticks_usec() < until:
				for n in 2000:
					i = (i + 524287) % big.size()
					big[i] = big[i] + 1.0
				var scratch: Dictionary = {"a": i, "b": [i, i + 1], "c": Vector3(i, 0, 0)}
				sink += float(scratch.a)
		var t0: int = Time.get_ticks_usec()
		var drives: Array = []
		for i in drivers.size():
			drives.append(drivers[i].control(world.vehicles[i]))
		world.step([], drives)
		if t >= 120:
			spent[busy] += Time.get_ticks_usec() - t0
			counted[busy] += 1
	print("160 vehicles' controls and step: %.2f ms a tick after nothing, %.2f ms after %.0f ms of work over %d MB (%d and %d ticks)%s" % [
		spent[0] / 1000.0 / maxi(counted[0], 1), spent[1] / 1000.0 / maxi(counted[1], 1), work_ms, megabytes,
		counted[0], counted[1], "" if sink >= 0.0 else "."])
	quit()
