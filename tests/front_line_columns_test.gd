## Prototype missions, Front Line's columns: vehicles driven by road drivers
## (sim/pilots/road_driver.gd), through the same controls a player uses,
## keep to the Front Line roads at their speed, slowing for bends; and a
## wave marches as a column (sim/pilots/column.gd): scouts out front,
## the tanks with their anti-air vehicles in the main body, the convoy behind;
## near contact the main body spreading out into a line across the road as
## wide as the ground allows, its tanks bounding in pairs, so one wreck's
## smoke can't hide the wave; and feeling its way once the scouts are lost.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Column = preload("res://sim/pilots/column.gd")
const UnformedColumn = preload("res://tests/controls/unformed_column.gd")
const LockstepColumn = preload("res://tests/controls/lockstep_column.gd")
const RoadboundColumn = preload("res://tests/controls/roadbound_column.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const ScoutBlindColumn = preload("res://tests/controls/scout_blind_column.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_drivers_keep_to_the_roads",
	"test_columns_march_in_order",
	"test_tanks_bound_near_contact",
	"test_without_scouts_the_tanks_feel_their_way",
	"test_waves_spread_out_near_contact",
	"test_one_wreck_cannot_hide_a_wave",
]

const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
## The wave starts bunched on the canyon road, its lead scout this far
## from the beach exit and the rest this far apart behind it, and takes this
## long to open out into its march.
const FORM_AT_M: float = 1500.0
const BUNCHED_M: float = 25.0
const FORM_SECONDS: int = 180
const MARCH_SECONDS: int = 300
## Marching, each gap's middle value must be within this share of the gap it
## keeps, and no gap ever under this share of it.
const GAP_AGREE: float = 0.1
const GAP_LEAST: float = 0.6
## Bounding: the contact is reported this far ahead of the lead tank, and
## the wave watched this long from the report; feeling its way, this long.
const CONTACT_AHEAD_M: float = 1400.0
const BOUND_SECONDS: int = 240
const FEEL_SECONDS: int = 300
## A tank counts as moving above this speed, m/s; a bound and a closing up
## must land within this of theirs, m.
const MOVING: float = 0.3
const BOUND_AGREE_M: float = 3.0
## Open ground: level, this high above the sea, with a straight road running
## north this far behind and ahead of where the wave starts, its vehicles
## this far apart; the line's width must come within SPREAD_AGREE_M of its
## tanks' full spread, and a vehicle this near the road's centre line is on
## it. The room open ground gives either side, m.
const OPEN_GROUND_M: float = 10.0
const ROAD_BACK_M: float = 6000.0
const ROAD_AHEAD_M: float = 6000.0
const MARCH_GAP_M: float = 45.0
const SPREAD_AGREE_M: float = 2.0
const ON_ROAD_M: float = 10.0
const OPEN_ROOM_M: float = 10000.0
## One wreck: the enemy crew watches from this far in front, the wave stands
## this long before its tank goes up, and the crew is counted this long after,
## the smoke at full (its fire's catch_s is 10 s), s.
const WATCH_FROM_M: float = 2000.0
const SETTLE_S: int = 30
const SMOKE_FULL_S: int = 20
## Set up in its line there, its scouts stand this far out either side of the
## road and its trucks on the road this far behind the line, this far apart.
const SCOUT_OUT_M: float = 325.0
const CONVOY_BACK_M: float = 300.0
const CONVOY_GAP_M: float = 30.0

const KINDS: Array[String] = ["tank", "anti_air_vehicle", "scout_car", "supply_truck"]
## Each kind's road speed in these drives, km/h.
const ROAD_KMH: Array[float] = [40.0, 40.0, 70.0, 60.0]
## They start this far apart along the road.
const START_GAP_M: float = 30.0
## How far from a road's centre line a vehicle may stray (its half width is
## 5 m), and the share of its grip it may use sideways.
const ROAD_KEEP_M: float = 2.5
const SIDEWAYS_SHARE: float = 0.5
## The coast road is driven from this far before its tightest bend to this
## far past it.
const BEND_SPAN_M: float = 2000.0


