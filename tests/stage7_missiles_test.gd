## Stage 7 gate: missiles and the magazine. A missile is a game object built
## from a few design numbers, run by game rules from the moment it leaves the
## rail: launch speed and height set its range, climbing and turning starve
## it, it ends only by hitting, fusing, crashing or running out of energy, its
## fuse can't arm inside the minimum arming distance, and an emptied magazine
## leaves only the gun for the full reload window.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const InputPatterns = preload("res://tests/input_patterns.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const SeaLevelAirMissile = preload("res://tests/controls/sea_level_air_missile.gd")
const TimedMissile = preload("res://tests/controls/timed_missile.gd")
const HitboxCheck = preload("res://tests/hitbox_check.gd")
const TrickleReloadJet = preload("res://tests/controls/trickle_reload_jet.gd")
const WindDeafMissile = preload("res://tests/controls/wind_deaf_missile.gd")

const STAGE: String = "Stage 7: Missiles and the magazine"
const TESTS: Array[String] = [
	"test_launch_matters",
	"test_climbing_starves_it",
	"test_turning_starves_it",
	"test_no_timers",
	"test_knife_fight_range",
	"test_magazine",
	"test_missiles_replay_exactly",
	"test_missiles_ride_the_wind",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]
const FIRE: int = 16

# True Star numbers (Draft): base missile range 2 km slow and low to 6 km fast
# and high, peak speed about Mach 2.5, minimum arming distance about 300 m,
# reload about 3 s per missile.
const RANGE_SLOW_LOW_M: float = 2000.0
const RANGE_FAST_HIGH_M: float = 6000.0
const RANGE_TOLERANCE: float = 0.10
const ARMING_DISTANCE_M: float = 300.0
const RELOAD_S_PER_MISSILE: float = 3.0

# The launch conditions for range. Slow and low: 450 km/h at 300 m. Fast and
# high: Mach 1.5 at 9,000 m.
const SLOW_LOW := [300.0, 450.0]  # m, km/h
const FAST_HIGH_ALTITUDE: float = 9000.0
const FAST_HIGH_MACH: float = 1.5

# The random launches.
const LAUNCHES: int = 10000
const KNIFE_FIGHT_SHOTS: int = 200
const ARMED_SHOTS: int = 200
const FREE_PER_WORLD: int = 200
const SHOTS_PER_TASK: int = 20
const SEED: int = 7007
## The longest any missile is followed before the test gives up on it.
const PATIENCE_TICKS: int = 120 * 600
## The replay test's control moves the press at 58 s.
const LATE_PRESS: int = 120 * 58
## How long the free launches are watched every tick for their fuses arming.
const ARMING_WATCH_TICKS: int = 120 * 20
## How finely the aimed shots step through each tick near the target to find
## their closest point to its hitboxes.
const HITBOX_STEPS: int = 16
## The replay test's flight is 60 s; it rewinds to the middle.
const HALF_FLIGHT: int = 120 * 30
## The wind test: a steady crosswind at every height, and how long it watches.
const CROSSWIND := Vector3(30.0, 0.0, 0.0)  # m/s, about 108 km/h
const WIND_WATCH_TICKS: int = 120 * 10

var _batch: Dictionary = {}


# --- Firing ---------------------------------------------------------------

## A jet in level flight, then one press of the missile button. Returns
## [world, missile, input].
static func _fire_level(airframe: String, altitude: float, speed: float, body: GDScript = null) -> Array:
	var world: RefCounted = TestWorlds.open_air(airframe, altitude, speed, false)
	var jet: RefCounted = world.jets[0]
	if body != null:
		world.missile_types[jet.missile_type].body = body
	var input := SimInput.new()
	input.throttle = 0.8
	input.buttons = FIRE
	world.step([input])
	input.buttons = 0
	return [world, world.missiles[0], input]


## Follows one missile: its supersonic reach (how far from where it left the
## rail it was when, its motor out, it fell back below the speed of sound),
## its peak Mach, and, unless `until_reach`, how it ended.
static func _follow(world: RefCounted, missile: RefCounted, input: RefCounted, until_reach: bool) -> Dictionary:
	var reach: float = -1.0
	var peak: float = 0.0
	var end: Dictionary = {}
	var ticks: int = 0
	while ticks < PATIENCE_TICKS:
		world.step([input])
		ticks += 1
		if not world.missile_ends.is_empty():
			end = world.missile_ends[0]
			break
		var mach: float = missile.mach_now()
		peak = maxf(peak, mach)
		if reach < 0.0 and missile.burned_out() and mach < 1.0:
			reach = missile.position.distance_to(missile.launch_point)
			if until_reach:
				break
	return {"reach": reach, "peak": peak, "end": end, "seconds": ticks * DT}


# --- Launch matters --------------------------------------------------------

