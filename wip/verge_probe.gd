## Scratch (Operation Poseidon's wip/): what lies beside each Front Line
## road, at a few distances out from its centre line on either side, every
## 25 m along it: the surface there and how far above or below the road it
## is. For choosing where waves leave the road to take cover.
## Run: godot --headless --path . --script res://wip/verge_probe.gd -- [offsets...]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var offsets: Array = []
	for a in args:
		offsets.append(float(a))
	if offsets.is_empty():
		offsets = [9.0, 12.0, 20.0]
	var world: RefCounted = TestWorlds.front_line()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	for name in map.roads:
		var points: Array = map.roads[name].points
		var ps := PackedVector2Array()
		for p in points:
			ps.append(Vector2(float(p[0]), float(p[1])))
		var total: float = 0.0
		var alongs := PackedFloat64Array()
		for i in ps.size():
			if i > 0:
				total += ps[i].distance_to(ps[i - 1])
			alongs.append(total)
		for off in offsets:
			var counts: Dictionary = {}
			var steepest: float = 0.0
			var steep_at: float = 0.0
			var bad: Array = []
			var d: float = 0.0
			while d < total:
				var i: int = 0
				while i < ps.size() - 2 and alongs[i + 1] < d:
					i += 1
				var span: float = maxf(alongs[i + 1] - alongs[i], 1e-6)
				var c: Vector2 = ps[i].lerp(ps[i + 1], (d - alongs[i]) / span)
				var dir: Vector2 = (ps[i + 1] - ps[i]).normalized()
				var right := Vector2(-dir.y, dir.x)
				var road_h: float = world.structures.surface_at(c.x, c.y, world.terrain)[0]
				for s in [1.0, -1.0]:
					var q: Vector2 = c + right * s * off
					var under: Array = world.structures.surface_at(q.x, q.y, world.terrain)
					counts[under[1]] = counts.get(under[1], 0) + 1
					var rise: float = absf(float(under[0]) - road_h)
					if rise > steepest:
						steepest = rise
						steep_at = d
					if under[1] != "ground" and under[1] != "sand" and bad.size() < 6:
						bad.append("%s at %.0f m %s" % [under[1], d, "right" if s > 0.0 else "left"])
				d += 25.0
			print("%s, %.0f m out: %s; most height off the road %.1f m (at %.0f m); not ground or sand: %s" % [
					name, off, counts, steepest, steep_at, bad])
	quit()