## Drives one of each kind along part of a road, from `from` to `to` m along
## it, each with a road driver at its road speed (aiming `aim` m ahead if
## set). Returns {"worst_off": m off the centre line at worst, "off_road":
## ticks off the road, "sideways": the most sideways acceleration as a share
## of grip, "arrived": how many reached the end, "seconds", "slowest": the
## lowest speed in a bend as a share of road speed, "bend_speed": km/h at the
## tightest bend per kind}.
static func _drive_road(road: String, from: float, to: float, aim: float = 0.0) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	var points: Array = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads[road].points
	# The part of the road to drive, as its own route.
	var whole := RoadDriver.new()
	var line: Array = []
	for p in points:
		line.append(p)
	whole.follow(line, _Spot.new(float(points[0][0]), float(points[0][1])))
	var part: Array = []
	to = minf(to, whole.length())
	var d: float = from
	while d < to:
		var p: Vector2 = whole.point_at(d)
		part.append([p.x, p.y])
		d += 10.0
	var drivers: Array = []
	for k in KINDS.size():
		var start: Vector2 = whole.point_at(from + (KINDS.size() - 1 - k) * START_GAP_M)
		world.add_vehicle(KINDS[k], start.x, start.y, whole.heading_at(from + (KINDS.size() - 1 - k) * START_GAP_M))
		var driver: RefCounted = RoadDriver.new()
		driver.follow(part, world.vehicles[k])
		driver.speed = ROAD_KMH[k] / 3.6
		if aim > 0.0:
			driver.aim_nearest = aim
			driver.aim_farthest = aim
		drivers.append(driver)
	var out: Dictionary = {"worst_off": 0.0, "off_road": 0, "sideways": 0.0, "arrived": 0, "seconds": 0.0}
	var drives: Array = []
	drives.resize(KINDS.size())
	var done: Array = []
	done.resize(KINDS.size())
	done.fill(false)
	var limit: int = int((to - from) / (ROAD_KMH[0] / 3.6) * 1.6 * 120.0) + 120 * 60
	var headings: Array = []
	for vehicle in world.vehicles:
		headings.append(vehicle.heading)
	for tick in limit:
		for k in KINDS.size():
			drives[k] = drivers[k].control(world.vehicles[k])
		world.step([], drives)
		var all_done: bool = true
		for k in KINDS.size():
			var vehicle: RefCounted = world.vehicles[k]
			var driver: RefCounted = drivers[k]
			var on: Vector2 = driver.point_at(driver.along)
			var off_now: float = on.distance_to(Vector2(vehicle.ground_x, vehicle.ground_z))
			out.worst_off = maxf(out.worst_off, off_now)
			if world.structures.surface_at(vehicle.ground_x, vehicle.ground_z, world.terrain)[1] != "road":
				out.off_road += 1
			var turning: float = wrapf(vehicle.heading - headings[k], -PI, PI) / SimConstants.DT
			headings[k] = vehicle.heading
			var grip: float = float(vehicle.cover("road")["grip"]) * SimConstants.GRAVITY
			if absf(turning * vehicle.speed) / grip > maxf(out.sideways, 0.4):
				print("DBG side ", road, " t ", tick, " k ", k, " share ", absf(turning * vehicle.speed) / grip, " v ", vehicle.speed, " along ", driver.along, " steer ", drives[k].steer, " off ", off_now)
			out.sideways = maxf(out.sideways, absf(turning * vehicle.speed) / grip)
			if not done[k] and driver.along >= driver.length() - vehicle.half.z - 1.0 and vehicle.speed == 0.0:
				done[k] = true
				out.arrived += 1
			all_done = all_done and done[k]
		if all_done:
			out.seconds = (tick + 1) * SimConstants.DT
			break
	return out


## A stand-in for a vehicle, for finding a place along a route.
class _Spot:
	extends RefCounted
	var ground_x: float
	var ground_z: float

	func _init(x: float, z: float) -> void:
		ground_x = x
		ground_z = z


## Where along a road its tightest bend is, m.
static func _tightest(road: String) -> float:
	var points: Array = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads[road].points
	var driver: RefCounted = RoadDriver.new()
	driver.follow(points, _Spot.new(float(points[0][0]), float(points[0][1])))
	var best: float = 0.0
	var at: float = 0.0
	var d: float = 0.0
	while d < driver.length() - 50.0:
		var b: float = driver.bend(d, d + 50.0)
		if b > best:
			best = b
			at = d
		d += 25.0
	return at


