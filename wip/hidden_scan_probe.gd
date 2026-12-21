## Scratch (Operation Poseidon's wip/): which points along a road are hidden
## from every armed ship of the carrier side at the war's start (no clear
## line within the crew's reach for a tank), and how far the nearest
## destroyer is from each.
## Run: godot --headless --path . --script res://wip/hidden_scan_probe.gd -- road from to step
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const Sight = preload("res://sim/pilots/sight.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var road_name: String = args[0]
	var from: int = int(args[1])
	var to: int = int(args[2])
	var step: int = int(args[3])
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	Fleet.new().configure_group(world, DataFiles.load_json("res://data/naval/fleet.json"), map, 1)
	var road: Array = map.roads[road_name].points
	var reach: float = Sight.FIGHTER_SPOT_M * 2.0 / Sight.FIGHTER_SIZE_M * 7.9
	var line: String = ""
	for point in range(from, mini(to, road.size()), step):
		var p: Array = road[point]
		var top := Vector3(float(p[0]), world.terrain.height_at(float(p[0]), float(p[1])) + 2.4, float(p[1]))
		var seen_by: int = 0
		var nearest: float = INF
		for k in world.vehicles.size():
			var ship: RefCounted = world.vehicles[k]
			if not ship.has_method("sail_speed") or not ship.has_gun:
				continue
			var eyes: Vector3 = Sight.eyes_of(ship)
			var d: float = eyes.distance_to(top)
			if ship.fires_shells:
				nearest = minf(nearest, d)
			if d <= reach and Sight.clear_line(world, eyes, top, 0):
				seen_by += 1
		line += "%d:%s%.1fkm " % [point, "SEEN" if seen_by > 0 else "hid", nearest / 1000.0]
	print(line)
	quit()
