## Scratch (Operation Poseidon's wip/): both bases' waves on the Front Line
## map for some minutes, timing every part of every tick (the bases sending
## waves, the crews looking, the drivers and gunners, the world's step), and
## printing the worst ticks part by part, and the average.
## Run: godot --headless --path . --script res://wip/spike_probe.gd -- [minutes] [worst to show]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = float(args[0]) if args.size() > 0 else 11.0
	var show: int = int(args[1]) if args.size() > 1 else 12
	var world: RefCounted = TestWorlds.front_line()
	var waves: Dictionary = DataFiles.load_json("res://data/ground/waves.json")
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sights: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var bases: Array = []
	for name in ["airbase", "carrier"]:
		bases.append(BaseCommand.new().configure(name, waves, map, march, sights, hope))
	var drives: Array = []
	var ticks: Array = []
	var total := [0, 0, 0, 0]
	var count: int = roundi(minutes * 60.0 * 120.0)
	for tick in count:
		var t0: int = Time.get_ticks_usec()
		for base in bases:
			base.update(world)
		drives.resize(world.vehicles.size())
		var t1: int = Time.get_ticks_usec()
		for base in bases:
			base.look(world)
		var t2: int = Time.get_ticks_usec()
		for base in bases:
			base.control(drives)
		var t3: int = Time.get_ticks_usec()
		world.step([], drives)
		var t4: int = Time.get_ticks_usec()
		var parts := [t1 - t0, t2 - t1, t3 - t2, t4 - t3]
		for p in 4:
			total[p] += parts[p]
		ticks.append([t4 - t0, tick, parts, world.vehicles.size()])
	ticks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("%d ticks, %d vehicles at the end; average per tick %.3f ms sending, %.3f looking, %.3f driving and gunning, %.3f the step" % [
		count, world.vehicles.size(), total[0] / 1000.0 / count, total[1] / 1000.0 / count, total[2] / 1000.0 / count,
		total[3] / 1000.0 / count])
	for i in mini(show, ticks.size()):
		var t: Array = ticks[i]
		print("tick %6d (%.1f s), %3d vehicles: %.2f ms = sending %.2f, looking %.2f, driving and gunning %.2f, step %.2f" % [
			t[1], t[1] / 120.0, t[3], t[0] / 1000.0, t[2][0] / 1000.0, t[2][1] / 1000.0, t[2][2] / 1000.0,
			t[2][3] / 1000.0])
	quit()