## Drivers keep to the roads: one of each kind, each with a road driver at
## its road speed (tank and anti-air vehicle 40 km/h, scout car 70, supply
## truck 60), drives the whole canyon road from the beach exit to the
## airbase, and the coast road through its tightest bend at the river's
## mouth. Every tick every vehicle is on the road, within 2.5 m of its
## centre line, using at most half its grip sideways, and every one gets to
## the end and stops there. Control: drivers aiming 250 m down the road cut
## its corners and are caught.
func test_drivers_keep_to_the_roads() -> Dictionary:
	var canyon: Dictionary = _drive_road("canyon_road", 0.0, 1e9)
	var bend: float = _tightest("coast_road")
	var coast: Dictionary = _drive_road("coast_road", maxf(bend - BEND_SPAN_M, 0.0), bend + BEND_SPAN_M)
	var cutting: Dictionary = _drive_road("coast_road", maxf(bend - BEND_SPAN_M, 0.0), bend + BEND_SPAN_M, 250.0)
	var ok := func(r: Dictionary) -> bool:
		return r.off_road == 0 and r.worst_off <= ROAD_KEEP_M and r.sideways <= SIDEWAYS_SHARE and r.arrived == KINDS.size()
	return {
		"name": "Drivers keep to the roads",
		"passed": ok.call(canyon) and ok.call(coast) and not ok.call(cutting),
		"detail": "one of each kind with a road driver (tank and anti-air vehicle at 40 km/h, scout car 70, supply truck 60) drove the canyon road from the beach exit to the airbase in %.0f s, off the road for %d ticks, at worst %.2f m off its centre line, using at most %.0f%% of their grip sideways, and the coast road 2 km either side of its tightest bend in %.0f s, off it for %d ticks, at worst %.2f m off it and %.0f%% of their grip; %d and %d of 4 got to the end and stopped; control: drivers aiming 250 m down the road strayed %.1f m and left it for %d ticks, and were caught" % [
			canyon.seconds, canyon.off_road, canyon.worst_off, 100.0 * canyon.sideways, coast.seconds, coast.off_road,
			coast.worst_off, 100.0 * coast.sideways, canyon.arrived, coast.arrived, cutting.worst_off, cutting.off_road],
	}


## The Front Line map with a wave (columns.json) bunched on the canyon
## road, formed into a column from a script. Returns [world, column].
static func _wave(script: GDScript) -> Array:
	var world: RefCounted = TestWorlds.front_line()
	var numbers: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var points: Array = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads.canyon_road.points
	var line := RoadDriver.new()
	line.follow(points, _Spot.new(float(points[0][0]), float(points[0][1])))
	var kinds: Array = numbers.wave
	for i in kinds.size():
		var at: float = FORM_AT_M - i * BUNCHED_M
		var p: Vector2 = line.point_at(at)
		world.add_vehicle(kinds[i], p.x, p.y, line.heading_at(at))
	var column: RefCounted = script.new()
	column.form(world.vehicles, points, numbers)
	# Its crews don't look here, so it's handed the world whose ground it sets
	# up on.
	column._world = world
	return [world, column]


## Steps a column's world a number of ticks, calling `watch` after each with
## the tick.
static func _march(world: RefCounted, column: RefCounted, ticks: int, watch: Callable) -> void:
	for tick in ticks:
		world.step([], column.control())
		watch.call(tick)


## The gap between vehicle i and the one ahead of it (i - 1), front to back,
## along the route.
static func _gap_between(column: RefCounted, i: int) -> float:
	return column.drivers[i - 1].along - column.drivers[i].along - column.vehicles[i - 1].half.z - column.vehicles[i].half.z


static func _median(values: Array) -> float:
	var sorted: Array = values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0


## One march: forms the wave and marches it. Returns {"overtakes":
## ticks with any vehicle ahead of the one in front of it, "off_road",
## "gaps": [[wanted, middle value, least]], "body_speed": the main body's
## average speed, km/h, "ok"}.
static func _march_check(script: GDScript) -> Dictionary:
	var made: Array = _wave(script)
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	var count: int = column.vehicles.size()
	var out: Dictionary = {"overtakes": 0, "off_road": 0, "gaps": []}
	var samples: Array = []
	for i in count:
		samples.append([])
	var body_moved: float = 0.0
	var tanks: Array = []
	for i in count:
		if column.roles[i] == Column.Role.TANK:
			tanks.append(i)
	var start_along: Array = []
	var watch := func(tick: int) -> void:
		for i in range(1, count):
			if column.drivers[i].along >= column.drivers[i - 1].along:
				out.overtakes += 1
				break
		if tick < FORM_SECONDS * 120:
			return
		if tick == FORM_SECONDS * 120:
			for t in tanks:
				start_along.append(column.drivers[t].along)
		for i in count:
			var vehicle: RefCounted = column.vehicles[i]
			if world.structures.surface_at(vehicle.ground_x, vehicle.ground_z, world.terrain)[1] != "road":
				out.off_road += 1
			if i > 0 and tick % 60 == 0:
				samples[i].append(_gap_between(column, i))
	_march(world, column, (FORM_SECONDS + MARCH_SECONDS) * 120, watch)
	for k in tanks.size():
		body_moved += column.drivers[tanks[k]].along - start_along[k]
	out["body_speed"] = body_moved / tanks.size() / MARCH_SECONDS * 3.6
	var ok: bool = out.overtakes == 0 and out.off_road == 0
	for i in range(1, count):
		var wanted: float = column._gap(column.roles[i - 1], column.roles[i])
		var middle: float = _median(samples[i])
		var least: float = samples[i].min()
		out.gaps.append([wanted, middle, least])
		ok = ok and absf(middle - wanted) <= GAP_AGREE * wanted and least >= GAP_LEAST * wanted
	var march: float = float(column.numbers.march_kmh)
	ok = ok and out.body_speed >= 0.8 * march and out.body_speed <= 1.02 * march
	out["ok"] = ok
	return out


