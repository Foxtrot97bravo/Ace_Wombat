## Scratch (Operation Poseidon's wip/): checks the carrier hull's quick box
## test never changes first_hit's answer: two structures from the Front Line
## map, one with the quick test turned off, asked the same paths (near the
## hull and across the map, every length and heading, clearances of 0, 3 and
## 25 m), every answer compared; then times both.
## Run: godot --headless --path . --script res://wip/hull_check_probe.gd -- [paths]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Structures = preload("res://sim/world/structures.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 200000
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var quick: RefCounted = Structures.new()
	quick.configure(map)
	var plain: RefCounted = Structures.new()
	plain.configure(map)
	plain.first_hit(Vector3.ZERO, Vector3.ONE, 0.0)
	plain._hull_low = Vector3(-INF, -INF, -INF)
	plain._hull_high = Vector3(INF, INF, INF)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var c: Vector3 = quick.deck_centre
	var paths: Array = []
	for n in count:
		var near: bool = n % 3 != 0
		var a: Vector3
		if near:
			a = c + Vector3(rng.randf_range(-400.0, 400.0), rng.randf_range(-40.0, 60.0), rng.randf_range(-400.0, 400.0))
		else:
			a = Vector3(rng.randf_range(-20000.0, 20000.0), rng.randf_range(0.0, 3000.0), rng.randf_range(-20000.0, 20000.0))
		var way := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.5, 0.5), rng.randf_range(-1.0, 1.0)).normalized()
		var length: float = [1.0, 9.0, 120.0, 1500.0][n % 4]
		var clearance: float = [0.0, 0.0, 3.0, 25.0][(n / 4) % 4]
		paths.append([a, a + way * length, clearance])
	var differ: int = 0
	var hits: int = 0
	for p in paths:
		var q: float = quick.first_hit(p[0], p[1], p[2])
		var r: float = plain.first_hit(p[0], p[1], p[2])
		if q >= 0.0:
			hits += 1
		if q != r:
			differ += 1
	var t0: int = Time.get_ticks_usec()
	for p in paths:
		quick.first_hit(p[0], p[1], p[2])
	var t1: int = Time.get_ticks_usec()
	for p in paths:
		plain.first_hit(p[0], p[1], p[2])
	var t2: int = Time.get_ticks_usec()
	print("%d paths (%d meet the hull): %d answers differ; %.2f us a path with the quick test, %.2f without" % [
		paths.size(), hits, differ, (t1 - t0) / float(paths.size()), (t2 - t1) / float(paths.size())])
	quit()