## Launch matters: each airframe's base missile, fired level, reaches the True
## Star range slow and low and fast and high, within 10%, and both launch speed
## and height add range. Range is how far the missile flies on its line before
## it falls back below the speed of sound, too slow to run down a fighter at
## full power. Control: a missile that loses speed as if in sea-level air at
## every height is caught.
func test_launch_matters() -> Dictionary:
	var fast_high_speed: float = FAST_HIGH_MACH * Atmosphere.speed_of_sound(FAST_HIGH_ALTITUDE)
	var conditions: Array = [
		["slow and low", SLOW_LOW[0], SLOW_LOW[1] * KMH],
		["fast and low", 300.0, 1100.0 * KMH],
		["middle", 5000.0, 900.0 * KMH],
		["slow and high", FAST_HIGH_ALTITUDE, 700.0 * KMH],
		["fast and high", FAST_HIGH_ALTITUDE, fast_high_speed],
	]
	var passed: bool = true
	var parts: Array[String] = []
	for airframe in AIRFRAMES:
		var reach: Dictionary = {}
		var peak_fast_high: float = 0.0
		for c in conditions:
			var fired: Array = _fire_level(airframe, c[1], c[2])
			var flight: Dictionary = _follow(fired[0], fired[1], fired[2], true)
			reach[c[0]] = flight.reach
			if c[0] == "fast and high":
				peak_fast_high = flight.peak
		var slow_low: float = reach["slow and low"]
		var fast_high: float = reach["fast and high"]
		var in_range: bool = absf(slow_low / RANGE_SLOW_LOW_M - 1.0) <= RANGE_TOLERANCE \
			and absf(fast_high / RANGE_FAST_HIGH_M - 1.0) <= RANGE_TOLERANCE
		var grows: bool = reach["fast and low"] > slow_low and fast_high > reach["slow and high"] \
			and reach["slow and high"] > slow_low and fast_high > reach["fast and low"]
		passed = passed and in_range and grows
		parts.append("the %s's base missile reached %.2f km slow and low and %.2f km fast and high (fast and low %.2f, middle %.2f, slow and high %.2f km; peak Mach %.2f fast and high)" % [
			airframe.replace("_", " "), slow_low / 1000.0, fast_high / 1000.0, reach["fast and low"] / 1000.0,
			reach["middle"] / 1000.0, reach["slow and high"] / 1000.0, peak_fast_high])
	var control: Array = _fire_level("light_fighter", FAST_HIGH_ALTITUDE, fast_high_speed, SeaLevelAirMissile)
	var control_reach: float = _follow(control[0], control[1], control[2], true).reach
	var caught: bool = absf(control_reach / RANGE_FAST_HIGH_M - 1.0) > RANGE_TOLERANCE
	passed = passed and caught
	return {
		"name": "Launch matters",
		"passed": passed,
		"detail": "fired level, %s (True Star 2 km slow and low, 450 km/h at 300 m, to 6 km fast and high, Mach 1.5 at 9,000 m, within 10%%; both launch speed and height add range); range is how far the missile flies on its line before it falls back below the speed of sound; control: a missile that loses speed as if in sea-level air at every height reached %.2f km fast and high (%s)" % [
			"; ".join(parts), control_reach / 1000.0, "caught" if caught else "NOT caught"],
	}


# --- Climbing starves it ---------------------------------------------------

## A missile fired straight up from 1,000 m at 500 km/h. Returns its highest
## point, when it stopped climbing, how it ended and how it was moving then.
static func _vertical_shot(airframe: String, endless_motor: bool) -> Dictionary:
	var world: RefCounted = TestWorlds.open_air(airframe, 1000.0, 500.0 * KMH, false)
	var jet: RefCounted = world.jets[0]
	jet.place(Vector3(0.0, 1000.0, 0.0), Vector3(0.0, 500.0 * KMH, 0.0), Quaternion(Vector3.RIGHT, PI * 0.5))
	jet.measure(world)
	# No seeker: fired straight up, a heat-seeker would lock the sun (30° off
	# vertical, inside its cone) and chase it. This test measures the
	# missile's energy on its own line.
	world.missile_types[jet.missile_type].seeker = ""
	if endless_motor:
		world.missile_types[jet.missile_type].boost_ticks = 1 << 40
	var input := SimInput.new()
	input.throttle = 1.0
	input.buttons = FIRE
	world.step([input])
	input.buttons = 0
	var missile: RefCounted = world.missiles[0]
	var apex: float = missile.position.y
	var apex_t: float = -1.0
	var end: Dictionary = {}
	var ticks: int = 0
	while ticks < 120 * 120:
		world.step([input])
		ticks += 1
		if not world.missile_ends.is_empty():
			end = world.missile_ends[0]
			break
		if missile.position.y > apex:
			apex = missile.position.y
		if apex_t < 0.0 and missile.velocity.y <= 0.0:
			apex_t = ticks * DT
	var how: int = end.get("how", Missile.End.NONE)
	var last: RefCounted = end.get("missile", missile)
	return {"apex": apex, "apex_t": apex_t, "how": how, "end_t": ticks * DT,
		"end_altitude": last.position.y, "falling": last.velocity.y < 0.0}


## Climbing starves it: fired straight up at 500 km/h, a missile climbs to a
## highest point, stops climbing and falls (at least 100 m) until it runs out
## of energy. Control: a missile whose motor never burns out keeps climbing,
## and is caught.
func test_climbing_starves_it() -> Dictionary:
	var passed: bool = true
	var parts: Array[String] = []
	for airframe in AIRFRAMES:
		var shot: Dictionary = _vertical_shot(airframe, false)
		var fell: float = shot.apex - shot.end_altitude
		var ok: bool = shot.apex_t > 0.0 and shot.how == Missile.End.OUT_OF_ENERGY and shot.falling and fell >= 100.0
		passed = passed and ok
		parts.append("the %s's climbed to %.0f m, stopped climbing %.1f s after launch, and fell %.0f m before it ran out of energy, %.1f s after launch" % [
			airframe.replace("_", " "), shot.apex, shot.apex_t, fell, shot.end_t])
	var control: Dictionary = _vertical_shot("light_fighter", true)
	var caught: bool = control.apex_t < 0.0
	passed = passed and caught
	return {
		"name": "Climbing starves it",
		"passed": passed,
		"detail": "fired straight up from 1,000 m at 500 km/h, %s; control: a missile whose motor never burns out %s (%s)" % [
			"; ".join(parts),
			"was still climbing after 120 s, %.0f km up" % (control.apex / 1000.0) if control.apex_t < 0.0 else "stopped climbing at %.0f m" % control.apex,
			"caught" if caught else "NOT caught"],
	}


# --- Turning starves it ----------------------------------------------------