## Columns march in order: a wave (columns.json), started bunched 25 m
## apart on the canyon road, opens out into its march: the scouts 600 m
## ahead of the main body, the main body 40 m apart, the convoy 300 m back
## and its trucks 30 m apart. Marching up the road for 5 minutes, no vehicle
## ever passes the one in front, all stay on the road, every gap's middle
## value is within 10% of its gap and none closes under 60% of it, and the
## main body keeps near its march speed. Control: a column whose vehicles
## keep no gaps is caught.
func test_columns_march_in_order() -> Dictionary:
	var r: Dictionary = _march_check(Column)
	var control: Dictionary = _march_check(UnformedColumn)
	var kinds: Array = DataFiles.load_json(COLUMNS_FILE).wave
	var gaps: Array[String] = []
	for g in r.gaps:
		gaps.append("%.0f (%.0f, least %.0f)" % g)
	return {
		"name": "Columns march in order",
		"passed": r.ok and not control.ok,
		"detail": "a wave of %d scout cars, %d tanks with %d anti-air vehicles among them and %d supply trucks, started bunched 25 m apart on the canyon road, opened out into its march in %d s and marched on %d s with %d ticks of any vehicle passing the one in front and %d off the road, the main body at %.1f km/h (march %.0f); each gap behind the one ahead, wanted (middle value, least), m: %s; control: a column keeping no gaps was caught" % [
			kinds.count("scout_car"), kinds.count("tank"), kinds.count("anti_air_vehicle"), kinds.count("supply_truck"),
			FORM_SECONDS, MARCH_SECONDS, r.overtakes, r.off_road, r.body_speed, 35.0, ", ".join(gaps)],
	}


## Watches tank pairs bound once the column has formed its line: returns
## {"together": ticks both tanks of a pair moved at once, "bounds": how far
## each finished move of a pair's front tank took it, "closes": how far each
## rear tank stopped from level with its partner, its place in the line
## allowed for, "max_speed": the main body's top speed, m/s}. Call `watch`
## from _march.
static func _pair_watch(column: RefCounted) -> Array:
	var seen: Dictionary = {"together": 0, "bounds": [], "closes": [], "max_speed": 0.0, "moving": {}, "started": {}}
	var watch := func(tick: int) -> void:
		if not column.deployed:
			return
		for p in column.pairs.size():
			var pair: Dictionary = column.pairs[p]
			var front: RefCounted = column.vehicles[pair.front]
			var rear: RefCounted = column.vehicles[pair.rear]
			seen.max_speed = maxf(seen.max_speed, maxf(front.speed, rear.speed))
			if front.speed > MOVING and rear.speed > MOVING:
				seen.together += 1
			for which in [pair.front, pair.rear]:
				var moving: bool = column.vehicles[which].speed > MOVING
				if not seen.moving.has(which):
					# The first tick watched: a move already under way isn't counted.
					seen.moving[which] = moving
					continue
				var was: bool = seen.moving[which]
				if moving and not was:
					seen.started[which] = column.drivers[which].along
				elif was and not moving and seen.started.has(which):
					if which == pair.front:
						seen.bounds.append(column.drivers[which].along - seen.started[which])
					else:
						seen.closes.append(column.drivers[which].along + column.places[which][1]
								- column.drivers[pair.front].along - column.places[pair.front][1])
				seen.moving[which] = moving
	return [seen, watch]


