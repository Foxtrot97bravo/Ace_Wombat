## Scratch (Operation Poseidon's wip/): checks the native surfaces against
## structures.gd's GDScript ones before there's a test for it. Points all over
## the Front Line map and the test range, and close about their roads, sand,
## runways and carrier decks, asked of both; then again after the cover is set
## up anew with a road moved, the deck moved and the runway taken away. Every
## answer must be the same; then times both.
## Run: godot --headless --path . --script res://wip/surfaces_probe.gd -- [points]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Structures = preload("res://sim/world/structures.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 100000
	for name in ["front line", "test range"]:
		var terrain: RefCounted = TestWorlds.front_line_terrain() if name == "front line" else TestWorlds.test_range_terrain()
		var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP if name == "front line" else TestWorlds.TEST_RANGE_MAP)
		var structures: RefCounted = Structures.new()
		structures.configure(map)
		print("%s: %s" % [name, _compare(structures, terrain, map, count, 31)])
		# The cover set up anew with every road shifted 7 m, the deck moved and
		# turned, and the runway taken away.
		var moved: Dictionary = map.duplicate(true)
		for road in moved.get("roads", {}).values():
			for p in road.points:
				p[0] = float(p[0]) + 7.0
		structures.cover.configure(moved)
		if structures.has_carrier:
			structures.deck_centre = structures.deck_centre + Vector3(40.0, 0.0, -25.0)
			structures.deck_forward = Vector3(0.6, 0.0, -0.8)
			structures.deck_right = structures.deck_forward.cross(Vector3.UP).normalized()
		structures.has_runway = false
		print("%s, changed: %s" % [name, _compare(structures, terrain, moved, count / 2, 32)])
	quit()


## Asks the native and GDScript surfaces the same points: random over the
## map, and near each road, strip of sand, runway and deck. Returns a summary.
static func _compare(structures: RefCounted, terrain: RefCounted, map: Dictionary, count: int, seed_value: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var points: Array = []
	var span_x: float = terrain.cells_x * terrain.cell_size
	var span_z: float = terrain.cells_z * terrain.cell_size
	var near: Array = []
	for road in map.get("roads", {}).values():
		for p in road.points:
			near.append(Vector2(float(p[0]), float(p[1])))
	for strip in map.get("sand", []):
		for i in strip.from_x.size():
			var z: float = float(strip.z0) + i * float(strip.dz)
			near.append(Vector2(float(strip.from_x[i]), z))
			near.append(Vector2(float(strip.to_x[i]), z))
	if structures.has_runway:
		near.append(Vector2(structures.runway_threshold.x, structures.runway_threshold.z))
	if structures.has_carrier:
		near.append(Vector2(structures.deck_centre.x, structures.deck_centre.z))
	for n in count:
		if n % 2 == 0 or near.is_empty():
			points.append(Vector2(terrain.origin_x + rng.randf_range(-0.1, 1.1) * span_x,
				terrain.origin_z + rng.randf_range(-0.1, 1.1) * span_z))
		else:
			var c: Vector2 = near[rng.randi_range(0, near.size() - 1)]
			points.append(c + Vector2(rng.randf_range(-120.0, 120.0), rng.randf_range(-120.0, 120.0)))
	var differ: int = 0
	var kinds: Dictionary = {}
	for p in points:
		var a: Array = structures.surface_at(p.x, p.y, terrain)
		var b: Array = structures.walk_surface_at(p.x, p.y, terrain)
		if var_to_bytes(a) != var_to_bytes(b):
			differ += 1
		kinds[b[1]] = kinds.get(b[1], 0) + 1
	var t0: int = Time.get_ticks_usec()
	for p in points:
		structures.surface_at(p.x, p.y, terrain)
	var t1: int = Time.get_ticks_usec()
	for p in points:
		structures.walk_surface_at(p.x, p.y, terrain)
	var t2: int = Time.get_ticks_usec()
	return "%d points, %d answers differ (%s); natively %.2f us a point, in GDScript %.2f" % [points.size(), differ,
		str(kinds), (t1 - t0) / float(points.size()), (t2 - t1) / float(points.size())]
