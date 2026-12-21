## Scratch (Operation Poseidon's wip/): what a road driver's controls and a
## vehicle's drive cost, part by part, for vehicles spread along the canyon
## road on and off its line, as in a big fight.
## Run: godot --headless --path . --script res://wip/driver_probe.gd -- [vehicles] [ticks]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const SimConstants = preload("res://sim/sim_constants.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 160
	var ticks: int = int(args[1]) if args.size() > 1 else 240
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
	for n in count:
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
	var spent := {"control": 0, "drive": 0, "project": 0, "bend": 0, "point_at": 0, "cover": 0}
	for t in ticks:
		var drives: Array = []
		var t0: int = Time.get_ticks_usec()
		for i in drivers.size():
			drives.append(drivers[i].control(world.vehicles[i]))
		spent.control += Time.get_ticks_usec() - t0
		var t1: int = Time.get_ticks_usec()
		world.step([], drives)
		spent.drive += Time.get_ticks_usec() - t1
		for i in drivers.size():
			var dr: RefCounted = drivers[i]
			var v: RefCounted = world.vehicles[i]
			var a: int = Time.get_ticks_usec()
			dr._project(Vector2(v.ground_x, v.ground_z), maxi(dr._segment - 2, 0), mini(dr._segment + 4, dr.route.size() - 1))
			var b: int = Time.get_ticks_usec()
			dr.bend(dr.along, dr.along + 60.0)
			var c: int = Time.get_ticks_usec()
			dr.point_at(dr.along + 20.0)
			var e: int = Time.get_ticks_usec()
			v.cover("road")
			var f: int = Time.get_ticks_usec()
			spent.project += b - a
			spent.bend += c - b
			spent.point_at += e - c
			spent.cover += f - e
	# The vehicles' drive, part by part, at where they ended up.
	var parts := {"was_orientation": 0, "read_controls": 0, "surface_at": 0, "cover": 0, "normal": 0, "ahead": 0,
		"next_speed": 0, "turn_rate": 0, "take_cover": 0}
	for t in 40:
		for i in world.vehicles.size():
			var v: RefCounted = world.vehicles[i]
			var a: int = Time.get_ticks_usec()
			v.orientation()
			var b: int = Time.get_ticks_usec()
			v.controls.read_from(world._flat_inputs, world.vehicle_input_offset(i))
			v.controls.clamp_ranges()
			var c: int = Time.get_ticks_usec()
			var under: Array = world.structures.surface_at(v.ground_x, v.ground_z, world.terrain)
			var d: int = Time.get_ticks_usec()
			var on: Dictionary = v.cover(under[1])
			var e: int = Time.get_ticks_usec()
			var normal: Vector3 = v._normal(world, v.ground_x, v.ground_z, under[1])
			var f: int = Time.get_ticks_usec()
			var ahead: Vector3 = v._ahead(normal)
			var g: int = Time.get_ticks_usec()
			v.next_speed(v.speed, v.controls, on, normal, ahead, under[0], SimConstants.DT)
			var h: int = Time.get_ticks_usec()
			v.turn_rate(v.controls.steer, v.speed, on, normal)
			var k: int = Time.get_ticks_usec()
			var saved: float = v.covered
			v._take_cover(under[1], 0.0, SimConstants.DT)
			v.covered = saved
			var m: int = Time.get_ticks_usec()
			parts.was_orientation += b - a
			parts.read_controls += c - b
			parts.surface_at += d - c
			parts.cover += e - d
			parts.normal += f - e
			parts.ahead += g - f
			parts.next_speed += h - g
			parts.turn_rate += k - h
			parts.take_cover += m - k
	var line2: String = "  a vehicle's drive, part by part (us, once each; the drive does surface_at and the normal twice):"
	for key in parts:
		line2 += " %s %.2f," % [key, parts[key] / float(40 * world.vehicles.size())]
	print(line2)
	var n_calls: float = float(count * ticks)
	print("%d vehicles, %d ticks: the drivers' controls %.2f us a vehicle, the vehicles' drive (the world's step) %.2f us a vehicle; of the controls: projecting %.2f, the bend ahead %.2f, a point along %.2f, cover %.2f us" % [
		count, ticks, spent.control / n_calls, spent.drive / n_calls, spent.project / n_calls, spent.bend / n_calls,
		spent.point_at / n_calls, spent.cover / n_calls])
	quit()
