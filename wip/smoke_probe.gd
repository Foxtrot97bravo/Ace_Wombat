## Scratch (Operation Poseidon's wip/): a tank throws smoke in front of an
## enemy tank's crew 1 km off; prints when the crew has it in sight, how much
## light a jet's line down to it keeps, its salvos left, and whether a replay
## matches.
## Run: godot --headless --path . --script res://wip/smoke_probe.gd
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const Sight = preload("res://sim/pilots/sight.gd")

const PRESSES: Array = [120, 120 * 90, 120 * 100]
const LOOKS_S: Array = [0.9, 2.0, 5.0, 30.0, 55.0, 62.0, 70.0, 80.0]


func _initialize() -> void:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(10.0)
	world.structures.configure({})
	world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	world.add_vehicle("tank", 0.0, -1000.0, PI, 1)
	var sight: RefCounted = Sight.new().configure("tank", DataFiles.load_json("res://data/ground/sights.json"))
	var start: PackedFloat64Array = world.snapshot()
	var record: Array = []
	var looks: Dictionary = {}
	for s in LOOKS_S:
		looks[roundi(s * 120.0)] = s
	for t in 120 * 105:
		var mine := DriveInput.new()
		if t in PRESSES:
			mine.buttons = DriveInput.SMOKE
		record.append(world.step([], [mine, DriveInput.new()]))
		sight.look(world, world.vehicles[1], 1)
		if looks.has(t):
			var target: Vector3 = Sight.eyes_of(world.vehicles[0])
			var jet_behind: float = world.sight_through(Vector3(0.0, 2010.0, 600.0), target, world.tick)
			var jet_over_enemy: float = world.sight_through(Vector3(0.0, 1510.0, -1500.0), target, world.tick)
			var crew_line: float = world.sight_through(Sight.eyes_of(world.vehicles[1]), target, world.tick)
			print("%5.1f s: enemy crew has it in sight %s (light on its line %.3f); a jet's line down from behind keeps %.3f, from over the enemy %.3f; salvos left %d, smoke columns %d" % [
				looks[t], str(sight.contacts.has("vehicle 0") and sight.contacts["vehicle 0"].in_sight), crew_line, jet_behind, jet_over_enemy,
				world.vehicles[0].smoke_left, world.wind.smoke.count()])
	var end: PackedFloat64Array = world.snapshot()
	world.restore(start)
	for t in record.size():
		world.step_flat(record[t])
	print("replay matches: %s" % str(world.snapshot() == end))
	quit()
