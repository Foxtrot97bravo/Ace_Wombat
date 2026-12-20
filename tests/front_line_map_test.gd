## Prototype missions, the Front Line map: it passes the Stage 1 terrain tests
## (nothing passes through its ground, and line of sight agrees with a slow
## point-by-point check), and its layout is the True Star's: the land side
## starts holding 80 to 90 percent of the map, the carrier side lands on a
## gentle beach in a coast of cliffs, every road is drivable, the canyon road
## runs in a real canyon, the airbase is level and deep in the land side's
## ground, and the carrier and the supply ship have open water.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Structures = preload("res://sim/world/structures.gd")
const Stage1Test = preload("res://tests/stage1_air_and_terrain_test.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_nothing_passes_through_the_front_line_map",
	"test_line_of_sight_on_the_front_line_map",
	"test_front_line_map_layout",
]

const OBJECTS: int = 20000
const TOP_SPEED: float = 3000.0 / 3.6
const HIT_TOLERANCE: float = 0.001
const SIGHT_TESTS: int = 3000
## Where on the map random shots and sight lines go: all of it, inside a
## margin.
const MAP_HALF := Vector2(17500.0, 11500.0)
## The True Star's share of the map the land side starts holding.
const LAND_SHARE_MIN: float = 0.8
const LAND_SHARE_MAX: float = 0.9
## A road must climb no steeper than this between any two points 5 m apart,
## and lie this level across its width.
const ROAD_GRADE_MAX: float = 0.08
const ROAD_CROSS_MAX: float = 0.05
## The canyon: walls at least this much higher than the road, this far to
## both sides of it, for at least this long a stretch.
const CANYON_WALL_M: float = 200.0
const CANYON_OUT_M: float = 400.0
const CANYON_LONG_M: float = 3000.0
## The beach: a shore this gentle across its first 600 m, at least this long;
## the cliffs: a shore at least this steep in its first 100 m.
const BEACH_SLOPE_MAX: float = 0.05
const BEACH_LONG_M: float = 1500.0
const CLIFF_SLOPE_MIN: float = 0.25
## The airbase: level within this along and across its runway, and at least
## this far from the beach.
const RUNWAY_LEVEL_M: float = 0.5
const AIRBASE_DEEP_M: float = 15000.0
## Open water: at least this far from land.
const CARRIER_CLEAR_M: float = 1500.0
const LANE_CLEAR_M: float = 1000.0


## A random shot at the Front Line map, as Stage 1 fires them at the test
## range: a third dive in from anywhere on the map, a third hit steep walls
## and ridges, and a third skim in low, which clips crests.
static func _shot(terrain: RefCounted, steep: Array, rng: RandomNumberGenerator) -> Array:
	while true:
		var kind: int = rng.randi_range(0, 2)
		var target: Vector3
		var azimuth: float = rng.randf_range(0.0, TAU)
		var elevation: float
		if kind == 0:
			target = Vector3(rng.randf_range(-MAP_HALF.x, MAP_HALF.x), 0.0, rng.randf_range(-MAP_HALF.y, MAP_HALF.y))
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
		var direction := Vector3(cos(azimuth) * cos(elevation), sin(elevation), sin(azimuth) * cos(elevation))
		var speed: float = TOP_SPEED if rng.randf() < 0.2 else rng.randf_range(100.0, TOP_SPEED)
		var start: Vector3 = target - direction * rng.randf_range(0.0, 60.0)
		# Inside the map: past its edges the sim holds the edge's height out
		# for ever, which Stage 1's triangle check doesn't know about.
		var inside: bool = absf(start.x) < MAP_HALF.x and absf(start.z) < MAP_HALF.y
		if inside and start.y - terrain.height_at(start.x, start.z) > 0.05:
			return [start, direction * speed]
	return []


