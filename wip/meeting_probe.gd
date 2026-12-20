## Scratch (Operation Poseidon's wip/): two manned battalions marching at each
## other on a level road, with their hope and their gunners. Prints how the
## meeting goes and what it costs.
## Run: godot --headless --path . --script res://wip/meeting_probe.gd -- [seconds] [gap_m]
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://sim/pilots/column.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var seconds: int = int(args[0]) if args.size() > 0 else 240
	var gap: float = float(args[1]) if args.size() > 1 else 5000.0
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(10.0)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sights: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope_numbers: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var columns: Array = []
	var indices: Array = []
	for side in 2:
		var dir: float = -1.0 if side == 0 else 1.0
		var points: Array = [[0.0, -dir * 12000.0], [0.0, dir * 12000.0]]
		var lead_z: float = -dir * gap * 0.5
		var members: Array = []
		var idx: Array = []
		for i in march.battalion.size():
			var z: float = lead_z - dir * 25.0 * i
			var k: int = world.add_vehicle(march.battalion[i], 0.0, z, 0.0 if side == 0 else PI, side)
			idx.append(k)
			members.append(world.vehicles[k])
		var column: RefCounted = Column.new()
		column.form(members, points, march, sights, side)
		column.give_hope(hope_numbers, 11 + side)
		column.man_guns(world.bomb_types, world.gun_types, 100 * side)
		columns.append(column)
		indices.append(idx)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var started: int = Time.get_ticks_usec()
	for tick in seconds * 120:
		for column in columns:
			column.look(world)
		for c in columns.size():
			var out: Array = columns[c].control()
			for i in out.size():
				drives[indices[c][i]] = out[i]
		world.step([], drives)
		if tick % 1200 == 1199:
			var line: String = "%3d s:" % ((tick + 1) / 120)
			for c in columns.size():
				var column: RefCounted = columns[c]
				var tank: RefCounted = column.vehicles[2]
				line += "  side %d lost %d hope %.2f %s bounding %s contact %.0f tank1 z %.0f speed %.1f;" % [c, column.hope.lost,
					column.hope.hope, "BROKEN" if column.broken else ("DUG IN" if column.dug_in else ""), column.bounding, column.contact, tank.position.z, tank.speed]
			line += " shells in air %d" % world.bombs.size()
			print(line)
	var wall: float = (Time.get_ticks_usec() - started) / 1000000.0
	print("%.1f s wall for %d s, %.3f ms per tick" % [wall, seconds, wall * 1000.0 / (seconds * 120)])
	quit()
