## Scratch (Operation Poseidon's wip/): a fingerprint of the road drivers'
## controls, to check a change to them gives the same answers to the bit:
## vehicles of every kind along the canyon road, on its line and out on
## verges either side, some following others, driven by their road drivers
## for 1,500 ticks at speeds that change and lines they're told to stop at;
## every tick's controls and the world's state hashed. Run it before and
## after a change; the two hashes must match.
## Run: godot --headless --path . --script res://wip/drivers_hash_probe.gd
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")


func _initialize() -> void:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var trace := PackedFloat64Array()
	for road_name in ["canyon_road", "coast_road", "plain_road"]:
		var points: Array = map.roads[road_name].points
		var line: Array = RoadDriver.line_of(points)
		var probe: RefCounted = RoadDriver.new()
		probe.follow_line(line, _Spot.new(float(points[0][0]), float(points[0][1])))
		var start: int = world.vehicles.size()
		var kinds: Array = ["tank", "scout_car", "anti_air_vehicle", "supply_truck"]
		var drivers: Array = []
		for n in 24:
			var d: float = 300.0 + n * 45.0
			var p: Vector2 = probe.point_at(d)
			var heading: float = probe.heading_at(d)
			var lane: float = [0.0, 9.0, -9.0][n % 3]
			p += Vector2(cos(heading), sin(heading)) * lane
			var k: int = world.add_vehicle(kinds[n % 4], p.x, p.y, heading, 0)
			var driver: RefCounted = RoadDriver.new()
			# Half follow the shared line, half their own.
			if n % 2 == 0:
				driver.follow_line(line, world.vehicles[k])
			else:
				driver.follow(points, world.vehicles[k])
			driver.lane = lane
			driver.speed = 6.0 + (n % 5) * 2.0
			if n % 4 == 1 and drivers.size() > 0:
				driver.leader = world.vehicles[k - 1]
				driver.leader_driver = drivers[drivers.size() - 1]
				driver.gap = 25.0
			if n % 6 == 5:
				driver.stop_at = driver.along + 400.0
			drivers.append(driver)
		for t in 1500:
			var drives: Array = []
			drives.resize(world.vehicles.size())
			for i in drivers.size():
				if t == 700:
					drivers[i].speed = 14.0 - drivers[i].speed * 0.5
				drives[start + i] = drivers[i].control(world.vehicles[start + i])
				var dr: RefCounted = drives[start + i]
				trace.append_array([dr.throttle, dr.brake, dr.steer, drivers[i].along])
			world.step([], drives)
		trace.append_array(world.snapshot())
	print("road drivers' fingerprint: %s (%d numbers)" % [str(hash(var_to_bytes(trace))), trace.size()])
	quit()


## A vehicle-shaped stand-in at a route's start, for the probe driver.
class _Spot:
	extends RefCounted
	var ground_x: float
	var ground_z: float

	func _init(x: float, z: float) -> void:
		ground_x = x
		ground_z = z