## A missile fired level; once its motor burns out, it either pulls as hard as
## it can through a flat 180° turn or (with `turn_ticks` set) flies straight
## on its line for that many ticks. Returns its speed when the motor burned
## out and at the end, and how long it took.
static func _drag_shot(airframe: String, altitude: float, speed: float, turn_ticks: int, free_turns: bool = false) -> Dictionary:
	var fired: Array = _fire_level(airframe, altitude, speed)
	if free_turns:
		fired[1].type.turn_speed_loss = 0.0
	var world: RefCounted = fired[0]
	var missile: RefCounted = fired[1]
	var input: RefCounted = fired[2]
	while not missile.burned_out():
		world.step([input])
	var start_speed: float = missile.air_speed()
	if turn_ticks < 0:
		missile.steer = Missile.Steer.HARD_TURN
		missile.steer_axis = Vector3.UP
	var heading: float = atan2(missile.velocity.x, -missile.velocity.z)
	var turned: float = 0.0
	var ticks: int = 0
	var ended: bool = false
	while ticks < 120 * 120:
		if turn_ticks >= 0 and ticks >= turn_ticks:
			break
		if turn_ticks < 0 and turned >= PI:
			break
		world.step([input])
		ticks += 1
		if not world.missile_ends.is_empty():
			ended = true
			break
		var now: float = atan2(missile.velocity.x, -missile.velocity.z)
		turned += absf(wrapf(now - heading, -PI, PI))
		heading = now
	return {"start": start_speed, "end": missile.air_speed(), "ticks": ticks, "turned": turned, "ended": ended}


## Turning starves it: dragged through a 180° turn at its hardest pull once
## its motor is out, a missile loses at least half its speed, and ends clearly
## slower (by 10% or more) than the same missile flying straight for the same
## time: the turn itself costs it. Control: a missile whose turns cost it no
## speed is caught.
func test_turning_starves_it() -> Dictionary:
	var conditions: Array = [
		["slow and low", SLOW_LOW[0], SLOW_LOW[1] * KMH],
		["middle", 5000.0, 900.0 * KMH],
		["fast and high", FAST_HIGH_ALTITUDE, FAST_HIGH_MACH * Atmosphere.speed_of_sound(FAST_HIGH_ALTITUDE)],
	]
	var least_loss: float = 1.0
	var least_extra: float = 1.0
	var longest: float = 0.0
	var passed: bool = true
	for airframe in AIRFRAMES:
		for c in conditions:
			var turn: Dictionary = _drag_shot(airframe, c[1], c[2], -1)
			var straight: Dictionary = _drag_shot(airframe, c[1], c[2], turn.ticks)
			var completed: bool = turn.turned >= PI or turn.ended
			var loss: float = 1.0 - turn.end / turn.start
			var extra: float = 1.0 - turn.end / straight.end
			passed = passed and completed and loss >= 0.5 and extra >= 0.10
			least_loss = minf(least_loss, loss)
			least_extra = minf(least_extra, extra)
			longest = maxf(longest, turn.ticks * DT)
	var fast_high_speed: float = FAST_HIGH_MACH * Atmosphere.speed_of_sound(FAST_HIGH_ALTITUDE)
	var control_turn: Dictionary = _drag_shot("light_fighter", FAST_HIGH_ALTITUDE, fast_high_speed, -1, true)
	var control_straight: Dictionary = _drag_shot("light_fighter", FAST_HIGH_ALTITUDE, fast_high_speed, control_turn.ticks, true)
	var control_extra: float = 1.0 - control_turn.end / control_straight.end
	var caught: bool = control_extra < 0.10
	passed = passed and caught
	return {
		"name": "Turning starves it",
		"passed": passed,
		"detail": "dragged through a flat 180° turn at its hardest pull once its motor was out (both airframes' missiles, slow and low, middle and fast and high), every missile lost %.0f%% or more of its speed (at least half needed), taking up to %.1f s, and ended %.0f%% or more slower than the same missile flying straight for the same time; control: a missile whose turns cost it no speed ended the turn %.0f%% %s than flying straight (%s)" % [
			least_loss * 100.0, longest, least_extra * 100.0, absf(control_extra) * 100.0,
			"slower" if control_extra >= 0.0 else "faster", "caught" if caught else "NOT caught"],
	}


# --- The random launches ---------------------------------------------------

## Runs the 10,000 random launches once, for both tests that need them. Each
## launch is set up from its own seed.
func _launches(body: GDScript = null, arming_override: float = -1.0) -> Dictionary:
	if body == null and arming_override < 0.0 and not _batch.is_empty():
		return _batch
	var free: int = LAUNCHES - KNIFE_FIGHT_SHOTS - ARMED_SHOTS
	var shared: Dictionary = _shared(body, arming_override, free)
	var merged: Dictionary = {"ends": [], "armed_at": [], "unended": 0, "passes": [], "launches": 0}
	for task in ceili(float(free) / FREE_PER_WORLD):
		_free_launches(task, shared, merged)
	for task in ceili(float(KNIFE_FIGHT_SHOTS + ARMED_SHOTS) / SHOTS_PER_TASK):
		_target_shots(task, shared, merged)
	if body == null and arming_override < 0.0:
		_batch = merged
	return merged


static func _shared(body: GDScript, arming: float, free: int) -> Dictionary:
	return {
		"terrain": TestWorlds.test_range_terrain(),
		"map": DataFiles.load_json(TestWorlds.TEST_RANGE_MAP),
		"body": body,
		"arming": arming,
		"free": free,
	}


## A world over the test range, with its terrain, carrier and runway, in
## still air.
static func _range_world(shared: Dictionary) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = shared.terrain
	world.structures.configure(shared.map)
	return world


