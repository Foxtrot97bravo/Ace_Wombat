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
	print("lanes z ", fleet.lanes_z, "\nlanes shore ", fleet.lanes_shore)
	var drives: Array = []
	var beached_at: Dictionary = {}
	var closest: Array = [INF, 0.0, -1, -1, 0.0, 0.0]
	var started: int = Time.get_ticks_msec()
	for t in roundi(minutes * 60.0 * 120.0):
		var before: int = base.columns.size()
		base.update(world)
		for c in range(before, base.columns.size()):
			var column: RefCounted = base.columns[c]
			print("%.0f s: wave on road %d comes ashore, %d vehicles, the last at (%.0f, %.0f), the lead at (%.0f, %.0f)" % [t / 120.0,
				base.route_of[c], column.vehicles.size(), column.vehicles[-1].ground_x, column.vehicles[-1].ground_z,
				column.vehicles[0].ground_x, column.vehicles[0].ground_z])
		drives.resize(world.vehicles.size())
		base.look(world)
		base.control(drives)
		fleet.control(world, drives)
		world.step([], drives)
		for c in fleet.craft.size():
			var ship: RefCounted = fleet.craft_ships[c]
			if ship.aground and not beached_at.has(c):
				beached_at[c] = t
				print("craft %d (berth %d, lane %d) beached at %.0f s at (%.0f, %.0f)" % [c, fleet.craft_berth[c], fleet.craft_lane[c], t / 120.0, ship.ground_x, ship.ground_z])
			if not ship.aground and beached_at.has(c) and fleet.craft_doing[c] == Fleet.Craft.WAITING:
				beached_at.erase(c)
		# The closest any two craft come, and when.
		for a in fleet.craft.size():
			for b in range(a + 1, fleet.craft.size()):
				var gap: float = Vector2(fleet.craft_ships[a].ground_x - fleet.craft_ships[b].ground_x,
					fleet.craft_ships[a].ground_z - fleet.craft_ships[b].ground_z).length()
				if gap < closest[0]:
					closest = [gap, t / 120.0, a, b, fleet.craft_ships[a].ground_x, fleet.craft_ships[a].ground_z]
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
		var wrecks: int = 0
		for vehicle in column.vehicles:
			if vehicle.wrecked:
				wrecks += 1
		print("column %d (road %d): %d vehicles, %d wrecked, the lead at (%.0f, %.0f), %.0f m from the beach exit" % [c, base.route_of[c],
			column.vehicles.size(), wrecks, lead.ground_x, lead.ground_z, Vector2(lead.ground_x, lead.ground_z).distance_to(Vector2(exit[0], exit[1]))])
	print("closest two craft came: %.1f m at %.0f s (craft %d and %d, at (%.0f, %.0f))" % closest)
	for c in fleet.craft.size():
		var ship: RefCounted = fleet.craft_ships[c]
		print("craft %d: doing %d at (%.0f, %.0f), berth %d at %s" % [c, fleet.craft_doing[c], ship.ground_x, ship.ground_z, fleet.craft_berth[c], fleet.berth_point(fleet.craft_berth[c])])
	print("ran in %.0f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	quit()
