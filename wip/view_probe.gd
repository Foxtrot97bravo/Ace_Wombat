## Scratch (Operation Poseidon's wip/): what building the crews' view of the
## world costs (Sight.view_of), whole and part by part, with 160 vehicles on
## the canyon road and 16 jets overhead.
## Run: godot --headless --path . --script res://wip/view_probe.gd -- [rounds]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const JetFactory = preload("res://sim/jet_factory.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var rounds: int = int(args[0]) if args.size() > 0 else 2000
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var line: Array = RoadDriver.line_of(map.roads.canyon_road.points)
	var probe: RefCounted = RoadDriver.new()
	probe.route = line[0]
	probe._along = line[1]
	var middle: float = probe.length() / 2.0
	var kinds: Array = ["tank", "tank", "anti_air_vehicle", "supply_truck", "scout_car"]
	for n in 160:
		var d: float = middle - 2400.0 + n * 30.0
		var p: Vector2 = probe.point_at(d)
		world.add_vehicle(kinds[n % kinds.size()], p.x, p.y, probe.heading_at(d), n % 2)
	for v in world.vehicles:
		v.speed = 8.0
	var t0: int = Time.get_ticks_usec()
	for r in rounds:
		Sight.view_of(world)
	var whole: float = float(Time.get_ticks_usec() - t0) / rounds
	var parts := {"position": 0, "half.z": 0, "exposed_centre": 0, "length shown": 0, "velocity": 0, "wrecked": 0}
	for r in rounds / 10:
		for other in world.vehicles:
			var a: int = Time.get_ticks_usec()
			var p: Vector3 = other.position
			var b: int = Time.get_ticks_usec()
			var hz: float = other.half.z
			var c: int = Time.get_ticks_usec()
			var centre: Vector3 = other.exposed_centre()
			var d: int = Time.get_ticks_usec()
			var length: float = 2.0 * other.half.z * (1.0 - other.covered)
			var e: int = Time.get_ticks_usec()
			var v: Vector3 = other.velocity()
			var f: int = Time.get_ticks_usec()
			var w: bool = other.wrecked
			var g: int = Time.get_ticks_usec()
			parts.position += b - a
			parts["half.z"] += c - b
			parts.exposed_centre += d - c
			parts["length shown"] += e - d
			parts.velocity += f - e
			parts.wrecked += g - f
	var line_out: String = "the view of 160 vehicles and %d jets: %.1f us a round; a vehicle's parts (us, with the timer's own cost):" % [
		world.jets.size(), whole]
	for key in parts:
		line_out += " %s %.2f," % [key, float(parts[key]) / (rounds / 10 * 160)]
	print(line_out)
	quit()
