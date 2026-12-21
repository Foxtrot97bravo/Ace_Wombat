## Scratch (Operation Poseidon's wip/): the native terrain walk against the
## GDScript one on the Front Line map: random paths of every length, on and
## off the grid, with and without clearance; counts any answer that differs
## by a single bit and times both.
## Run: godot --headless --path . --script res://wip/native_terrain_probe.gd -- [paths]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const Native = preload("res://sim/native.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 20000
	print("native module loaded: %s" % Native.loaded())
	var terrain: RefCounted = TestWorlds.front_line_terrain()
	print("walker: %s" % terrain._walker)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var paths: Array = []
	var span_x: float = terrain.cells_x * terrain.cell_size
	var span_z: float = terrain.cells_z * terrain.cell_size
	for n in count:
		var kind: int = n % 4
		var a := Vector3(terrain.origin_x + rng.randf_range(-0.1, 1.1) * span_x, 0.0,
			terrain.origin_z + rng.randf_range(-0.1, 1.1) * span_z)
		a.y = terrain.height_at(a.x, a.z) + rng.randf_range(-2.0, 60.0)
		var length: float = [9.2, 120.0, 1500.0, 6000.0][kind]
		var way := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 0.1), rng.randf_range(-1.0, 1.0)).normalized()
		var b: Vector3 = a + way * length
		paths.append([a, b, [0.0, 0.0, 3.0, 25.0][kind]])
	var differ: int = 0
	var hits: int = 0
	var first_bad: String = ""
	for p in paths:
		var native: float = terrain._walker.first_hit(p[0], p[1], p[2])
		var here: float = terrain.walk_first_hit(p[0], p[1], p[2])
		if native >= 0.0:
			hits += 1
		if native != here:
			differ += 1
			if first_bad == "":
				first_bad = "%s -> %s (%.1f): native %.17g, GDScript %.17g" % [p[0], p[1], p[2], native, here]
	print("%d paths, %d hit the ground, %d differ%s" % [paths.size(), hits, differ, (": " + first_bad) if differ > 0 else ""])
	var t0: int = Time.get_ticks_usec()
	for p in paths:
		terrain._walker.first_hit(p[0], p[1], p[2])
	var t1: int = Time.get_ticks_usec()
	for p in paths:
		terrain.walk_first_hit(p[0], p[1], p[2])
	var t2: int = Time.get_ticks_usec()
	print("native %.2f us a path, GDScript %.2f us" % [(t1 - t0) / float(paths.size()), (t2 - t1) / float(paths.size())])
	quit()