## Tanks bound near contact: three minutes after the wave forms up on the
## canyon road, it's told the enemy is 1,400 m ahead of its lead tank,
## within the 4 km where it sets up. The scouts pull off the road and stop;
## the main body forms its line, every tank and anti-air vehicle on its lane
## and each pair's two tanks side by side; and for four minutes from the
## report its tanks bound in pairs: never both tanks of a pair moving at once,
## each front tank moving up 150 m at a time while its partner covers it, and
## each rear tank then stopping level with it, the line moving up a bound at
## a time. The anti-air vehicles stay among the tanks and the convoy keeps
## back. Control: pairs whose two tanks move up together are caught.
func test_tanks_bound_near_contact() -> Dictionary:
	var r: Dictionary = _bound_check(Column)
	var control: Dictionary = _bound_check(LockstepColumn)
	return {
		"name": "Tanks bound near contact",
		"passed": r.ok and not control.ok,
		"detail": "told of the enemy 1,400 m ahead of its lead tank on the canyon road, the wave's scouts pulled off %.0f and %.0f m from the road and stopped, and its main body formed its line %.1f s after the report (%d tanks and anti-air vehicles off their lanes, each pair's tanks side by side %.0f to %.0f m apart, the canyon floor taking %d abreast); for the rest of %d s its tanks bounded in pairs: %d ticks with both tanks of a pair moving, %d bounds of %.1f to %.1f m (150), %d rear tanks stopping %.1f to %.1f m from level with their partners, the line moving up %d times; the anti-air vehicles stayed within %.0f m of a tank and the convoy kept at least %.0f m back (300); control: pairs whose tanks moved up together had both moving for %d ticks, caught" % [
			r.scout_off[0], r.scout_off[1], r.formed_s, r.off_lanes, r.apart_least, r.apart_most, r.abreast, BOUND_SECONDS,
			r.together, r.bounds.size(), r.bounds.min() if not r.bounds.is_empty() else 0.0,
			r.bounds.max() if not r.bounds.is_empty() else 0.0, r.closes.size(), r.closes.min() if not r.closes.is_empty() else 0.0,
			r.closes.max() if not r.closes.is_empty() else 0.0, r.advances, r.anti_air_reach, r.convoy_back, control.together],
	}


## One bounding run, from a column script. Returns {"together", "bounds",
## "closes", "formed_s": s from the report to its line formed, or -1,
## "off_lanes": tanks and anti-air vehicles off their lanes then, "apart_least"
## and "apart_most": how far apart each pair's tanks stood, "abreast": tanks
## in the line's front row, "advances": times the line moved up, "scout_off":
## each scout's distance off the road at the end, "anti_air_reach": the
## farthest an anti-air vehicle got from a tank, "convoy_back": the nearest
## the convoy came to the main body, "ok"}.
static func _bound_check(script: GDScript) -> Dictionary:
	var made: Array = _wave(script)
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	_march(world, column, FORM_SECONDS * 120, func(tick: int) -> void: pass)
	var lead: int = column._first_alive(Column.Role.TANK)
	column.report_contact(column.drivers[lead].along + CONTACT_AHEAD_M)
	var watching: Array = _pair_watch(column)
	var seen: Dictionary = watching[0]
	var first_truck: int = column._first_alive(Column.Role.TRUCK)
	var extra: Dictionary = {"formed_s": -1.0, "off_lanes": 0, "side_by_side": true, "apart_least": INF, "apart_most": 0.0,
		"abreast": 0, "advances": 0, "line": -INF, "anti_air_reach": 0.0, "convoy_back": INF}
	var watch := func(tick: int) -> void:
		watching[1].call(tick)
		if not column.deployed:
			return
		if extra.formed_s < 0.0:
			extra.formed_s = (tick + 1) / 120.0
			for i in column.vehicles.size():
				if column.places[i] != null \
						and absf(column.drivers[i].off_line(column.vehicles[i]) - column.drivers[i].lane) > Column.ON_LANE_M:
					extra.off_lanes += 1
				if column.places[i] != null and column.roles[i] == Column.Role.TANK and column.places[i][1] == 0.0:
					extra.abreast += 1
			for p in column.pairs:
				var apart: float = absf(column.places[p.front][0] - column.places[p.rear][0])
				extra.apart_least = minf(extra.apart_least, apart)
				extra.apart_most = maxf(extra.apart_most, apart)
				if column.places[p.front][1] != column.places[p.rear][1] or apart < Column.MIN_PAIR_ROOM_M:
					extra.side_by_side = false
		if column.line_at != extra.line:
			if extra.line != -INF:
				extra.advances += 1
			extra.line = column.line_at
		var last_body: float = INF
		for i in column.vehicles.size():
			if column.places[i] == null:
				continue
			last_body = minf(last_body, column.drivers[i].along)
			if column.roles[i] != Column.Role.ANTI_AIR:
				continue
			var nearest: float = INF
			for p in column.pairs:
				for which in [p.front, p.rear]:
					nearest = minf(nearest, absf(column.drivers[which].along - column.drivers[i].along))
			extra.anti_air_reach = maxf(extra.anti_air_reach, nearest)
		extra.convoy_back = minf(extra.convoy_back, last_body - column.drivers[first_truck].along)
	_march(world, column, BOUND_SECONDS * 120, watch)
	var scout_off: Array = []
	for i in column.vehicles.size():
		if column.roles[i] == Column.Role.SCOUT:
			var line := RoadDriver.new()
			line.follow(column.route, column.vehicles[i])
			scout_off.append(line.point_at(line.along).distance_to(Vector2(column.vehicles[i].ground_x, column.vehicles[i].ground_z)))
	var out: Dictionary = {"together": seen.together, "bounds": seen.bounds, "closes": seen.closes, "scout_off": scout_off}
	out.merge(extra)
	if out.apart_least == INF:
		out.apart_least = 0.0
	var bound: float = float(column.numbers.bound_m)
	var ok: bool = extra.formed_s >= 0.0 and extra.formed_s <= float(column.numbers.deploy_most_s) and extra.off_lanes == 0 \
		and extra.side_by_side and seen.together == 0 and seen.bounds.size() >= 2 * column.pairs.size() \
		and seen.closes.size() >= column.pairs.size() and extra.advances >= 3
	for b in seen.bounds:
		ok = ok and absf(b - bound) <= BOUND_AGREE_M
	for c in seen.closes:
		ok = ok and absf(c) <= BOUND_AGREE_M
	for off in scout_off:
		ok = ok and off >= float(column.numbers.pull_off_m) - 2.0
	ok = ok and extra.anti_air_reach <= 2.0 * bound and extra.convoy_back >= float(column.numbers.convoy_back_m) - 30.0
	out["ok"] = ok
	return out


