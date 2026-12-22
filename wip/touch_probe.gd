## Scratch (Operation Poseidon's wip/): whether reading a vehicle's
## orientation between ticks (as a readout or a renderer would) changes what
## the sim does. Runs the same wave driving over a ridge and turning about
## twice, once untouched and once with every vehicle's exposed_centre() read
## after every tick, and compares the world's state after each tick.
## Run: godot --headless --path . --script res://wip/touch_probe.gd
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://sim/pilots/column.gd")
const HopeTest = preload("res://tests/front_line_hope_test.gd")
const GateProbe = preload("res://wip/gate_probe.gd")

const SECONDS: float = 60.0


func _initialize() -> void:
	var plain: Array = _run(false)
	var touched: Array = _run(true)
	var first: int = -1
	for t in plain.size():
		if plain[t] != touched[t]:
			first = t
			break
	print("ticks %d, first differing tick %d" % [plain.size(), first])
	if first >= 0:
		var a: PackedFloat64Array = plain[first]
		var b: PackedFloat64Array = touched[first]
		var shown: int = 0
		for k in mini(a.size(), b.size()):
			if a[k] != b[k] and shown < 8:
				print("  value %d: %.17g vs %.17g" % [k, a[k], b[k]])
				shown += 1
	quit()


func _run(touch: bool) -> Array:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	GateProbe._make_ground(world.terrain, 600.0, INF)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sight_numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var held: Array = HopeTest._held_places(march)
	var unit: RefCounted = HopeTest._unit(world, march, sight_numbers, [[0.0, 1500.0], [0.0, 0.0]], 1500.0,
			held[1], 0, HopeTest.Role.HOLDS, Column, held[0])
	var column: RefCounted = unit.column
	column.give_hope(DataFiles.load_json("res://data/ground/hope.json"), 11)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var states: Array = []
	var pulled: bool = false
	for tick in roundi(SECONDS * 120.0):
		column.look(world)
		if tick == 600 and not pulled:
			pulled = true
			column._pull_back()
		var out: Array = column.control()
		for i in out.size():
			drives[unit.indices[i]] = out[i]
		world.step([], drives, [])
		if touch:
			for vehicle in world.vehicles:
				vehicle.exposed_centre()
		states.append(world.snapshot())
	return states
