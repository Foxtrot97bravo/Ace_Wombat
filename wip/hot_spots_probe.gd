## Scratch (Operation Poseidon's wip/): what single calls cost on the Front
## Line map: a crew's sight line (Sight.clear_line) between points 0.5 to 4 km
## apart near the roads, the terrain's first hit on a shell's one-tick path,
## a vehicle's drive step, a road driver's controls, and a base sending one
## wave, part by part.
## Run: godot --headless --path . --script res://wip/hot_spots_probe.gd
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")


func _initialize() -> void:
	var world: RefCounted = TestWorlds.front_line()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var points: Array = map.roads.canyon_road.points + map.roads.coast_road.points
	# Sight lines.
	var lines: Array = []
	while lines.size() < 4000:
		var a: Array = points[rng.randi_range(0, points.size() - 1)]
		var b: Array = points[rng.randi_range(0, points.size() - 1)]
		var pa := Vector3(float(a[0]), 0.0, float(a[1]))
		var pb := Vector3(float(b[0]), 0.0, float(b[1]))
		var d: float = pa.distance_to(pb)
		if d < 500.0 or d > 4000.0:
			continue
		pa.y = world.terrain.height_at(pa.x, pa.z) + 3.0
		pb.y = world.terrain.height_at(pb.x, pb.z) + 1.5
		lines.append([pa, pb])
	var t0: int = Time.get_ticks_usec()
	var clear: int = 0
	for l in lines:
		if Sight.clear_line(world, l[0], l[1], 0):
			clear += 1
	var t1: int = Time.get_ticks_usec()
	print("sight line, 0.5 to 4 km: %.1f us a call (%d of %d clear)" % [(t1 - t0) / float(lines.size()), clear, lines.size()])
	t0 = Time.get_ticks_usec()
	for l in lines:
		world.terrain.first_hit(l[0], l[1], 0.0)
	t1 = Time.get_ticks_usec()
	print("  of which the terrain: %.1f us a call" % [(t1 - t0) / float(lines.size())])
	t0 = Time.get_ticks_usec()
	for l in lines:
		world.structures.first_hit(l[0], l[1], 0.0)
	t1 = Time.get_ticks_usec()
	print("  the structures: %.1f us a call" % [(t1 - t0) / float(lines.size())])
	t0 = Time.get_ticks_usec()
	for l in lines:
		world.sight_through(l[0], l[1], 0)
	t1 = Time.get_ticks_usec()
	print("  the weather: %.1f us a call" % [(t1 - t0) / float(lines.size())])
	# A shell's one-tick path (1100 m/s: 9.2 m), low over the ground.
	var paths: Array = []
	for l in lines:
		var way: Vector3 = (l[1] - l[0]).normalized() * 9.2
		paths.append([l[0], l[0] + way])
	t0 = Time.get_ticks_usec()
	for p in paths:
		world.terrain.first_hit(p[0], p[1], 0.0)
		world.structures.first_hit(p[0], p[1], 0.0)
	t1 = Time.get_ticks_usec()
	print("a shell's tick against the ground: %.1f us" % [(t1 - t0) / float(paths.size())])
	# Surface under a vehicle.
	t0 = Time.get_ticks_usec()
	for l in lines:
		world.structures.surface_at(l[0].x, l[0].z, world.terrain)
	t1 = Time.get_ticks_usec()
	print("the surface under a point: %.1f us" % [(t1 - t0) / float(lines.size())])
	# One base sending one wave, part by part.
	var waves: Dictionary = DataFiles.load_json("res://data/ground/waves.json")
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sights: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var route: Array = map.roads.coast_road.points
	t0 = Time.get_ticks_usec()
	var members: Array = []
	for i in march.wave.size():
		var p: Array = route[mini(i, route.size() - 1)]
		var k: int = world.add_vehicle(march.wave[i], float(p[0]), float(p[1]), 0.0, 0)
		members.append(world.vehicles[k])
	t1 = Time.get_ticks_usec()
	var column: RefCounted = Column.new()
	column.form(members, route, march, sights, 0)
	var t2: int = Time.get_ticks_usec()
	column.give_hope(hope, 5)
	var t3: int = Time.get_ticks_usec()
	column.man_guns(world.bomb_types, world.gun_types, 9)
	var t4: int = Time.get_ticks_usec()
	print("one wave of %d: adding the vehicles %.2f ms, forming the column %.2f ms, its hope %.2f ms, manning its guns %.2f ms" % [
		march.wave.size(), (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, (t4 - t3) / 1000.0])
	t0 = Time.get_ticks_usec()
	var drives: Array = []
	for n in 120:
		drives = column.control()
	t1 = Time.get_ticks_usec()
	print("its controls: %.3f ms a tick (drivers, gunners, cover)" % [(t1 - t0) / 120000.0])
	t0 = Time.get_ticks_usec()
	for n in 120:
		for i in column.drivers.size():
			column.drivers[i].control(column.vehicles[i])
	t1 = Time.get_ticks_usec()
	print("  its drivers alone: %.3f ms a tick" % [(t1 - t0) / 120000.0])
	quit()
