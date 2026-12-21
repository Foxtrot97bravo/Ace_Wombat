## Scratch (Operation Poseidon's wip/): what sending a wave costs, part by
## part: adding each of its vehicles to the world (sim_world.gd's
## add_vehicle, its steps timed one by one in a copy of it) and forming its
## column (column.gd's form, its steps timed in a copy), on the Front Line
## map's canyon road with 80 vehicles already out.
## Run: godot --headless --path . --script res://wip/wave_cost_probe.gd -- [waves]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var waves: int = int(args[0]) if args.size() > 0 else 8
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sight_numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var points: Array = map.roads.canyon_road.points
	for n in 80:
		var at: Array = BaseCommand._point_along(points, 30.0 * n)
		world.add_vehicle(march.wave[n % march.wave.size()], at[0], at[1], at[2], 0)
	var parts := {"configure": 0, "place": 0, "cover and stock": 0, "arm": 0, "lists": 0, "resize inputs": 0,
		"line_of": 0, "drivers' follow_line": 0, "sights": 0, "the rest": 0}
	var catalog: Dictionary = DataFiles.load_json(SimWorld.VEHICLES_FILE)
	var gunnery: Dictionary = DataFiles.load_json(SimWorld.GUNNERY_FILE)
	for w in waves:
		var members: Array = []
		for i in march.wave.size():
			var kind: String = march.wave[i]
			var at: Array = BaseCommand._point_along(points, 2400.0 + 20.0 * i + 500.0 * w)
			var t0: int = Time.get_ticks_usec()
			var vehicle: RefCounted = Vehicle.new().configure(kind, catalog[kind])
			var t1: int = Time.get_ticks_usec()
			vehicle.place(world, at[0], at[1], at[2])
			var t2: int = Time.get_ticks_usec()
			vehicle.cover_numbers = world._cover_numbers
			var t3: int = Time.get_ticks_usec()
			if gunnery.has(kind):
				var gun: Dictionary = gunnery[kind]
				vehicle.arm(gun, world.shell_type_index(gun.shell) if gun.has("shell") else world.vehicle_gun_type_index(kind, gun.rounds))
			var t4: int = Time.get_ticks_usec()
			world.vehicles.append(vehicle)
			world.vehicle_sides.append(0)
			var t5: int = Time.get_ticks_usec()
			world._flat_inputs.resize(world.input_width())
			var t6: int = Time.get_ticks_usec()
			members.append(vehicle)
			parts.configure += t1 - t0
			parts.place += t2 - t1
			parts["cover and stock"] += t3 - t2
			parts.arm += t4 - t3
			parts.lists += t5 - t4
			parts["resize inputs"] += t6 - t5
		var f0: int = Time.get_ticks_usec()
		var line: Array = RoadDriver.line_of(points)
		var f1: int = Time.get_ticks_usec()
		for vehicle in members:
			var driver: RefCounted = RoadDriver.new()
			driver.follow_line(line, vehicle)
		var f2: int = Time.get_ticks_usec()
		for vehicle in members:
			var sight: RefCounted = Sight.new()
			sight.configure(vehicle.id, sight_numbers)
			sight.unit = members
		var f3: int = Time.get_ticks_usec()
		parts.line_of += f1 - f0
		parts["drivers' follow_line"] += f2 - f1
		parts.sights += f3 - f2
	var out: String = "a wave of %d, part by part (ms a wave, over %d waves):" % [march.wave.size(), waves]
	for key in parts:
		if key != "the rest":
			out += " %s %.3f," % [key, parts[key] / 1000.0 / waves]
	print(out)
	print("the canyon road has %d points" % points.size())
	quit()
