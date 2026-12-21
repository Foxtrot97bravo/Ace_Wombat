## Prototype missions, Front Line's navy, its ships: the carrier, destroyers,
## patrol boats, landing craft and the supply ship sail through their own
## controls, pushed by their engines against the water's drag, never held by a
## speed cap; turn by their rudders only while they move; run aground at the
## shore; and take hits by their boxes and structure, as vehicles do. Every
## sail is checked against a slow check of the same physics worked out here
## from the ship data.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Ship = preload("res://sim/bodies/ship.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const SpeedCappedShip = preload("res://tests/controls/speed_capped_ship.gd")
const PivotingShip = preload("res://tests/controls/pivoting_ship.gd")
const DraglessShip = preload("res://tests/controls/dragless_ship.gd")
const ShorelessShip = preload("res://tests/controls/shoreless_ship.gd")
const BoxlessShip = preload("res://tests/controls/boxless_ship.gd")
const ForgetfulShip = preload("res://tests/controls/forgetful_ship.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_ships_sail_on_their_power",
	"test_ships_coast_to_a_stop",
	"test_ships_turn_by_their_rudders",
	"test_ships_run_aground_at_the_shore",
	"test_ships_take_hits",
	"test_ships_replay_exactly",
]

const SHIPS_FILE: String = "res://data/naval/ships.json"
const KINDS: Array[String] = ["carrier", "destroyer", "patrol_boat", "landing_craft", "supply_ship"]
const DT: float = 1.0 / 120.0
const KNOT: float = 1852.0 / 3600.0
const CREEP: float = 0.01
## Open sea on the Front Line map, west of the coast, where each sail starts,
## facing north (-z): 22 km of water lie ahead.
const OPEN_SEA := Vector2(-16000.0, 11000.0)
## Each sail ahead or astern: full throttle from a standstill for this long,
## long enough to settle at its top speed (the carrier's last part takes
## minutes); the slow check's Runge-Kutta steps a tick.
const SAIL_SECONDS: int = 600
const FINE: int = 4
## How closely each sail must follow the slow check, its speed at every tick
## end within this share of its top speed, and end at its top speed, within
## this share of it.
const SPEED_AGREE: float = 0.002
const TOP_AGREE: float = 0.005
## The coasting test: from its top speed, engines stopped, this long.
const COAST_SECONDS: int = 180
## The turning test: how closely each circle must match the ship's tactical
## diameter, and how long it holds full rudder standing still.
const CIRCLE_AGREE: float = 0.01
const STANDING_SECONDS: int = 60
## The grounding test: each kind sails east at the landing beach from this
## far out, along the beach's middle, then backs off astern for BACK_SECONDS.
const BEACH_Z: float = 1500.0
const RUN_IN_M: float = 3000.0
const BACK_SECONDS: int = 60
## The hits test: heavy bombs fall on each ship's middle from this high, and
## a near miss bursts in the water this far off a destroyer's side.
const DROP_M: float = 300.0
const NEAR_MISS_M: float = 20.0
## The replay test.
const REPLAY_SECONDS: int = 120


static func _catalog() -> Dictionary:
	return DataFiles.load_json(SHIPS_FILE)


## A world on the Front Line map, with no ships yet.
static func _sea_world() -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	world.structures.configure(DataFiles.load_json(TestWorlds.FRONT_LINE_MAP))
	return world


## Adds a ship of a kind built on a script (Ship, or a control) to a world,
## as add_ship does. Returns its place in vehicles.
static func _add(world: RefCounted, script: GDScript, kind: String, x: float, z: float, heading: float) -> int:
	var ship: RefCounted = script.new().configure(kind, _catalog()[kind])
	ship.place(world, x, z, heading)
	world.vehicles.append(ship)
	world.vehicle_sides.append(0)
	world._flat_inputs.resize(world.input_width())
	return world.vehicles.size() - 1


