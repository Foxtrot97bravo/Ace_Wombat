## Scratch (Operation Poseidon's wip/): checks the native rounds against the
## GDScript ones before there's a test for it. Builds two identical worlds on
## the Front Line map (16 jets in a merge, two of them crashed, the carrier
## at sea), fills both with the same rounds (fired at jets close by, at the
## ground, at the carrier's hull, and some about to be spent), flies one
## world's through the native module and the other's through GDScript, and
## compares their rounds, ends and jets byte for byte every tick; then again
## in a layered wind. Then times both.
## Run: godot --headless --path . --script res://wip/native_rounds_probe.gd -- [rounds] [ticks]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var count: int = int(args[0]) if args.size() > 0 else 3000
	var ticks: int = int(args[1]) if args.size() > 1 else 240
	for windy in [false, true]:
		var worlds: Array = [_world(windy), _world(windy)]
		worlds[1].rounds.use_native = false
		for w in worlds:
			_fill(w, count)
		var differ: int = 0
		var first_differ: String = ""
		var ended := [0, 0, 0]
		var times := [0, 0]
		for t in ticks:
			for k in 2:
				var w: RefCounted = worlds[k]
				var froms := PackedVector3Array()
				var orientations: Array = []
				for jet in w.jets:
					froms.append(jet.position)
					orientations.append(jet.orientation)
				var t0: int = Time.get_ticks_usec()
				w.rounds.step(w, froms, orientations)
				times[k] += Time.get_ticks_usec() - t0
				w.tick += 1
			var a: RefCounted = worlds[0].rounds
			var b: RefCounted = worlds[1].rounds
			var same: bool = var_to_bytes(a.ids) == var_to_bytes(b.ids) and var_to_bytes(a.shooters) == var_to_bytes(b.shooters) \
				and var_to_bytes(a.types) == var_to_bytes(b.types) and var_to_bytes(a.ages) == var_to_bytes(b.ages) \
				and var_to_bytes(a.positions) == var_to_bytes(b.positions) and var_to_bytes(a.velocities) == var_to_bytes(b.velocities) \
				and var_to_bytes(a.ends) == var_to_bytes(b.ends)
			for j in worlds[0].jets.size():
				same = same and var_to_bytes(worlds[0].jets[j].structure) == var_to_bytes(worlds[1].jets[j].structure) \
					and worlds[0].jets[j].killed == worlds[1].jets[j].killed
			if not same:
				differ += 1
				if first_differ.is_empty():
					first_differ = "tick %d: %d and %d rounds, %d and %d ends; first ends %s / %s" % [t, a.count(), b.count(),
						a.ends.size(), b.ends.size(), str(a.ends.slice(0, 2)), str(b.ends.slice(0, 2))]
			for e in a.ends:
				ended[int(e.how)] += 1
		print("%s: %d rounds over %d ticks, %d ticks differ; ended %d on jets, %d on the ground or the hull, %d spent; native %.3f ms a tick, GDScript %.3f ms a tick" % [
			"layered wind" if windy else "calm air", count, ticks, differ, ended[0], ended[1], ended[2],
			times[0] / 1000.0 / ticks, times[1] / 1000.0 / ticks])
		if differ > 0:
			print("  " + first_differ)
	quit()


func _world(windy: bool) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	if windy:
		world.wind.configure([{"altitude": 0.0, "wind": [6.0, 0.0, -3.0]}, {"altitude": 3000.0, "wind": [25.0, 0.5, 10.0]}])
	var line: Array = RoadDriver.line_of(map.roads.canyon_road.points)
	var road: RefCounted = RoadDriver.new()
	road.route = line[0]
	road._along = line[1]
	var over: Vector2 = road.point_at(road.length() / 2.0)
	var middle := Vector3(over.x, 0.0, over.y)
	middle.y = world.terrain.height_at(middle.x, middle.z) + 300.0
	var sides := PackedInt32Array()
	for i in 16:
		var jet: RefCounted = JetFactory.create("light_fighter")
		var at: Vector3 = middle + Vector3((i % 4) * 300.0 - 450.0, (i / 4) * 60.0, (i / 4) * 250.0 - 375.0)
		var turn := Quaternion(Vector3(0.3, 1.0, 0.1).normalized(), 0.4 * i)
		jet.place(at, turn * Vector3(0.0, 0.0, -220.0), turn)
		world.add_jet(jet)
		sides.append(i % 2)
		if i == 5 or i == 11:
			jet.crashed = true
	world.jet_sides = sides
	world.gun_type_index("cannon_20mm") if world.gun_types.is_empty() else 0
	return world


func _fill(world: RefCounted, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var gun: int = 0
	var lifetime: int = world.gun_types[gun].lifetime_ticks
	var structures: RefCounted = world.structures
	for n in count:
		var kind: int = n % 4
		var shooter: int = rng.randi_range(0, 15) if rng.randf() < 0.9 else -2 - rng.randi_range(0, 50)
		var from: Vector3
		var to: Vector3
		match kind:
			0, 1:
				to = world.jets[rng.randi_range(0, 15)].position + Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-6.0, 6.0))
				from = to + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(30.0, 400.0)
			2:
				to = world.jets[0].position + Vector3(rng.randf_range(-3000.0, 3000.0), 0.0, rng.randf_range(-3000.0, 3000.0))
				to.y = world.terrain.height_at(to.x, to.z)
				from = to + Vector3(rng.randf_range(-300.0, 300.0), rng.randf_range(20.0, 600.0), rng.randf_range(-300.0, 300.0))
			3:
				if structures.has_carrier and n % 8 == 3:
					to = structures.deck_centre + Vector3(rng.randf_range(-20.0, 20.0), rng.randf_range(-15.0, 0.0), rng.randf_range(-120.0, 120.0))
				else:
					to = world.jets[rng.randi_range(0, 15)].position + Vector3(rng.randf_range(-200.0, 200.0), rng.randf_range(-200.0, 200.0), rng.randf_range(-200.0, 200.0))
				from = to + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.2, 1.0), rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(100.0, 900.0)
		var v: Vector3 = (to - from).normalized() * rng.randf_range(700.0, 1100.0)
		world.rounds.add(n + 1, shooter, gun, from, v)
		if n % 7 == 0:
			world.rounds.ages[world.rounds.ages.size() - 1] = lifetime - rng.randi_range(1, 30)