## One world's share of the free launches: missiles fired as if from jets
## anywhere over the test range, from 100 to 10,000 m, at 300 to 1,600 km/h,
## climbing or diving up to 60°, nose up to 15° off the flight path, at any
## bank, each followed until it ends.
static func _free_launches(task: int, shared: Dictionary, out: Dictionary) -> void:
	var first: int = task * FREE_PER_WORLD
	_free_launches_range(first, mini(first + FREE_PER_WORLD, shared.free), shared, out)


static func _free_launches_range(first: int, last: int, shared: Dictionary, out: Dictionary) -> void:
	var world: RefCounted = _range_world(shared)
	var types: Array[int] = [world.missile_type_index("light_fighter_base"), world.missile_type_index("heavy_interceptor_base")]
	for t in types:
		if shared.body != null:
			world.missile_types[t].body = shared.body
		if shared.arming >= 0.0:
			world.missile_types[t].arming_distance = shared.arming
	for i in range(first, last):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([SEED, i])
		var type_index: int = types[0] if rng.randf() < 0.6 else types[1]
		var x: float = rng.randf_range(-9000.0, 9000.0)
		var z: float = rng.randf_range(-9000.0, 9000.0)
		var ground: float = world.structures.surface_at(x, z, world.terrain)[0]
		var altitude: float = rng.randf_range(maxf(ground + 30.0, 100.0), 10000.0)
		var speed: float = rng.randf_range(300.0, 1600.0) * KMH
		var path: float = deg_to_rad(rng.randf_range(-60.0, 60.0))
		var heading: float = rng.randf_range(-PI, PI)
		var bank: float = rng.randf_range(-PI, PI)
		var alpha: float = deg_to_rad(rng.randf_range(0.0, 15.0))
		var flight := Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, path)
		var attitude: Quaternion = flight * Quaternion(Vector3.FORWARD, bank) * Quaternion(Vector3.RIGHT, alpha)
		var type: RefCounted = world.missile_types[type_index]
		var kick: Vector3 = attitude * Vector3(0.0, -type.ejection_speed, 0.0)
		world.launch_missile(type_index, -1, Vector3(x, altitude, z), flight * Vector3.FORWARD * speed + kick,
			attitude * Vector3.FORWARD)
	out["launches"] = out.get("launches", 0) + last - first
	_run_until_all_end(world, out)


## Steps a world until every missile in it has ended, noting where each one's
## fuse armed and how each one ended.
static func _run_until_all_end(world: RefCounted, out: Dictionary) -> void:
	var ends: Array = out.get("ends", [])
	var armed_at: Array = out.get("armed_at", [])
	var seen_armed: Dictionary = {}
	var ticks: int = 0
	while not world.missiles.is_empty() and ticks < PATIENCE_TICKS:
		var before: Dictionary = {}
		for j in world.jets.size():
			before[j] = [world.jets[j].position, world.jets[j].orientation]
		world.step([])
		ticks += 1
		# Every missile here left the rail on the first tick, and all of them
		# have flown well past the arming distance within 20 s.
		if ticks <= ARMING_WATCH_TICKS:
			for missile in world.missiles:
				if missile.armed and not seen_armed.has(missile.id):
					seen_armed[missile.id] = true
					armed_at.append(missile.position.distance_to(missile.launch_point))
		for end in world.missile_ends:
			var record: Dictionary = _check_end(world, end, before)
			if end.missile.armed and not seen_armed.has(end.id):
				seen_armed[end.id] = true
				armed_at.append(end.missile.position.distance_to(end.missile.launch_point))
			ends.append(record)
	out["unended"] = out.get("unended", 0) + world.missiles.size()
	out["ends"] = ends
	out["armed_at"] = armed_at


## Checks one ending against the world, independently of the sim's own
## reason: a crash must be at the ground or a structure; a fuse must be armed
## and inside its outer edge of a jet's hitboxes; a strike by an unarmed
## missile (a dud) must be on a jet's hitboxes, short of the arming distance;
## out of energy must have its motor out, be too slow to turn 1 G, and have
## lost height and speed over its last tick. `jets_before`: each jet's
## [position, orientation] at the start of the tick. Returns what was checked.
static func _check_end(world: RefCounted, end: Dictionary, jets_before: Dictionary) -> Dictionary:
	var missile: RefCounted = end.missile
	var how: int = end.how
	var verified: bool = false
	match how:
		Missile.End.CRASH:
			var way: Vector3 = missile.velocity.normalized()
			verified = world._first_hit(end.at - way, end.at + way, 0.0) >= 0.0
		Missile.End.FUSE, Missile.End.HIT:
			var jet: RefCounted = world.jets[end.jet]
			var was: Array = jets_before[end.jet]
			var gap: float = HitboxCheck.distance(jet, end.at, (was[0] as Vector3).lerp(jet.position, end.share),
				(was[1] as Quaternion).slerp(jet.orientation, end.share))
			if how == Missile.End.FUSE:
				verified = gap <= missile.type.fuse_radius + 0.01 and end.from_launch >= missile.type.arming_distance - 0.01
			else:
				var travel: float = (end.from_velocity as Vector3).length() * DT
				verified = gap <= 0.01 and end.from_launch < missile.type.arming_distance + travel
		Missile.End.OUT_OF_ENERGY:
			# Its turn limit, worked out here from its type's numbers. These
			# launches fly in still air, so its speed over the ground is its
			# speed through the air.
			var speed: float = missile.velocity.length()
			var share: float = minf(speed / missile.type.turn_full_speed, 1.0)
			var most_g: float = missile.type.turn_g * share * share
			verified = missile.motor_ticks <= 0 and missile.age > missile.type.rail_drop_ticks \
				and most_g < 1.0 and missile.velocity.y < 0.0 and speed < (end.from_velocity as Vector3).length()
	return {"how": how, "verified": verified, "seconds": missile.age * DT, "from_launch": end.from_launch}


