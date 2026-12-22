extends SceneTree
## Checks a cloud puff the way the sim uses it: inside or not, how much it
## hides along a line, how rough its air is, and how far you see in it, each
## against the numbers worked out by hand. Control: a cloud bank the same size
## holds a point the puff's round corner leaves out.
##
## godot --headless --path . --script res://wip/cloud_puff_probe.gd

const WindField = preload("res://sim/air/wind_field.gd")


func _init() -> void:
	var field := WindField.new()
	field.configure_weather({"features": [
		{"type": "cloud_puff", "centre_m": [0.0, 1000.0, 0.0], "size_m": [800.0, 400.0, 800.0], "drift_m_s": [0.0, 0.0, 0.0]},
		{"type": "cloud_bank", "centre_m": [5000.0, 1000.0, 0.0], "size_m": [800.0, 400.0, 800.0], "drift_m_s": [0.0, 0.0, 0.0]},
	]})
	var puff: RefCounted = field.features[0]
	var bank: RefCounted = field.features[1]
	var checks: Array = [
		["middle inside", puff.inside_cloud(Vector3(0, 1000, 0), 0), true],
		["390 m north inside", puff.inside_cloud(Vector3(0, 1000, -390), 0), true],
		["410 m north outside", puff.inside_cloud(Vector3(0, 1000, -410), 0), false],
		["190 m up inside", puff.inside_cloud(Vector3(0, 1190, 0), 0), true],
		["210 m up outside", puff.inside_cloud(Vector3(0, 1210, 0), 0), false],
		["round corner outside the puff", puff.inside_cloud(Vector3(370, 1000, 370), 0), false],
		["control: the same corner inside the bank", bank.inside_cloud(Vector3(5370, 1000, 370), 0), true],
	]
	var failed: int = 0
	for c in checks:
		var ok: bool = c[1] == c[2]
		failed += 0 if ok else 1
		print("%s  %s" % ["ok  " if ok else "FAIL", c[0]])
	# Through the middle east to west: 800 m of cloud, 3.912 / 200 m each.
	var depth: float = puff.optical_depth(Vector3(-1000, 1000, 0), Vector3(1000, 1000, 0), 0)
	var want: float = 800.0 * 3.912 / 200.0
	print("%s  depth through the middle %.3f (by hand %.3f)" % ["ok  " if absf(depth - want) < 0.01 else "FAIL", depth, want])
	failed += 0 if absf(depth - want) < 0.01 else 1
	# A line 300 m north of the middle: chord 2 * 400 * sqrt(1 - (300/400)^2).
	depth = puff.optical_depth(Vector3(-1000, 1000, -300), Vector3(1000, 1000, -300), 0)
	want = 2.0 * 400.0 * sqrt(1.0 - 0.75 * 0.75) * 3.912 / 200.0
	print("%s  depth 300 m off the middle %.3f (by hand %.3f)" % ["ok  " if absf(depth - want) < 0.01 else "FAIL", depth, want])
	failed += 0 if absf(depth - want) < 0.01 else 1
	depth = puff.optical_depth(Vector3(-1000, 1000, -500), Vector3(1000, 1000, -500), 0)
	print("%s  depth of a line passing outside %.3f" % ["ok  " if depth == 0.0 else "FAIL", depth])
	failed += 0 if depth == 0.0 else 1
	# A line that stops halfway in: from outside to the middle, 400 m of cloud.
	depth = puff.optical_depth(Vector3(-1000, 1000, 0), Vector3(0, 1000, 0), 0)
	want = 400.0 * 3.912 / 200.0
	print("%s  depth from outside to the middle %.3f (by hand %.3f)" % ["ok  " if absf(depth - want) < 0.01 else "FAIL", depth, want])
	failed += 0 if absf(depth - want) < 0.01 else 1
	var rough: Array = [puff.roughness_at(Vector3(0, 1000, 0), 0), puff.roughness_at(Vector3(0, 1000, -400), 0), puff.roughness_at(Vector3(0, 1000, -490), 0)]
	var rough_ok: bool = absf(rough[0] - 0.8) < 1e-6 and absf(rough[1] - 0.4) < 0.01 and rough[2] == 0.0
	print("%s  roughness middle %.2f, at the surface %.2f, 90 m out %.2f m/s" % ["ok  " if rough_ok else "FAIL", rough[0], rough[1], rough[2]])
	failed += 0 if rough_ok else 1
	var seen: float = field.visibility_at(Vector3(0, 1000, 0), 0)
	print("%s  visibility inside %.0f m, outside %.0f m" % ["ok  " if seen == 200.0 else "FAIL", seen, field.visibility_at(Vector3(0, 1000, -600), 0)])
	failed += 0 if seen == 200.0 else 1
	var gust: Vector3 = field.wind_at(Vector3(50, 1020, 30), 0)
	print("%s  gust inside %.2f m/s, outside %.2f m/s" % ["ok  " if gust.length() > 0.0 else "FAIL", gust.length(), field.wind_at(Vector3(0, 1000, -600), 0).length()])
	failed += 0 if gust.length() > 0.0 else 1
	# The wind field's shortcut past far puffs gives exactly what asking every
	# feature gives, on the test range's own weather and cloud field.
	var DataFiles = load("res://sim/data_files.gd")
	var weather: Dictionary = DataFiles.load_json("res://data/weather/test_range_weather.json")
	weather["features"] = weather["features"] + DataFiles.load_json("res://data/weather/test_range_cloud_field.json")["features"]
	var full := WindField.new()
	full.configure_weather(weather)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var differ: int = 0
	var touched: int = 0
	for k in 20000:
		var p := Vector3(rng.randf_range(-9000, 9000), rng.randf_range(0, 4000), rng.randf_range(-9000, 7000))
		var q := p + Vector3(rng.randf_range(-6000, 6000), rng.randf_range(-1500, 1500), rng.randf_range(-6000, 6000))
		var tick: int = rng.randi_range(0, 120 * 600)
		var air: Vector3 = full.layered_wind(p.y)
		var sum: float = 0.0
		var far: float = full.clear_visibility
		var through: float = 0.0
		for f in full.features:
			air += f.air_at(p, tick, full.turbulence)
			var r: float = f.roughness_at(p, tick)
			sum += r * r
			if f.inside_cloud(p, tick):
				far = minf(far, f.visibility)
			through += f.optical_depth(p, q, tick)
		if through > 0.0 or sqrt(sum) > 0.0:
			touched += 1
		if air != full.wind_at(p, tick) or sqrt(sum) != full.roughness_at(p, tick) or far != full.visibility_at(p, tick) or exp(-through) != full.cloud_sight(p, q, tick):
			differ += 1
	print("%s  shortcut against every feature: %d of 20000 points and sight lines differ (%d touched cloud)" % ["ok  " if differ == 0 and touched > 0 else "FAIL", differ, touched])
	failed += 0 if differ == 0 and touched > 0 else 1
	print("ALL OK" if failed == 0 else "%d FAILED" % failed)
	quit()