## Without scouts the tanks feel their way: three minutes after the wave
## forms up, both its scouts are knocked out. For five minutes the main body
## never goes faster than its 15 km/h feeling speed, and it sets up and its
## tanks bound in pairs as they go. Control: a column that never notices its
## scouts are gone marches on at full speed and is caught.
func test_without_scouts_the_tanks_feel_their_way() -> Dictionary:
	var r: Dictionary = _feel_check(Column)
	var control: Dictionary = _feel_check(ScoutBlindColumn)
	return {
		"name": "Without scouts the tanks feel their way",
		"passed": r.ok and not control.ok,
		"detail": "with both scouts knocked out, the main body went no faster than %.1f km/h (feeling its way at %.0f) and its tanks bounded in pairs, %d bounds and %d closings up, %d ticks with both tanks of a pair moving; control: a column that never noticed marched on at up to %.1f km/h and was caught" % [
			r.max_speed * 3.6, 15.0, r.bounds, r.closes, r.together, control.max_speed * 3.6],
	}


static func _feel_check(script: GDScript) -> Dictionary:
	var made: Array = _wave(script)
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	_march(world, column, FORM_SECONDS * 120, func(tick: int) -> void: pass)
	for i in column.vehicles.size():
		if column.roles[i] == Column.Role.SCOUT:
			column.vehicles[i].take_hit(1.0e9)
	var watching: Array = _pair_watch(column)
	var fastest: Array = [0.0]
	var watch := func(tick: int) -> void:
		watching[1].call(tick)
		if tick < 10 * 120:
			return
		for i in column.vehicles.size():
			var role: int = column.roles[i]
			if role == Column.Role.TANK or role == Column.Role.ANTI_AIR:
				fastest[0] = maxf(fastest[0], column.vehicles[i].speed)
	_march(world, column, FEEL_SECONDS * 120, watch)
	var seen: Dictionary = watching[0]
	var feeling: float = float(column.numbers.feeling_kmh) / 3.6
	return {"max_speed": fastest[0], "bounds": seen.bounds.size(), "closes": seen.closes.size(), "together": seen.together,
		"ok": fastest[0] <= feeling * (1.0 + RoadDriver.CATCH_UP_SHARE) + 0.3 and seen.together == 0
				and seen.bounds.size() >= 2 * column.pairs.size()}


## A wave marching up a straight road on level open ground, formed from a
## script, its vehicles in marching order MARCH_GAP_M apart, the lead at the
## road's far end less ROAD_AHEAD_M. Returns [world, column].
static func _open_wave(script: GDScript) -> Array:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(OPEN_GROUND_M)
	var numbers: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var kinds: Array = numbers.wave
	for i in kinds.size():
		world.add_vehicle(kinds[i], 0.0, i * MARCH_GAP_M, 0.0)
	var column: RefCounted = script.new()
	column.form(world.vehicles, [[0.0, ROAD_BACK_M], [0.0, -ROAD_AHEAD_M]], numbers)
	column._world = world
	return [world, column]


