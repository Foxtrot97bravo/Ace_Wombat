## Scratch (Operation Poseidon's wip/): what the mess costs a tick at its
## worst: 160 vehicles driving the three roads among 60 wrecks with their
## smoke and 3,000 craters. Times the drivers minding wrecks against drivers
## that don't, and the world's step (catching fires, wrecks in the way,
## craters under the tracks) against a clean world's.
## Run: godot --headless --path . --script res://wip/mess_cost_probe.gd
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")

const TICKS: int = 1200


func _initialize() -> void:
	for messy in [false, true]:
		var setup: Array = _world(messy)
		var world: RefCounted = setup[0]
		var drivers: Array = setup[1]
		var spent_drive: int = 0
		var spent_step: int = 0
		var worst_drive: int = 0
		for t in TICKS:
			var drives: Array = []
			drives.resize(world.vehicles.size())
			var t0: int = Time.get_ticks_usec()
			for k in drivers.size():
				drives[k] = drivers[k].control(world.vehicles[k])
			var t1: int = Time.get_ticks_usec()
			world.step([], drives)
			var t2: int = Time.get_ticks_usec()
			spent_drive += t1 - t0
			spent_step += t2 - t1
			worst_drive = maxi(worst_drive, t1 - t0)
		print("%s: %d vehicles, %d wrecks, %d smoke columns, %d craters: drivers %.3f ms a tick (worst %.2f ms), the world's step %.3f ms a tick" % [
			"messy" if messy else "clean", drivers.size(), world.structures.wrecks.count(), world.wind.smoke.count(),
			world.structures.craters.count(), spent_drive / 1000.0 / TICKS, worst_drive / 1000.0, spent_step / 1000.0 / TICKS])
	quit()


static func _world(messy: bool) -> Array:
	var world: RefCounted = TestWorlds.front_line()
	world.jet_sides = []
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var kinds: Array = ["tank", "anti_air_vehicle", "scout_car", "supply_truck"]
	var drivers: Array = []
	var roads: Array = ["plain_road", "coast_road", "canyon_road"]
	var lines: Array = []
	for road in roads:
		lines.append(RoadDriver.line_of(map.roads[road].points))
	for n in 160:
		var line: Array = lines[n % 3]
		var probe: RefCounted = RoadDriver.new()
		probe.route = line[0]
		probe._along = line[1]
		var d: float = 300.0 + (n / 3) * 40.0
		var p: Vector2 = probe.point_at(d)
		var k: int = world.add_vehicle(kinds[n % 4], p.x, p.y, probe.heading_at(d), n % 2)
		var driver: RefCounted = RoadDriver.new()
		driver.follow_line(line, world.vehicles[k])
		driver.speed = 10.0
		driver.lane = [0.0, 9.0, -9.0][n % 3]
		if messy:
			driver.world = world
		drivers.append(driver)
	if messy:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for w in 60:
			var line: Array = lines[w % 3]
			var probe: RefCounted = RoadDriver.new()
			probe.route = line[0]
			probe._along = line[1]
			var d: float = 400.0 + rng.randf_range(0.0, 2400.0)
			var p: Vector2 = probe.point_at(d) + Vector2(rng.randf_range(-15.0, 15.0), rng.randf_range(-15.0, 15.0))
			var k: int = world.add_vehicle("tank", p.x, p.y, rng.randf_range(-PI, PI), 1)
			world.vehicles[k].take_hit(1.0e9)
		for c in 3000:
			var line: Array = lines[c % 3]
			var probe: RefCounted = RoadDriver.new()
			probe.route = line[0]
			probe._along = line[1]
			var p: Vector2 = probe.point_at(rng.randf_range(300.0, 3000.0)) + Vector2(rng.randf_range(-20.0, 20.0), rng.randf_range(-20.0, 20.0))
			world.structures.craters.add(p.x, p.y, [1.0, 1.25, 0.75, 6.0][c % 4])
		world.step([], [])
	return [world, drivers]
