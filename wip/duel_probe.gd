## Scratch (Operation Poseidon's wip/): the land side's defenses against the
## carrier side's fleet as the map lays them out, no jets and no waves.
## Prints every ship and site wrecked, when, and each gun's shots, then where
## everything stands.
## Run: godot --headless --path . --script res://wip/duel_probe.gd -- [minutes]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const Defenses = preload("res://sim/pilots/defenses.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = float(args[0]) if args.size() > 0 else 10.0
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var waves: Dictionary = DataFiles.load_json("res://data/ground/waves.json").duplicate(true)
	waves.first_s = 1.0e9
	var sights: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var columns: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var carrier_base: RefCounted = BaseCommand.new().configure("carrier", waves, map, columns, sights, hope)
	carrier_base.fleet = Fleet.new().configure_group(world, DataFiles.load_json("res://data/naval/fleet.json"), map, carrier_base.side)
	var land_base: RefCounted = BaseCommand.new().configure("airbase", waves, map, columns, sights, hope)
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/defenses.json")
	land_base.defenses = Defenses.new().configure(world, numbers.front_line, land_base.side, sights, float(numbers.raid_over_s))
	var bases: Array = [land_base, carrier_base]
	var drives: Array = []
	var wrecked: Dictionary = {}
	var started: int = Time.get_ticks_msec()
	for t in roundi(minutes * 60.0 * 120.0):
		for base in bases:
			base.update(world)
		drives.resize(world.vehicles.size())
		BaseCommand.look_all(world, bases)
		for base in bases:
			base.control(drives)
		carrier_base.fleet.control(world, drives)
		world.step([], drives)
		for k in world.vehicles.size():
			var v: RefCounted = world.vehicles[k]
			if v.wrecked and not wrecked.has(k):
				wrecked[k] = t
				print("%.0f s: %s %d (side %d) at (%.0f, %.0f) wrecked" % [t / 120.0, v.id, k, world.vehicle_sides[k], v.ground_x, v.ground_z])
	for k in world.vehicles.size():
		var v: RefCounted = world.vehicles[k]
		if v.has_gun and v.fires_shells:
			print("%s %d (side %d) at (%.0f, %.0f): %d shells, structure %.0f of %.0f" % [v.id, k, world.vehicle_sides[k], v.ground_x, v.ground_z,
				v.load_full - v.ammo, v.structure, v.strength])
	print("ran in %.0f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	quit()