## One task's share of the shots at target jets. Each target flies straight
## at the missile's line, head on, offset to pass 0 to 5 m from where the
## missile will be: half are met inside the minimum arming distance (the
## missile is fired diving, so it reaches the ground soon after), half beyond
## it. Each is set up by flying the missile and the target alone first, so the
## two meet where they're meant to.
static func _target_shots(task: int, shared: Dictionary, out: Dictionary) -> void:
	var first: int = task * SHOTS_PER_TASK
	var last: int = mini(first + SHOTS_PER_TASK, KNIFE_FIGHT_SHOTS + ARMED_SHOTS)
	for k in range(first, last):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([SEED, "shot", k])
		var knife_fight: bool = k < KNIFE_FIGHT_SHOTS
		var airframe: String = "light_fighter" if rng.randf() < 0.6 else "heavy_interceptor"
		var meet_at: float = rng.randf_range(40.0, 280.0) if knife_fight else rng.randf_range(350.0, 4000.0)
		var path: float = deg_to_rad(rng.randf_range(-40.0, -25.0) if knife_fight else rng.randf_range(-20.0, 20.0))
		var heading: float = rng.randf_range(-PI, PI)
		var altitude: float = rng.randf_range(450.0, 650.0) if knife_fight else rng.randf_range(1500.0, 9000.0)
		var speed: float = rng.randf_range(500.0, 1100.0) * KMH
		var offset: float = rng.randf_range(0.0, 5.0)
		var offset_angle: float = rng.randf_range(-PI, PI)
		var target_speed: float = rng.randf_range(600.0, 900.0) * KMH
		var shot: Dictionary = _shoot_at_target(shared, airframe, Vector3(0.0, altitude, 0.0), heading, path, speed,
			meet_at, offset, offset_angle, target_speed)
		out["launches"] = out.get("launches", 0) + 1
		var ends: Array = out.get("ends", [])
		ends.append_array(shot.ends)
		out["ends"] = ends
		var armed_at: Array = out.get("armed_at", [])
		armed_at.append_array(shot.armed_at)
		out["armed_at"] = armed_at
		var passes: Array = out.get("passes", [])
		passes.append(shot.pass)
		out["passes"] = passes
		out["unended"] = out.get("unended", 0) + shot.unended


static func _shoot_at_target(shared: Dictionary, airframe: String, at: Vector3, heading: float, path: float,
		speed: float, meet_at: float, offset: float, offset_angle: float, target_speed: float) -> Dictionary:
	var flight := Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, path)
	var line: Vector3 = flight * Vector3.FORWARD
	var type_id: String = "light_fighter_base" if airframe == "light_fighter" else "heavy_interceptor_base"
	# The missile alone: where it is when it's meet_at from where it left the
	# rail, and when.
	var lone: RefCounted = SimWorld.new()
	lone.terrain.make_flat(-10000.0)
	var lone_type: int = lone.missile_type_index(type_id)
	_tune_type(lone.missile_types[lone_type], shared)
	var kick: Vector3 = flight * Vector3(0.0, -lone.missile_types[lone_type].ejection_speed, 0.0)
	var probe: RefCounted = lone.launch_missile(lone_type, -1, at, line * speed + kick, line)
	_seeker_off(probe)
	var meet_tick: int = 0
	while probe.position.distance_to(at) < meet_at and meet_tick < 120 * 30:
		lone.step([])
		meet_tick += 1
	var meet: Vector3 = probe.position
	var across: Vector3 = Missile.across_unit(Vector3.ZERO, line).rotated(line, offset_angle)
	# The target alone, flying the line back toward the shooter with a drone
	# pilot holding the climb or dive: how far it moves in meet_tick ticks.
	var target_flight := Quaternion(Vector3.UP, -(heading + PI)) * Quaternion(Vector3.RIGHT, -path)
	var drift: Vector3 = _target_drift(airframe, meet + across * offset, target_flight, -path, target_speed, meet_tick)
	# The real shot: the target starts where it will be at the meeting point
	# on time.
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(0.0)
	var target: RefCounted = JetFactory.create(airframe)
	var start: Vector3 = meet + across * offset - drift
	target.place(start, target_flight * Vector3.FORWARD * target_speed, target_flight)
	target.core_spool = 1.0
	target.afterburner = 1.0
	world.add_jet(target)
	target.measure(world)
	var pilot: RefCounted = _climb_pilot(target_flight, -path, target_speed)
	var type_index: int = world.missile_type_index(type_id)
	_tune_type(world.missile_types[type_index], shared)
	var missile: RefCounted = world.launch_missile(type_index, -1, at, line * speed + kick, line)
	_seeker_off(missile)
	var closest: float = INF
	var closest_from_launch: float = 0.0
	var closest_armed: bool = false
	var out: Dictionary = {"ends": [], "armed_at": [], "unended": 0}
	var seen_armed: bool = false
	var ticks: int = 0
	while not world.missiles.is_empty() and ticks < PATIENCE_TICKS:
		var before: Dictionary = {0: [target.position, target.orientation]}
		var from: Vector3 = missile.position
		var was_armed: bool = missile.armed
		world.step([pilot.fly(target)])
		ticks += 1
		# The closest the missile came to the target's hitboxes this tick,
		# along both paths, a step at a time.
		if from.distance_to(before[0][0]) < 60.0 or missile.position.distance_to(target.position) < 60.0:
			for i in HITBOX_STEPS + 1:
				var u: float = float(i) / HITBOX_STEPS
				var point: Vector3 = from.lerp(missile.position, u)
				var miss: float = HitboxCheck.distance(target, point, (before[0][0] as Vector3).lerp(target.position, u),
					(before[0][1] as Quaternion).slerp(target.orientation, u))
				if miss < closest:
					closest = miss
					closest_from_launch = point.distance_to(missile.launch_point)
					closest_armed = was_armed
		if missile.armed and not seen_armed:
			seen_armed = true
			out.armed_at.append(missile.position.distance_to(missile.launch_point))
		for end in world.missile_ends:
			if end.missile.armed and not seen_armed:
				seen_armed = true
				out.armed_at.append(end.missile.position.distance_to(end.missile.launch_point))
			out.ends.append(_check_end(world, end, before))
	out.unended = world.missiles.size()
	var fused: bool = not out.ends.is_empty() and out.ends[0].how == Missile.End.FUSE
	out["pass"] = {"closest": closest, "from_launch": closest_from_launch, "armed": closest_armed, "fused": fused,
		"meant": meet_at}
	return out