## Nothing passes through the Front Line map (the Stage 1 test on this map):
## 20,000 objects fired into its ground at up to 3,000 km/h, from anywhere on
## the map and at its steepest walls, cliffs and crests, each tick checked
## against Stage 1's brute-force check of every triangle. Control: checking
## only where each tick ends lets objects through, and is caught.
func test_nothing_passes_through_the_front_line_map() -> Dictionary:
	var terrain: RefCounted = TestWorlds.front_line_terrain()
	var stage1: RefCounted = Stage1Test.new()
	var steep: Array = stage1._steep_points(terrain).filter(func(p: Vector2) -> bool:
		return absf(p.x) < MAP_HALF.x and absf(p.y) < MAP_HALF.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001
	var hits: int = 0
	var pass_throughs: int = 0
	var wrong_place: int = 0
	var ticks: int = 0
	for n in OBJECTS:
		var shot: Array = _shot(terrain, steep, rng)
		var p: Vector3 = shot[0]
		var v: Vector3 = shot[1]
		for tick in 1200:
			var next_p: Vector3 = p + v * SimConstants.DT
			ticks += 1
			var t_sim: float = terrain.first_hit(p, next_p)
			var t_ref: float = stage1._brute_first_hit(terrain, p, next_p)
			if t_sim < 0.0:
				if t_ref >= 0.0 or terrain.height_at(next_p.x, next_p.z) >= next_p.y:
					pass_throughs += 1
					break
				p = next_p
				v += Vector3.DOWN * (SimConstants.GRAVITY * SimConstants.DT)
				continue
			hits += 1
			# Where it hit, in 64-bit numbers, as Stage 1 works it out.
			var at_x: float = p.x + (float(next_p.x) - p.x) * t_sim
			var at_y: float = p.y + (float(next_p.y) - p.y) * t_sim
			var at_z: float = p.z + (float(next_p.z) - p.z) * t_sim
			if t_ref < 0.0 or absf(t_sim - t_ref) * p.distance_to(next_p) > HIT_TOLERANCE \
					or absf(at_y - terrain.height_at(at_x, at_z)) > HIT_TOLERANCE:
				wrong_place += 1
			break
	# Control: Stage 1's endpoint-only check, on this map.
	var control: int = 0
	var crng := RandomNumberGenerator.new()
	crng.seed = 7002
	for n in 4000:
		var shot: Array = _shot(terrain, steep, crng)
		var p: Vector3 = shot[0]
		var v: Vector3 = shot[1]
		for tick in 1200:
			var next_p: Vector3 = p + v * SimConstants.DT
			if terrain.height_at(next_p.x, next_p.z) < next_p.y:
				if stage1._brute_first_hit(terrain, p, next_p) >= 0.0:
					control += 1
					break
				p = next_p
				v += Vector3.DOWN * (SimConstants.GRAVITY * SimConstants.DT)
				continue
			break
	return {
		"name": "Nothing passes through the Front Line map",
		"passed": hits == OBJECTS and pass_throughs == 0 and wrong_place == 0 and control > 0,
		"detail": "%d of %d objects fired at up to 3,000 km/h, at anywhere on the map and at its %d steepest cells (walls, cliffs and crests), hit the ground; %d pass-throughs and %d misplaced hits in %d ticks checked against Stage 1's brute-force check of every triangle; control: checking only where each tick ends let %d of 4000 through, and was caught" % [
			hits, OBJECTS, steep.size(), pass_throughs, wrong_place, ticks, control],
	}


## Line of sight on the Front Line map (the Stage 1 test on this map): 3,000
## random sight lines near the ground, anywhere on the map, agree with Stage
## 1's point-by-point check. Controls: sampling every 50 m, and testing each
## block's highest point, are both caught.
func test_line_of_sight_on_the_front_line_map() -> Dictionary:
	var terrain: RefCounted = TestWorlds.front_line_terrain()
	var stage1: RefCounted = Stage1Test.new()
	var steepest: float = stage1._steepest_slope(terrain)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7003
	var agreed: int = 0
	var blocked: int = 0
	var grazes: int = 0
	var coarse_wrong: int = 0
	var block_wrong: int = 0
	for n in SIGHT_TESTS:
		var a: Vector3
		var b: Vector3
		while true:
			a = Vector3(rng.randf_range(-MAP_HALF.x, MAP_HALF.x), 0.0, rng.randf_range(-MAP_HALF.y, MAP_HALF.y))
			var heading: float = rng.randf_range(0.0, TAU)
			b = a + Vector3(cos(heading), 0.0, sin(heading)) * rng.randf_range(50.0, 2500.0)
			if absf(b.x) < MAP_HALF.x and absf(b.z) < MAP_HALF.y:
				break
		a.y = terrain.height_at(a.x, a.z) + rng.randf_range(1.0, 400.0)
		b.y = terrain.height_at(b.x, b.z) + rng.randf_range(1.0, 400.0)
		var sim_clear: bool = terrain.line_of_sight(a, b)
		var reference: int = stage1._slow_sight(terrain, a, b, 1.0 + steepest)
		if reference == 2:
			grazes += 1
			agreed += 1
		elif (reference == 0) == sim_clear:
			agreed += 1
		if reference == 1:
			blocked += 1
		if reference != 2:
			if stage1._coarse_sight(terrain, a, b) != (reference == 0):
				coarse_wrong += 1
			if stage1._block_top_sight(terrain, a, b) != (reference == 0):
				block_wrong += 1
	return {
		"name": "Line of sight on the Front Line map",
		"passed": agreed == SIGHT_TESTS and blocked > 0 and coarse_wrong > 0 and block_wrong > 0,
		"detail": "%d of %d sight lines anywhere on the map agreed with Stage 1's point-by-point check (%d blocked, %d clear, %d grazes within 1 mm); controls: sampling every 50 m got %d wrong and testing each block's highest point got %d wrong, and both were caught" % [
			agreed, SIGHT_TESTS, blocked, SIGHT_TESTS - blocked - grazes, grazes, coarse_wrong, block_wrong],
	}


# --- The layout ---------------------------------------------------------------

## The share of the map that is sea: terrain at the sea's surface.
static func _sea_share(terrain: RefCounted) -> float:
	var sea: int = 0
	for value in terrain.heights:
		if value <= 0.5:
			sea += 1
	return float(sea) / terrain.heights.size()


## A line's points every `step` metres along it, as (x, z).
static func _along(points: Array, step: float) -> Array:
	var out: Array = [Vector2(points[0][0], points[0][1])]
	for k in range(1, points.size()):
		var a := Vector2(points[k - 1][0], points[k - 1][1])
		var b := Vector2(points[k][0], points[k][1])
		var n: int = maxi(1, ceili(a.distance_to(b) / step))
		for i in range(1, n + 1):
			out.append(a.lerp(b, float(i) / n))
	return out


## How a road drives: its steepest climb between points 5 m apart, how far it
## tilts across its width (over 4 m either side of its middle), and its lowest
## point. {"grade", "cross", "lowest", "length"}.
static func _drive(terrain: RefCounted, points: Array) -> Dictionary:
	var line: Array = _along(points, 5.0)
	var out: Dictionary = {"grade": 0.0, "cross": 0.0, "lowest": INF, "length": 0.0}
	for k in line.size():
		var p: Vector2 = line[k]
		var y: float = terrain.height_at(p.x, p.y)
		out.lowest = minf(out.lowest, y)
		if k == 0:
			continue
		var q: Vector2 = line[k - 1]
		var run: float = p.distance_to(q)
		out.length += run
		out.grade = maxf(out.grade, absf(y - terrain.height_at(q.x, q.y)) / maxf(run, 0.001))
		var side: Vector2 = (p - q).normalized().orthogonal() * 4.0
		out.cross = maxf(out.cross, absf(terrain.height_at(p.x + side.x, p.y + side.y) - terrain.height_at(p.x - side.x, p.y - side.y)) / 8.0)
	return out


## The longest stretch of a road with walls at least CANYON_WALL_M above it
## CANYON_OUT_M to both sides (m).
static func _canyon_stretch(terrain: RefCounted, points: Array) -> float:
	var line: Array = _along(points, 20.0)
	var longest: float = 0.0
	var run: float = 0.0
	for k in range(1, line.size()):
		var p: Vector2 = line[k]
		var side: Vector2 = (p - line[k - 1]).normalized().orthogonal() * CANYON_OUT_M
		var y: float = terrain.height_at(p.x, p.y)
		var walled: bool = terrain.height_at(p.x + side.x, p.y + side.y) - y >= CANYON_WALL_M \
				and terrain.height_at(p.x - side.x, p.y - side.y) - y >= CANYON_WALL_M
		run = run + p.distance_to(line[k - 1]) if walled else 0.0
		longest = maxf(longest, run)
	return longest


## Where the shore is along a row of the map (the first land east of the sea),
## and how steeply it rises over the next `reach` metres.
static func _shore(terrain: RefCounted, z: float, reach: float) -> Dictionary:
	var x: float = -MAP_HALF.x - 400.0
	while x < 0.0 and terrain.height_at(x, z) <= 0.5:
		x += 4.0
	return {"x": x, "slope": (terrain.height_at(x + reach, z) - terrain.height_at(x, z)) / reach,
		"steepest": _steepest_on(terrain, Vector2(x, z), Vector2(x + reach, z))}


static func _steepest_on(terrain: RefCounted, a: Vector2, b: Vector2) -> float:
	var steepest: float = 0.0
	var n: int = maxi(1, ceili(a.distance_to(b) / 8.0))
	for k in range(1, n + 1):
		var p: Vector2 = a.lerp(b, float(k) / n)
		var q: Vector2 = a.lerp(b, float(k - 1) / n)
		steepest = maxf(steepest, absf(terrain.height_at(p.x, p.y) - terrain.height_at(q.x, q.y)) / p.distance_to(q))
	return steepest


## How many metres of coast, by rows 50 m apart, have a gentle shore (its first
## 600 m no steeper than BEACH_SLOPE_MAX anywhere) between z0 and z1.
static func _gentle_coast(terrain: RefCounted, z0: float, z1: float) -> float:
	var gentle: float = 0.0
	var z: float = z0
	while z <= z1:
		if _shore(terrain, z, 600.0).steepest <= BEACH_SLOPE_MAX:
			gentle += 50.0
		z += 50.0
	return gentle


## How level a strip is, along and across: the most its ground differs from
## its highest point over its length and width (m).
static func _unevenness(terrain: RefCounted, from: Vector3, way: Vector3, length: float, width: float) -> float:
	var side: Vector3 = way.cross(Vector3.UP).normalized()
	var lo: float = INF
	var hi: float = -INF
	for i in range(0, int(length / 10.0) + 1):
		for j in range(-2, 3):
			var p: Vector3 = from + way * (i * 10.0) + side * (j * width / 4.0)
			var y: float = terrain.height_at(p.x, p.z)
			lo = minf(lo, y)
			hi = maxf(hi, y)
	return hi - lo


## How far a box of water is from the nearest land, sampled every 100 m, and
## its land beyond that: the nearest land within `look` m of any point of the
## box, or `look` if none.
static func _clearance(terrain: RefCounted, lo: Vector2, hi: Vector2, look: float) -> float:
	var nearest: float = look
	var x: float = lo.x - look
	while x <= hi.x + look:
		var z: float = lo.y - look
		while z <= hi.y + look:
			if terrain.height_at(x, z) > 0.5:
				var dx: float = maxf(maxf(lo.x - x, x - hi.x), 0.0)
				var dz: float = maxf(maxf(lo.y - z, z - hi.y), 0.0)
				nearest = minf(nearest, Vector2(dx, dz).length())
			z += 100.0
		x += 100.0
	return nearest


## The lane's clearance: the nearest land to any point along it, within `look`.
static func _lane_clearance(terrain: RefCounted, lane: Array, look: float) -> float:
	var nearest: float = look
	for p in _along(lane, 200.0):
		nearest = minf(nearest, _clearance(terrain, p, p, look))
	return nearest


## The Front Line map's layout (not a gate test of its own: the True Star's
## Front Line asks for it): the sea is 10 to 20 percent of the map, so the land
## side starts holding 80 to 90; every road climbs no steeper than 8% and lies
## level across; the canyon road runs at least 3 km between walls 200 m above
## it 400 m to both sides; the landing beach is a gentle shore at least 1.5 km
## long and the coast north and south of it is cliffs; the runway is level
## within 0.5 m and at least 15 km from the beach; the carrier's waters are 1.5
## km clear of land and the supply lane 1 km. Controls: the same checks catch a
## straight road over the ridge, the coast road taken for a canyon, the cliffs
## taken for a beach, a runway laid on the ridge and water boxes touching land.
func test_front_line_map_layout() -> Dictionary:
	var terrain: RefCounted = TestWorlds.front_line_terrain()
	var data: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var fl: Dictionary = data.front_line
	var notes: PackedStringArray = []
	var right: bool = true
	# The sides.
	var sea: float = _sea_share(terrain)
	var land: float = 1.0 - sea
	right = right and land >= LAND_SHARE_MIN and land <= LAND_SHARE_MAX
	notes.append("the sea is %.1f%% of the map, so the land side starts holding %.1f%%" % [sea * 100.0, land * 100.0])
	# The roads.
	var road_notes: PackedStringArray = []
	for name in fl.roads:
		var road: Dictionary = _drive(terrain, fl.roads[name].points)
		right = right and road.grade <= ROAD_GRADE_MAX and road.cross <= ROAD_CROSS_MAX and road.lowest > 0.5
		road_notes.append("%s %.1f km, steepest %.1f%%, tilting %.1f%% across" % [name.replace("_", " "), road.length / 1000.0, road.grade * 100.0, road.cross * 100.0])
	notes.append("the roads drive: " + ", ".join(road_notes))
	# The canyon.
	var canyon: float = _canyon_stretch(terrain, fl.roads.canyon_road.points)
	right = right and canyon >= CANYON_LONG_M
	notes.append("the canyon road runs %.1f km between walls at least %.0f m above it %.0f m to both sides" % [canyon / 1000.0, CANYON_WALL_M, CANYON_OUT_M])
	# The beach and the cliffs.
	var beach: Dictionary = fl.beach
	var gentle: float = _gentle_coast(terrain, float(beach.from_z), float(beach.to_z))
	var north_cliff: Dictionary = _shore(terrain, float(beach.from_z) - 1500.0, 100.0)
	var south_cliff: Dictionary = _shore(terrain, float(beach.to_z) + 1500.0, 100.0)
	right = right and gentle >= BEACH_LONG_M and north_cliff.steepest >= CLIFF_SLOPE_MIN and south_cliff.steepest >= CLIFF_SLOPE_MIN
	notes.append("the landing beach is a gentle shore along %.1f km of coast, and 1.5 km north and south of it the shore rises %.0f%% and %.0f%% (cliffs)" % [gentle / 1000.0, north_cliff.steepest * 100.0, south_cliff.steepest * 100.0])
	# The airbase.
	var structures: RefCounted = Structures.new()
	structures.configure(data)
	var runway: float = _unevenness(terrain, structures.runway_threshold, structures.runway_heading, structures.runway_length, structures.runway_width)
	var exit_ := Vector2(beach.exit[0], beach.exit[1])
	var centre: Vector3 = structures.runway_threshold + structures.runway_heading * (structures.runway_length * 0.5)
	var deep: float = exit_.distance_to(Vector2(centre.x, centre.z))
	right = right and runway <= RUNWAY_LEVEL_M and deep >= AIRBASE_DEEP_M \
			and absf(structures.runway_threshold.y - terrain.height_at(structures.runway_threshold.x, structures.runway_threshold.z)) <= RUNWAY_LEVEL_M
	notes.append("the runway is level within %.2f m and %.1f km from the beach" % [runway, deep / 1000.0])
	# Open water.
	var waters: Dictionary = fl.carrier_waters
	var lo := Vector2(waters.min[0], waters.min[1])
	var hi := Vector2(waters.max[0], waters.max[1])
	var carrier_clear: float = _clearance(terrain, lo, hi, CARRIER_CLEAR_M + 500.0)
	var lane_clear: float = _lane_clearance(terrain, fl.supply_lane, LANE_CLEAR_M + 500.0)
	var deck: Vector3 = structures.deck_centre
	var deck_in: bool = deck.x >= lo.x and deck.x <= hi.x and deck.z >= lo.y and deck.z <= hi.y
	right = right and carrier_clear >= CARRIER_CLEAR_M and lane_clear >= LANE_CLEAR_M and deck_in
	notes.append("the carrier starts in its waters, %.1f km clear of land at least, and the supply lane is %.1f km clear" % [carrier_clear / 1000.0, lane_clear / 1000.0])
	# Controls.
	var caught: PackedStringArray = []
	var straight: Dictionary = _drive(terrain, [[exit_.x, exit_.y], [centre.x, centre.z]])
	if straight.grade > ROAD_GRADE_MAX:
		caught.append("a straight road from the beach to the airbase climbs %.0f%%" % (straight.grade * 100.0))
	var coast_canyon: float = _canyon_stretch(terrain, fl.roads.coast_road.points)
	if coast_canyon < CANYON_LONG_M:
		caught.append("the coast road has only %.1f km of canyon" % (coast_canyon / 1000.0))
	var cliffs: float = _gentle_coast(terrain, float(beach.to_z) + 1500.0, float(beach.to_z) + 3500.0)
	if cliffs < BEACH_LONG_M:
		caught.append("2 km of the southern coast has only %.1f km of gentle shore" % (cliffs / 1000.0))
	var ridge_runway: float = _unevenness(terrain, Vector3(-5500.0, 0.0, -4000.0), Vector3.FORWARD, structures.runway_length, structures.runway_width)
	if ridge_runway > RUNWAY_LEVEL_M:
		caught.append("a runway laid on the ridge is %.0f m uneven" % ridge_runway)
	var shore_box: float = _clearance(terrain, Vector2(-11500.0, -4000.0), Vector2(-10500.0, 6000.0), CARRIER_CLEAR_M + 500.0)
	if shore_box < CARRIER_CLEAR_M:
		caught.append("waters against the shore are %.1f km from land" % (shore_box / 1000.0))
	var all_caught: bool = caught.size() == 5
	return {
		"name": "The Front Line map's layout",
		"passed": right and all_caught,
		"detail": "%s; controls: %s (%s)" % ["; ".join(notes), ", ".join(caught), "all caught" if all_caught else "NOT all caught"],
	}
