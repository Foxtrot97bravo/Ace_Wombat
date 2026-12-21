## Scratch (Operation Poseidon's wip/): candidate spots for sites on the Front
## Line map: the ground's height there, how much it rises and falls across
## 60 m, the nearest road, and for coastal spots which points at sea a crew
## 3 m up could see.
## Run: godot --headless --path . --script res://wip/site_spot_probe.gd -- x,z x,z ...
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Sight = preload("res://sim/pilots/sight.gd")


func _initialize() -> void:
	var world: RefCounted = TestWorlds.front_line()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var sea_points: Array = [Vector2(-11000, 1500), Vector2(-12500, 1000), Vector2(-12000, 2200), Vector2(-13500, 1500), Vector2(-11500, 0)]
	for a in OS.get_cmdline_user_args():
		var parts: PackedStringArray = a.split(",")
		var x: float = float(parts[0])
		var z: float = float(parts[1])
		var h: float = world.terrain.height_at(x, z)
		var lo: float = h
		var hi: float = h
		for dx in [-30.0, 0.0, 30.0]:
			for dz in [-30.0, 0.0, 30.0]:
				var g: float = world.terrain.height_at(x + dx, z + dz)
				lo = minf(lo, g)
				hi = maxf(hi, g)
		var nearest_road: float = INF
		var road_name: String = ""
		for name in map.roads:
			for p in map.roads[name].points:
				var d: float = Vector2(x, z).distance_to(Vector2(float(p[0]), float(p[1])))
				if d < nearest_road:
					nearest_road = d
					road_name = name
		var surface: Array = world.structures.surface_at(x, z, world.terrain)
		var sees: Array = []
		var eyes := Vector3(x, h + 3.0, z)
		for s in sea_points:
			sees.append("yes" if Sight.clear_line(world, eyes, Vector3(s.x, 8.0, s.y), 0) else "no")
		print("(%.0f, %.0f): %.1f m high, %.1f to %.1f across 60 m, %s; nearest road %s %.0f m; sees the sea points %s" % [x, z, h, lo, hi, surface[1], road_name, nearest_road, sees])
	quit()