## A wave told of the enemy 1,400 m ahead of its lead tank, from [world,
## column], until it forms its line (or deploy_most_s and ten seconds more).
## Returns {"formed_s", "width": from its leftmost tank to its rightmost, m,
## "on_road": tanks and anti-air vehicles within ON_ROAD_M of the road's
## centre line, "side_by_side": whether each pair's tanks stood side by side,
## "steep": tanks and anti-air vehicles on ground steeper than steepest,
## "near_sea": those within sea_room_m of the sea, "abreast": tanks in the
## front row, "rows"}.
static func _spread(made: Array) -> Dictionary:
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	var lead: int = column._first_alive(Column.Role.TANK)
	column.report_contact(column.drivers[lead].along + CONTACT_AHEAD_M)
	var formed: Array = [-1]
	var watch := func(tick: int) -> void:
		if column.deployed and formed[0] < 0:
			formed[0] = tick + 1
	_march(world, column, roundi((float(column.numbers.deploy_most_s) + 10.0) * 120.0), watch)
	var out: Dictionary = {"formed_s": formed[0] / 120.0 if formed[0] >= 0 else -1.0, "width": 0.0, "on_road": 0,
		"side_by_side": true, "steep": 0, "near_sea": 0, "abreast": 0, "rows": 0}
	if formed[0] < 0:
		return out
	var least: float = INF
	var most: float = -INF
	var backs: Dictionary = {}
	var steepest: float = float(column.numbers.steepest)
	var sea_room: float = float(column.numbers.sea_room_m)
	for i in column.vehicles.size():
		if column.places[i] == null:
			continue
		var vehicle: RefCounted = column.vehicles[i]
		var off: float = column.drivers[i].off_line(vehicle)
		if absf(off) < ON_ROAD_M:
			out.on_road += 1
		var up: Vector3 = world.terrain.normal_at(vehicle.ground_x, vehicle.ground_z)
		if sqrt(maxf(1.0 - up.y * up.y, 0.0)) > steepest * up.y:
			out.steep += 1
		for n in 16:
			var a: float = TAU * n / 16.0
			if world.structures.surface_at(vehicle.ground_x + sea_room * cos(a), vehicle.ground_z + sea_room * sin(a),
					world.terrain)[1] == "sea":
				out.near_sea += 1
				break
		if column.roles[i] != Column.Role.TANK:
			continue
		least = minf(least, off)
		most = maxf(most, off)
		backs[column.places[i][1]] = true
		if column.places[i][1] == 0.0:
			out.abreast += 1
	out.width = most - least
	out.rows = backs.size()
	for p in column.pairs:
		if column.places[p.front][1] != column.places[p.rear][1] \
				or absf(column.places[p.front][0] - column.places[p.rear][0]) < Column.MIN_PAIR_ROOM_M:
			out.side_by_side = false
	return out


## Waves spread out near contact: told of the enemy ahead, a wave on level
## open ground leaves its road and forms its line across it, its twelve tanks
## spread over 550 m (50 m apart), each pair side by side and every tank and
## anti-air vehicle off the road; on the canyon road it spreads as wide as the
## canyon floor lets it, its pairs in rows, none of them on ground steeper
## than steepest or near the sea. Control: a wave that stays on its road is
## caught.
func test_waves_spread_out_near_contact() -> Dictionary:
	var numbers: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var tanks: int = numbers.wave.count("tank")
	var full: float = float(tanks - 1) * float(numbers.spread_m)
	var open: Dictionary = _spread(_open_wave(Column))
	var canyon_made: Array = _wave(Column)
	_march(canyon_made[0], canyon_made[1], FORM_SECONDS * 120, func(tick: int) -> void: pass)
	var canyon: Dictionary = _spread(canyon_made)
	var roadbound: Dictionary = _spread(_open_wave(RoadboundColumn))
	var spread_ok := func(r: Dictionary) -> bool:
		return r.formed_s >= 0.0 and r.on_road == 0 and r.side_by_side and r.steep == 0 and r.near_sea == 0
	var passed: bool = spread_ok.call(open) and absf(open.width - full) <= SPREAD_AGREE_M and open.rows == 1 \
		and spread_ok.call(canyon) and canyon.abreast >= 2 and not spread_ok.call(roadbound)
	return {
		"name": "Waves spread out near contact",
		"passed": passed,
		"detail": "told of the enemy 1,400 m ahead, a wave on level open ground formed its line %.1f s after, its %d tanks spread over %.1f m (%.0f), %d abreast in %d row, %d tanks or anti-air vehicles on the road, each pair %s; on the canyon road it formed up in %.1f s, %d abreast in %d rows %.1f m wide, %d on the road, %d on ground steeper than %.2f, %d within %.0f m of the sea, each pair %s; control: a wave that stays on its road had %d of them on it, caught" % [
			open.formed_s, tanks, open.width, full, open.abreast, open.rows, open.on_road,
			"side by side" if open.side_by_side else "NOT side by side", canyon.formed_s, canyon.abreast, canyon.rows,
			canyon.width, canyon.on_road, canyon.steep, float(numbers.steepest), canyon.near_sea,
			float(numbers.sea_room_m), "side by side" if canyon.side_by_side else "NOT side by side", roadbound.on_road],
	}


