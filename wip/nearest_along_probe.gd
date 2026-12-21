## Scratch (Operation Poseidon's wip/): the road driver's grid lookup against
## projecting on every segment, for points on and off every Front Line road;
## counts any answer that differs and times both.
## Run: godot --headless --path . --script res://wip/nearest_along_probe.gd -- [points a road]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 5000
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var differ: int = 0
	var grid_us: int = 0
	var full_us: int = 0
	var total: int = 0
	for name in map.roads:
		var points: Array = map.roads[name].points
		var line: Array = RoadDriver.line_of(points)
		var a := RoadDriver.new()
		var b := RoadDriver.new()
		var stand := Node3D.new()
		var start := {"ground_x": float(points[0][0]), "ground_z": float(points[0][1])}
		a.route = line[0]
		a._along = line[1]
		b.route = line[0]
		b._along = line[1]
		for n in count:
			var p: Array = points[rng.randi_range(0, points.size() - 1)]
			var off: float = [0.0, 9.0, 40.0, 600.0, 5000.0][n % 5]
			var q := Vector2(float(p[0]), float(p[1])) + Vector2.from_angle(rng.randf() * TAU) * off * rng.randf()
			var t0: int = Time.get_ticks_usec()
			var g: float = a.nearest_along(q)
			var t1: int = Time.get_ticks_usec()
			var f: float = b._project(q, 0, b.route.size() - 1)
			var t2: int = Time.get_ticks_usec()
			grid_us += t1 - t0
			full_us += t2 - t1
			total += 1
			if g != f or a._segment != b._segment:
				differ += 1
		stand.free()
	print("%d points on and off %d roads: %d differ; grid %.2f us a point, every segment %.2f us" % [total, map.roads.size(),
		differ, grid_us / float(total), full_us / float(total)])
	quit()
