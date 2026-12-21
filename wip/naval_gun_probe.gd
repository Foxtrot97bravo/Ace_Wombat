## Scratch (Operation Poseidon's wip/): a destroyer's main gun, manned by the
## gunner (gunner.gd, used as it is), on one enemy tank ashore at a range.
## Measured from outside: whether the crew spots it, the shells fired, where
## they burst from the tank, whether it's wrecked, and what the gunner's
## controls cost a call.
## The destroyer lies at the picket's station; the tank stands on the coast
## road, at the point given by its number along the road.
## Run: godot --headless --path . --script res://wip/naval_gun_probe.gd -- [road point ...]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Gunner = preload("res://sim/pilots/gunner.gd")
const DriveInput = preload("res://sim/drive_input.gd")


func _initialize() -> void:
	var points: Array = []
	for a in OS.get_cmdline_user_args():
		points.append(int(a))
	if points.is_empty():
		points = [60, 100, 140, 180, 220, 300]
	for point in points:
		_try(point)
	quit()


func _try(point: int) -> void:
	var world: RefCounted = TestWorlds.front_line()
	var ship_at := Vector2(-11500.0, 0.0)
	var s: int = world.add_ship("destroyer", ship_at.x, ship_at.y, 0.0, 1)
	var ship: RefCounted = world.vehicles[s]
	var road: Array = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads.coast_road.points
	var target_at := Vector2(float(road[point][0]), float(road[point][1]))
	var range_m: float = ship_at.distance_to(target_at)
	var k: int = world.add_vehicle("tank", target_at.x, target_at.y, PI * 0.5, 0)
	var tank: RefCounted = world.vehicles[k]
	var sight: RefCounted = Sight.new().configure("destroyer", DataFiles.load_json("res://data/ground/sights.json"))
	sight.unit = [ship]
	var gunner: RefCounted = Gunner.new()
	gunner.take_post(ship, sight, world.bomb_types[ship.shell_type], null, 11)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var drive := DriveInput.new()
	var fired: int = 0
	var bursts: Array = []
	var spotted_at: float = -1.0
	var cost_total: int = 0
	var cost_most: int = 0
	var calls: int = 0
	var wrecked_at: float = -1.0
	for t in 180 * 120:
		sight.look(world, ship, 1)
		if spotted_at < 0.0 and not sight.spotted().is_empty():
			spotted_at = t / 120.0
		drive.clear()
		var started: int = Time.get_ticks_usec()
		gunner.control(sight.now, drive)
		var cost: int = Time.get_ticks_usec() - started
		cost_total += cost
		cost_most = maxi(cost_most, cost)
		calls += 1
		drives[s] = drive
		var ammo_before: int = ship.ammo
		world.step([], drives)
		if ship.ammo < ammo_before:
			fired += ammo_before - ship.ammo
		for end in world.bomb_ends:
			var at: Vector3 = end.get("at", end.get("bomb").position if end.has("bomb") else Vector3.ZERO)
			bursts.append(Vector2(at.x, at.z).distance_to(Vector2(tank.ground_x, tank.ground_z)))
		if tank.wrecked and wrecked_at < 0.0:
			wrecked_at = t / 120.0
	bursts.sort()
	var median: float = bursts[bursts.size() / 2] if not bursts.is_empty() else -1.0
	print("road point %d, range %5.0f m: spotted at %.1f s; %d shells fired, %d burst, nearest %.1f m, median %.1f m from the tank; tank %s; gunner control %.1f µs a call on average, %d µs at most" % [
		point, range_m, spotted_at, fired, bursts.size(), bursts[0] if not bursts.is_empty() else -1.0, median,
		"wrecked at %.0f s (structure %.0f)" % [wrecked_at, tank.structure] if wrecked_at >= 0.0 else "whole (structure %.0f)" % tank.structure,
		float(cost_total) / calls, cost_most])