## Turns a missile's seeker off, so it holds its line: these shots test the
## fuse and its arming distance, and aim themselves.
static func _seeker_off(missile: RefCounted) -> void:
	if "lock_lost" in missile:
		missile.lock_lost = true


static func _tune_type(type: RefCounted, shared: Dictionary) -> void:
	if shared.body != null:
		type.body = shared.body
	if shared.arming >= 0.0:
		type.arming_distance = shared.arming


## A drone pilot holding a straight climb (or dive) at the target's heading
## and speed.
static func _climb_pilot(flight: Quaternion, climb: float, speed: float) -> RefCounted:
	var pilot: RefCounted = DronePilot.new()
	var forward: Vector3 = flight * Vector3.FORWARD
	pilot.heading = atan2(forward.x, -forward.z)
	pilot.speed = speed
	pilot.climb_angle = climb
	pilot.start(DronePilot.Move.CLIMB)
	return pilot


## How far a target jet moves in `ticks`, flown alone from `at` with the same
## pilot the real shot uses.
static func _target_drift(airframe: String, at: Vector3, flight: Quaternion, climb: float, speed: float, ticks: int) -> Vector3:
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(-10000.0)
	var jet: RefCounted = JetFactory.create(airframe)
	jet.place(at, flight * Vector3.FORWARD * speed, flight)
	jet.core_spool = 1.0
	jet.afterburner = 1.0
	world.add_jet(jet)
	jet.measure(world)
	var pilot: RefCounted = _climb_pilot(flight, climb, speed)
	for i in ticks:
		world.step([pilot.fly(jet)])
	return jet.position - at


## No timers: in 10,000 random launches, every missile ends by hitting,
## fusing, crashing or running out of energy, each checked against the world
## rather than taken from the sim's word. Control: a missile with a hidden
## 20 s timer that reports running out of energy is caught.
func test_no_timers() -> Dictionary:
	var batch: Dictionary = _launches()
	var counts: Dictionary = {}
	var unverified: int = 0
	var longest: float = 0.0
	for end in batch.ends:
		counts[end.how] = counts.get(end.how, 0) + 1
		if not end.verified:
			unverified += 1
		longest = maxf(longest, end.seconds)
	var ended: int = batch.ends.size()
	var passed: bool = batch.launches == LAUNCHES and ended == LAUNCHES and batch.unended == 0 and unverified == 0
	# The control runs a tenth as many launches: a hidden timer shows up fast.
	var control: Dictionary = _control_launches(TimedMissile, -1.0)
	var control_unverified: int = 0
	for end in control.ends:
		if not end.verified:
			control_unverified += 1
	var caught: bool = control_unverified > 0
	passed = passed and caught
	return {
		"name": "No timers",
		"passed": passed,
		"detail": "in %d random launches (from 100 to 10,000 m over the test range, 300 to 1,600 km/h, climbing or diving up to 60°, %d of them at target jets), every missile ended and each ending checked out against the world: %d fused at a target, %d crashed into the ground or a structure, %d ran out of energy (motor out, too slow to hold itself up, losing height and speed), %d struck a jet before arming (duds); %d endings didn't check out and %d missiles never ended; the longest flight lasted %.1f s; control: a missile with a hidden 20 s timer reported running out of energy %d times when it hadn't (%s)" % [
			batch.launches, KNIFE_FIGHT_SHOTS + ARMED_SHOTS, counts.get(Missile.End.FUSE, 0),
			counts.get(Missile.End.CRASH, 0), counts.get(Missile.End.OUT_OF_ENERGY, 0), counts.get(Missile.End.HIT, 0),
			unverified, batch.unended, longest, control_unverified, "caught" if caught else "NOT caught"],
	}


## A smaller batch for a control: one free-launch world and one task of shots.
func _control_launches(body: GDScript, arming: float) -> Dictionary:
	var shared: Dictionary = _shared(body, arming, FREE_PER_WORLD)
	var merged: Dictionary = {"ends": [], "armed_at": [], "unended": 0, "passes": [], "launches": 0}
	_free_launches(0, shared, merged)
	_target_shots(0, shared, merged)
	return merged


