## Scratch (Operation Poseidon's wip/): the land side's coastal guns against
## one enemy ship lying still off the landing beach. Prints the shells each
## coastal gun fired, where they burst from the ship, and the ship's damage.
## Run: godot --headless --path . --script res://wip/coastal_probe.gd -- [kind] [x] [z] [seconds]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Defenses = preload("res://sim/pilots/defenses.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var kind: String = args[0] if args.size() > 0 else "destroyer"
	var x: float = float(args[1]) if args.size() > 1 else -11500.0
	var z: float = float(args[2]) if args.size() > 2 else 1500.0
	var seconds: int = int(args[3]) if args.size() > 3 else 120
	var world: RefCounted = TestWorlds.front_line()
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/defenses.json")
	var defenses: RefCounted = Defenses.new().configure(world, numbers.front_line, 0, DataFiles.load_json("res://data/ground/sights.json"),
			float(numbers.raid_over_s))
	var s: int = world.add_ship(kind, x, z, 0.0, 1)
	var ship: RefCounted = world.vehicles[s]
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var bursts: Array = []
	var first: float = -1.0
	for t in seconds * 120:
		defenses.look(world)
		defenses.control(drives)
		world.step([], drives)
		for end in world.bomb_ends:
			var bomb: RefCounted = end.get("bomb")
			if bomb == null or bomb.launcher > -2 or not defenses.crews.has(-2 - bomb.launcher):
				continue
			var at: Vector3 = end.get("at", bomb.position)
			if first < 0.0:
				first = t / 120.0
			bursts.append(Vector2(at.x, at.z).distance_to(Vector2(ship.ground_x, ship.ground_z)))
		if ship.wrecked:
			break
	bursts.sort()
	var fired: Array = []
	for k in defenses.crews:
		if world.vehicles[k].fires_shells:
			fired.append("%s %d at (%.0f, %.0f): %d shells, %.1f km off" % [world.vehicles[k].id, k, world.vehicles[k].ground_x,
				world.vehicles[k].ground_z, world.vehicles[k].load_full - world.vehicles[k].ammo,
				world.vehicles[k].position.distance_to(ship.position) / 1000.0])
	print("%s at (%.0f, %.0f): %s; first burst %.1f s, %d bursts, nearest %.1f m, median %.1f m; the ship %s (structure %.0f of %.0f)" % [kind, x, z,
		"; ".join(fired), first, bursts.size(), bursts[0] if not bursts.is_empty() else -1.0, bursts[bursts.size() / 2] if not bursts.is_empty() else -1.0,
		"sunk" if ship.wrecked else "afloat", ship.structure, ship.strength])
	quit()