## One wreck can't hide a wave: a wave set up in its line on level open
## ground, an enemy tank's crew watching it from WATCH_FROM_M straight ahead
## of its middle. The tank nearest the middle of its line is wrecked, and once
## its smoke has thickened the crew still has in sight every vehicle it saw
## before but at most one. Control: the same wave set up in file on its road,
## its lead tank wrecked, the smoke hides most of what lies behind it, caught.
func test_one_wreck_cannot_hide_a_wave() -> Dictionary:
	var line: Dictionary = _wreck_in(true)
	var file: Dictionary = _wreck_in(false)
	var passed: bool = line.before >= 2 and line.before - line.after <= 1 \
		and file.before >= 2 and file.before - file.after > file.before / 2
	return {
		"name": "One wreck can't hide a wave",
		"passed": passed,
		"detail": "a wave set up in its line on level open ground, an enemy tank's crew %.0f m in front of its middle: the crew had %d of the wave's other vehicles in sight before the tank nearest the middle of the line went up, and %d of them %.0f s after, its smoke at full; control: the same wave set up in file on its road, its lead tank gone up, %d in sight before and %d after, caught" % [
			WATCH_FROM_M, line.before, line.after, SMOKE_FULL_S, file.before, file.after],
	}


## A wave set up on level open ground facing north, in its line (or in file
## on its road, MARCH_GAP_M apart), an enemy tank watching it from
## WATCH_FROM_M in front: after SETTLE_S, the wave's tank nearest the middle
## of its line (or its lead) is wrecked. Returns {"before": how many of the
## wave's other vehicles the enemy crew had in sight on its last look before
## the wreck, "after": how many of them it has in sight on its last look
## SMOKE_FULL_S after}.
static func _wreck_in(in_line: bool) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(OPEN_GROUND_M)
	var numbers: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var kinds: Array = numbers.wave
	var places: Array = Column.line_places(kinds, numbers, OPEN_ROOM_M, OPEN_ROOM_M)
	var trucks: int = 0
	for i in kinds.size():
		var role: int = Column.ROLES[kinds[i]]
		var x: float = 0.0
		var z: float = i * MARCH_GAP_M
		if in_line:
			if places[i] != null:
				x = places[i][0]
				z = places[i][1]
			elif role == Column.Role.SCOUT:
				x = -SCOUT_OUT_M if i % 2 == 0 else SCOUT_OUT_M
				z = 0.0
			else:
				z = CONVOY_BACK_M + trucks * CONVOY_GAP_M
				trucks += 1
		world.add_vehicle(kinds[i], x, z, 0.0, 0)
	var column: RefCounted = Column.new()
	column.form(world.vehicles.duplicate(), [[0.0, ROAD_BACK_M], [0.0, 0.0]], numbers)
	column._world = world
	column.set_up_in_place()
	var watcher: int = world.add_vehicle("tank", 0.0, -WATCH_FROM_M, PI, 1)
	var crew: RefCounted = Sight.new().configure("tank", DataFiles.load_json(SIGHTS_FILE))
	# The tank to go up: the one nearest the middle of the line, or the lead.
	var marked: int = -1
	for i in kinds.size():
		if Column.ROLES[kinds[i]] != Column.Role.TANK:
			continue
		if marked < 0 or (in_line and absf(world.vehicles[i].ground_x) < absf(world.vehicles[marked].ground_x)):
			marked = i
	var counted: Array = [0, 0]
	var wreck_tick: int = SETTLE_S * 120
	var drives: Array = []
	drives.resize(world.vehicles.size())
	for t in wreck_tick + SMOKE_FULL_S * 120:
		if t == wreck_tick:
			world.vehicles[marked].take_hit(1.0e9)
		crew.view = Sight.view_of(world)
		if crew.look(world, world.vehicles[watcher], 1):
			var seen: int = 0
			for i in kinds.size():
				var key: String = Sight.vehicle_key(i)
				if i != marked and crew.contacts.has(key) and crew.contacts[key].in_sight:
					seen += 1
			counted[0 if t < wreck_tick else 1] = seen
		var out: Array = column.control()
		for i in out.size():
			drives[i] = out[i]
		drives[watcher] = DriveInput.new()
		world.step([], drives)
	return {"before": counted[0], "after": counted[1]}
