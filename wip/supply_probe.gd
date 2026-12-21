## Scratch (Operation Poseidon's wip/): supply runs, watched. The carrier
## side's fleet on the Front Line map with its base sending no waves; prints
## the convoy every minute, when it gets through, turns and gets back, the
## base's tickets, how far its escorts stray from their stations while it
## sails in, and the closest any of its ships comes to land or to another
## ship. Optionally sinks the supply ship at a time.
## Run: godot --headless --path . --script res://wip/supply_probe.gd -- [minutes] [sink at s]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const SupplyRun = preload("res://sim/pilots/supply_run.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = float(args[0]) if args.size() > 0 else 70.0
	var sink_s: int = int(args[1]) if args.size() > 1 else -1
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var waves: Dictionary = DataFiles.load_json("res://data/ground/waves.json").duplicate(true)
	waves.first_s = 1.0e9
	var base: RefCounted = BaseCommand.new().configure("carrier", waves, map, DataFiles.load_json("res://data/ground/columns.json"),
			DataFiles.load_json("res://data/ground/sights.json"), DataFiles.load_json("res://data/ground/hope.json"))
	var fleet: RefCounted = Fleet.new().configure_group(world, DataFiles.load_json("res://data/naval/fleet.json"), map, base.side)
	base.fleet = fleet
	var run: RefCounted = fleet.supply
	var drives: Array = []
	var tickets: int = base.tickets
	var doing: int = run.doing
	var worst_stray: Array = [0.0, 0.0, 0.0]
	var nearest_land: float = INF
	var closest: Array = [INF, 0.0, -1, -1]
	var started: int = Time.get_ticks_msec()
	print("offshore at %s, lane %s, tickets %d" % [run.offshore_point(), run.lane, tickets])
	for t in roundi(minutes * 60.0 * 120.0):
		base.update(world)
		drives.resize(world.vehicles.size())
		fleet.control(world, drives)
		world.step([], drives)
		if sink_s >= 0 and t == sink_s * 120:
			world.vehicles[run.ship].take_hit(INF)
			print("%.0f s: supply ship sunk at (%.0f, %.0f)" % [t / 120.0, world.vehicles[run.ship].ground_x, world.vehicles[run.ship].ground_z])
		var supply: RefCounted = world.vehicles[run.ship]
		if base.tickets != tickets:
			print("%.0f s: tickets %d -> %d" % [t / 120.0, tickets, base.tickets])
			tickets = base.tickets
		if run.doing != doing:
			print("%.0f s: run %d -> %d, supply ship at (%.0f, %.0f) %.1f m/s, %.0f m from the beach exit" % [t / 120.0, doing, run.doing,
				supply.ground_x, supply.ground_z, supply.speed, Vector2(supply.ground_x, supply.ground_z).distance_to(run.beach_at)])
			doing = run.doing
		if run.doing == SupplyRun.Run.SAILING_IN and absf(supply.speed) > 0.5:
			for i in run.escorts.size():
				var escort: RefCounted = world.vehicles[run.escorts[i]]
				var station: Array = run.numbers.sea_wave[i]
				var reach: float = Vector2(float(station[1]), float(station[2])).length()
				worst_stray[i] = maxf(worst_stray[i], Vector2(escort.ground_x, escort.ground_z).distance_to(run.escort_helms[i].station()) / reach)
		if t % 120 == 0:
			var convoy: Array = [run.ship]
			convoy.append_array(run.escorts)
			for k in convoy:
				var body: RefCounted = world.vehicles[k]
				if body.aground:
					print("%.0f s: ship %d aground at (%.0f, %.0f)" % [t / 120.0, k, body.ground_x, body.ground_z])
				# The nearest land on rings out to 1.5 km.
				var r: float = 50.0
				while r <= 1500.0 and r < nearest_land:
					var found: bool = false
					for a in 24:
						var q: Vector2 = Vector2(body.ground_x, body.ground_z) + Vector2.from_angle(a * TAU / 24.0) * r
						if world.terrain.height_at(q.x, q.y) > 0.0:
							found = true
							break
					if found:
						nearest_land = r
						break
					r += 50.0
				for j in world.vehicles.size():
					if j == k or (convoy.has(j) and j < k):
						continue
					var other: RefCounted = world.vehicles[j]
					var gap: float = Vector2(body.ground_x - other.ground_x, body.ground_z - other.ground_z).length()
					if gap < closest[0]:
						closest = [gap, t / 120.0, k, j]
		if t % (300 * 120) == 0:
			var line: String = "%.0f s: run %d, supply ship at (%.0f, %.0f) %.1f m/s; escorts off their stations:" % [t / 120.0, run.doing,
				supply.ground_x, supply.ground_z, supply.speed]
			for i in run.escorts.size():
				var escort: RefCounted = world.vehicles[run.escorts[i]]
				line += " %.0f m" % Vector2(escort.ground_x, escort.ground_z).distance_to(run.escort_helms[i].station())
			print(line)
	print("escorts' worst stray while it sailed in, share of their station's distance: %.2f, %.2f, %.2f" % worst_stray)
	print("nearest land to any convoy ship (to 1.5 km): %.0f m; closest two ships: %.1f m at %.0f s (ships %d and %d)" % [nearest_land, closest[0], closest[1], closest[2], closest[3]])
	print("runs %d, delivered %d, ran in %.0f s" % [run.runs, run.delivered, (Time.get_ticks_msec() - started) / 1000.0])
	quit()