## Knife-fight range: in the same 10,000 launches, no fuse armed inside the
## minimum arming distance; every missile that passed within its fuse's outer
## edge of a target before flying that far passed without fusing, and those
## met beyond it fused. Control: fuses that arm at 100 m are caught.
func test_knife_fight_range() -> Dictionary:
	var batch: Dictionary = _launches()
	var nearest_arming: float = INF
	for d in batch.armed_at:
		nearest_arming = minf(nearest_arming, d)
	var close_unarmed: int = 0
	var close_unarmed_fused: int = 0
	var close_armed: int = 0
	var close_armed_fused: int = 0
	for p in batch.passes:
		if p.closest > 6.0:
			continue
		if p.from_launch < ARMING_DISTANCE_M:
			close_unarmed += 1
			if p.fused:
				close_unarmed_fused += 1
		else:
			close_armed += 1
			if p.fused:
				close_armed_fused += 1
	var passed: bool = nearest_arming >= ARMING_DISTANCE_M and 2 * batch.armed_at.size() > LAUNCHES \
		and 2 * close_unarmed >= KNIFE_FIGHT_SHOTS and close_unarmed_fused == 0 \
		and 2 * close_armed >= ARMED_SHOTS and close_armed_fused == close_armed
	var control: Dictionary = _control_launches(null, 100.0)
	var control_nearest: float = INF
	for d in control.armed_at:
		control_nearest = minf(control_nearest, d)
	var control_fused_close: int = 0
	for p in control.passes:
		if p.closest <= 6.0 and p.from_launch < ARMING_DISTANCE_M and p.fused:
			control_fused_close += 1
	var caught: bool = control_nearest < ARMING_DISTANCE_M
	passed = passed and caught
	return {
		"name": "Knife-fight range",
		"passed": passed,
		"detail": "in the same %d launches, %d fuses armed, the nearest %.1f m from where its missile left the rail (minimum arming distance %.0f m); %d missiles passed within 6 m of a target jet's hitboxes before flying %.0f m and %d of them fused; %d passed within 6 m of one beyond it and %d of them fused; control: fuses that arm at 100 m armed as near as %.1f m and fused on %d targets inside %.0f m (%s)" % [
			batch.launches, batch.armed_at.size(), nearest_arming, ARMING_DISTANCE_M, close_unarmed, ARMING_DISTANCE_M,
			close_unarmed_fused, close_armed, close_armed_fused, control_nearest, control_fused_close, ARMING_DISTANCE_M,
			"caught" if caught else "NOT caught"],
	}


# --- The magazine ----------------------------------------------------------

## Presses the missile button on every other tick for `seconds` and returns
## the ticks that launched a missile.
static func _hold_fire(world: RefCounted, seconds: float) -> Array[int]:
	var launches: Array[int] = []
	var input := SimInput.new()
	input.throttle = 0.9
	var start: int = world.tick
	for i in roundi(seconds * 120.0):
		input.buttons = FIRE if i % 2 == 0 else 0
		var before: int = world.next_missile_id
		world.step([input])
		if world.next_missile_id > before:
			launches.append(world.tick - 1 - start)
	return launches


## Three magazines' worth of firing with the trigger held: the magazine's
## size, every missile fired before it emptied, the gap each emptying left,
## and how many missiles each refill held.
static func _magazine_run(airframe: String, jet_script: GDScript = null) -> Dictionary:
	var jet: RefCounted
	if jet_script == null:
		jet = JetFactory.create(airframe)
	else:
		jet = jet_script.new()
		jet.configure(JetFactory.airframe_data(airframe), DataFiles.load_json(JetFactory.STORES_FILE))
	var world: RefCounted = TestWorlds.open_air(jet, 6000.0, 800.0 * KMH, false)
	var size: int = world.jets[0].magazine_size
	var window: float = size * RELOAD_S_PER_MISSILE
	var launches: Array[int] = _hold_fire(world, 3.0 * window + 6.0)
	# Group launches into magazines: a gap longer than half a second starts a new one.
	var magazines: Array = []
	var gaps: Array[float] = []
	var current: Array[int] = []
	for i in launches.size():
		if i > 0 and launches[i] - launches[i - 1] > 60:
			magazines.append(current)
			gaps.append((launches[i] - launches[i - 1]) * DT)
			current = []
		current.append(launches[i])
	magazines.append(current)
	return {"size": size, "window": window, "magazines": magazines, "gaps": gaps, "launches": launches.size()}


## Magazine: holding the trigger empties the magazine, then nothing fires for
## the full reload window (3 s per missile it holds), then it's full again,
## every time: total ammo never runs out. The gun that covers the window comes
## in Stage 11. Control: a magazine that tops itself up one missile at a time
## is caught.
func test_magazine() -> Dictionary:
	var passed: bool = true
	var parts: Array[String] = []
	for airframe in AIRFRAMES:
		var run: Dictionary = _magazine_run(airframe)
		var full_every_time: bool = run.magazines.size() >= 4
		for m in run.magazines.slice(0, run.magazines.size() - 1):
			full_every_time = full_every_time and m.size() == run.size
		var gaps_ok: bool = not run.gaps.is_empty()
		for g in run.gaps:
			gaps_ok = gaps_ok and g >= run.window and g <= run.window + 3.0 * DT
		passed = passed and full_every_time and gaps_ok
		var gap_low: float = run.gaps.min() if not run.gaps.is_empty() else 0.0
		var gap_high: float = run.gaps.max() if not run.gaps.is_empty() else 0.0
		parts.append("the %s's %d-missile magazine emptied %d times, each time with no missile for %.2f to %.2f s (its window %.0f s), and came back full every time" % [
			airframe.replace("_", " "), run.size, run.gaps.size(), gap_low, gap_high, run.window])
	var control: Dictionary = _magazine_run("light_fighter", TrickleReloadJet)
	var control_gap: float = control.gaps.min() if not control.gaps.is_empty() else 0.0
	var caught: bool = control.gaps.is_empty() or control_gap < control.window
	passed = passed and caught
	return {
		"name": "Magazine",
		"passed": passed,
		"detail": "with the trigger held: %s; total ammo never ran out (the gun that covers the window comes in Stage 11); control: a magazine that tops itself up one missile at a time fired again %.2f s after emptying (%s)" % [
			"; ".join(parts), control_gap, "caught" if caught else "NOT caught"],
	}


# --- Replay ------------------------------------------------------------------