## The slow check's acceleration through the water, m/s², worked out from the
## ship data: the engines' push at a throttle (the power over speed, no more
## than the bollard pull, a share of both astern) and the water's drag, with
## its top speed where full power balances the drag.
static func _acceleration(data: Dictionary, throttle: float, v: float) -> float:
	var power: float = float(data.power_mw) * 1.0e6
	var bollard: float = float(data.bollard_kn) * 1000.0
	var top: float = float(data.top_speed_kn) * KNOT
	var drag: float = power / (top * top * top)
	var mass: float = float(data.displacement_t) * 1000.0 * (1.0 + float(data.added_mass_share))
	var push: float = 0.0
	if throttle > 0.0:
		push = throttle * minf(power / maxf(absf(v), CREEP), bollard)
	elif throttle < 0.0:
		push = throttle * float(data.astern_share) * minf(power / maxf(absf(v), CREEP), bollard)
	return (push - drag * v * absf(v)) / mass


## The slow check: speed at every tick end, by Runge-Kutta in FINE steps a
## tick, from `v` at a throttle.
static func _slow_speeds(data: Dictionary, throttle: float, v: float, ticks: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var h: float = DT / FINE
	for t in ticks:
		for s in FINE:
			var k1: float = _acceleration(data, throttle, v)
			var k2: float = _acceleration(data, throttle, v + 0.5 * h * k1)
			var k3: float = _acceleration(data, throttle, v + 0.5 * h * k2)
			var k4: float = _acceleration(data, throttle, v + h * k3)
			v += h / 6.0 * (k1 + 2.0 * k2 + 2.0 * k3 + k4)
		out.append(v)
	return out


## The top speed at a throttle (ahead if positive, astern if negative, as a
## positive number): where the slow check's acceleration is zero, found by
## halving.
static func _top_speed(data: Dictionary, throttle: float) -> float:
	var way: float = signf(throttle)
	var lo: float = 0.0
	var hi: float = 100.0
	for n in 80:
		var mid: float = 0.5 * (lo + hi)
		if _acceleration(data, throttle, way * mid) * way > 0.0:
			lo = mid
		else:
			hi = mid
	return 0.5 * (lo + hi)


## One sail: a ship of a kind built on a script, at a throttle from a speed,
## facing north in open sea, for some ticks. Returns its speed at every tick
## end.
static func _sail(script: GDScript, kind: String, throttle: float, from_speed: float, ticks: int) -> PackedFloat64Array:
	var world: RefCounted = _sea_world()
	var k: int = _add(world, script, kind, OPEN_SEA.x, OPEN_SEA.y, 0.0)
	world.vehicles[k].speed = from_speed
	var drive := DriveInput.new()
	drive.throttle = throttle
	var speeds := PackedFloat64Array()
	for t in ticks:
		world.step([], [drive])
		speeds.append(world.vehicles[k].speed)
	return speeds


## The widest gap between a sail and the slow check, as a share of `scale`.
static func _gap(speeds: PackedFloat64Array, slow: PackedFloat64Array, scale: float) -> float:
	var widest: float = 0.0
	for t in speeds.size():
		widest = maxf(widest, absf(speeds[t] - slow[t]))
	return widest / scale


## Every kind sails on its power against the water's drag: full ahead and
## full astern from a standstill for 10 minutes, its speed at every tick
## within 0.2% of its top speed of a slow check worked out from the ship
## data, ending ahead within 0.5% of its top speed in the data. (Astern it
## heads for where its push astern balances the drag, which the biggest
## don't reach in 10 minutes.) Control: a ship with no drag held to its top
## speed by a cap gets there the wrong way, and is caught.
func test_ships_sail_on_their_power() -> Dictionary:
	var catalog: Dictionary = _catalog()
	var lines: Array = []
	var passed: bool = true
	var ticks: int = SAIL_SECONDS * 120
	for kind in KINDS:
		var data: Dictionary = catalog[kind]
		var top: float = float(data.top_speed_kn) * KNOT
		var ahead: PackedFloat64Array = _sail(Ship, kind, 1.0, 0.0, ticks)
		var astern: PackedFloat64Array = _sail(Ship, kind, -1.0, 0.0, ticks)
		var gap: float = maxf(_gap(ahead, _slow_speeds(data, 1.0, 0.0, ticks), top),
				_gap(astern, _slow_speeds(data, -1.0, 0.0, ticks), top))
		var top_astern: float = _top_speed(data, -1.0)
		var off_ahead: float = absf(ahead[ticks - 1] - top) / top
		var half_time: float = 0.0
		for t in ticks:
			if ahead[t] >= top * 0.5:
				half_time = (t + 1) * DT
				break
		passed = passed and gap <= SPEED_AGREE and off_ahead <= TOP_AGREE
		lines.append("%s %.1f kn (%.1f top), half of it in %.0f s, %.1f kn astern (heading for %.1f), widest gap %.3f%%" % [
			kind, ahead[ticks - 1] / KNOT, top / KNOT, half_time, -astern[ticks - 1] / KNOT, top_astern / KNOT, gap * 100.0])
	var capped: PackedFloat64Array = _sail(SpeedCappedShip, "destroyer", 1.0, 0.0, ticks)
	var destroyer: Dictionary = catalog.destroyer
	var control_gap: float = _gap(capped, _slow_speeds(destroyer, 1.0, 0.0, ticks), float(destroyer.top_speed_kn) * KNOT)
	return {
		"name": "Ships sail on their power",
		"passed": passed and control_gap > SPEED_AGREE,
		"detail": "full ahead and full astern for %d s: %s; control: a destroyer with no drag held by a speed cap strayed %.1f%% of its top speed from the slow check, caught" % [
			SAIL_SECONDS, "; ".join(lines), control_gap * 100.0],
	}


## Every kind coasts to a stop with its engines stopped: from its top speed
## for 3 minutes, its speed at every tick within 0.2% of the slow check's,
## never turning back the other way. Control: a ship the water doesn't slow
## coasts on, and is caught.
func test_ships_coast_to_a_stop() -> Dictionary:
	var catalog: Dictionary = _catalog()
	var lines: Array = []
	var passed: bool = true
	var ticks: int = COAST_SECONDS * 120
	for kind in KINDS:
		var data: Dictionary = catalog[kind]
		var top: float = float(data.top_speed_kn) * KNOT
		var speeds: PackedFloat64Array = _sail(Ship, kind, 0.0, top, ticks)
		var gap: float = _gap(speeds, _slow_speeds(data, 0.0, top, ticks), top)
		var lowest: float = INF
		var half_time: float = 0.0
		for t in ticks:
			lowest = minf(lowest, speeds[t])
			if half_time == 0.0 and speeds[t] <= top * 0.5:
				half_time = (t + 1) * DT
		passed = passed and gap <= SPEED_AGREE and lowest >= 0.0
		lines.append("%s down to %.1f kn%s, widest gap %.3f%%" % [kind, speeds[ticks - 1] / KNOT,
			", half its top speed in %.0f s" % half_time if half_time > 0.0 else "", gap * 100.0])
	var destroyer: Dictionary = catalog.destroyer
	var top_d: float = float(destroyer.top_speed_kn) * KNOT
	var coasting: PackedFloat64Array = _sail(DraglessShip, "destroyer", 0.0, top_d, ticks)
	var control_gap: float = _gap(coasting, _slow_speeds(destroyer, 0.0, top_d, ticks), top_d)
	return {
		"name": "Ships coast to a stop",
		"passed": passed and control_gap > SPEED_AGREE,
		"detail": "engines stopped at top speed, %d s: %s; control: a destroyer the water doesn't slow was still at %.1f kn, %.0f%% of its top speed off the slow check, caught" % [
			COAST_SECONDS, "; ".join(lines), coasting[ticks - 1] / KNOT, control_gap * 100.0],
	}


## A ship of a kind built on a script, at a steady speed (top speed, or half
## of it) with full rudder for one full circle in open sea. Returns the
## circle's diameter, from how far its path reached across, east to west and
## north to south.
static func _circle(script: GDScript, kind: String, speed_share: float) -> float:
	var data: Dictionary = _catalog()[kind]
	var world: RefCounted = _sea_world()
	var k: int = _add(world, script, kind, OPEN_SEA.x, OPEN_SEA.y - 4000.0, 0.0)
	var ship: RefCounted = world.vehicles[k]
	var v: float = float(data.top_speed_kn) * KNOT * speed_share
	ship.speed = v
	var drive := DriveInput.new()
	# The throttle that holds that speed: its push there balances the drag.
	drive.throttle = ship.water_drag * v * v / minf(ship.power / v, ship.thrust_most)
	drive.steer = 1.0
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var ticks: int = ceili(TAU * float(data.tactical_diameter_m) * 0.5 / v / DT) + 120
	for t in ticks:
		world.step([], [drive])
		lo = Vector2(minf(lo.x, ship.ground_x), minf(lo.y, ship.ground_z))
		hi = Vector2(maxf(hi.x, ship.ground_x), maxf(hi.y, ship.ground_z))
	return ((hi.x - lo.x) + (hi.y - lo.y)) * 0.5


## The heading a ship of a kind built on a script ends at after full rudder
## standing still for STANDING_SECONDS, from facing north.
static func _standing_turn(script: GDScript, kind: String) -> float:
	var world: RefCounted = _sea_world()
	var k: int = _add(world, script, kind, OPEN_SEA.x, OPEN_SEA.y, 0.0)
	var drive := DriveInput.new()
	drive.steer = 1.0
	for t in STANDING_SECONDS * 120:
		world.step([], [drive])
	return world.vehicles[k].heading


## Every kind turns by its rudder only while it moves: at full rudder, at its
## top speed and at half of it, it sails a circle within 1% of its tactical
## diameter, and standing still with full rudder for a minute it doesn't turn
## at all. Control: a ship that turns at the same rate whatever its speed
## turns standing still and sails a tighter circle slower, and is caught.
func test_ships_turn_by_their_rudders() -> Dictionary:
	var catalog: Dictionary = _catalog()
	var lines: Array = []
	var passed: bool = true
	for kind in KINDS:
		var diameter: float = float(catalog[kind].tactical_diameter_m)
		var fast: float = _circle(Ship, kind, 1.0)
		var slow: float = _circle(Ship, kind, 0.5)
		var standing: float = _standing_turn(Ship, kind)
		passed = passed and absf(fast - diameter) <= CIRCLE_AGREE * diameter \
				and absf(slow - diameter) <= CIRCLE_AGREE * diameter and standing == 0.0
		lines.append("%s %.0f and %.0f m (%.0f)" % [kind, fast, slow, diameter])
	var pivot_slow: float = _circle(PivotingShip, "destroyer", 0.5)
	var pivot_standing: float = _standing_turn(PivotingShip, "destroyer")
	var destroyer_diameter: float = float(catalog.destroyer.tactical_diameter_m)
	return {
		"name": "Ships turn by their rudders",
		"passed": passed and pivot_standing != 0.0 and absf(pivot_slow - destroyer_diameter) > CIRCLE_AGREE * destroyer_diameter,
		"detail": "circles at full rudder at top speed and half of it (tactical diameter): %s; none turned standing still with full rudder for %d s; control: a destroyer turning at one rate whatever its speed turned %.0f° standing still and sailed a %.0f m circle at half speed, caught" % [
			", ".join(lines), STANDING_SECONDS, rad_to_deg(absf(pivot_standing)), pivot_slow],
	}


## Where the shore is east of a point along the beach's middle: where the
## ground first rises above the sea, found a metre at a time and then halved
## to a tenth of a millimetre.
static func _shore_x(world: RefCounted, from_x: float) -> float:
	var x: float = from_x
	while world.terrain.height_at(x, BEACH_Z) <= 0.0:
		x += 1.0
	var lo: float = x - 1.0
	var hi: float = x
	while hi - lo > 1e-4:
		var mid: float = 0.5 * (lo + hi)
		if world.terrain.height_at(mid, BEACH_Z) > 0.0:
			hi = mid
		else:
			lo = mid
	return hi


## A ship of a kind built on a script sails east at the landing beach at full
## throttle from RUN_IN_M out until it has stopped for 30 s, then backs off
## full astern. Returns {"aground", "bow_x": where its bow stopped, "shore_x",
## "step": its last tick's travel at speed before it first ran aground,
## "crept": m it moved held at full throttle aground, "backed": m it backed
## off, "bow_on_land"}.
static func _run_in(script: GDScript, kind: String) -> Dictionary:
	var world: RefCounted = _sea_world()
	var shore: float = _shore_x(world, -12000.0)
	var k: int = _add(world, script, kind, shore - RUN_IN_M, BEACH_Z, PI * 0.5)
	var ship: RefCounted = world.vehicles[k]
	var drive := DriveInput.new()
	drive.throttle = 1.0
	var step: float = 0.0
	var still: int = 0
	var aground: bool = false
	var stopped_x: float = 0.0
	for t in 900 * 120:
		var before: float = ship.ground_x
		world.step([], [drive])
		if ship.ground_x != before:
			if not aground:
				step = ship.ground_x - before
			still = 0
		else:
			if still == 0:
				stopped_x = ship.ground_x
			still += 1
		aground = aground or ship.aground
		if still >= 30 * 120:
			break
	var bow_x: float = ship.ground_x + ship.half.z
	var crept: float = ship.ground_x - stopped_x
	var held_at: float = ship.ground_x
	drive.throttle = -1.0
	for t in BACK_SECONDS * 120:
		world.step([], [drive])
	return {"aground": aground, "bow_x": bow_x, "shore_x": shore, "step": step, "crept": crept,
		"backed": held_at - ship.ground_x, "bow_on_land": world.terrain.height_at(bow_x, BEACH_Z) > 0.0}


## Every kind runs aground at the shore: sailed at the landing beach at full
## throttle, it stops where the next tick would carry its bow past where the
## ground rises above the sea, pushing on it creeps up until its bow is
## within a centimetre of it, held at full throttle there it then stays put,
## and full astern it backs off. Control: a ship that never runs aground
## sails up the beach onto the land, and is caught.
func test_ships_run_aground_at_the_shore() -> Dictionary:
	var lines: Array = []
	var passed: bool = true
	for kind in KINDS:
		var run: Dictionary = _run_in(Ship, kind)
		var short: float = run.shore_x - run.bow_x
		passed = passed and run.aground and short >= 0.0 and short <= 0.01 and run.crept == 0.0 \
				and run.backed > 10.0 and not run.bow_on_land
		lines.append("%s %.1f mm short (it ran in at %.2f m a tick), backed off %.0f m" % [kind, short * 1000.0, run.step, run.backed])
	var control: Dictionary = _run_in(ShorelessShip, "destroyer")
	return {
		"name": "Ships run aground at the shore",
		"passed": passed and control.bow_on_land,
		"detail": "sailed at the landing beach full ahead, each stopped its bow short of where the ground rises above the sea: %s, and held there at full throttle for 30 s none moved; control: a destroyer that never runs aground ran its bow %.0f m up onto the land, caught" % [
			"; ".join(lines), control.bow_x - control.shore_x],
	}


## Drops heavy bombs on the middle of a ship of a kind built on a script, one
## at a time, until it sinks or `most` have fallen. Returns {"bombs": how many
## fell, "struck": how many burst on it, "sunk", "each": the structure each
## burst on it took (the smallest), "stopped": whether it stopped, sailing at
## its top speed as they fell, once sunk}.
static func _bomb(script: GDScript, kind: String, most: int) -> Dictionary:
	var world: RefCounted = _sea_world()
	world.bomb_type_index("heavy_bomb")
	var k: int = _add(world, script, kind, OPEN_SEA.x, OPEN_SEA.y, 0.0)
	var ship: RefCounted = world.vehicles[k]
	var drive := DriveInput.new()
	drive.throttle = 1.0
	ship.speed = float(_catalog()[kind].top_speed_kn) * KNOT
	var out: Dictionary = {"bombs": 0, "struck": 0, "sunk": false, "each": INF, "stopped": false}
	while out.bombs < most and not ship.wrecked:
		var above: Vector3 = ship.centre() + Vector3(0.0, DROP_M, 0.0)
		var bomb: RefCounted = world.drop_bomb(world.bomb_type_index("heavy_bomb"), -1, above, Vector3(0.0, -100.0, 0.0) + ship.velocity())
		out.bombs += 1
		var before: float = ship.structure
		for t in 1200:
			world.step([], [drive])
			if not world.bomb_ends.is_empty():
				if int(world.bomb_ends[0].vehicle) == k:
					out.struck += 1
					out.each = minf(out.each, before - ship.structure)
				break
	out.sunk = ship.wrecked
	if ship.wrecked:
		world.step([], [drive])
		var x: float = ship.ground_x
		for t in 120:
			world.step([], [drive])
		out.stopped = ship.speed == 0.0 and ship.ground_x == x
	return out


## A heavy bomb bursting in the water NEAR_MISS_M off a destroyer's side.
## Returns [the damage the world says the destroyer took, the structure it
## lost].
static func _near_miss() -> Array:
	var world: RefCounted = _sea_world()
	var k: int = _add(world, Ship, "destroyer", OPEN_SEA.x, OPEN_SEA.y, 0.0)
	var ship: RefCounted = world.vehicles[k]
	var at: Vector3 = ship.position + Vector3(ship.half.x + NEAR_MISS_M, DROP_M, 0.0)
	world.drop_bomb(world.bomb_type_index("heavy_bomb"), -1, at, Vector3(0.0, -100.0, 0.0))
	for t in 1200:
		world.step([], [])
		if not world.bomb_ends.is_empty():
			var end: Dictionary = world.bomb_ends[0]
			return [float(end.damage.get("vehicles", {}).get(k, 0.0)), ship.strength - ship.structure]
	return [0.0, 0.0]


## Ships take hits by their boxes and structure, as vehicles do: heavy bombs
## falling on each kind sailing at its top speed burst on its box, each
## taking its direct hit, until its structure is gone and it sinks and stops
## (the ship data's structure over the bomb's direct hit: the carrier 20, a
## destroyer 4, the supply ship 3, a patrol boat and a landing craft 1); one
## bursting in the water 20 m off a destroyer's side takes the share its
## blast reaches. Control: a ship with no box lets the bombs through to the
## water, and is caught.
func test_ships_take_hits() -> Dictionary:
	var catalog: Dictionary = _catalog()
	var direct: float = float(DataFiles.load_json("res://data/stores/blasts.json").heavy_bomb.direct_hit)
	var lines: Array = []
	var passed: bool = true
	for kind in KINDS:
		var expected: int = ceili(float(catalog[kind].structure) / direct)
		var result: Dictionary = _bomb(Ship, kind, expected + 2)
		passed = passed and result.sunk and result.stopped and result.bombs == expected and result.struck == expected \
				and absf(result.each - minf(direct, fmod(float(catalog[kind].structure), direct) if fmod(float(catalog[kind].structure), direct) > 0.0 else direct)) < 1e-6
		lines.append("%s sunk by %d of %d (%d expected)" % [kind, result.struck, result.bombs, expected])
	var miss: Array = _near_miss()
	passed = passed and miss[0] > 0.0 and miss[0] < direct and absf(miss[0] - miss[1]) < 1e-6
	var control: Dictionary = _bomb(BoxlessShip, "destroyer", 6)
	return {
		"name": "Ships take hits",
		"passed": passed and control.struck == 0,
		"detail": "heavy bombs on each sailing at top speed: %s, each stopping once sunk; a near miss %.0f m off a destroyer's side took %.0f; control: a destroyer with no box had %d of %d bombs burst on it, caught" % [
			"; ".join(lines), NEAR_MISS_M, miss[1], control.struck, control.bombs],
	}


## Ships' wandering controls for the replay test: ahead, astern, turning.
static func _wander(tick: int, k: int, drive: RefCounted) -> void:
	var phase: int = (tick / 1800 + k) % 4
	drive.throttle = [1.0, 0.6, -0.8, 1.0][phase]
	drive.steer = sin(tick * 0.004 + k) * [1.0, 0.3, 0.6, 0.0][phase]


## A world near the landing beach with a destroyer, a patrol boat, a landing
## craft and the supply ship built on a script, the landing craft facing the
## beach a few hundred metres out, so it runs aground.
static func _replay_world(script: GDScript) -> RefCounted:
	var world: RefCounted = _sea_world()
	var shore: float = _shore_x(world, -12000.0)
	_add(world, script, "destroyer", shore - 3000.0, BEACH_Z - 1500.0, 0.3)
	_add(world, script, "patrol_boat", shore - 2000.0, BEACH_Z + 1500.0, 2.0)
	_add(world, script, "landing_craft", shore - 300.0, BEACH_Z, PI * 0.5)
	_add(world, script, "supply_ship", shore - 5000.0, BEACH_Z, -1.0)
	return world


## Sails the replay world with ships built on a script, then replays it in a
## new world and rewinds it to halfway. Returns {"replayed", "rewound",
## "grounded": whether any ran aground, "sailed": m sailed between them}.
static func _replay(script: GDScript) -> Dictionary:
	var world: RefCounted = _replay_world(script)
	var drives: Array = []
	for k in world.vehicles.size():
		drives.append(DriveInput.new())
	var recorded: Array = []
	var halfway := PackedFloat64Array()
	var grounded: bool = false
	var sailed: float = 0.0
	var ticks: int = REPLAY_SECONDS * 120
	for tick in ticks:
		for k in drives.size():
			_wander(tick, k, drives[k])
		var before: Array = []
		for ship in world.vehicles:
			before.append(Vector2(ship.ground_x, ship.ground_z))
		recorded.append(world.step([], drives))
		for k in world.vehicles.size():
			var ship: RefCounted = world.vehicles[k]
			sailed += Vector2(ship.ground_x, ship.ground_z).distance_to(before[k])
			grounded = grounded or ship.aground
		if tick == ticks / 2 - 1:
			halfway = world.snapshot()
	var end: PackedFloat64Array = world.snapshot()
	var replay: RefCounted = _replay_world(script)
	for packed in recorded:
		replay.step_flat(packed)
	var replayed: bool = replay.snapshot() == end
	world.restore(halfway)
	for tick in range(ticks / 2, ticks):
		world.step_flat(recorded[tick])
	return {"replayed": replayed, "rewound": world.snapshot() == end, "grounded": grounded, "sailed": sailed}


## Ships replay and rewind exactly: a destroyer, a patrol boat, a landing
## craft and the supply ship sail 2 minutes near the landing beach on
## wandering controls, the landing craft running aground; re-sailed from the
## packed inputs in a new world, and rewound to halfway and re-sailed, the
## world's state matches to the bit. Control: a ship that doesn't keep its
## speed in its state is caught on the rewind.
func test_ships_replay_exactly() -> Dictionary:
	var result: Dictionary = _replay(Ship)
	var control: Dictionary = _replay(ForgetfulShip)
	return {
		"name": "Ships replay and rewind exactly",
		"passed": result.replayed and result.rewound and result.grounded and not control.rewound,
		"detail": "four ships sailed %d s near the landing beach on wandering controls, %.0f m between them, %s; re-sailed from the packed inputs in a new world the state %s, and rewound to %d s and re-sailed it %s; control: a ship that doesn't keep its speed in its state was %s on the rewind" % [
			REPLAY_SECONDS, result.sailed, "one running aground" if result.grounded else "none running aground",
			"matched to the bit" if result.replayed else "differed", REPLAY_SECONDS / 2,
			"matched to the bit" if result.rewound else "differed", "caught" if not control.rewound else "not caught"],
	}
