## Stage 1 gate: the air and terrain.
## Each test checks the sim against an independent reference, and each has a
## control: a plausible broken version that the same check must catch.
extends RefCounted

const Atmosphere = preload("res://sim/air/atmosphere.gd")
const WindField = preload("res://sim/air/wind_field.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const STAGE: String = "Stage 1: The air and terrain"
const TESTS: Array[String] = [
	"test_standard_atmosphere",
	"test_wind_by_altitude",
	"test_nothing_passes_through_terrain",
	"test_line_of_sight",
]

## The U.S. Standard Atmosphere, 1976 (the International Standard Atmosphere
## below 32 km), at geometric altitudes: altitude (m), density (kg/m³) and
## speed of sound (m/s), to the published tables' precision. Cross-checked
## against the ambiance library and the Engineering ToolBox table.
const STANDARD_ATMOSPHERE_TABLE: Array = [
	[0, 1.225, 340.29], [500, 1.1673, 338.37], [1000, 1.1117, 336.43],
	[1500, 1.0581, 334.49], [2000, 1.0066, 332.53], [2500, 0.95695, 330.56],
	[3000, 0.90925, 328.58], [3500, 0.8634, 326.59], [4000, 0.81935, 324.59],
	[4500, 0.77704, 322.57], [5000, 0.73643, 320.55], [5500, 0.69747, 318.50],
	[6000, 0.66011, 316.45], [6500, 0.62431, 314.39], [7000, 0.59002, 312.31],
	[7500, 0.55719, 310.21], [8000, 0.52579, 308.11], [8500, 0.49576, 305.98],
	[9000, 0.46706, 303.85], [9500, 0.43966, 301.70], [10000, 0.41351, 299.53],
	[10500, 0.38857, 297.35], [11000, 0.3648, 295.15], [11500, 0.33743, 295.07],
	[12000, 0.31194, 295.07], [12500, 0.28837, 295.07], [13000, 0.2666, 295.07],
	[13500, 0.24646, 295.07], [14000, 0.22786, 295.07], [14500, 0.21065, 295.07],
	[15000, 0.19475, 295.07],
]
const ATMOSPHERE_TOLERANCE: float = 0.01

const OBJECTS: int = 100000
const CONTROL_OBJECTS: int = 10000
const JETS: int = 1000
const TOP_SPEED: float = 3000.0 / 3.6  # 3,000 km/h in m/s
const HIT_TOLERANCE: float = 0.001  # m
const JET_TOLERANCE: float = 0.05  # m: jet positions are 32-bit floats
const SIGHT_TESTS: int = 10000
const SAMPLE_SPACING: float = 1.0  # m, for the point-by-point check
const GRAZE: float = 0.001  # m
const COARSE_SPACING: float = 50.0  # m, for a line-of-sight control


func test_standard_atmosphere() -> Dictionary:
	var real: Array = _atmosphere_errors(Atmosphere.density, Atmosphere.speed_of_sound)
	var control: Array = _atmosphere_errors(_no_tropopause_density, _no_tropopause_speed_of_sound)
	var passed: bool = real[0] < ATMOSPHERE_TOLERANCE and real[1] < ATMOSPHERE_TOLERANCE \
		and maxf(control[0], control[1]) > ATMOSPHERE_TOLERANCE
	return {
		"name": "Air density and the speed of sound match the standard atmosphere",
		"passed": passed,
		"detail": "at %d altitudes from 0 to 15,000 m, density was off by at most %.3f%% and the speed of sound by at most %.3f%% (limit 1%%); control: an atmosphere with no tropopause was off by %.1f%%, and was caught" % [
			STANDARD_ATMOSPHERE_TABLE.size(), real[0] * 100.0, real[1] * 100.0, maxf(control[0], control[1]) * 100.0],
	}


func _atmosphere_errors(density: Callable, speed_of_sound: Callable) -> Array:
	var worst_density: float = 0.0
	var worst_sound: float = 0.0
	for row in STANDARD_ATMOSPHERE_TABLE:
		var h: float = float(row[0])
		worst_density = maxf(worst_density, absf(density.call(h) / float(row[1]) - 1.0))
		worst_sound = maxf(worst_sound, absf(speed_of_sound.call(h) / float(row[2]) - 1.0))
	return [worst_density, worst_sound]


## Control: the troposphere's cooling carried on past 11 km, a classic slip.
func _no_tropopause_temperature(h: float) -> float:
	return 288.15 - 0.0065 * Atmosphere.geopotential(h)


func _no_tropopause_density(h: float) -> float:
	var t: float = _no_tropopause_temperature(h)
	var p: float = 101325.0 * pow(t / 288.15, Atmosphere.G0 / (Atmosphere.GAS_CONSTANT * 0.0065))
	return p / (Atmosphere.GAS_CONSTANT * t)


func _no_tropopause_speed_of_sound(h: float) -> float:
	return sqrt(1.4 * Atmosphere.GAS_CONSTANT * _no_tropopause_temperature(h))


func test_wind_by_altitude() -> Dictionary:
	var wind := WindField.new()
	# Given out of order on purpose: the field sorts its layers.
	wind.configure([
		{"altitude": 3000.0, "wind": [30.0, 0.0, -10.0]},
		{"altitude": 0.0, "wind": [0.0, 0.0, 0.0]},
		{"altitude": 1000.0, "wind": [10.0, 0.0, 0.0]},
	])
	var real_misses: int = _wind_misses(func(p: Vector3) -> Vector3: return wind.wind_at(p, 0))
	var calm := WindField.new()
	var calm_ok: bool = calm.is_calm() and calm.wind_at(Vector3(0.0, 500.0, 0.0), 0) == Vector3.ZERO
	# Control: a field that snaps to the nearest layer instead of blending.
	var nearest := func(p: Vector3) -> Vector3:
		if p.y < 500.0:
			return Vector3.ZERO
		if p.y < 2000.0:
			return Vector3(10.0, 0.0, 0.0)
		return Vector3(30.0, 0.0, -10.0)
	var control_misses: int = _wind_misses(nearest)
	return {
		"name": "Wind by altitude",
		"passed": real_misses == 0 and calm_ok and control_misses > 0,
		"detail": "%d of 7 altitudes gave the right wind, and calm air gives none; control: snapping to the nearest layer got %d wrong, and was caught" % [7 - real_misses, control_misses],
	}


func _wind_misses(wind_at: Callable) -> int:
	var expected: Array = [
		[-200.0, Vector3.ZERO], [0.0, Vector3.ZERO], [500.0, Vector3(5.0, 0.0, 0.0)],
		[1000.0, Vector3(10.0, 0.0, 0.0)], [2000.0, Vector3(20.0, 0.0, -5.0)],
		[3000.0, Vector3(30.0, 0.0, -10.0)], [8000.0, Vector3(30.0, 0.0, -10.0)],
	]
	var misses: int = 0
	for e in expected:
		var got: Vector3 = wind_at.call(Vector3(123.0, e[0], -456.0))
		if got.distance_to(e[1]) > 0.0001:
			misses += 1
	return misses


## 100,000 objects fired into the terrain at up to 3,000 km/h. Every tick,
## the swept collision's answer is checked against a slow brute-force check:
## the path against every triangle under it, one by one. A pass-through is a
## tick where the path crossed the ground and the sim saw no hit.
func test_nothing_passes_through_terrain() -> Dictionary:
	var terrain: RefCounted = TestWorlds.test_range_terrain()
	var steep: Array = _steep_points(terrain)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1001
	var ticks: int = 0
	var hits: int = 0
	var pass_throughs: int = 0
	var wrong_place: int = 0
	var fastest: float = 0.0
	for n in OBJECTS:
		var shot: Array = _shot(terrain, steep, rng)
		var p: Vector3 = shot[0]
		var v: Vector3 = shot[1]
		fastest = maxf(fastest, v.length())
		for tick in 1200:
			var next_p: Vector3 = p + v * SimConstants.DT
			ticks += 1
			var t_sim: float = terrain.first_hit(p, next_p)
			var t_ref: float = _brute_first_hit(terrain, p, next_p)
			var length: float = p.distance_to(next_p)
			if t_sim < 0.0:
				if t_ref >= 0.0 or terrain.height_at(next_p.x, next_p.z) >= next_p.y:
					pass_throughs += 1
					break
				p = next_p
				v += Vector3.DOWN * (SimConstants.GRAVITY * SimConstants.DT)
				continue
			hits += 1
			var at_x: float = p.x + (float(next_p.x) - p.x) * t_sim
			var at_y: float = p.y + (float(next_p.y) - p.y) * t_sim
			var at_z: float = p.z + (float(next_p.z) - p.z) * t_sim
			if t_ref < 0.0 or absf(t_sim - t_ref) * length > HIT_TOLERANCE \
					or absf(at_y - terrain.height_at(at_x, at_z)) > HIT_TOLERANCE:
				wrong_place += 1
			break
	var jets: Array = _fly_jets_into_terrain(terrain, steep)
	var control_pass_throughs: int = _endpoint_only_control(terrain, steep)
	var passed: bool = hits == OBJECTS and pass_throughs == 0 and wrong_place == 0 \
		and jets[0] == JETS and jets[1] == 0 and control_pass_throughs > 0
	return {
		"name": "Nothing passes through the terrain",
		"passed": passed,
		"detail": "%d of %d objects fired at up to %d km/h hit the ground; %d pass-throughs and %d misplaced hits in %d ticks checked against a brute-force check; %d of %d jets flown into ridges and canyon walls at 3,000 km/h stopped with the part that hit first (fuselage, nose, tail or a wingtip) at the surface, and %d had any part below it; control: checking only where each tick ends let %d of %d objects through, and was caught" % [
			hits, OBJECTS, roundi(fastest * 3.6), pass_throughs, wrong_place, ticks,
			jets[0], JETS, jets[1], control_pass_throughs, CONTROL_OBJECTS],
	}


## A random shot: a start point and a velocity aimed at a point on the
## ground, from close range. A third dive in from anywhere, a third hit steep
## walls and ridges, and a third skim in low, which clips crests.
func _shot(terrain: RefCounted, steep: Array, rng: RandomNumberGenerator) -> Array:
	while true:
		var kind: int = rng.randi_range(0, 2)
		var target: Vector3
		var direction: Vector3
		var azimuth: float = rng.randf_range(0.0, TAU)
		var elevation: float
		if kind == 0:
			target = Vector3(rng.randf_range(-9000.0, 9000.0), 0.0, rng.randf_range(-9000.0, 9000.0))
			elevation = deg_to_rad(rng.randf_range(-90.0, -5.0))
		else:
			var point: Vector2 = steep[rng.randi_range(0, steep.size() - 1)]
			target = Vector3(point.x + rng.randf_range(-16.0, 16.0), 0.0, point.y + rng.randf_range(-16.0, 16.0))
			if kind == 1:
				var uphill: Vector3 = -terrain.normal_at(target.x, target.z)
				azimuth = atan2(uphill.z, uphill.x) + deg_to_rad(rng.randf_range(-60.0, 60.0))
				elevation = deg_to_rad(rng.randf_range(-30.0, 10.0))
			else:
				elevation = deg_to_rad(rng.randf_range(-6.0, -0.3))
		target.y = terrain.height_at(target.x, target.z)
		direction = Vector3(cos(azimuth) * cos(elevation), sin(elevation), sin(azimuth) * cos(elevation))
		var speed: float = TOP_SPEED if rng.randf() < 0.2 else rng.randf_range(100.0, TOP_SPEED)
		var start: Vector3 = target - direction * rng.randf_range(0.0, 60.0)
		if start.y - terrain.height_at(start.x, start.z) > 0.05:
			return [start, direction * speed]
	return []


## Centres of the cells whose slope is steeper than 45°.
func _steep_points(terrain: RefCounted) -> Array:
	var points: Array = []
	var cs: float = terrain.cell_size
	for j in terrain.cells_z:
		for i in terrain.cells_x:
			var x: float = terrain.origin_x + (i + 0.5) * cs
			var z: float = terrain.origin_z + (j + 0.5) * cs
			var n: Vector3 = terrain.normal_at(x, z)
			if n.y < 0.7071:
				points.append(Vector2(x, z))
	return points


## The reference: the path against every triangle under its bounding box,
## one by one, with the Moller-Trumbore ray-triangle test.
func _brute_first_hit(terrain: RefCounted, p0: Vector3, p1: Vector3) -> float:
	var cs: float = terrain.cell_size
	var ox: float = terrain.origin_x
	var oz: float = terrain.origin_z
	var stride: int = terrain.cells_x + 1
	var h: PackedFloat32Array = terrain.heights
	var i0: int = clampi(floori((minf(p0.x, p1.x) - ox) / cs) - 1, 0, terrain.cells_x - 1)
	var i1: int = clampi(floori((maxf(p0.x, p1.x) - ox) / cs) + 1, 0, terrain.cells_x - 1)
	var j0: int = clampi(floori((minf(p0.z, p1.z) - oz) / cs) - 1, 0, terrain.cells_z - 1)
	var j1: int = clampi(floori((maxf(p0.z, p1.z) - oz) / cs) + 1, 0, terrain.cells_z - 1)
	var o := [float(p0.x), float(p0.y), float(p0.z)]
	var d := [float(p1.x) - o[0], float(p1.y) - o[1], float(p1.z) - o[2]]
	var best: float = INF
	for j in range(j0, j1 + 1):
		var za: float = oz + j * cs
		var zb: float = za + cs
		for i in range(i0, i1 + 1):
			var xa: float = ox + i * cs
			var xb: float = xa + cs
			var b: int = j * stride + i
			var h00: float = h[b]
			var h10: float = h[b + 1]
			var h01: float = h[b + stride]
			var h11: float = h[b + stride + 1]
			var t: float = _segment_triangle(o, d, xa, h00, za, xb, h10, za, xb, h11, zb)
			if t >= 0.0 and t < best:
				best = t
			t = _segment_triangle(o, d, xa, h00, za, xb, h11, zb, xa, h01, zb)
			if t >= 0.0 and t < best:
				best = t
	return best if best < INF else -1.0


func _segment_triangle(o: Array, d: Array, ax: float, ay: float, az: float, bx: float, by: float, bz: float, cx: float, cy: float, cz: float) -> float:
	var e1x: float = bx - ax
	var e1y: float = by - ay
	var e1z: float = bz - az
	var e2x: float = cx - ax
	var e2y: float = cy - ay
	var e2z: float = cz - az
	var dx: float = d[0]
	var dy: float = d[1]
	var dz: float = d[2]
	var px: float = dy * e2z - dz * e2y
	var py: float = dz * e2x - dx * e2z
	var pz: float = dx * e2y - dy * e2x
	var det: float = e1x * px + e1y * py + e1z * pz
	if absf(det) < 1e-12:
		return -1.0
	var inv: float = 1.0 / det
	var tx: float = o[0] - ax
	var ty: float = o[1] - ay
	var tz: float = o[2] - az
	var u: float = (tx * px + ty * py + tz * pz) * inv
	if u < 0.0 or u > 1.0:
		return -1.0
	var qx: float = ty * e1z - tz * e1y
	var qy: float = tz * e1x - tx * e1z
	var qz: float = tx * e1y - ty * e1x
	var v: float = (dx * qx + dy * qy + dz * qz) * inv
	if v < 0.0 or u + v > 1.0:
		return -1.0
	var t: float = (e2x * qx + e2y * qy + e2z * qz) * inv
	if t < 0.0 or t > 1.0:
		return -1.0
	return t


## Jets in the full sim, flown at 3,000 km/h into steep ground. A jet hits
## with whatever part reaches the ground first: its fuselage (the sphere its
## terrain clearance sets round its centre) or its nose, tail or a wingtip.
## Returns how many stopped with that part at the surface and how many ever
## ended a tick with any part below it.
func _fly_jets_into_terrain(terrain: RefCounted, steep: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2002
	var stopped: int = 0
	var below: int = 0
	var full_throttle := SimInput.new()
	full_throttle.throttle = 1.0
	for n in JETS:
		# Aim at a point 1.5 m above a steep slope, from a start in open air,
		# so the straight path ends in the ground.
		var jet: RefCounted = JetFactory.create()
		var start: Vector3
		var direction: Vector3
		while true:
			var point: Vector2 = steep[rng.randi_range(0, steep.size() - 1)]
			var target := Vector3(point.x, 0.0, point.y)
			target.y = terrain.height_at(target.x, target.z) + 1.5
			var uphill: Vector3 = -terrain.normal_at(target.x, target.z)
			var azimuth: float = atan2(uphill.z, uphill.x) + deg_to_rad(rng.randf_range(-45.0, 45.0))
			var elevation: float = deg_to_rad(rng.randf_range(-20.0, 5.0))
			direction = Vector3(cos(azimuth) * cos(elevation), sin(elevation), sin(azimuth) * cos(elevation))
			start = target - direction * rng.randf_range(30.0, 90.0)
			# The whole jet starts in open air: its fuselage and its nose, tail
			# and wingtips.
			jet.place(start, direction * TOP_SPEED, Basis.looking_at(direction, Vector3.UP).get_rotation_quaternion())
			var clear: bool = start.y - 1.5 - terrain.height_at(start.x, start.z) > 1.0
			for part in jet.airframe_points:
				var at: Vector3 = jet.world_point(part)
				clear = clear and at.y - terrain.height_at(at.x, at.z) > 1.0
			if clear:
				break
		var world: RefCounted = TestWorlds.test_range()
		world.add_jet(jet)
		for tick in 240:
			world.step([full_throttle])
			var gap: float = jet.position.y - jet.terrain_clearance - terrain.height_at(jet.position.x, jet.position.z)
			for point in jet.airframe_points:
				var at: Vector3 = jet.world_point(point)
				gap = minf(gap, at.y - terrain.height_at(at.x, at.z))
			if gap < -JET_TOLERANCE:
				below += 1
				break
			if jet.crashed:
				if absf(gap) <= JET_TOLERANCE:
					stopped += 1
				break
	return [stopped, below]


## Control: collision checked only where each tick ends, the classic way
## fast objects tunnel through thin ridges.
func _endpoint_only_control(terrain: RefCounted, steep: Array) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1001
	var pass_throughs: int = 0
	for n in CONTROL_OBJECTS:
		var shot: Array = _shot(terrain, steep, rng)
		var p: Vector3 = shot[0]
		var v: Vector3 = shot[1]
		for tick in 1200:
			var next_p: Vector3 = p + v * SimConstants.DT
			var ended_below: bool = terrain.height_at(next_p.x, next_p.z) >= next_p.y
			if not ended_below:
				if _brute_first_hit(terrain, p, next_p) >= 0.0:
					pass_throughs += 1
					break
				p = next_p
				v += Vector3.DOWN * (SimConstants.GRAVITY * SimConstants.DT)
				continue
			break
	return pass_throughs


## 10,000 random sight lines near the ground, checked against a slow
## point-by-point check: sample the line every metre, and wherever the
## terrain's steepest slope means the ground could rise between two samples,
## sample that gap finer, down to a millimetre.
func test_line_of_sight() -> Dictionary:
	var terrain: RefCounted = TestWorlds.test_range_terrain()
	var steepest: float = _steepest_slope(terrain)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3003
	var agreed: int = 0
	var blocked: int = 0
	var grazes: int = 0
	var coarse_wrong: int = 0
	var block_wrong: int = 0
	for n in SIGHT_TESTS:
		var a: Vector3
		var b: Vector3
		while true:
			a = Vector3(rng.randf_range(-9000.0, 9000.0), 0.0, rng.randf_range(-9000.0, 9000.0))
			var heading: float = rng.randf_range(0.0, TAU)
			var reach: float = rng.randf_range(50.0, 2500.0)
			b = a + Vector3(cos(heading), 0.0, sin(heading)) * reach
			if absf(b.x) < 9500.0 and absf(b.z) < 9500.0:
				break
		a.y = terrain.height_at(a.x, a.z) + rng.randf_range(1.0, 400.0)
		b.y = terrain.height_at(b.x, b.z) + rng.randf_range(1.0, 400.0)
		var sim_clear: bool = terrain.line_of_sight(a, b)
		var reference: int = _slow_sight(terrain, a, b, 1.0 + steepest)
		if reference == 2:
			grazes += 1
			agreed += 1
		elif (reference == 0) == sim_clear:
			agreed += 1
		if reference == 1:
			blocked += 1
		if reference != 2:
			if _coarse_sight(terrain, a, b) != (reference == 0):
				coarse_wrong += 1
			if _block_top_sight(terrain, a, b) != (reference == 0):
				block_wrong += 1
	var passed: bool = agreed == SIGHT_TESTS and coarse_wrong > 0 and block_wrong > 0
	return {
		"name": "Line of sight matches a point-by-point check",
		"passed": passed,
		"detail": "%d of %d agreed (%d blocked, %d clear, %d grazes within 1 mm); controls: sampling every %d m saw through ridges %d times, and testing against each block's highest point blocked clear lines %d times; both were caught" % [
			agreed, SIGHT_TESTS, blocked, SIGHT_TESTS - blocked - grazes, grazes, int(COARSE_SPACING), coarse_wrong, block_wrong],
	}


## The steepest slope of any triangle, as rise over run.
func _steepest_slope(terrain: RefCounted) -> float:
	var h: PackedFloat32Array = terrain.heights
	var stride: int = terrain.cells_x + 1
	var steepest: float = 0.0
	for j in terrain.cells_z:
		for i in terrain.cells_x:
			var b: int = j * stride + i
			var h00: float = h[b]
			var h10: float = h[b + 1]
			var h01: float = h[b + stride]
			var h11: float = h[b + stride + 1]
			steepest = maxf(steepest, Vector2(h10 - h00, h11 - h10).length())
			steepest = maxf(steepest, Vector2(h11 - h01, h01 - h00).length())
	return steepest / terrain.cell_size


## 0 = clear, 1 = blocked, 2 = a graze: within a millimetre, too close to call.
func _slow_sight(terrain: RefCounted, a: Vector3, b: Vector3, rate: float) -> int:
	var length: float = a.distance_to(b)
	var steps: int = maxi(1, ceili(length / SAMPLE_SPACING))
	var prev_s: float = 0.0
	var prev_gap: float = a.y - terrain.height_at(a.x, a.z)
	if prev_gap <= 0.0:
		return 1
	var graze: bool = false
	for k in range(1, steps + 1):
		var s: float = length * k / steps
		var gap: float = _gap(terrain, a, b, s / length)
		if gap <= 0.0:
			return 1
		var verdict: int = _refine(terrain, a, b, length, rate, prev_s, prev_gap, s, gap)
		if verdict == 1:
			return 1
		if verdict == 2:
			graze = true
		prev_s = s
		prev_gap = gap
	return 2 if graze else 0


func _gap(terrain: RefCounted, a: Vector3, b: Vector3, t: float) -> float:
	var x: float = a.x + (b.x - a.x) * t
	var z: float = a.z + (b.z - a.z) * t
	return a.y + (b.y - a.y) * t - terrain.height_at(x, z)


## Between two samples the gap can shrink at most `rate` per metre, so it can
## only reach zero if (gap_a + gap_b) / 2 < rate * spacing / 2. Only then is
## the interval split.
func _refine(terrain: RefCounted, a: Vector3, b: Vector3, length: float, rate: float, s0: float, g0: float, s1: float, g1: float) -> int:
	if 0.5 * (g0 + g1) - 0.5 * rate * (s1 - s0) > 0.0:
		return 0
	if s1 - s0 < GRAZE:
		return 2
	var sm: float = 0.5 * (s0 + s1)
	var gm: float = _gap(terrain, a, b, sm / length)
	if gm <= 0.0:
		return 1
	var left: int = _refine(terrain, a, b, length, rate, s0, g0, sm, gm)
	if left == 1:
		return 1
	var right: int = _refine(terrain, a, b, length, rate, sm, gm, s1, g1)
	if right == 1:
		return 1
	return 2 if left == 2 or right == 2 else 0


## Control: sample the line every 50 m, a cheap sight check that misses ridges.
func _coarse_sight(terrain: RefCounted, a: Vector3, b: Vector3) -> bool:
	var steps: int = maxi(1, ceili(a.distance_to(b) / COARSE_SPACING))
	for k in steps + 1:
		if _gap(terrain, a, b, float(k) / steps) <= 0.0:
			return false
	return true


## Control: test the line against the highest point of each terrain block it
## crosses, without walking the ground inside. It blocks lines that are clear.
func _block_top_sight(terrain: RefCounted, a: Vector3, b: Vector3) -> bool:
	var block_size: float = terrain.BLOCK_CELLS * terrain.cell_size
	var steps: int = maxi(1, ceili(a.distance_to(b) / 8.0))
	for k in steps + 1:
		var p: Vector3 = a.lerp(b, float(k) / steps)
		var bx: int = clampi(int((p.x - terrain.origin_x) / block_size), 0, terrain.blocks_x - 1)
		var bz: int = clampi(int((p.z - terrain.origin_z) / block_size), 0, terrain.blocks_z - 1)
		if p.y <= terrain.block_max[bz * terrain.blocks_x + bx]:
			return false
	return true