## Missiles replay exactly (not in the gate; the foundation's promise kept): a
## minute of a dogfight over the test range with missiles fired throughout,
## replayed from its inputs, ends with every jet and missile where it was, to
## the bit; and a rewind to a tick with missiles in flight re-simulates the
## rest exactly. Control: the same flight with one press of the button moved a
## tick later ends differently.
func test_missiles_replay_exactly() -> Dictionary:
	var recording: RefCounted = InputPatterns.airborne_flight(1, 60 * SimConstants.TICK_RATE, 7007)
	var ticks: int = recording.tick_count()
	var flats: Array = []
	for i in ticks:
		var flat: PackedFloat32Array = recording.flat_at(i)
		# A press of the missile button every 2 s.
		if i % 240 == 0:
			flat[4] = float(int(flat[4]) | FIRE)
		flats.append(flat)
	var first: RefCounted = TestWorlds.jets(1)
	var middle := PackedFloat64Array()
	var most_in_flight: int = 0
	for i in ticks:
		if i == HALF_FLIGHT:
			middle = first.snapshot()
		first.step_flat(flats[i])
		most_in_flight = maxi(most_in_flight, first.missiles.size())
	var end_state: PackedFloat64Array = first.snapshot()
	var replay: RefCounted = TestWorlds.jets(1)
	for i in ticks:
		replay.step_flat(flats[i])
	var same: bool = replay.snapshot() == end_state
	var rewound: RefCounted = TestWorlds.jets(1)
	rewound.restore(middle)
	var in_flight_at_rewind: int = rewound.missiles.size()
	for i in range(HALF_FLIGHT, ticks):
		rewound.step_flat(flats[i])
	var rewind_same: bool = rewound.snapshot() == end_state
	var moved: RefCounted = TestWorlds.jets(1)
	for i in ticks:
		var flat: PackedFloat32Array = flats[i].duplicate()
		# The press at 58 s, a tick late: that missile is still in flight at the end.
		if i == LATE_PRESS:
			flat[4] = float(int(flat[4]) & ~FIRE)
		if i == LATE_PRESS + 1:
			flat[4] = float(int(flat[4]) | FIRE)
		moved.step_flat(flat)
	var caught: bool = moved.snapshot() != end_state
	var airborne: bool = not first.jets[0].crashed
	return {
		"name": "Missiles replay exactly",
		"passed": same and rewind_same and in_flight_at_rewind > 0 and caught and airborne,
		"detail": "a minute of a dogfight over the test range firing %d missiles (up to %d in flight at once), replayed from its inputs, ended %s; rewound to the middle with %d missiles in flight, it re-simulated the rest %s; control: the same flight with one press of the button a tick later %s" % [
			first.next_missile_id - 1, most_in_flight, "identical to the bit" if same else "DIFFERENT",
			in_flight_at_rewind, "exactly" if rewind_same else "DIFFERENTLY",
			"ended differently, and was caught" if caught else "ended the same: NOT caught"],
	}


# --- Wind ----------------------------------------------------------------------

## One missile of the light fighter's base type, launched at 5,000 m in open
## air, moving 250 m/s north through the air, and watched for up to 10 s.
## `wind` blows the same at every height. Returns where it went over the
## ground, its speed through the air, and how long it was watched.
static func _wind_shot(wind: Vector3, body: GDScript = null) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(-10000.0)
	if wind != Vector3.ZERO:
		world.wind.configure([{"altitude": 0.0, "wind": [wind.x, wind.y, wind.z]}])
	var type_index: int = world.missile_type_index("light_fighter_base")
	if body != null:
		world.missile_types[type_index].body = body
	var start := Vector3(0.0, 5000.0, 0.0)
	var line := Vector3.FORWARD
	var missile: RefCounted = world.launch_missile(type_index, -1, start, line * 250.0 + wind, line)
	var ticks: int = 0
	while ticks < WIND_WATCH_TICKS and world.missile_ends.is_empty():
		world.step([])
		ticks += 1
	return {"moved": missile.position - start, "air_speed": missile.air_speed(), "seconds": ticks * DT}


## Missiles ride the wind (not in the gate; the air's promise kept): the air
## carries a missile as it carries every jet. Fired across a steady crosswind,
## a missile flies the same flight through the air as in calm air, and over the
## ground it drifts downwind by exactly the wind's own drift. Control: a
## missile deaf to the wind is caught.
func test_missiles_ride_the_wind() -> Dictionary:
	var calm: Dictionary = _wind_shot(Vector3.ZERO)
	var windy: Dictionary = _wind_shot(CROSSWIND)
	var expected: Vector3 = CROSSWIND * windy.seconds
	var drift: Vector3 = windy.moved - calm.moved
	var drift_error: float = drift.distance_to(expected)
	var speed_gap: float = absf(windy.air_speed - calm.air_speed)
	var watched: bool = windy.seconds == calm.seconds and windy.seconds >= WIND_WATCH_TICKS * DT
	var control: Dictionary = _wind_shot(CROSSWIND, WindDeafMissile)
	var control_drift: Vector3 = control.moved - calm.moved
	var control_error: float = control_drift.distance_to(CROSSWIND * control.seconds)
	var caught: bool = control_error > 10.0
	var speed_note: String = "under 0.001 m/s" if speed_gap < 0.001 else "only %.3f m/s" % speed_gap
	var drift_note: String = "under 1 cm" if drift_error < 0.01 else "only %.2f m" % drift_error
	return {
		"name": "Missiles ride the wind",
		"passed": watched and drift_error < 0.01 and speed_gap < 0.001 and caught,
		"detail": "fired north across a steady %.0f km/h crosswind at 5,000 m and watched %.0f s, a missile flew the same flight through the air as in calm air (its speed through the air matched to %s) and drifted %.1f m downwind over the ground, the wind's own drift to %s; control: a missile deaf to the wind drifted %.1f m, %.1f m short of the wind's drift (%s)" % [
			CROSSWIND.length() * 3.6, windy.seconds, speed_note, drift.dot(CROSSWIND.normalized()), drift_note,
			control_drift.dot(CROSSWIND.normalized()), control_error, "caught" if caught else "NOT caught"],
	}
