## Scratch (Operation Poseidon's wip/): naval gunfire on a target the troops
## show the ships. The carrier side's base and fleet on the Front Line map;
## enemy tanks parked on the coast road where the ships can't see them; a
## carrier-side column of tanks sent up the coast road toward them. Prints
## when the troops first fire on them, when the ships do, where the ships'
## shells burst from the nearest enemy, and when each enemy is wrecked.
## Run: godot --headless --path . --script res://wip/show_probe.gd -- [minutes] [enemy road point] [troops from point]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = float(args[0]) if args.size() > 0 else 6.0
	var enemy_point: int = int(args[1]) if args.size() > 1 else 140
	var troops_from: int = int(args[2]) if args.size() > 2 else 90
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
	var road: Array = map.roads.coast_road.points
	# The enemy: three tanks parked along the road, 40 m apart.
	var enemies: Array = []
	for i in 3:
		var p: Array = road[enemy_point + i * 2]
		var q: Array = road[enemy_point + i * 2 + 1]
		var k: int = world.add_vehicle("tank", float(p[0]), float(p[1]), atan2(float(q[0]) - float(p[0]), -(float(q[1]) - float(p[1]))), 0)
		enemies.append(k)
	# The troops: two tanks sent up the road toward them.
	var route: Array = road.slice(troops_from, enemy_point - 10)
	base._send_wave(world, 0, 0, ["tank", "tank"], route)
	var troops: Array = base.indices[0]
	var drives: Array = []
	var troops_first: float = -1.0
	var ships_first: float = -1.0
	var ships_near: Array = []
	var shown_first: float = -1.0
	var wrecked_at: Dictionary = {}
	var ship_set: Dictionary = {}
	for k in fleet.crews.keys():
		ship_set[k] = true
	for t in roundi(minutes * 60.0 * 120.0):
		base.update(world)
		drives.resize(world.vehicles.size())
		base.look(world)
		if shown_first < 0.0 and not fleet.shown.is_empty():
			shown_first = t / 120.0
			print("%.1f s: shown to the ships: %s" % [shown_first, fleet.shown.keys()])
		base.control(drives)
		fleet.control(world, drives)
		world.step([], drives)
		for end in world.bomb_ends:
			var bomb: RefCounted = end.get("bomb")
			var at: Vector3 = end.get("at", bomb.position if bomb != null else Vector3.ZERO)
			# A vehicle's shell names it as -2 - its place in the world's vehicles.
			var by: int = -2 - bomb.launcher if bomb != null and bomb.launcher <= -2 else -1
			var nearest: float = INF
			for k in enemies:
				nearest = minf(nearest, Vector2(at.x, at.z).distance_to(Vector2(world.vehicles[k].ground_x, world.vehicles[k].ground_z)))
			if troops.has(by) and troops_first < 0.0:
				troops_first = t / 120.0
				print("%.1f s: the troops' first shell burst %.0f m from the nearest enemy" % [troops_first, nearest])
			elif fleet.crews.has(by):
				if ships_first < 0.0:
					ships_first = t / 120.0
					print("%.1f s: the ships' first shell (vehicle %d) burst %.0f m from the nearest enemy" % [ships_first, by, nearest])
				ships_near.append(nearest)
		for k in enemies:
			if world.vehicles[k].wrecked and not wrecked_at.has(k):
				wrecked_at[k] = t / 120.0
				print("%.1f s: enemy %d wrecked" % [t / 120.0, k])
	ships_near.sort()
	print("ships' shells: %d burst, nearest %.1f m, median %.1f m from the nearest enemy" % [ships_near.size(),
		ships_near[0] if not ships_near.is_empty() else -1.0, ships_near[ships_near.size() / 2] if not ships_near.is_empty() else -1.0])
	var lead: RefCounted = world.vehicles[troops[0]]
	print("troops' lead at (%.0f, %.0f), %s; crews afloat: %s" % [lead.ground_x, lead.ground_z, "wrecked" if lead.wrecked else "whole", fleet.crews.keys()])
	quit()
