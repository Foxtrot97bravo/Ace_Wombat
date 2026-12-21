## Prototype missions, Front Line's columns: vehicles driven by road drivers
## (sim/pilots/road_driver.gd), through the same controls a player uses,
## keep to the Front Line roads at their speed, slowing for bends; and a
## wave marches as a column (sim/pilots/column.gd): scouts out front,
## the tanks with their anti-air vehicle in the main body, the convoy behind,
## the tanks bounding in pairs near contact, and feeling their way once the
## scouts are lost.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Column = preload("res://sim/pilots/column.gd")
const UnformedColumn = preload("res://tests/controls/unformed_column.gd")
const UnboundingColumn = preload("res://tests/controls/unbounding_column.gd")
const ScoutBlindColumn = preload("res://tests/controls/scout_blind_column.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_drivers_keep_to_the_roads",
	"test_columns_march_in_order",
	"test_tanks_bound_near_contact",
	"test_without_scouts_the_tanks_feel_their_way",
]

const COLUMNS_FILE: String = "res://data/ground/columns.json"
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
## Bounding: the contact is reported this far ahead of the lead tank, and the
## bounding watched this long, from this long after the report.
const CONTACT_AHEAD_M: float = 1400.0
const BOUND_SECONDS: int = 240
const SETTLE_SECONDS: int = 15
## A tank counts as moving above this speed, m/s; a bound and a closing up
## must land within this of theirs, m.
const MOVING: float = 0.3
const BOUND_AGREE_M: float = 3.0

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


## Watches tank pairs bound for a while after `from_tick`: returns
## {"together": ticks both tanks of a pair moved at once, "bounds": distances
## of finished bounds, "closes": gaps at finished closings up, "max_speed":
## the main body's top speed, m/s}. Call `watch` from _march.
static func _pair_watch(column: RefCounted, from_tick: int) -> Array:
	var seen: Dictionary = {"together": 0, "bounds": [], "lead_bounds": [], "short_wrong": 0, "closes": [], "max_speed": 0.0,
		"moving": {}, "started": {}}
	var watch := func(tick: int) -> void:
		if tick < from_tick:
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
						var moved: float = column.drivers[which].along - seen.started[which]
						seen.bounds.append(moved)
						if p == 0:
							seen.lead_bounds.append(moved)
						elif absf(moved - float(column.numbers.bound_m)) > BOUND_AGREE_M and not _closed_up(column.drivers[which], front):
							# A short bound must end closed up behind the vehicle ahead.
							seen.short_wrong += 1
					else:
						seen.closes.append(_gap_between(column, which) if which == pair.front + 1 \
								else column.drivers[pair.front].along - column.drivers[which].along - front.half.z - rear.half.z)
				seen.moving[which] = moving
	return [seen, watch]


## Whether a driver's vehicle ended closed up behind the vehicle it follows:
## at its gap, to within BOUND_AGREE_M (a tank creeping behind one closing up
## slowly stops a little short of the driver's own 1 m).
static func _closed_up(driver: RefCounted, vehicle: RefCounted) -> bool:
	if driver.leader == null or driver.leader_driver == null:
		return false
	var room: float = driver.leader_driver.along - driver.along - (driver.leader.half.z + vehicle.half.z) - driver.gap
	return room <= BOUND_AGREE_M


## Tanks bound near contact: three minutes after the wave forms up, it's
## told the enemy is 1,400 m ahead of its lead tank, within the 1,500 m
## where its tanks start bounding. The scouts pull off the road and stop,
## and for four minutes the tanks bound in pairs: never both tanks of a pair
## moving at once; the lead pair's front tank moving up 150 m at a time, the
## other front tanks 150 m or less, stopping closed up behind the vehicle
## ahead; each rear tank closing up 40 m behind its partner. The anti-air
## vehicle stays among them and the convoy keeps back. Control: tanks that
## never bound are caught.
func test_tanks_bound_near_contact() -> Dictionary:
	var r: Dictionary = _bound_check(Column)
	var control: Dictionary = _bound_check(UnboundingColumn)
	return {
		"name": "Tanks bound near contact",
		"passed": r.ok and not control.ok,
		"detail": "told of the enemy 1,400 m ahead of its lead tank, the wave's scouts pulled off %.0f and %.0f m from the road and stopped, and for %d s its tanks bounded in pairs: %d ticks with both tanks of a pair moving; the lead pair's %d bounds %.1f to %.1f m (150), the other pair's %d %.1f to %.1f m, ending closed up behind the anti-air vehicle when short; %d closings up to %.1f to %.1f m behind (40); the anti-air vehicle stayed within %.0f m of a tank and the convoy kept at least %.0f m back (300); control: tanks that never bound moved together for %d ticks and were caught" % [
			r.scout_off[0], r.scout_off[1], BOUND_SECONDS, r.together, r.lead_bounds.size(), r.lead_bounds.min(),
			r.lead_bounds.max(), r.bounds.size() - r.lead_bounds.size(), _least_other(r), _most_other(r),
			r.closes.size(), r.closes.min() if not r.closes.is_empty() else 0.0, r.closes.max() if not r.closes.is_empty() else 0.0,
			r.anti_air_reach, r.convoy_back, control.together],
	}


