## Scratch (Operation Poseidon's wip/): both bases' waves on the Front Line
## map, timing each part of a tick: the crews looking, the drivers and
## gunners, and the world's step, with the mess (wrecks, smoke, craters) as
## it builds.
## Run: godot --headless --path . --script res://wip/front_cost_probe.gd -- [minutes]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: int = int(args[0]) if args.size() > 0 else 12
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
	var spent: Dictionary = {"look_tick": 0, "look_other": 0, "control": 0, "step": 0}
	var look_ticks: int = 0
	var worst: int = 0
	var other_ticks: int = 0
	for tick in minutes * 60 * 120:
		for base in bases:
			base.update(world)
		drives.resize(world.vehicles.size())
		var t0: int = Time.get_ticks_usec()
		for base in bases:
			base.look(world)
		var t1: int = Time.get_ticks_usec()
		for base in bases:
			base.control(drives)
		var t2: int = Time.get_ticks_usec()
		world.step([], drives)
		var t3: int = Time.get_ticks_usec()
		worst = maxi(worst, t3 - t0)
		if tick % 24 == 0:
			spent.look_tick += t1 - t0
			look_ticks += 1
		else:
			spent.look_other += t1 - t0
			other_ticks += 1
		spent.control += t2 - t1
		spent.step += t3 - t2
		if tick % 7200 == 7199:
			var n: int = look_ticks + other_ticks
			print("%2d min, %3d vehicles (%d wrecks, %d smoke columns, %d craters): worst tick %.2f ms; per tick on average %.2f ms looking (%.2f ms on a look tick, %.3f ms between), %.2f ms drivers and gunners, %.2f ms the world's step" % [
				(tick + 1) / 7200, world.vehicles.size(), world.structures.wrecks.count(), world.wind.smoke.count(),
				world.structures.craters.count(), worst / 1000.0, (spent.look_tick + spent.look_other) / 1000.0 / n,
				spent.look_tick / 1000.0 / maxi(look_ticks, 1), spent.look_other / 1000.0 / maxi(other_ticks, 1),
				spent.control / 1000.0 / n, spent.step / 1000.0 / n])
			spent = {"look_tick": 0, "look_other": 0, "control": 0, "step": 0}
			look_ticks = 0
			other_ticks = 0
			worst = 0
	quit()
