## Scratch (Operation Poseidon's wip/): what a wave's gunners cost a tick
## with enemy jets overhead: a company wave on level ground, its crews looking
## and its gunners manned, and jets of the other side flying straight and
## level over it, timed tick by tick; prints the average, the worst ticks and
## which ticks of every 24 they fall on.
## Run: godot --headless --path . --script res://wip/gunner_cost_probe.gd -- [jets] [seconds]
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const ProfilingWorld = preload("res://wip/profiling_world.gd")
const ProfilingColumn = preload("res://wip/profiling_column.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var jets: int = int(args[0]) if args.size() > 0 else 16
	var seconds: int = int(args[1]) if args.size() > 1 else 30
	var world: RefCounted = ProfilingWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(10.0)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sights: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var points: Array = [[0.0, 3000.0], [0.0, -20000.0]]
	var members: Array = []
	for i in march.wave.size():
		var k: int = world.add_vehicle(march.wave[i], 0.0, 2000.0 - 30.0 * i, 0.0, 0)
		members.append(world.vehicles[k])
	var column: RefCounted = ProfilingColumn.new()
	column.form(members, points, march, sights, 0)
	column.man_guns(world.bomb_types, world.gun_types, 11)
	var sides := PackedInt32Array()
	var pilots: Array = []
	for j in jets:
		var jet: RefCounted = JetFactory.create("light_fighter")
		var at := Vector3(-3000.0 + 400.0 * (j % 4), 1500.0 + 100.0 * (j / 4), 1500.0 - 300.0 * (j / 4))
		jet.place(at, Vector3(150.0, 0.0, 0.0), Basis.looking_at(Vector3(1.0, 0.0, 0.0), Vector3.UP).get_rotation_quaternion())
		jet.core_spool = 0.85
		for k in jet.structure.size():
			jet.structure[k] = 1.0e12
		world.add_jet(jet)
		jet.measure(world)
		sides.append(1)
		var drone: RefCounted = DronePilot.new()
		drone.heading = PI * 0.5
		drone.altitude = at.y
		drone.speed = 150.0
		drone.start(DronePilot.Move.STRAIGHT)
		pilots.append(drone)
	world.jet_sides = sides
	var by_phase: Array = []
	by_phase.resize(24)
	by_phase.fill(0)
	var counts: Array = []
	counts.resize(24)
	counts.fill(0)
	var worst: Array = []
	var total: int = 0
	var gun_total: int = 0
	for tick in seconds * 120:
		var inputs: Array = []
		for j in jets:
			inputs.append(pilots[j].fly(world.jets[j]))
		ProfilingWorld.clear()
		var t0: int = Time.get_ticks_usec()
		column.look(world)
		var drives: Array = column.control()
		var t1: int = Time.get_ticks_usec()
		world.step(inputs, drives)
		var gun: int = ProfilingWorld.spent.get("gunners", 0)
		total += t1 - t0
		gun_total += gun
		by_phase[tick % 24] += gun
		counts[tick % 24] += 1
		worst.append([gun, tick, t1 - t0])
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("%d jets overhead, %d s: the wave's looking and controls %.3f ms a tick on average, its gunners %.3f ms" % [
		jets, seconds, total / 1000.0 / (seconds * 120), gun_total / 1000.0 / (seconds * 120)])
	var phases: String = "gunners by tick of every 24 (ms on average):"
	for p in 24:
		phases += " %.2f" % [by_phase[p] / 1000.0 / maxi(counts[p], 1)]
	print(phases)
	for i in 6:
		print("tick %d (%d of 24): gunners %.2f ms, the wave's look and controls %.2f ms" % [worst[i][1], worst[i][1] % 24,
			worst[i][0] / 1000.0, worst[i][2] / 1000.0])
	quit()
