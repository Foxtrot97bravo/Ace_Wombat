## Scratch (Operation Poseidon's wip/): a wave setting up in its line and
## bounding, on the canyon road (the columns test's wave) or on flat ground
## with a straight road. Prints the room it read, the places it took, how
## long it took to form up, and every 10 s each tank's lane, how far it is off
## it and where it stands against the line; and what reading the ground cost.
## Run: godot --headless --path . --script res://wip/line_probe.gd -- canyon|flat [seconds]
extends SceneTree

const ColumnsTest = preload("res://tests/front_line_columns_test.gd")
const Column = preload("res://sim/pilots/column.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var where: String = args[0] if args.size() > 0 else "canyon"
	var seconds: int = int(args[1]) if args.size() > 1 else 240
	var world: RefCounted
	var column: RefCounted
	if where == "flat":
		world = SimWorld.new()
		world.terrain = Terrain.new()
		world.terrain.make_flat(10.0)
		var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
		var points: Array = [[0.0, 6000.0], [0.0, -6000.0]]
		var members: Array = []
		var back: float = 0.0
		for i in march.wave.size():
			var k: int = world.add_vehicle(march.wave[i], 0.0, back, 0.0, 0)
			members.append(world.vehicles[k])
			back += 45.0
		column = Column.new()
		column.form(members, points, march, DataFiles.load_json("res://data/ground/sights.json"), 0)
		ColumnsTest._march(world, column, 20 * 120, func(tick: int) -> void: pass)
	else:
		var made: Array = ColumnsTest._wave(Column)
		world = made[0]
		column = made[1]
		ColumnsTest._march(world, column, ColumnsTest.FORM_SECONDS * 120, func(tick: int) -> void: pass)
	var lead: int = column._first_alive(Column.Role.TANK)
	column.look(world)
	var t0: int = Time.get_ticks_usec()
	var at: float = column.drivers[lead].along + 150.0
	var left: float = column._room(at, -1.0, 550.0)
	var right: float = column._room(at, 1.0, 550.0)
	var cost: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("%s: room left %.0f m, right %.0f m at %.0f m along (read in %.2f ms)" % [where, left, right, at, cost])
	column.report_contact(column.drivers[lead].along + ColumnsTest.CONTACT_AHEAD_M)
	var formed: Array = [-1]
	var advances: Array = [0]
	var last_line: Array = [-INF]
	var watch := func(tick: int) -> void:
		if column.deployed and formed[0] < 0:
			formed[0] = tick
			print("formed up %.1f s after contact" % [tick / 120.0])
		if column.bounding and column.line_at != last_line[0]:
			if last_line[0] != -INF:
				advances[0] += 1
			last_line[0] = column.line_at
		if tick % (10 * 120) != 0:
			return
		var parts: Array = []
		for i in column.vehicles.size():
			if column.places[i] == null:
				continue
			var d: RefCounted = column.drivers[i]
			var v: RefCounted = column.vehicles[i]
			parts.append("%s%d %+.0f(%+.1f) %+.0f %s" % ["T" if column.roles[i] == Column.Role.TANK else "A", i,
				d.lane, d.off_line(v) - d.lane, d.along - column.line_at, "m" if v.speed > 0.3 else "s"])
		var phases: Array = []
		for p in column.pairs:
			phases.append(p.phase)
		var truck: int = column._first_alive(Column.Role.TRUCK)
		var rear: int = column._rearmost_in_line()
		print("t %3d s line %.0f phases %s convoy %.0f m back | %s" % [tick / 120, column.line_at, str(phases),
			column.drivers[rear].along - column.drivers[truck].along if rear >= 0 and truck >= 0 else -1.0, ", ".join(parts)])
	ColumnsTest._march(world, column, seconds * 120, watch)
	print("line moved up %d times in %d s" % [advances[0], seconds])
	quit()
