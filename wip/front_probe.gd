## Scratch (Operation Poseidon's wip/): both bases sending their waves on the
## Front Line map, no jets. Prints every battalion's state each minute and
## what a tick costs.
## Run: godot --headless --path . --script res://wip/front_probe.gd -- [minutes]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: int = int(args[0]) if args.size() > 0 else 20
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
	var started: int = Time.get_ticks_usec()
	var last: int = started
	for tick in minutes * 60 * 120:
		for base in bases:
			base.update(world)
		drives.resize(world.vehicles.size())
		for base in bases:
			base.look(world)
		for base in bases:
			base.control(drives)
		world.step([], drives)
		if tick % 7200 == 7199:
			var now: int = Time.get_ticks_usec()
			print("%2d min, %d vehicles, %.2f ms a tick this minute" % [(tick + 1) / 7200, world.vehicles.size(), (now - last) / 1000.0 / 7200.0])
			last = now
			for b in bases.size():
				var base: RefCounted = bases[b]
				for c in base.columns.size():
					var column: RefCounted = base.columns[c]
					var alive: int = 0
					for v in column.vehicles:
						if not v.wrecked:
							alive += 1
					var state: String = "broken" if column.broken else ("dug in" if column.dug_in else ("set up" if column.bounding else "marching"))
					var lead: float = -1.0
					for d in column.drivers.size():
						if not column.vehicles[d].wrecked and column.roles[d] == 1:
							lead = column.drivers[d].along
							break
					print("   side %d wave %d route %d level %d: %d alive, %s, hope %.2f, lead tank %.1f km along" % [base.side, c, base.route_of[c],
						base.level_of[c], alive, state, column.hope.hope, lead / 1000.0])
	print("%.1f s wall" % ((Time.get_ticks_usec() - started) / 1000000.0))
	quit()
