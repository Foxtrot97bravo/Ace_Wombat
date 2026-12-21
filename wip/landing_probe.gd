## Scratch (Operation Poseidon's wip/): one landing, watched. The carrier
## base with its fleet on the Front Line map sends its first waves by sea;
## prints the landing craft as they run in and beach, when each wave comes
## ashore and where its vehicles are a few minutes on.
## Run: godot --headless --path . --script res://wip/landing_probe.gd -- [minutes]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = float(args[0]) if args.size() > 0 else 15.0
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var base: RefCounted = BaseCommand.new().configure("carrier", DataFiles.load_json("res://data/ground/waves.json"), map,
			DataFiles.load_json("res://data/ground/columns.json"), DataFiles.load_json("res://data/ground/sights.json"),
			DataFiles.load_json("res://data/ground/hope.json"))
	var fleet: RefCounted = Fleet.new().configure_group(world, DataFiles.load_json("res://data/naval/fleet.json"), map, base.side)
	base.fleet = fleet
	var drives: Array = []
	var beached_at: Dictionary = {}
	var started: int = Time.get_ticks_msec()
	for t in roundi(minutes * 60.0 * 120.0):
		base.update(world)
		drives.resize(world.vehicles.size())
		base.look(world)
		base.control(drives)
		fleet.control(world, drives)
		world.step([], drives)
		for c in fleet.craft.size():
			var ship: RefCounted = fleet.craft_ships[c]
			if ship.aground and not beached_at.has(c):
				beached_at[c] = t
				print("craft %d beached at %.0f s at (%.0f, %.0f)" % [c, t / 120.0, ship.ground_x, ship.ground_z])
		if t % (60 * 120) == 0:
			var line: String = "%.0f s: %d vehicles, %d columns, %d craft:" % [t / 120.0, world.vehicles.size(), base.columns.size(), fleet.craft.size()]
			for c in fleet.craft.size():
				var ship: RefCounted = fleet.craft_ships[c]
				line += " [%d at (%.0f, %.0f) %.1f m/s]" % [fleet.craft_doing[c], ship.ground_x, ship.ground_z, ship.speed]
			print(line)
	var exit: Array = map.front_line.beach.exit
	for c in base.columns.size():
		var column: RefCounted = base.columns[c]
		var lead: RefCounted = column.vehicles[0]
		print("column %d (road %d): %d vehicles, the lead at (%.0f, %.0f), %.0f m from the beach exit" % [c, base.route_of[c],
			column.vehicles.size(), lead.ground_x, lead.ground_z, Vector2(lead.ground_x, lead.ground_z).distance_to(Vector2(exit[0], exit[1]))])
	print("ran in %.0f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	quit()
