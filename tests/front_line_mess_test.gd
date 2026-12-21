## Prototype missions, Front Line's mess (sim/world/craters.gd,
## sim/air/smoke.gd, sim/world/wrecks.gd and the road drivers): the craters
## bursts leave stay and slow whatever comes next; a burning wreck's smoke
## hides what's behind it from everyone until its fire is out; and wrecks
## stay in the way: nothing drives into one, and drivers on the march steer
## round one on their road. Measured from outside: how long vehicles take
## over a stretch of road, what crews have in sight, and where vehicles go.
extends RefCounted

const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const Column = preload("res://sim/pilots/column.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Craters = preload("res://sim/world/craters.gd")
const Smoke = preload("res://sim/air/smoke.gd")
const Wrecks = preload("res://sim/world/wrecks.gd")
const CraterlessCraters = preload("res://tests/controls/craterless_craters.gd")
const ClearSmoke = preload("res://tests/controls/clear_smoke.gd")
const GhostWrecks = preload("res://tests/controls/ghost_wrecks.gd")
const WreckBlindColumn = preload("res://tests/controls/wreck_blind_column.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_craters_slow_what_comes_next",
	"test_smoke_hides_what_is_behind_it",
	"test_wrecks_are_in_the_way",
	"test_drivers_steer_round_wrecks",
]

const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const WRECKS_FILE: String = "res://data/ground/wrecks.json"
const ROADS: Array[String] = ["plain_road", "coast_road", "canyon_road"]

## Craters: the stretch of the plain road shelled, m along it, with heavy
## bombs dropped on its line every BOMB_EVERY_M and tank shells every
## SHELL_EVERY_M, from DROP_M up, all burst before anything drives. Every
## kind of vehicle then drives it at up to CRATER_SPEED, from before it, and
## must take at least SLOWER more time over it than over it smooth.
const STRETCH_FROM_M: float = 600.0
const STRETCH_TO_M: float = 1400.0
const BOMB_EVERY_M: float = 100.0
const SHELL_EVERY_M: float = 20.0
const DROP_M: float = 200.0
const CRATER_SPEED: float = 20.0
const SLOWER: float = 0.05
const KINDS: Array[String] = ["tank", "anti_air_vehicle", "scout_car", "supply_truck"]

## Smoke: three tanks on open ground in a line, SPACING_M apart, the middle
## one wrecked by a heavy bomb at BOMB_AT_S; the crews at the ends must see it
## go up, lose each other within LOST_WITHIN_S of it, stay hidden from each
## other till its fire starts to die, and see each other again once it's out.
const SPACING_M: float = 300.0
const BOMB_AT_S: float = 5.0
const LOST_WITHIN_S: float = 5.0

## In the way: a tank driven flat out at a wreck turned across its way,
## RAM_M ahead on open ground, for RAM_S.
const RAM_M: float = 80.0
const RAM_S: float = 30.0

## Steering round: a column (the wave's first vehicles: a scout car, two
## tanks, the anti-air vehicle and a supply truck) formed bunched from
## FORM_AT_M along each road marches up it, past a wreck turned across it at
## WRECK_AT_M, to PAST_M beyond; each vehicle must get there no more than
## LOST_MOST_S later than on the clear road, none standing short of the wreck.
const COLUMN: Array[String] = ["scout_car", "tank", "tank", "anti_air_vehicle", "supply_truck"]
const FORM_AT_M: float = 400.0
const BUNCHED_M: float = 15.0
const WRECK_AT_M: float = 1200.0
const WRECK_TURN: float = 1.2
const PAST_M: float = 300.0
const LOST_MOST_S: float = 30.0
const MARCH_S: float = 400.0


## Craters slow whatever comes next: a stretch of the plain road shelled with
## heavy bombs and tank shells, every burst leaving its crater on the road,
## and every kind of vehicle then driving it at up to 72 km/h takes longer
## over it than over the same stretch smooth. Control: bursts that dig no
## craters leave the road as fast as before, and are caught.
func test_craters_slow_what_comes_next() -> Dictionary:
	var smooth: Dictionary = _over_stretch(CraterlessCraters, false)
	var shelled: Dictionary = _over_stretch(Craters, true)
	var control: Dictionary = _over_stretch(CraterlessCraters, true)
	var passed: bool = shelled.craters > 0 and control.craters == 0
	var caught: bool = false
	var lines: Array = []
	for kind in KINDS:
		var slower: float = shelled.times[kind] / smooth.times[kind] - 1.0
		var control_slower: float = control.times[kind] / smooth.times[kind] - 1.0
		passed = passed and slower >= SLOWER
		caught = caught or control_slower < SLOWER
		lines.append("the %s %.1f s against %.1f s smooth (%.0f%% slower, down to %.0f km/h in the craters)" % [
			kind.replace("_", " "), shelled.times[kind], smooth.times[kind], 100.0 * slower, 3.6 * shelled.slowest[kind]])
	return {
		"name": "Craters slow whatever comes next",
		"passed": passed and caught,
		"detail": "%d heavy bombs and %d tank shells on %.0f m of the plain road left %d craters on it; over it %s; control: bursts that dig no craters left %d, and the slowest kind was %.1f%% slower than smooth, caught" % [
			shelled.bombs, shelled.shells, STRETCH_TO_M - STRETCH_FROM_M, shelled.craters, "; ".join(lines),
			control.craters, 100.0 * _most_slower(control.times, smooth.times)],
	}


## A burning wreck's smoke hides what's behind it from everyone: three tanks
## on open ground in a line, the middle one wrecked by a heavy bomb; the
## crew it was an enemy to sees it go up, the crews at either end then lose
## each other in its smoke, and
## stay hidden from each other while it burns, till the smoke thins away as
## the fire dies; the air the jets' pilots and seekers look through is as
## thick. Control: smoke anyone can see through hides nothing, and is caught.
func test_smoke_hides_what_is_behind_it() -> Dictionary:
	var burning: Dictionary = _smoke_between(Smoke)
	var clear: Dictionary = _smoke_between(ClearSmoke)
	var numbers: Dictionary = DataFiles.load_json(WRECKS_FILE)
	var burn_s: float = float(numbers.burn_s)
	var fade_s: float = float(numbers.fade_s)
	var passed: bool = burning.wrecked_s > 0.0 and burning.went_up
	for end in 2:
		passed = passed and burning.lost_s[end] >= 0.0 and burning.lost_s[end] <= LOST_WITHIN_S \
			and burning.seen_while_thick[end] == 0 and burning.back_s[end] > burn_s - fade_s \
			and burning.back_s[end] <= burn_s
	var caught: bool = clear.lost_s[0] < 0.0 and clear.lost_s[1] < 0.0
	return {
		"name": "Smoke hides what's behind it",
		"passed": passed and caught,
		"detail": "tanks %.0f m apart on open ground, the middle one wrecked by a heavy bomb at %.1f s: the crew it was an enemy to saw it go up (%s), and the end crews lost each other %.1f s and %.1f s after in its smoke (the line between them keeping %.4f of its light at its thickest; the wind's sight, as the jets' pilots and seekers look, %.4f), saw each other on none of their looks while it burnt at full, and again %.0f s and %.0f s after, as it died out (%.0f s fire, its last %.0f s dying); control: smoke anyone can see through hid nothing (%s lost sight), caught" % [
			SPACING_M, burning.wrecked_s, "yes" if burning.went_up else "no", burning.lost_s[0], burning.lost_s[1], burning.thickest, burning.wind_thickest, burning.back_s[0],
			burning.back_s[1], burn_s, fade_s, "neither crew" if caught else "a crew"],
	}


## Wrecks are in the way: a tank driven flat out at a wreck turned across its
## way on open ground stops dead against it, creeping up no more than the
## last of the gap and never into it, and stands there however it pushes. Control: wrecks a vehicle drives straight through let it
## through, and are caught.
func test_wrecks_are_in_the_way() -> Dictionary:
	var real: Dictionary = _ram(Wrecks)
	var ghost: Dictionary = _ram(GhostWrecks)
	var passed: bool = not real.overlapped and not real.passed and real.stopped_s > 0.0 and real.gap < 0.5 \
		and real.closed <= real.gap + 0.001 and real.stood_s >= RAM_S - real.stopped_s - 1.0 and real.standing
	var caught: bool = ghost.overlapped and ghost.passed
	return {
		"name": "Wrecks are in the way",
		"passed": passed and caught,
		"detail": "a tank driven flat out at a wreck %.0f m ahead, turned across its way, met it at %.1f m/s %.1f s in and stopped dead %.1f cm short of it, crept up the last %.1f cm and never into it, and stood against it %.1f s of the remaining %.1f s pushing; control: wrecks it could drive through let it through (%s), caught" % [
			RAM_M, real.met_speed, real.stopped_s, 100.0 * real.gap, 100.0 * real.closed, real.stood_s,
			RAM_S - real.stopped_s, "into it and out the far side" if caught else "not through"],
	}


## Drivers steer round wrecks: on each of the three roads, a column marching
## up it meets a wreck turned across it, and every vehicle steers round it,
## out to whichever side has dry open ground, never standing short of it and
## getting past it hardly later than on the clear road. Control: a column
## whose drivers never see the wrecks on their way is stopped at it, and is
## caught.
func test_drivers_steer_round_wrecks() -> Dictionary:
	var passed: bool = true
	var lines: Array = []
	for road in ROADS:
		var clear: Dictionary = _march_past(Column, road, false)
		var wrecked: Dictionary = _march_past(Column, road, true)
		var late: float = -INF
		for i in COLUMN.size():
			late = maxf(late, wrecked.past_s[i] - clear.past_s[i])
		passed = passed and wrecked.all_past and clear.all_past and late <= LOST_MOST_S and wrecked.stood_s == 0.0 \
			and wrecked.touched == 0
		lines.append("on the %s every vehicle got %.0f m past it, at most %.1f s later than on the clear road, swerving up to %.1f m to the %s, coming no nearer it than %.1f m and never standing short of it" % [
			road.replace("_", " "), PAST_M, late, wrecked.swerve, "left" if wrecked.swerve_side < 0.0 else "right",
			wrecked.nearest, ])
	var blind: Dictionary = _march_past(WreckBlindColumn, "plain_road", true)
	var caught: bool = not blind.all_past and blind.stood_s > 60.0
	return {
		"name": "Drivers steer round wrecks",
		"passed": passed and caught,
		"detail": "a column of %s marching at 35 km/h meets a tank wreck across its road: %s; control: drivers blind to wrecks stood short of it %.0f s and %d of %d vehicles never got past, caught" % [
			", ".join(COLUMN).replace("_", " "), "; ".join(lines), blind.stood_s, blind.not_past, COLUMN.size()],
	}


## The kinds' times over the plain road's stretch, after it was shelled (or
## not) under these craters' rules: {"times", "slowest" (kind -> s, m/s),
## "craters" on the stretch, "bombs", "shells"}.
static func _over_stretch(craters: GDScript, shelled: bool) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	world.structures.craters = craters.new()
	var line: Array = RoadDriver.line_of(DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads.plain_road.points)
	var road: RefCounted = _road_of(line)
	var out: Dictionary = {"times": {}, "slowest": {}, "craters": 0, "bombs": 0, "shells": 0}
	if shelled:
		var heavy: int = world.bomb_type_index("heavy_bomb")
		var shell: int = world.shell_type_index("tank_shell")
		for every in [[BOMB_EVERY_M, heavy, 50.0], [SHELL_EVERY_M, shell, 300.0]]:
			var d: float = STRETCH_FROM_M + float(every[0]) * 0.5
			while d < STRETCH_TO_M:
				var p: Vector2 = road.point_at(d)
				world.drop_bomb(every[1], -1, Vector3(p.x, world.terrain.height_at(p.x, p.y) + DROP_M, p.y),
					Vector3(0.0, -float(every[2]), 0.0))
				out["bombs" if every[1] == heavy else "shells"] += 1
				d += float(every[0])
		for t in 10 * SimConstants.TICK_RATE:
			world.step([], [])
	var craters_on: Dictionary = {}
	for c in world.structures.craters.count():
		var disc: Array = world.structures.craters.disc(c)
		var at: Vector3 = road._against_route(Vector2(disc[0], disc[1]), STRETCH_FROM_M, STRETCH_TO_M)
		if at.z <= disc[2]:
			craters_on[c] = true
	out.craters = craters_on.size()
	var drivers: Array = []
	var ks: Array = []
	for n in KINDS.size():
		var start: float = STRETCH_FROM_M - 150.0 - n * 120.0
		var p: Vector2 = road.point_at(start)
		var k: int = world.add_vehicle(KINDS[n], p.x, p.y, road.heading_at(start), 0)
		var driver: RefCounted = RoadDriver.new()
		driver.follow_line(line, world.vehicles[k])
		driver.speed = CRATER_SPEED
		drivers.append(driver)
		ks.append(k)
		out.slowest[KINDS[n]] = INF
	var entered: Array = [-1, -1, -1, -1]
	var left: Array = [-1, -1, -1, -1]
	for t in 240 * SimConstants.TICK_RATE:
		var drives: Array = []
		drives.resize(world.vehicles.size())
		for n in KINDS.size():
			drives[ks[n]] = drivers[n].control(world.vehicles[ks[n]])
		world.step([], drives)
		var done: bool = true
		for n in KINDS.size():
			var along: float = drivers[n].along
			if along >= STRETCH_FROM_M and entered[n] < 0:
				entered[n] = t
			if along >= STRETCH_TO_M and left[n] < 0:
				left[n] = t
			if entered[n] >= 0 and left[n] < 0:
				out.slowest[KINDS[n]] = minf(out.slowest[KINDS[n]], world.vehicles[ks[n]].speed)
			done = done and left[n] >= 0
		if done:
			break
	for n in KINDS.size():
		out.times[KINDS[n]] = float(left[n] - entered[n]) / SimConstants.TICK_RATE if left[n] >= 0 else INF
	return out


## The most slower any kind was than smooth, as a share.
static func _most_slower(times: Dictionary, smooth: Dictionary) -> float:
	var most: float = -INF
	for kind in times:
		most = maxf(most, times[kind] / smooth[kind] - 1.0)
	return most


## A route's driver set on a line, to measure along it.
static func _road_of(line: Array) -> RefCounted:
	var road: RefCounted = RoadDriver.new()
	road.route = line[0]
	road._along = line[1]
	return road


## A straight run of open ground, at least `length` m, nearly level and with
## nothing but air between its ends at a crew's height: [start, way (a unit
## Vector2), heading], from a seed.
static func _open_ground(world: RefCounted, length: float, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for attempt in 20000:
		var p := Vector2(rng.randf_range(-9000.0, 9000.0), rng.randf_range(-8000.0, 8000.0))
		var heading: float = rng.randf_range(-PI, PI)
		var way := Vector2(sin(heading), -cos(heading))
		var h0: float = world.terrain.height_at(p.x, p.y)
		var open: bool = true
		for n in int(length / 10.0) + 1:
			var q: Vector2 = p + way * (n * 10.0)
			if world.structures.surface_at(q.x, q.y, world.terrain)[1] != "ground" \
					or absf(world.terrain.height_at(q.x, q.y) - h0) > 3.0:
				open = false
				break
		if not open:
			continue
		var end: Vector2 = p + way * length
		if world.terrain.first_hit(Vector3(p.x, h0 + 2.5, p.y),
				Vector3(end.x, world.terrain.height_at(end.x, end.y) + 1.0, end.y)) >= 0.0:
			continue
		return [p, way, heading]
	return []


## Three tanks in a line on open ground, a heavy bomb wrecking the middle
## one, the end crews watching, with this smoke: {"wrecked_s", "went_up"
## (the near crew, its enemy, saw it go up before the smoke could hide
## anything), "lost_s" (when each lost the other after it, s, or
## -1), "seen_while_thick" (each one's looks seeing the other while the fire
## burnt at full), "back_s" (when each saw the other again after it, s),
## "thickest" (the least light the line between their eyes kept), and
## "wind_thickest" (the same through the wind's sight)}.
static func _smoke_between(smoke: GDScript) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	world.wind.smoke = smoke.new()
	world.jet_sides = []
	var ground: Array = _open_ground(world, 2.0 * SPACING_M, 91)
	var ks: Array = []
	for n in 3:
		var p: Vector2 = ground[0] + ground[1] * (n * SPACING_M)
		ks.append(world.add_vehicle("tank", p.x, p.y, ground[2], 0 if n == 0 else 1))
	var numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var crews: Array = [Sight.new().configure("tank", numbers), Sight.new().configure("tank", numbers)]
	var ends: Array = [ks[0], ks[2]]
	var sides: Array = [0, 1]
	var others: Array = [Sight.vehicle_key(ks[2]), Sight.vehicle_key(ks[0])]
	var fire: Dictionary = DataFiles.load_json(WRECKS_FILE)
	var full_until: float = float(fire.burn_s) - float(fire.fade_s)
	var heavy: int = world.bomb_type_index("heavy_bomb")
	var middle: RefCounted = world.vehicles[ks[1]]
	var out: Dictionary = {"wrecked_s": -1.0, "went_up": false, "lost_s": [-1.0, -1.0],
		"seen_while_thick": [0, 0], "back_s": [-1.0, -1.0], "thickest": 1.0, "wind_thickest": 1.0}
	var wrecked_at: int = -1
	var dropped: bool = false
	var knew_middle: bool = false
	var middle_key: String = Sight.vehicle_key(ks[1])
	var ticks: int = int((float(fire.burn_s) + 60.0 + BOMB_AT_S + 10.0) * SimConstants.TICK_RATE)
	for t in ticks:
		if not dropped and t >= int((BOMB_AT_S - 3.0) * SimConstants.TICK_RATE):
			dropped = true
			var above: Vector3 = middle.position + Vector3(0.0, DROP_M, 0.0)
			world.drop_bomb(heavy, -1, above, Vector3(0.0, -50.0, 0.0))
		for e in 2:
			crews[e].view = Sight.view_of(world)
			if not crews[e].look(world, world.vehicles[ends[e]], sides[e]):
				continue
			if wrecked_at < 0:
				knew_middle = knew_middle or (e == 0 and crews[e].contacts.has(middle_key))
				continue
			var seen: bool = crews[e].contacts.has(others[e]) and crews[e].contacts[others[e]].in_sight
			var since_s: float = float(t - wrecked_at) / SimConstants.TICK_RATE
			if not seen and out.lost_s[e] < 0.0:
				out.lost_s[e] = since_s
			if seen and out.lost_s[e] >= 0.0 and since_s < full_until:
				out.seen_while_thick[e] += 1
			if seen and out.lost_s[e] >= 0.0 and since_s >= full_until and out.back_s[e] < 0.0:
				out.back_s[e] = since_s
			if e == 0 and knew_middle and out.lost_s[e] < 0.0 and not crews[e].contacts.has(middle_key):
				out.went_up = true
		if wrecked_at >= 0:
			var a: Vector3 = Sight.eyes_of(world.vehicles[ends[0]])
			var b: Vector3 = Sight.eyes_of(world.vehicles[ends[1]])
			out.thickest = minf(out.thickest, world.sight_through(a, b, world.tick))
			out.wind_thickest = minf(out.wind_thickest, world.wind.sight(a, b, world.tick))
		world.step([], [])
		if wrecked_at < 0 and middle.wrecked:
			wrecked_at = t + 1
			out.wrecked_s = float(wrecked_at) / SimConstants.TICK_RATE
	return out


## A tank driven flat out at a wreck turned across its way on open ground,
## with these wrecks: {"overlapped" (its box ever in the wreck's), "passed"
## (its middle beyond the wreck's), "met_speed" (m/s when it stopped),
## "stopped_s" (when, s), "stood_s" (how long it stood after), "gap" (m
## between it and the wreck where it stopped, along its way), "closed" (how
## far it crept on after, m), "standing" (still at the end)}.
static func _ram(wrecks: GDScript) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	world.structures.wrecks = wrecks.new()
	world.jet_sides = []
	var ground: Array = _open_ground(world, RAM_M + 40.0, 93)
	var at: Vector2 = ground[0] + ground[1] * RAM_M
	var wreck: int = world.add_vehicle("tank", at.x, at.y, ground[2] + PI * 0.5, 1)
	world.vehicles[wreck].take_hit(1.0e9)
	var tank: int = world.add_vehicle("tank", ground[0].x, ground[0].y, ground[2], 0)
	var w: RefCounted = world.vehicles[wreck]
	var reference: RefCounted = Wrecks.new()
	reference.add(w.ground_x, w.ground_z, w.heading, w.half.x, w.half.z)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	drives[tank] = DriveInput.new()
	drives[tank].throttle = 1.0
	var out: Dictionary = {"overlapped": false, "passed": false, "met_speed": 0.0, "stopped_s": -1.0, "stood_s": 0.0,
		"gap": INF, "closed": 0.0, "standing": false}
	var stopped_ahead: float = 0.0
	var last_speed: float = 0.0
	for t in int(RAM_S * SimConstants.TICK_RATE):
		world.step([], drives)
		var v: RefCounted = world.vehicles[tank]
		if reference.overlaps(0, v.ground_x, v.ground_z, sin(v.heading), cos(v.heading), v.half.x, v.half.z):
			out.overlapped = true
		var ahead: float = (Vector2(v.ground_x, v.ground_z) - ground[0]).dot(ground[1])
		if ahead > RAM_M:
			out.passed = true
		if v.speed == 0.0 and last_speed > 1.0 and out.stopped_s < 0.0:
			out.stopped_s = float(t + 1) / SimConstants.TICK_RATE
			out.met_speed = last_speed
			# The gap along its way: from its front to the wreck's nearest
			# side, the wreck turned square across the way.
			out.gap = RAM_M - w.half.x - ahead - v.half.z
			stopped_ahead = ahead
		if out.stopped_s >= 0.0:
			out.closed = ahead - stopped_ahead
			if v.speed == 0.0:
				out.stood_s += 1.0 / SimConstants.TICK_RATE
		last_speed = v.speed
		out.standing = v.speed == 0.0
	return out


## A column marching up a road, with a tank wreck turned across it at
## WRECK_AT_M or none: {"past_s" (each vehicle's time to PAST_M beyond it),
## "all_past", "not_past", "stood_s" (the longest any stood still in the
## last 60 m short of it), "touched" (ticks any's box touched it), "nearest" (the least any
## middle came to its middle, m), "swerve" (the farthest any swerved), and
## "swerve_side"}.
static func _march_past(script: GDScript, road_name: String, wrecked: bool) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	world.jet_sides = []
	var numbers: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var points: Array = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads[road_name].points
	var road: RefCounted = _road_of(RoadDriver.line_of(points))
	for i in COLUMN.size():
		var d: float = FORM_AT_M - i * BUNCHED_M
		var p: Vector2 = road.point_at(d)
		world.add_vehicle(COLUMN[i], p.x, p.y, road.heading_at(d), 0)
	var column: RefCounted = script.new()
	column.form(world.vehicles.slice(0, COLUMN.size()), points, numbers)
	var reference: RefCounted = Wrecks.new()
	var wreck_at: Vector2 = road.point_at(WRECK_AT_M)
	if wrecked:
		var k: int = world.add_vehicle("tank", wreck_at.x, wreck_at.y, road.heading_at(WRECK_AT_M) + WRECK_TURN, 1)
		world.vehicles[k].take_hit(1.0e9)
		var w: RefCounted = world.vehicles[k]
		reference.add(w.ground_x, w.ground_z, w.heading, w.half.x, w.half.z)
	var out: Dictionary = {"past_s": [], "all_past": false, "not_past": 0, "stood_s": 0.0, "touched": 0,
		"nearest": INF, "swerve": 0.0, "swerve_side": 0.0}
	var past: Array = []
	past.resize(COLUMN.size())
	past.fill(-1)
	var standing: Array = []
	standing.resize(COLUMN.size())
	standing.fill(0)
	for t in int(MARCH_S * SimConstants.TICK_RATE):
		column.look(world)
		var drives: Array = column.control()
		drives.resize(world.vehicles.size())
		world.step([], drives)
		var all_past: bool = true
		for i in COLUMN.size():
			var v: RefCounted = world.vehicles[i]
			var along: float = column.drivers[i].along
			if along >= WRECK_AT_M + PAST_M and past[i] < 0:
				past[i] = t + 1
			all_past = all_past and past[i] >= 0
			if not wrecked:
				continue
			var swerve: float = column.drivers[i].swerve
			if absf(swerve) > absf(out.swerve):
				out.swerve = swerve
				out.swerve_side = signf(swerve)
			out.nearest = minf(out.nearest, Vector2(v.ground_x, v.ground_z).distance_to(wreck_at))
			if reference.overlaps(0, v.ground_x, v.ground_z, sin(v.heading), cos(v.heading), v.half.x + 0.05,
					v.half.z + 0.05):
				out.touched += 1
			if along < WRECK_AT_M and along > WRECK_AT_M - 60.0 and v.speed < 0.1:
				standing[i] += 1
				out.stood_s = maxf(out.stood_s, float(standing[i]) / SimConstants.TICK_RATE)
			else:
				standing[i] = 0
		if all_past:
			out.all_past = true
			break
	out.swerve = absf(out.swerve)
	for i in COLUMN.size():
		out.past_s.append(float(past[i]) / SimConstants.TICK_RATE if past[i] >= 0 else INF)
		if past[i] < 0:
			out.not_past += 1
	return out
