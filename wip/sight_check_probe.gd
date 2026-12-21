## Scratch (Operation Poseidon's wip/): which of the carrier side's armed
## ships can see which points ashore at the war's start, by line of sight
## and their crews' reach for a tank.
## Run: godot --headless --path . --script res://wip/sight_check_probe.gd -- [coast road point ...]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const Sight = preload("res://sim/pilots/sight.gd")


func _initialize() -> void:
	var points: Array = []
	for a in OS.get_cmdline_user_args():
		points.append(int(a))
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var fleet: RefCounted = Fleet.new().configure_group(world, DataFiles.load_json("res://data/naval/fleet.json"), map, 1)
	var road: Array = map.roads.coast_road.points
	for point in points:
		var p: Array = road[point]
		var e: int = world.add_vehicle("tank", float(p[0]), float(p[1]), 0.0, 0)
		var enemy: RefCounted = world.vehicles[e]
		var top: Vector3 = enemy.position + Vector3(0.0, 2.0 * enemy.half.y, 0.0)
		for k in world.vehicles.size():
			var ship: RefCounted = world.vehicles[k]
			if not ship.has_method("sail_speed") or not ship.has_gun:
				continue
			var eyes: Vector3 = Sight.eyes_of(ship)
			print("point %d at (%.0f, %.0f, %.1f): %s %d at (%.0f, %.0f) %.0f m, line %s" % [point, top.x, top.z, top.y, ship.id, k,
				ship.ground_x, ship.ground_z, eyes.distance_to(top), "clear" if Sight.clear_line(world, eyes, top, 0) else "blocked"])
	quit()