## One bounding run, from a column script. Returns {"together", "bounds",
## "closes", "scout_off": each scout's distance off the road at the end,
## "anti_air_reach": the farthest the anti-air vehicle got from a tank,
## "convoy_back": the nearest the convoy came to the main body, "ok"}.
static func _bound_check(script: GDScript) -> Dictionary:
	var made: Array = _wave(script)
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	_march(world, column, FORM_SECONDS * 120, func(tick: int) -> void: pass)
	var lead: int = column._first_alive(Column.Role.TANK)
	column.report_contact(column.drivers[lead].along + CONTACT_AHEAD_M)
	var watching: Array = _pair_watch(column, SETTLE_SECONDS * 120)
	var seen: Dictionary = watching[0]
	var anti_air: int = column._first_alive(Column.Role.ANTI_AIR)
	var first_truck: int = column._first_alive(Column.Role.TRUCK)
	var extra: Dictionary = {"anti_air_reach": 0.0, "convoy_back": INF}
	var watch := func(tick: int) -> void:
		watching[1].call(tick)
		var nearest: float = INF
		var last_body: float = INF
		for p in column.pairs:
			for which in [p.front, p.rear]:
				nearest = minf(nearest, absf(column.drivers[which].along - column.drivers[anti_air].along))
				last_body = minf(last_body, column.drivers[which].along)
		last_body = minf(last_body, column.drivers[anti_air].along)
		extra.anti_air_reach = maxf(extra.anti_air_reach, nearest)
		extra.convoy_back = minf(extra.convoy_back, last_body - column.drivers[first_truck].along)
	_march(world, column, BOUND_SECONDS * 120, watch)
	var scout_off: Array = []
	for i in column.vehicles.size():
		if column.roles[i] == Column.Role.SCOUT:
			var line := RoadDriver.new()
			line.follow(column.route, column.vehicles[i])
			scout_off.append(line.point_at(line.along).distance_to(Vector2(column.vehicles[i].ground_x, column.vehicles[i].ground_z)))
	var out: Dictionary = {"together": seen.together, "bounds": seen.bounds, "lead_bounds": seen.lead_bounds, "closes": seen.closes,
		"scout_off": scout_off,
		"anti_air_reach": extra.anti_air_reach, "convoy_back": extra.convoy_back}
	var bound: float = float(column.numbers.bound_m)
	var gap: float = float(column.numbers.body_gap_m)
	var ok: bool = seen.together == 0 and seen.bounds.size() >= 2 * column.pairs.size() and seen.closes.size() >= column.pairs.size()
	ok = ok and seen.short_wrong == 0 and seen.lead_bounds.size() >= 2
	for b in seen.lead_bounds:
		ok = ok and absf(b - bound) <= BOUND_AGREE_M
	for b in seen.bounds:
		ok = ok and b <= bound + BOUND_AGREE_M
	for c in seen.closes:
		ok = ok and absf(c - gap) <= BOUND_AGREE_M
	for off in scout_off:
		ok = ok and off >= float(column.numbers.pull_off_m) - 2.0
	ok = ok and extra.anti_air_reach <= 2.0 * bound and extra.convoy_back >= float(column.numbers.convoy_back_m) - 30.0
	out["ok"] = ok
	return out


## Without scouts the tanks feel their way: three minutes after the wave
## forms up, both its scouts are knocked out. For four minutes, from ten
## seconds after, the main body never goes faster than its 15 km/h feeling
## speed (and the 15% more a vehicle may add to close up on the one ahead),
## and its tanks bound in pairs as they go. Control: a column that never
## notices its scouts are gone marches on at full speed and is caught.
func test_without_scouts_the_tanks_feel_their_way() -> Dictionary:
	var r: Dictionary = _feel_check(Column)
	var control: Dictionary = _feel_check(ScoutBlindColumn)
	return {
		"name": "Without scouts the tanks feel their way",
		"passed": r.ok and not control.ok,
		"detail": "with both scouts knocked out, the main body went no faster than %.1f km/h (feeling its way at %.0f, and up to 15%% more to close up) and its tanks bounded in pairs, %d bounds and %d closings up, %d ticks with both tanks of a pair moving; control: a column that never noticed marched on at up to %.1f km/h and was caught" % [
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
	var watching: Array = _pair_watch(column, 10 * 120)
	_march(world, column, 240 * 120, watching[1])
	var seen: Dictionary = watching[0]
	var feeling: float = float(column.numbers.feeling_kmh) / 3.6
	return {"max_speed": seen.max_speed, "bounds": seen.bounds.size(), "closes": seen.closes.size(), "together": seen.together,
		"ok": seen.max_speed <= feeling * (1.0 + RoadDriver.CATCH_UP_SHARE) + 0.3 and seen.together == 0
				and seen.bounds.size() >= 2 * column.pairs.size()}


## The shortest and longest bound of the pairs behind the lead pair.
static func _least_other(r: Dictionary) -> float:
	var others: Array = _others(r)
	return others.min() if not others.is_empty() else 0.0


static func _most_other(r: Dictionary) -> float:
	var others: Array = _others(r)
	return others.max() if not others.is_empty() else 0.0


static func _others(r: Dictionary) -> Array:
	var others: Array = r.bounds.duplicate()
	for b in r.lead_bounds:
		others.erase(b)
	return others
