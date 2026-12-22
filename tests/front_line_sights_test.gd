## Prototype missions, Front Line's sights (sim/pilots/sight.gd): ground
## crews see an enemy only when the line from their eyes to it is clear of
## terrain, cloud and smoke, and within their eyes' reach for something that
## size; they spot it only after a reaction time of having it in sight, and
## remember where they last saw it; and a column knows only what its crews
## have spotted, by an audit of its code and by marching it at enemies it
## can and can't see.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Stage1Test = preload("res://tests/stage1_air_and_terrain_test.gd")
const ColumnsTest = preload("res://tests/front_line_columns_test.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const Column = preload("res://sim/pilots/column.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const TerrainBlindSight = preload("res://tests/controls/terrain_blind_sight.gd")
const FarSightedSight = preload("res://tests/controls/far_sighted_sight.gd")
const CloudBlindSight = preload("res://tests/controls/cloud_blind_sight.gd")
const InstantSight = preload("res://tests/controls/instant_sight.gd")
const ClairvoyantSight = preload("res://tests/controls/clairvoyant_sight.gd")
const ClairvoyantColumn = preload("res://tests/controls/clairvoyant_column.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_crews_see_only_what_is_in_sight",
	"test_crews_spot_after_a_reaction_time_and_remember",
	"test_columns_know_only_what_their_crews_see",
]

const SIGHTS_FILE: String = "res://data/ground/sights.json"
## The slow sight check's sample spacing, m.
const SLOW_SPACING: float = 4.0
const KINDS: Array[String] = ["tank", "anti_air_vehicle", "scout_car", "supply_truck"]
const SEED: int = 16001
## Static sight checks across the map.
const PLACEMENTS: int = 1500
## Reaction checks: targets driving out from behind cover, at this speed.
const EMERGING: int = 30
const EMERGE_SPEED: float = 20.0
## Column encounters, each followed for at most this long.
const ENCOUNTERS: int = 12
const ENCOUNTER_SECONDS: int = 150


static func _numbers() -> Dictionary:
	return DataFiles.load_json(SIGHTS_FILE)


## A random spot on the Front Line map's land, well inside its edges.
static func _land(rng: RandomNumberGenerator, world: RefCounted) -> Vector2:
	while true:
		var p := Vector2(rng.randf_range(-14000.0, 17000.0), rng.randf_range(-11000.0, 11000.0))
		if world.structures.surface_at(p.x, p.y, world.terrain)[1] != "sea":
			return p
	return Vector2.ZERO


## The slow check of one sight: distance within the eyes' reach for the
## target's length and the weather's visibility, the line clear of the ground
## by Stage 1's point-by-point check, and enough light through the weather.
## Returns 0 not seen, 1 seen, 2 a graze within 1 mm (either answer right).
static func _slow_seen(world: RefCounted, observer: RefCounted, target: RefCounted, numbers: Dictionary, rate: float,
		stage1: RefCounted) -> int:
	var eyes: Vector3 = Sight.eyes_of(observer)
	var at: Vector3 = target.centre()
	var reach: float = 5000.0 * (2.0 * target.half.z) / 10.0 * float(numbers.optics.get(observer.id, 1.0))
	if eyes.distance_to(at) > minf(reach, world.wind.visibility_at(eyes, world.tick)):
		return 0
	if world.wind.sight(eyes, at, world.tick) < 0.5:
		return 0
	var ground: int = _slow_line(world.terrain, eyes, at, rate, stage1)
	return 0 if ground == 1 else (2 if ground == 2 else 1)


## Stage 1's point-by-point sight check (0 clear, 1 blocked, 2 a graze within
## 1 mm), sampling every SLOW_SPACING m: between samples it splits wherever
## the ground could reach the line, so it's exact at any spacing.
static func _slow_line(terrain: RefCounted, a: Vector3, b: Vector3, rate: float, stage1: RefCounted) -> int:
	var length: float = a.distance_to(b)
	var steps: int = maxi(1, ceili(length / SLOW_SPACING))
	var prev_s: float = 0.0
	var prev_gap: float = a.y - terrain.height_at(a.x, a.z)
	if prev_gap <= 0.0:
		return 1
	var graze: bool = false
	for k in range(1, steps + 1):
		var s: float = length * k / steps
		var gap: float = stage1._gap(terrain, a, b, s / length)
		if gap <= 0.0:
			return 1
		var verdict: int = stage1._refine(terrain, a, b, length, rate, prev_s, prev_gap, s, gap)
		if verdict == 1:
			return 1
		if verdict == 2:
			graze = true
		prev_s = s
		prev_gap = gap
	return 2 if graze else 0


## Places pairs of vehicles across the Front Line map, and some under a fog
## bank on the plain, and checks what a sight script sees against the slow
## check. Returns {"checks", "wrong", "seen", "blocked_by_ground",
## "too_far", "fogged", "grazes"}.
static func _placements(script: GDScript) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	# A fog bank lying on the plain, 3 km across and 400 m deep.
	world.wind.configure_weather({"layers": [], "features": [
		{"type": "cloud_bank", "name": "fog", "centre_m": [3000.0, 300.0, -4000.0], "size_m": [3000.0, 400.0, 6000.0], "heading_deg": 0.0}]})
	var numbers: Dictionary = _numbers()
	var stage1: RefCounted = Stage1Test.new()
	var rate: float = 1.0 + stage1._steepest_slope(world.terrain)
	world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	world.add_vehicle("tank", 10.0, 10.0, 0.0, 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var out: Dictionary = {"checks": 0, "wrong": 0, "seen": 0, "blocked_by_ground": 0, "too_far": 0, "fogged": 0, "grazes": 0}
	var data: Dictionary = DataFiles.load_json("res://data/ground/vehicles.json")
	for n in PLACEMENTS:
		var observer_kind: String = KINDS[rng.randi_range(0, KINDS.size() - 1)]
		var target_kind: String = KINDS[rng.randi_range(0, KINDS.size() - 1)]
		var from: Vector2
		if n % 5 == 0:
			# Near the fog bank, either side of it or in it.
			from = Vector2(rng.randf_range(0.0, 6000.0), rng.randf_range(-7000.0, -1000.0))
		else:
			from = _land(rng, world)
		var toward: float = rng.randf_range(0.0, TAU)
		var distance: float = rng.randf_range(50.0, 9000.0)
		var to := from + Vector2(sin(toward), -cos(toward)) * distance
		if world.structures.surface_at(to.x, to.y, world.terrain)[1] == "sea" or absf(to.x) > 17500.0 or absf(to.y) > 11500.0:
			continue
		world.vehicles[0] = Vehicle.new().configure(observer_kind, data[observer_kind])
		world.vehicles[1] = Vehicle.new().configure(target_kind, data[target_kind])
		world.vehicles[0].place(world, from.x, from.y, rng.randf_range(-PI, PI))
		world.vehicles[1].place(world, to.x, to.y, rng.randf_range(-PI, PI))
		var sight: RefCounted = script.new().configure(observer_kind, numbers)
		world.tick = 0
		sight.look(world, world.vehicles[0], 0)
		var seen: bool = sight.contacts.has("vehicle 1") and sight.contacts["vehicle 1"].in_sight
		var slow: int = _slow_seen(world, world.vehicles[0], world.vehicles[1], numbers, rate, stage1)
		out.checks += 1
		if slow == 2:
			out.grazes += 1
		elif seen != (slow == 1):
			out.wrong += 1
		if slow == 1:
			out.seen += 1
		elif slow == 0:
			var eyes: Vector3 = Sight.eyes_of(world.vehicles[0])
			var at: Vector3 = world.vehicles[1].centre()
			if eyes.distance_to(at) > Sight.new().configure(observer_kind, numbers).reach(2.0 * world.vehicles[1].half.z):
				out.too_far += 1
			elif world.wind.sight(eyes, at, 0) < 0.5 or eyes.distance_to(at) > world.wind.visibility_at(eyes, 0):
				out.fogged += 1
			else:
				out.blocked_by_ground += 1
	return out


## Crews see only what is in sight: 1,500 pairs of vehicles of every kind
## placed across the Front Line map, 50 m to 9 km apart, some by a fog bank
## lying on the plain. Every sight's answer matched a slow check: the line
## from the crew's eyes to the target clear of the ground by Stage 1's
## point-by-point check, enough light through the fog, and the distance
## within their eyes' reach for something that long. Controls: sights that
## look through the ground, that see any distance, and that see through fog,
## are each caught.
func test_crews_see_only_what_is_in_sight() -> Dictionary:
	var r: Dictionary = _placements(Sight)
	var ground_blind: Dictionary = _placements(TerrainBlindSight)
	var far: Dictionary = _placements(FarSightedSight)
	var fog_blind: Dictionary = _placements(CloudBlindSight)
	return {
		"name": "Crews see only what is in sight",
		"passed": r.wrong == 0 and r.seen > 0 and r.blocked_by_ground > 0 and r.too_far > 0 and r.fogged > 0
				and ground_blind.wrong > 0 and far.wrong > 0 and fog_blind.wrong > 0,
		"detail": "%d pairs of vehicles 50 m to 9 km apart across the Front Line map, some by a fog bank on the plain: %d sights wrong against the slow check (%d seen, %d hidden by the ground, %d too far for the crew's eyes, %d fogged, %d grazes within 1 mm); controls: sights that look through the ground got %d wrong, that see any distance %d and that see through fog %d, and each was caught" % [
			r.checks, r.wrong, r.seen, r.blocked_by_ground, r.too_far, r.fogged, r.grazes, ground_blind.wrong, far.wrong,
			fog_blind.wrong],
	}


## A target drives out from behind a ridge toward a crew, then back behind
## it. Returns {"seen_tick": the first tick of the stretch the slow check had
## it in sight for when it was spotted (a glimpse cut short before the crew
## react doesn't count), "spotted_tick": the tick the sight first counted it
## spotted, "memory_ok": whether, out of sight again, the contact held where
## it was last seen}. The slow check runs at every look, and finds the first
## tick in sight by halving between looks.
static func _emerge(script: GDScript, index: int, rng: RandomNumberGenerator, world: RefCounted, stage1: RefCounted,
		rate: float, numbers: Dictionary) -> Dictionary:
	var observer: RefCounted = world.vehicles[0]
	var target: RefCounted = world.vehicles[1]
	# Find an observer and a line for the target that starts hidden and ends
	# in sight.
	var start: Vector2
	var finish: Vector2
	var placed: bool = false
	for attempt in 400:
		var from: Vector2 = _land(rng, world)
		observer.place(world, from.x, from.y, 0.0)
		var toward: float = rng.randf_range(0.0, TAU)
		var near: float = rng.randf_range(300.0, 1500.0)
		var a := from + Vector2(sin(toward), -cos(toward)) * (near + 300.0)
		var b := from + Vector2(sin(toward), -cos(toward)) * near
		if world.structures.surface_at(a.x, a.y, world.terrain)[1] == "sea" or world.structures.surface_at(b.x, b.y, world.terrain)[1] == "sea":
			continue
		target.place(world, a.x, a.y, 0.0)
		var hidden: bool = _slow_seen(world, observer, target, numbers, rate, stage1) == 0
		target.place(world, b.x, b.y, 0.0)
		var open: bool = _slow_seen(world, observer, target, numbers, rate, stage1) == 1
		if hidden and open:
			start = a
			finish = b
			placed = true
			break
	if not placed:
		return {}
	var sight: RefCounted = script.new().configure(observer.id, numbers)
	var out: Dictionary = {"seen_tick": -1, "spotted_tick": -1, "memory_ok": true}
	# 300 m in, at EMERGE_SPEED, then back out again.
	var ticks: int = int(300.0 / EMERGE_SPEED * 120.0)
	var put := func(tick: int) -> void:
		var share: float = float(tick) / ticks if tick < ticks else 2.0 - float(tick) / ticks
		var p: Vector2 = start.lerp(finish, share)
		target.place(world, p.x, p.y, 0.0)
	var last_seen_at := Vector3.ZERO
	var was_seen: bool = false
	var in_view: bool = false
	var tick: int = 0
	while tick < 2 * ticks:
		put.call(tick)
		world.tick = tick
		var slow: int = _slow_seen(world, observer, target, numbers, rate, stage1)
		if slow == 0 and out.spotted_tick < 0:
			in_view = false
		if slow == 1 and not in_view and out.spotted_tick < 0 and tick > 0:
			in_view = true
			# Halve back to the first tick in sight since the last look.
			var lo: int = tick - Sight.LOOK_TICKS
			var hi: int = tick
			while hi - lo > 1:
				var mid: int = (lo + hi) >> 1
				put.call(mid)
				if _slow_seen(world, observer, target, numbers, rate, stage1) == 1:
					hi = mid
				else:
					lo = mid
			out.seen_tick = hi
			put.call(tick)
		sight.look(world, observer, 0)
		var known: Dictionary = sight.contacts.get("vehicle 1", {})
		if slow == 1 or (slow == 2 and known.get("in_sight", false)):
			# In sight (or grazing the ground, where either answer is right and
			# the crew's counts).
			last_seen_at = target.centre()
		if out.spotted_tick < 0 and known.get("spotted", false):
			out.spotted_tick = tick
		if tick > ticks and slow == 0 and was_seen and not known.is_empty() and known.at.distance_to(last_seen_at) > 0.01:
			out.memory_ok = false
		was_seen = was_seen or slow == 1
		tick += Sight.LOOK_TICKS
	return out


## Runs the emerging targets with a sight script. Returns {"cases", "early",
## "late", "worst_wait", "forgot"}.
static func _emerging(script: GDScript) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	var numbers: Dictionary = _numbers()
	var stage1: RefCounted = Stage1Test.new()
	var rate: float = 1.0 + stage1._steepest_slope(world.terrain)
	world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	world.add_vehicle("tank", 10.0, 10.0, 0.0, 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	var reaction_ticks: int = int(ceil(float(numbers.reaction_s) * 120.0 - 1e-9))
	var out: Dictionary = {"cases": 0, "early": 0, "late": 0, "worst_wait": 0.0, "least_wait": INF, "forgot": 0}
	for n in EMERGING:
		var r: Dictionary = _emerge(script, n, rng, world, stage1, rate, numbers)
		if r.is_empty() or r.seen_tick < 0:
			continue
		out.cases += 1
		var wait: int = r.spotted_tick - r.seen_tick
		if r.spotted_tick < 0 or wait < reaction_ticks:
			out.early += 1
		elif wait > reaction_ticks + 2 * Sight.LOOK_TICKS:
			out.late += 1
		if r.spotted_tick >= 0:
			out.worst_wait = maxf(out.worst_wait, wait / 120.0)
			out.least_wait = minf(out.least_wait, wait / 120.0)
		if not r.memory_ok:
			out.forgot += 1
	return out


## Crews spot after a reaction time, and remember: 30 targets drive out from
## behind a ridge into a crew's sight at 20 m/s and back behind it. Every one is
## spotted no sooner than the crew's 0.35 s reaction time after the slow
## check first has it in sight, and within two looks after that; out of
## sight again, the crew remember it where they last saw it. Controls: a
## crew that spots the instant it sees, and one that keeps tracking a target
## through the ridge, are both caught.
func test_crews_spot_after_a_reaction_time_and_remember() -> Dictionary:
	var r: Dictionary = _emerging(Sight)
	var instant: Dictionary = _emerging(InstantSight)
	var clairvoyant: Dictionary = _emerging(ClairvoyantSight)
	return {
		"name": "Crews spot after a reaction time, and remember",
		"passed": r.cases >= EMERGING / 2 and r.early == 0 and r.late == 0 and r.forgot == 0 and instant.early > 0
				and clairvoyant.forgot > 0,
		"detail": "%d targets drove out from behind a ridge into a crew's sight and back: all spotted %.2f to %.2f s after the slow check first had them in sight (reaction %.2f s, and they look five times a second), %d too soon and %d too late, and remembered where last seen once out of sight again, %d not; controls: a crew spotting the instant it sees spotted %d too soon, and one tracking through the ridge lost the memory of %d, and both were caught" % [
			r.cases, r.least_wait, r.worst_wait, 0.35, r.early, r.late, r.forgot, instant.early, clairvoyant.forgot],
	}


## The audit: the column's and drivers' code reaches the world nowhere but
## through their crews' sights, its vehicles' and its squads' men's, and the
## ground (its terrain, what lies on it and the wrecks on the road): the
## column reads the ground beside the road to set up on, as a commander reads
## it off the map, and its drivers see the ground and the wrecks on their
## way. Returns the lines that break that rule.
const LOOKS: Array = ["func look(world: RefCounted)", "if sights[i].look(world, vehicles[i], side):",
	"if squad_sights[k].look(world, squads[k], side):"]
## Keeping the world, to read the ground of.
const KEEPS: Array = ["var _world: RefCounted = null", "_world = world", "drivers[i].world = world",
	"var world: RefCounted = null"]


static func _audit() -> Array:
	var broken: Array = []
	for path in ["res://sim/pilots/column.gd", "res://sim/pilots/road_driver.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		var lines: PackedStringArray = text.split("\n")
		for i in lines.size():
			var line: String = lines[i].strip_edges()
			if line.begins_with("#") or not line.contains("world") or line in KEEPS or _reads_ground(line):
				continue
			var looks: bool = false
			for way in LOOKS:
				looks = looks or line.begins_with(way)
			if not looks:
				broken.append("%s:%d %s" % [path.get_file(), i + 1, line])
	return broken


## Whether every use of the world in a line reads the ground (its terrain,
## the surface at a point, the wrecks) or checks the world is there.
static func _reads_ground(line: String) -> bool:
	var rest: String = RegEx.create_from_string("_?world\\s*[!=]=\\s*null").sub(line, "", true)
	rest = RegEx.create_from_string("_?world\\.(terrain|structures\\.(surface_at|wrecks))").sub(rest, "", true)
	return not rest.contains("world")


## Marches a small column (two scout cars and two tanks) up the canyon road
## at an enemy tank parked ahead, somewhere along the road or off it, and
## finds when the column first heard of the enemy and when the slow check
## first had it in any crew's sight. Returns {"seen_tick", "known_tick"}.
static func _encounter(script: GDScript, sight_script: GDScript, index: int, rng: RandomNumberGenerator) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	var march: Dictionary = DataFiles.load_json(ColumnsTest.COLUMNS_FILE)
	march = march.duplicate()
	march.wave = ["scout_car", "scout_car", "tank", "tank"]
	var numbers: Dictionary = _numbers()
	var points: Array = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads.canyon_road.points
	var line := RoadDriver.new()
	line.follow(points, ColumnsTest._Spot.new(float(points[0][0]), float(points[0][1])))
	var start: float = rng.randf_range(1500.0, line.length() - 4000.0)
	for i in march.wave.size():
		var at: float = start - i * 60.0
		var p: Vector2 = line.point_at(at)
		world.add_vehicle(march.wave[i], p.x, p.y, line.heading_at(at), 0)
	# The enemy: 1.5 to 3.5 km on along the road, on it or up to 600 m off it.
	var ahead: float = start + rng.randf_range(1500.0, 3500.0)
	var on: Vector2 = line.point_at(ahead)
	var h: float = line.heading_at(ahead)
	var side_off: float = 0.0 if index % 2 == 0 else rng.randf_range(-600.0, 600.0)
	var enemy_at: Vector2 = on + Vector2(cos(h), sin(h)) * side_off
	world.add_vehicle("tank", enemy_at.x, enemy_at.y, h + PI, 1)
	var column: RefCounted = script.new()
	column.form(world.vehicles.slice(0, march.wave.size()), points, march, numbers, 0)
	for i in column.sights.size():
		column.sights[i] = sight_script.new().configure(column.vehicles[i].id, numbers)
	var stage1: RefCounted = Stage1Test.new()
	var rate: float = 1.0 + stage1._steepest_slope(world.terrain)
	var enemy: RefCounted = world.vehicles[march.wave.size()]
	var out: Dictionary = {"seen_tick": -1, "known_tick": -1}
	for tick in ENCOUNTER_SECONDS * 120:
		if tick % Sight.LOOK_TICKS == 0 and out.seen_tick < 0:
			for vehicle in column.vehicles:
				# In sight, or grazing the ground, where either answer is right.
				if _slow_seen(world, vehicle, enemy, numbers, rate, stage1) >= 1:
					out.seen_tick = tick
					break
		column.look(world)
		if out.known_tick < 0 and column.contact < INF:
			out.known_tick = tick
			break
		world.step([], column.control())
	return out


## Runs the encounters. Returns {"cases", "early", "unseen", "heard_after":
## seconds from first in sight to the column hearing, at the least and most}.
static func _encounters(script: GDScript, sight_script: GDScript) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 2
	var reaction: float = float(_numbers().reaction_s)
	var out: Dictionary = {"cases": 0, "early": 0, "unseen": 0, "never_seen": 0, "least": INF, "most": 0.0}
	for n in ENCOUNTERS:
		var r: Dictionary = _encounter(script, sight_script, n, rng)
		out.cases += 1
		if r.seen_tick < 0:
			out.never_seen += 1
			if r.known_tick >= 0:
				out.unseen += 1
			continue
		if r.known_tick >= 0:
			var wait: float = (r.known_tick - r.seen_tick) / 120.0
			if wait < reaction - 1e-6:
				out.early += 1
			out.least = minf(out.least, wait)
			out.most = maxf(out.most, wait)
	return out


## Columns know only what their crews see: an audit of the column's and its
## drivers' code finds no way to the world but the crews' sights and the
## ground they read to set up on and drive over; and in 12
## marches up the canyon road at an enemy tank 1.5 to 3.5 km ahead, on the
## road or off it, the column never heard of the enemy before the slow check
## had it in a crew's sight for their reaction time, and never at all if no
## crew could see it. Control: a column that reads where the enemy is straight
## from the world is caught.
func test_columns_know_only_what_their_crews_see() -> Dictionary:
	var broken: Array = _audit()
	var r: Dictionary = _encounters(Column, Sight)
	var control: Dictionary = _encounters(ClairvoyantColumn, Sight)
	return {
		"name": "Columns know only what their crews see",
		"passed": broken.is_empty() and r.early == 0 and r.unseen == 0 and r.cases > 0 and r.cases > r.never_seen
				and control.early + control.unseen > 0,
		"detail": "the audit found %d lines reaching the world outside the crews' sights and the ground%s; in %d marches at an enemy tank ahead, a crew had it in sight in %d, and the column heard of it %.1f to %.1f s after (%d too soon); in the %d where no crew could see it, it heard %d times; control: a column reading the enemy straight from the world heard too soon or unseen %d times and was caught" % [
			broken.size(), (": " + "; ".join(broken)) if not broken.is_empty() else "", r.cases, r.cases - r.never_seen,
			r.least if r.least < INF else 0.0, r.most, r.early, r.never_seen, r.unseen, control.early + control.unseen],
	}
