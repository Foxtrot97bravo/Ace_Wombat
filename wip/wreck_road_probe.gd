## Scratch (Operation Poseidon's wip/): four vehicles drive up the plain road
## in file, a wrecked tank across their way; do they steer round it, and with
## drivers blind to wrecks, does it stop them?
## Run: godot --headless --path . --script res://wip/wreck_road_probe.gd
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")


func _initialize() -> void:
	for road in ["plain_road", "coast_road", "canyon_road"]:
		for seeing in [true, false]:
			_run(road, seeing)
	quit()


func _run(road_name: String, seeing: bool) -> void:
	var world: RefCounted = TestWorlds.front_line()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var points: Array = map.roads[road_name].points
	var line: Array = RoadDriver.line_of(points)
	var probe: RefCounted = RoadDriver.new()
	probe.route = line[0]
	probe._along = line[1]
	var wreck_at: float = 700.0
	var wp: Vector2 = probe.point_at(wreck_at)
	var wh: float = probe.heading_at(wreck_at) + 0.4
	var wreck: int = world.add_vehicle("tank", wp.x, wp.y, wh, 1)
	world.vehicles[wreck].take_hit(1.0e6)
	world.jet_sides = []
	var kinds: Array = ["tank", "tank", "scout_car", "supply_truck"]
	var drivers: Array = []
	var ks: Array = []
	for n in 4:
		var d: float = 500.0 - n * 30.0
		var p: Vector2 = probe.point_at(d)
		var k: int = world.add_vehicle(kinds[n], p.x, p.y, probe.heading_at(d), 0)
		var driver: RefCounted = RoadDriver.new()
		driver.follow_line(line, world.vehicles[k])
		driver.speed = 12.0
		driver.gap = 15.0
		if n > 0:
			driver.leader = world.vehicles[ks[n - 1]]
			driver.leader_driver = drivers[n - 1]
		if seeing:
			driver.world = world
		drivers.append(driver)
		ks.append(k)
	var closest: Array = [INF, INF, INF, INF]
	var most_swerve: float = 0.0
	var stuck_ticks: int = 0
	for t in 120 * 120:
		var drives: Array = []
		drives.resize(world.vehicles.size())
		for n in 4:
			drives[ks[n]] = drivers[n].control(world.vehicles[ks[n]])
			most_swerve = maxf(most_swerve, absf(drivers[n].swerve))
			var v: RefCounted = world.vehicles[ks[n]]
			closest[n] = minf(closest[n], Vector2(v.ground_x, v.ground_z).distance_to(wp))
		if world.vehicles[ks[0]].speed < 0.1 and drivers[0].along < wreck_at:
			stuck_ticks += 1
		world.step([], drives)
	var ends: Array = []
	for n in 4:
		ends.append("%.0f m (closest %.1f m%s)" % [drivers[n].along, closest[n], ", wrecked" if world.vehicles[ks[n]].wrecked else ""])
	print("%s, %s: wreck at %.0f m; after 120 s: %s; most swerve %.1f m; lead stood short of the wreck %.1f s" % [
		road_name, "drivers see wrecks" if seeing else "drivers blind to wrecks", wreck_at, ", ".join(ends),
		most_swerve, stuck_ticks / 120.0])
