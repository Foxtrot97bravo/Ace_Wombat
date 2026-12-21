## The native module (native/, sim/native.gd): the sim's hottest loops in
## C++, loaded headless, each giving its GDScript version's answers to the
## bit, so a server, a client and a replay agree whichever runs.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const Native = preload("res://sim/native.gd")

const STAGE: String = "Native module"
const TESTS: Array[String] = [
	"test_native_terrain_walk_agrees",
]

## Paths tried on each map, a quarter each of a shell's tick (9.2 m), a
## missile's or a bomb's (120 m), a sight line (1.5 km) and a radar's (6 km),
## the longer two with a clearance.
const PATHS: int = 20000
const LENGTHS: Array[float] = [9.2, 120.0, 1500.0, 6000.0]
const CLEARANCES: Array[float] = [0.0, 0.0, 3.0, 25.0]
## The control's walk sits this much higher, m.
const CONTROL_RAISE_M: float = 0.001


## Random paths over a terrain, from a seed: on and off the grid, starting a
## little under the ground to 60 m above it. Returns [[from, to, clearance]].
static func _paths(terrain: RefCounted, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var span_x: float = terrain.cells_x * terrain.cell_size
	var span_z: float = terrain.cells_z * terrain.cell_size
	var out: Array = []
	for n in PATHS:
		var kind: int = n % LENGTHS.size()
		var a := Vector3(terrain.origin_x + rng.randf_range(-0.1, 1.1) * span_x, 0.0,
			terrain.origin_z + rng.randf_range(-0.1, 1.1) * span_z)
		a.y = terrain.height_at(a.x, a.z) + rng.randf_range(-2.0, 60.0)
		var way := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 0.1), rng.randf_range(-1.0, 1.0)).normalized()
		out.append([a, a + way * LENGTHS[kind], CLEARANCES[kind]])
	return out


## How many of a terrain's paths the native walk answers differently from the
## GDScript walk, with the GDScript walk raised `raise` m (0 for none), and
## how many hit the ground. Returns [differ, hits].
static func _compare(terrain: RefCounted, paths: Array, raise: float) -> Array:
	var differ: int = 0
	var hits: int = 0
	for p in paths:
		var native: float = terrain._walker.first_hit(p[0], p[1], p[2])
		var here: float = terrain.walk_first_hit(p[0], p[1], p[2] + raise)
		if native >= 0.0:
			hits += 1
		if native != here:
			differ += 1
	return [differ, hits]


## The native terrain walk agrees with the GDScript one to the bit: 20,000
## paths each on the Front Line map and the test range, of every length, on
## and off the grid, with and without clearance, every answer the same, and it
## runs several times faster. Control: the GDScript walk raised a millimetre
## differs, and is caught.
func test_native_terrain_walk_agrees() -> Dictionary:
	var loaded: bool = Native.loaded()
	var front: RefCounted = TestWorlds.front_line_terrain()
	var range_terrain: RefCounted = TestWorlds.test_range_terrain()
	if not loaded or front._walker == null or range_terrain._walker == null:
		return {"name": "The native terrain walk agrees", "passed": false,
			"detail": "the native module didn't load (%s)" % Native.EXTENSION}
	var front_paths: Array = _paths(front, 6101)
	var range_paths: Array = _paths(range_terrain, 6102)
	var f: Array = _compare(front, front_paths, 0.0)
	var r: Array = _compare(range_terrain, range_paths, 0.0)
	var c: Array = _compare(front, front_paths, CONTROL_RAISE_M)
	var t0: int = Time.get_ticks_usec()
	for p in front_paths:
		front._walker.first_hit(p[0], p[1], p[2])
	var t1: int = Time.get_ticks_usec()
	for p in front_paths:
		front.walk_first_hit(p[0], p[1], p[2])
	var t2: int = Time.get_ticks_usec()
	var native_us: float = (t1 - t0) / float(front_paths.size())
	var here_us: float = (t2 - t1) / float(front_paths.size())
	return {
		"name": "The native terrain walk agrees",
		"passed": f[0] == 0 and r[0] == 0 and f[1] > 0 and r[1] > 0 and c[0] > 0,
		"detail": "%d paths on the Front Line map (%d hitting the ground) and %d on the test range (%d): %d and %d answers differed from the GDScript walk; natively %.2f us a path against %.2f in GDScript; control: the GDScript walk raised 1 mm differed on %d, caught" % [
			front_paths.size(), f[1], range_paths.size(), r[1], f[0], r[0], native_us, here_us, c[0]],
	}
