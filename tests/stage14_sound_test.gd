## Stage 14 gate: sound and feedback. Every sound and effect is worked out
## from the sim's state, tick by tick, in game/feedback: a missile's smoke
## trail ends on the tick its motor burns out; a missile that passes inside
## the True Star's near-miss range without its fuse firing plays the snap for
## that jet's pilot, and none farther out does; and nothing runs on a clock of
## its own, so the same flight sounds and looks the same at any frame rate and
## in a replay.
##
## Not here yet: the rattle of fragments from a missile's blast. It's wired
## (any structure a part loses that no round explains rattles), and waits for
## Kish's blasts to hand their damage to the jets.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimInput = preload("res://sim/sim_input.gd")
const FixedStepDriver = preload("res://sim/fixed_step_driver.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const Gunsight = preload("res://sim/bodies/gunsight.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const Feedback = preload("res://game/feedback/feedback.gd")
const MissileSmoke = preload("res://game/feedback/missile_smoke.gd")
const NearMisses = preload("res://game/feedback/near_misses.gd")
const ClockSmoke = preload("res://tests/controls/clock_smoke.gd")
const AfterTickSmoke = preload("res://tests/controls/after_tick_smoke.gd")
const TickEndNearMisses = preload("res://tests/controls/tick_end_near_misses.gd")
const FuseDeafNearMisses = preload("res://tests/controls/fuse_deaf_near_misses.gd")
const FrameClockFeedback = preload("res://tests/controls/frame_clock_feedback.gd")

const STAGE: String = "Stage 14: Sound and feedback"
const TESTS: Array[String] = [
	"test_smoke_ends_at_burnout",
	"test_near_miss_snap",
	"test_no_separate_timers",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const FIRE_GUN: int = 32
const MISSILE_TYPES: Array[String] = ["light_fighter_base", "heavy_interceptor_base"]
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]

## Smoke: the gate's 1,000 launches, a world of them at a time; each world
## flies until every missile has ended or had its motor out for a second.
const LAUNCHES: int = 1000
const LAUNCHES_PER_WORLD: int = 100
const CONTROL_LAUNCHES: int = 100
const SMOKE_SEED: int = 1414
const AFTER_BURNOUT_TICKS: int = 120
const SMOKE_PATIENCE_TICKS: int = 120 * 30

## Near misses. Formations: wingmen ahead of a missile coming off a rail in
## their midst, each placed to be passed 0 to 30 m off.
const SNAP_SEED: int = 1415
const FORMATION_WORLDS: int = 20
const GROUPS_PER_WORLD: int = 10
const WINGMEN: int = 3
const GROUP_SPACING_M: float = 5000.0
const FORMATION_TICKS: int = 200
## Missiles counted as the passed jet's own, met head-on 0 to 30 m off: a
## missile never chases or fuses on the jet it's counted to, so these passes
## are pure geometry, and fast.
const OWN_SHOTS: int = 150
## Missiles fired at a target, met head-on 0 to 15 m off, armed.
const TARGET_SHOTS: int = 60
const HEAD_ON_TICKS: int = 700
const QUIET_BAND_M: float = 30.0
## The pass finder looks at a missile and a jet in a tick only when they come
## within this of each other, m; it finds their closest point by sampling the
## tick this finely.
const NEAR_M: float = 200.0
const SAMPLES: int = 1000
## The coverage that makes the check mean something.
const ENOUGH_SNAPS: int = 100
const ENOUGH_QUIET: int = 100
const ENOUGH_FUSED: int = 10

## No timers: one 6 s fight, played at several frame pacings and replayed.
const FLIGHT_TICKS: int = 720
const FIGHT_SPEED: float = 750.0 * KMH
const FIRE_FROM_TICK: int = 30
const FIRE_UNTIL_TICK: int = 150
const TURN_TICK: int = 180
## Just past the pilot's 7 G onset, so the jet holds it long enough in the
## 6 s to strain the pilot: a harder pull bleeds the speed that holds it.
const TURN_G: float = 7.5
const BOOM_AT_S: float = 1.5
const BOOM_OFFSET_M: float = 150.0
const SNAP_AT_TICK: int = 240
const SNAP_OFFSET_M: float = 8.0
const FUSE_AT_TICK: int = 420
const FUSE_OFFSET_M: float = 2.0
const FAR_EAST_M: float = 6000.0
const FIGHT_ALTITUDE: float = 3000.0
## A wind down the jets' tracks, stronger with height, to carry the smoke.
const FIGHT_WIND: Array = [{"altitude": 0.0, "wind": [0.0, 0.0, 6.0]}, {"altitude": 6000.0, "wind": [0.0, 0.0, 12.0]}]

## The audit: reading any clock, or a timer, anywhere in the game's code; and
## in the feedback that decides every sound and effect, random numbers or the
## frame's time too.
const CLOCKS: Array[String] = [
	"Time.get_ticks", "Time.get_unix", "Time.get_time", "Time.get_date", "Time.get_datetime",
	"OS.get_ticks", "Timer.new", "\"Timer\"", "create_timer",
	"Engine.get_frames_drawn", "Engine.get_process_frames", "Engine.get_physics_frames",
]
const FEEDBACK_ONLY: Array[String] = ["randf", "randi", "randomize", "RandomNumberGenerator", "delta", "_process", "_physics_process"]


# --- Smoke ends at burnout ---

## In 1,000 launches, each smoke trail starts on its motor's first tick and
## ends on the exact tick it burns out, or where the missile ended if that
## came first, with a puff where the missile was on every tick the motor
## burned and none after. The missiles are launched as if from jets anywhere
## over the test range, as in Stage 7, with no jets about to steer for.
func test_smoke_ends_at_burnout() -> Dictionary:
	var shared: Dictionary = {
		"terrain": TestWorlds.test_range_terrain(),
		"map": DataFiles.load_json(TestWorlds.TEST_RANGE_MAP),
		"settings": DataFiles.load_json(Feedback.FEEDBACK_FILE).get("missile_smoke", {}),
	}
	var real: Dictionary = _smoke_tally()
	for w in ceili(float(LAUNCHES) / LAUNCHES_PER_WORLD):
		var first: int = w * LAUNCHES_PER_WORLD
		_smoke_world(shared, first, mini(first + LAUNCHES_PER_WORLD, LAUNCHES), MissileSmoke, real)
	var clock: Dictionary = _smoke_tally()
	_smoke_world(shared, 0, CONTROL_LAUNCHES, ClockSmoke, clock)
	var after: Dictionary = _smoke_tally()
	_smoke_world(shared, 0, CONTROL_LAUNCHES, AfterTickSmoke, after)
	var clock_caught: bool = clock.wrong > 0
	var after_caught: bool = after.wrong > 0
	var passed: bool = real.launches == LAUNCHES and real.wrong == 0 and real.unfinished == 0 \
		and clock_caught and after_caught
	return {
		"name": "Smoke ends at burnout",
		"passed": passed,
		"detail": "in %d launches (from 100 to 10,000 m over the test range, 300 to 1,600 km/h, climbing or diving up to 60°), every smoke trail started on its motor's first tick and ended on its last, with a puff where the missile was on each of the %d ticks the motors burned and none after: %d motors burned out in flight, %d missiles ended with the motor still burning (their trails end where they did) and %d ended before the motor lit and left no smoke; %d trails wrong%s; controls: smoke on a clock from launch got %d of %d trails wrong, and smoke read from the motor once each tick was over got %d of %d wrong (it misses the motor's last tick), and %s" % [
			real.launches, real.burn_ticks, real.burned_out, real.ended_burning, real.never_lit, real.wrong,
			"" if real.first_wrong == "" else " (" + real.first_wrong + ")",
			clock.wrong, clock.launches, after.wrong, after.launches,
			"both were caught" if clock_caught and after_caught else "NOT both caught"],
	}


static func _smoke_tally() -> Dictionary:
	return {"launches": 0, "burn_ticks": 0, "burned_out": 0, "ended_burning": 0, "never_lit": 0,
		"wrong": 0, "unfinished": 0, "first_wrong": ""}


## One world of launches, watched by a smoke script, with the truth kept here
## from each missile's motor: the ticks its burn time dropped, and where the
## missile was on the last of them.
static func _smoke_world(shared: Dictionary, first: int, last: int, smoke_script: GDScript, out: Dictionary) -> void:
	var world: RefCounted = SimWorld.new()
	world.terrain = shared.terrain
	world.structures.configure(shared.map)
	var types: Array[int] = []
	for type_id in MISSILE_TYPES:
		types.append(world.missile_type_index(type_id))
	for i in range(first, last):
		_launch_anywhere(world, types, i)
	out.launches += last - first
	var smoke: RefCounted = smoke_script.new().configure(shared.settings)
	smoke.observe(world)
	var motor: Dictionary = {}
	for missile in world.missiles:
		motor[missile.id] = missile.motor_ticks
	var burns: Dictionary = {}  # id -> [first tick, last tick, ticks, where on the last]
	var laid: Dictionary = {}  # id -> the same, from the smoke's puffs
	var ended: Dictionary = {}
	var out_at: Dictionary = {}  # id -> the tick its motor went out
	var ticks: int = 0
	while ticks < SMOKE_PATIENCE_TICKS:
		world.step([])
		ticks += 1
		var tick: int = world.tick
		var moved: Array = []
		for missile in world.missiles:
			moved.append([missile, missile.position])
		for end in world.missile_ends:
			moved.append([end.missile, end.at])
			ended[end.id] = tick
		for pair in moved:
			var missile: RefCounted = pair[0]
			if missile.motor_ticks < motor[missile.id]:
				var burn: Array = burns.get(missile.id, [tick, tick, 0, Vector3.ZERO])
				burn[1] = tick
				burn[2] += 1
				burn[3] = pair[1]
				burns[missile.id] = burn
				if missile.motor_ticks <= 0:
					out_at[missile.id] = tick
			motor[missile.id] = missile.motor_ticks
		smoke.step(world)
		for id in smoke.last_tick:
			if smoke.last_tick[id] != tick:
				continue
			var trail: RefCounted = smoke.trails[id]
			var puff: Array = laid.get(id, [smoke.first_tick[id], tick, 0, Vector3.ZERO])
			puff[1] = tick
			puff[2] += 1
			puff[3] = trail.points[trail.size() - 1]
			laid[id] = puff
		var finished: int = 0
		for id in motor:
			if ended.has(id) or (out_at.has(id) and tick - out_at[id] >= AFTER_BURNOUT_TICKS):
				finished += 1
		if finished == motor.size():
			break
	for id in motor:
		if not ended.has(id) and not out_at.has(id):
			out.unfinished += 1
		var burn: Array = burns.get(id, [])
		var puff: Array = laid.get(id, [])
		var right: bool = false
		if burn.is_empty():
			out.never_lit += 1
			right = puff.is_empty()
		else:
			out.burn_ticks += burn[2]
			if out_at.has(id):
				out.burned_out += 1
			else:
				out.ended_burning += 1
			right = not puff.is_empty() and puff[0] == burn[0] and puff[1] == burn[1] and puff[2] == burn[2] \
				and puff[3] == burn[3]
		if not right:
			out.wrong += 1
			if out.first_wrong == "":
				out.first_wrong = "missile %d: motor burned on ticks %s, smoke laid on %s" % [
					id, _span(burn), _span(puff)]


static func _span(record: Array) -> String:
	return "none" if record.is_empty() else "%d to %d (%d puffs)" % [record[0], record[1], record[2]]


## A missile fired as if from a jet anywhere over the test range: 100 to
## 10,000 m, 300 to 1,600 km/h, climbing or diving up to 60°, nose up to 15°
## off the flight path, at any bank. The same spread as Stage 7's launches.
static func _launch_anywhere(world: RefCounted, types: Array[int], i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SMOKE_SEED, i])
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


# --- The near-miss snap ---

## Every pass of a missile inside the near-miss range of a jet, with its fuse
## not firing, plays the snap for that jet's pilot, and no pass farther out
## does. Passes are found here on their own: for every missile and jet, each
## tick, by sampling their straight-line motion through the tick, and a pass
## is where they stop closing. Three kinds of pass: missiles coming off a
## rail in the midst of a formation (slow, unarmed), missiles met head-on by
## the jet they're counted to (fast, pure geometry), and missiles fired at a
## target (armed, so the fuse fires inside its outer edge).
func test_near_miss_snap() -> Dictionary:
	var range_m: float = float(DataFiles.load_json(Feedback.FEEDBACK_FILE)["near_miss_snap_m"])
	var tally: Dictionary = {
		"snaps": 0, "formation": 0, "own": 0, "target": 0, "fused": 0, "quiet": 0,
		"wrong": [0, 0, 0], "example": "",
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = SNAP_SEED
	for w in FORMATION_WORLDS:
		_watch_passes(_formation_world(rng), FORMATION_TICKS, range_m, "formation", tally)
	for s in OWN_SHOTS:
		_watch_passes(_head_on_world(rng, true), HEAD_ON_TICKS, range_m, "own", tally)
	for s in TARGET_SHOTS:
		_watch_passes(_head_on_world(rng, false), HEAD_ON_TICKS, range_m, "target", tally)
	var enough: bool = tally.snaps >= ENOUGH_SNAPS and tally.quiet >= ENOUGH_QUIET and tally.fused >= ENOUGH_FUSED
	var tick_end_caught: bool = tally.wrong[1] > 0
	var fuse_deaf_caught: bool = tally.wrong[2] > 0
	var passed: bool = tally.wrong[0] == 0 and enough and tick_end_caught and fuse_deaf_caught
	return {
		"name": "Near-miss snap",
		"passed": passed,
		"detail": "%d passes inside %.0f m (the True Star's near-miss range) with the fuse not firing all played the snap for the jet passed: %d by missiles coming off a rail amid a formation, %d by missiles met head-on by the jet they're counted to, %d by armed missiles missing their targets; %d passes where the fuse fired inside the range played none, and %d passes from %.0f to %.0f m played none; %d snaps wrong%s%s; controls: checking only at the end of each tick got %d wrong, and ignoring the fuse got %d wrong, and %s" % [
			tally.snaps, range_m, tally.formation, tally.own, tally.target, tally.fused, tally.quiet,
			range_m, QUIET_BAND_M, tally.wrong[0], "" if tally.example == "" else " (" + tally.example + ")",
			"" if enough else " (NOT enough passes to check: need %d snaps, %d quiet and %d fused)" % [ENOUGH_SNAPS, ENOUGH_QUIET, ENOUGH_FUSED],
			tally.wrong[1], tally.wrong[2], "both were caught" if tick_end_caught and fuse_deaf_caught else "NOT both caught"],
	}


## Flies a world, with the real snap and the two controls listening, and
## finds every pass on its own. Tallies what each got wrong.
static func _watch_passes(world: RefCounted, max_ticks: int, range_m: float, kind: String, tally: Dictionary) -> void:
	var detectors: Array = [
		NearMisses.new().configure(range_m),
		TickEndNearMisses.new().configure(range_m),
		FuseDeafNearMisses.new().configure(range_m),
	]
	for detector in detectors:
		detector.observe(world)
	var heard: Array = [{}, {}, {}]  # per detector: "missile:jet" -> ticks it snapped
	var passes: Array = []
	var missile_at: Dictionary = {}
	var jet_at := PackedVector3Array()
	var closing: Dictionary = {}
	var cleared: Dictionary = {}
	for jet in world.jets:
		jet_at.append(jet.position)
	for missile in world.missiles:
		missile_at[missile.id] = missile.position
	for t in max_ticks:
		if world.missiles.is_empty():
			break
		world.step([])
		for k in detectors.size():
			detectors[k].step(world)
			for snap in detectors[k].snaps:
				var key: String = "%d:%d" % [snap.missile, snap.jet]
				var ticks: Array = heard[k].get(key, [])
				ticks.append(world.tick)
				heard[k][key] = ticks
		var moved: Array = []
		for missile in world.missiles:
			moved.append([missile, missile.position, 1.0, false])
		for end in world.missile_ends:
			moved.append([end.missile, end.at, end.share, end.how == Missile.End.FUSE])
		for m in moved:
			var missile: RefCounted = m[0]
			var a0: Vector3 = missile_at[missile.id]
			var a1: Vector3 = m[1]
			missile_at[missile.id] = a1
			for j in world.jets.size():
				var jet: RefCounted = world.jets[j]
				if jet.crashed:
					continue
				var b0: Vector3 = jet_at[j]
				var b1: Vector3 = b0.lerp(jet.position, m[2])
				var key: String = "%d:%d" % [missile.id, j]
				var r0: Vector3 = a0 - b0
				var r1: Vector3 = a1 - b1
				var launcher: bool = j == missile.launcher
				var was_clear: bool = cleared.has(key)
				if launcher and r1.length() > range_m:
					cleared[key] = true
				if minf(r0.length(), r1.length()) - (r1 - r0).length() > NEAR_M:
					closing.erase(key)
					continue
				var closing_at_start: bool = r0.lerp(r1, 0.001).length() < r0.length()
				var opening_at_end: bool = r1.length() > r0.lerp(r1, 0.999).length()
				var was_closing: bool = closing.get(key, false)
				closing[key] = not opening_at_end
				# A fuse fires at the closest point: that ends the pass too.
				if not ((was_closing or closing_at_start) and (opening_at_end or m[3])):
					continue
				var nearest: float = INF
				for i in SAMPLES + 1:
					nearest = minf(nearest, r0.lerp(r1, float(i) / SAMPLES).length())
				passes.append({"key": key, "tick": world.tick, "distance": nearest, "fused": m[3],
					"rail": launcher and not was_clear})
		for j in world.jets.size():
			jet_at[j] = world.jets[j].position
	for p in passes:
		var expected: bool = p.distance <= range_m and not p.fused and not p.rail
		if expected:
			tally.snaps += 1
			tally[kind] += 1
		elif p.fused and p.distance <= range_m:
			tally.fused += 1
		elif p.distance > range_m and p.distance <= QUIET_BAND_M:
			tally.quiet += 1
		for k in detectors.size():
			# A control may snap on the way in, before the closest point.
			var early: int = 1 if k == 0 else 60
			var played: bool = false
			for snapped in heard[k].get(p.key, []):
				if snapped >= p.tick - early and snapped <= p.tick + 1:
					played = true
			if played != expected:
				tally.wrong[k] += 1
				if k == 0 and tally.example == "":
					tally.example = "a %s pass %.2f m off %s" % [kind, p.distance, "played no snap" if expected else "snapped"]
	# Snaps with no pass of that missile and jet at all.
	for k in detectors.size():
		var early: int = 1 if k == 0 else 60
		for key in heard[k]:
			for snapped in heard[k][key]:
				var explained: bool = false
				for p in passes:
					if p.key == key and snapped >= p.tick - early and snapped <= p.tick + 1:
						explained = true
				if not explained:
					tally.wrong[k] += 1
					if k == 0 and tally.example == "":
						tally.example = "a snap for %s on tick %d with no pass then" % [key, snapped]


## Formation worlds: groups 5 km apart, abeam, each a missile coming off a
## rail with three wingmen just ahead, placed from the missile's own path
## (flown alone first) to be passed 0 to 30 m off.
static func _formation_world(rng: RandomNumberGenerator) -> RefCounted:
	var world: RefCounted = _flat_world()
	for g in GROUPS_PER_WORLD:
		var speed: float = rng.randf_range(500.0, 900.0) * KMH
		var launch := Vector3(g * GROUP_SPACING_M, rng.randf_range(1500.0, 8000.0), 0.0)
		var type_id: String = MISSILE_TYPES[rng.randi() % MISSILE_TYPES.size()]
		var type_index: int = world.missile_type_index(type_id)
		var start_velocity := Vector3(0.0, -world.missile_types[type_index].ejection_speed, -speed)
		var path: Array = _solo_path(type_id, launch, start_velocity, 120)
		# In the formation's frame: where the missile is against its wingmen.
		for k in path.size():
			path[k] = path[k] - launch - Vector3(0.0, 0.0, -speed) * (k * DT)
		for m in WINGMEN:
			var along: float = rng.randf_range(15.0, 60.0)
			var k: int = 1
			while k < path.size() - 1 and -path[k].z < along:
				k += 1
			var way: Vector3 = (path[k] - path[k - 1]).normalized()
			var off: Vector3 = _across(way, rng.randf_range(-PI, PI)) * rng.randf_range(0.0, QUIET_BAND_M)
			var jet: RefCounted = JetFactory.create(AIRFRAMES[rng.randi() % AIRFRAMES.size()])
			world.add_jet(jet)
			_place_level(world, jet, launch + path[k] + off, Vector3(0.0, 0.0, -speed))
		world.launch_missile(type_index, -1, launch, start_velocity, Vector3.FORWARD)
	return world


## A missile and a jet meeting head-on: the jet placed from the missile's own
## path (flown alone first) to meet it 1.7 to 3.5 s after launch. `own`: the
## missile is counted to the jet, passing 0 to 30 m off; otherwise the jet is
## its target, 0 to 15 m off.
static func _head_on_world(rng: RandomNumberGenerator, own: bool) -> RefCounted:
	var world: RefCounted = _flat_world()
	var type_id: String = MISSILE_TYPES[rng.randi() % MISSILE_TYPES.size()]
	var type_index: int = world.missile_type_index(type_id)
	var speed: float = rng.randf_range(600.0, 1100.0) * KMH
	var launch := Vector3(0.0, rng.randf_range(2000.0, 6000.0), 0.0)
	var start_velocity := Vector3(0.0, -world.missile_types[type_index].ejection_speed, -speed)
	var path: Array = _solo_path(type_id, launch, start_velocity, 600)
	var meet: int = rng.randi_range(200, maxi(201, mini(420, path.size() - 2)))
	var way: Vector3 = (path[meet] - path[meet - 1]).normalized()
	var off: Vector3 = _across(way, rng.randf_range(-PI, PI)) * rng.randf_range(0.0, QUIET_BAND_M if own else 15.0)
	var velocity := Vector3(0.0, 0.0, rng.randf_range(500.0, 900.0) * KMH)
	var jet: RefCounted = JetFactory.create(AIRFRAMES[rng.randi() % AIRFRAMES.size()])
	world.add_jet(jet)
	_place_level(world, jet, path[meet] + off - velocity * (meet * DT), velocity)
	world.launch_missile(type_index, 0 if own else -1, launch, start_velocity, Vector3.FORWARD)
	return world


## Where a missile flies on its own, tick by tick, launch first.
static func _solo_path(type_id: String, launch: Vector3, start_velocity: Vector3, ticks: int) -> Array:
	var world: RefCounted = _flat_world()
	var line: Vector3 = Vector3(start_velocity.x, 0.0, start_velocity.z).normalized()
	world.launch_missile(world.missile_type_index(type_id), -1, launch, start_velocity, line)
	var path: Array = [launch]
	for k in ticks:
		world.step([])
		if world.missiles.is_empty():
			break
		path.append(world.missiles[0].position)
	return path


## A unit vector square to `way`, at an angle round it.
static func _across(way: Vector3, angle: float) -> Vector3:
	var side: Vector3 = way.cross(Vector3.UP).normalized()
	var up: Vector3 = side.cross(way).normalized()
	return side * cos(angle) + up * sin(angle)


static func _flat_world() -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(0.0)
	return world


## Puts a jet in level flight with a velocity, nose up by the angle of attack
## that holds 1 G, engine at military power.
static func _place_level(world: RefCounted, jet: RefCounted, at: Vector3, velocity: Vector3) -> void:
	var speed: float = velocity.length()
	_place(world, jet, at, speed, atan2(velocity.x, -velocity.z), asin(clampf(velocity.y / speed, -1.0, 1.0)))


## Puts a jet on a straight flight path (heading, climb angle), nose up by the
## angle of attack that holds it there, engine at military power.
static func _place(world: RefCounted, jet: RefCounted, at: Vector3, speed: float, heading: float, path: float) -> void:
	var velocity := Vector3(sin(heading) * cos(path), sin(path), -cos(heading) * cos(path)) * speed
	var turn := Quaternion(Vector3.UP, -heading)
	jet.place(at, velocity, turn * Quaternion(Vector3.RIGHT, path))
	jet.core_spool = 1.0
	jet.measure(world)
	var needed: float = jet.mass * 9.80665 * cos(path) / maxf(jet.dynamic_pressure * jet.wing_area, 1.0)
	var a: float = 0.0
	while a < 20.0 and jet.lift.at(a) * jet.lift_mach.at(jet.mach) < needed:
		a += 0.05
	jet.place(at, velocity, turn * Quaternion(Vector3.RIGHT, path + deg_to_rad(a)))
	jet.core_spool = 1.0
	jet.measure(world)


## Sits a shooter behind its target on the same path, at its own trim, just
## low enough and far enough across that its trimmed gun line lies along the
## gunsight's aim.
static func _sit_in_trail(world: RefCounted, shooter: RefCounted, target: RefCounted, range_m: float) -> void:
	var speed: float = target.velocity.length()
	var ahead: Vector3 = target.velocity / speed
	var right: Vector3 = ahead.cross(Vector3.UP).normalized()
	var up: Vector3 = right.cross(ahead)
	var heading: float = atan2(ahead.x, -ahead.z)
	var path: float = asin(clampf(ahead.y, -1.0, 1.0))
	var low: float = 0.0
	var side: float = 0.0
	for k in 6:
		_place(world, shooter, target.position - ahead * range_m - up * low - right * side, speed, heading, path)
		var sight: Dictionary = Gunsight.solve(world, shooter, target)
		var line: Vector3 = shooter.orientation * Vector3.FORWARD
		low += range_m * tan(asin(clampf(line.dot(up), -1.0, 1.0)) - asin(clampf(sight.aim.dot(up), -1.0, 1.0)))
		side += range_m * tan(asin(clampf(line.dot(right), -1.0, 1.0)) - asin(clampf(sight.aim.dot(right), -1.0, 1.0)))


# --- No separate timers ---

## One 6 s fight with every kind of sound and effect in it, played at 60, 30
## and 144 frames a second, on uneven frames with stalls, and replayed from
## its recording: every one gives the same sounds on the same ticks, and the
## same cockpit sound and smoke on every tick. And no game script reads a
## clock or starts a timer.
func test_no_separate_timers() -> Dictionary:
	var reference: Dictionary = _timer_run(Feedback, _even_frames(60.0), [])
	var runs: Dictionary = {
		"30 fps": _timer_run(Feedback, _even_frames(30.0), []),
		"144 fps": _timer_run(Feedback, _even_frames(144.0), []),
		"uneven frames with stalls": _timer_run(Feedback, _uneven_frames(), []),
		"a replay from its recording": _timer_run(Feedback, PackedFloat64Array(), reference.inputs),
	}
	var different: Array = []
	for run_name in runs:
		var at: int = _first_difference(reference.log, runs[run_name].log)
		if at >= 0:
			different.append("%s from tick %d" % [run_name, at])
	var control_60: Dictionary = _timer_run(FrameClockFeedback, _even_frames(60.0), [])
	var control_30: Dictionary = _timer_run(FrameClockFeedback, _even_frames(30.0), [])
	var control_at: int = _first_difference(control_60.log, control_30.log)
	var control_caught: bool = control_at >= 0
	var findings: Array = _audit_game()
	var planted_text: String = FileAccess.get_file_as_string("res://game/feedback/feedback.gd")
	planted_text += "\nvar started: int = Time.get_ticks_msec()\n"
	var planted: Array = _audit_text("game/feedback/feedback.gd with a clock read planted in it", planted_text, true)
	var audit_caught: bool = not planted.is_empty()
	var s: Dictionary = reference.stats
	var kinds: Dictionary = s.kinds
	var everything: bool = kinds.get(Feedback.Kind.SNAP, 0) > 0 and kinds.get(Feedback.Kind.BOOM, 0) > 0 \
		and kinds.get(Feedback.Kind.CLANG, 0) > 0 and s.smoke_puffs > 0 and s.damage_puffs > 0 \
		and s.max_strain >= 0.3 and s.gun_ticks > 0 and s.max_buffet > 0.0
	var passed: bool = different.is_empty() and findings.is_empty() and control_caught and audit_caught and everything
	var sounds: int = 0
	for kind in kinds:
		sounds += kinds[kind]
	return {
		"name": "No separate timers",
		"passed": passed,
		"detail": "one 6 s fight over flat ground, in a wind, with four jets (%d clangs from a gun pass and %d ticks of the gun firing, %d booms from a jet passing at Mach %.1f, %d snaps, %d blasts heard, %d puffs of missile smoke and %d of damage smoke, up to %.1f G with the pilot straining to %.0f%% and the buffet to %.0f%%) gave the same %d sounds on the same ticks, and the same cockpit sound and smoke on every one of %d ticks, at 60, 30 and 144 frames a second, on uneven frames with stalls and in a replay from its recording%s; an audit of every game script found %s; %s; controls: a G-suit hiss that fades on the frame's time differed between 60 and 30 frames a second (from tick %d), and a clock read planted in the feedback code was found, and %s" % [
			kinds.get(Feedback.Kind.CLANG, 0), s.gun_ticks, kinds.get(Feedback.Kind.BOOM, 0), s.boom_mach,
			kinds.get(Feedback.Kind.SNAP, 0), kinds.get(Feedback.Kind.BLAST, 0), s.smoke_puffs, s.damage_puffs,
			s.max_g, 100.0 * s.max_strain, 100.0 * s.max_buffet, sounds, FLIGHT_TICKS,
			"" if different.is_empty() else " — DIFFERENT: " + ", ".join(different),
			"no clock reads or timers, and no random numbers or frame times in the feedback" if findings.is_empty() else "%d problems (%s)" % [findings.size(), ", ".join(findings.slice(0, 3))],
			"no fragments rattled, as nothing in the sim makes fragments yet" if kinds.get(Feedback.Kind.RATTLE, 0) == 0 else "%d rattles" % kinds.get(Feedback.Kind.RATTLE, 0),
			control_at, "both were caught" if control_caught and audit_caught else "NOT both caught"],
	}


static func _even_frames(fps: float) -> PackedFloat64Array:
	return PackedFloat64Array([1.0 / fps])


## Frame times from 0 to 50 ms, with a quarter-second stall every so often
## and frames that take no time at all.
static func _uneven_frames() -> PackedFloat64Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1416
	var frames := PackedFloat64Array()
	for k in 400:
		var roll: float = rng.randf()
		if roll < 0.05:
			frames.append(0.25)
		elif roll < 0.15:
			frames.append(0.0)
		else:
			frames.append(rng.randf_range(0.002, 0.05))
	return frames


## Plays the fight with a feedback script: through the fixed-step driver at
## the given frame times, or, with recorded inputs, as a replay. The log
## holds every tick's sounds, cockpit sound and smoke, as numbers.
func _timer_run(feedback_script: GDScript, frames: PackedFloat64Array, replay: Array) -> Dictionary:
	var fight: Dictionary = _fight()
	var world: RefCounted = fight.world
	var feedback: RefCounted = feedback_script.new().configure()
	feedback.observe(world)
	var log: Array = []
	var inputs: Array = []
	var stats: Dictionary = {"kinds": {}, "smoke_puffs": 0, "damage_puffs": 0, "max_strain": 0.0, "max_g": 0.0,
		"max_buffet": 0.0, "gun_ticks": 0, "boom_mach": 0.0}
	var on_tick := func(sim_world: RefCounted, applied: PackedFloat32Array) -> void:
		if sim_world.tick > FLIGHT_TICKS:
			return
		feedback.step(sim_world)
		inputs.append(applied.duplicate())
		log.append(_signature(feedback, sim_world))
		_count(feedback, sim_world, stats)
	if replay.is_empty():
		var driver: RefCounted = FixedStepDriver.new(world)
		var source := func(_next_tick: int) -> PackedFloat32Array:
			return _fight_inputs(fight)
		var f: int = 0
		while world.tick < FLIGHT_TICKS:
			var frame_time: float = frames[f % frames.size()]
			f += 1
			driver.advance(frame_time, source, on_tick)
			if feedback.has_method("frame"):
				feedback.frame(frame_time)
	else:
		for packed in replay:
			world.step_flat(packed)
			on_tick.call(world, packed)
	return {"log": log, "inputs": inputs, "stats": stats}


## The fight. Jet 0, the light fighter everything happens to, flies north at
## 3,000 m; jet 1 sits 300 m behind it and fires a 1 s gun burst into it; jet 2
## comes the other way at Mach 1.4 and passes 150 m to its side 1.5 s in; and
## from 1.5 s jet 0 pulls a 7.5 G turn. Jet 3 flies 6 km to the east: one of
## its own missiles meets it head-on 8 m off at 2 s, and a missile fired at
## it meets it at 3.5 s. A wind down their tracks carries the smoke.
static func _fight() -> Dictionary:
	var world: RefCounted = _flat_world()
	world.wind.configure(FIGHT_WIND)
	for airframe in ["light_fighter", "light_fighter", "heavy_interceptor", "light_fighter"]:
		world.add_jet(JetFactory.create(airframe))
	var me: RefCounted = world.jets[0]
	var shooter: RefCounted = world.jets[1]
	var fast: RefCounted = world.jets[2]
	var far: RefCounted = world.jets[3]
	_place_level(world, me, Vector3(0.0, FIGHT_ALTITUDE, 0.0), Vector3(0.0, 0.0, -FIGHT_SPEED))
	_sit_in_trail(world, shooter, me, 300.0)
	var fast_speed: float = 1.4 * Atmosphere.speed_of_sound(FIGHT_ALTITUDE)
	_place_level(world, fast, Vector3(BOOM_OFFSET_M, FIGHT_ALTITUDE, -(FIGHT_SPEED + fast_speed) * BOOM_AT_S), Vector3(0.0, 0.0, fast_speed))
	fast.afterburner = 1.0
	var far_start := Vector3(FAR_EAST_M, FIGHT_ALTITUDE, 0.0)
	_place_level(world, far, far_start, Vector3(0.0, 0.0, -FIGHT_SPEED))
	var pilots: Array = []
	for jet in world.jets:
		var pilot := TestPilot.new(jet)
		pilot.level(jet.position.y, jet.velocity.length())
		pilots.append(pilot)
	# Jet 3's path, flown alone first, so the two missiles meet it where planned.
	var alone: RefCounted = _flat_world()
	alone.wind.configure(FIGHT_WIND)
	var twin: RefCounted = JetFactory.create("light_fighter")
	alone.add_jet(twin)
	_place_level(alone, twin, far_start, Vector3(0.0, 0.0, -FIGHT_SPEED))
	var twin_pilot := TestPilot.new(twin)
	twin_pilot.level(twin.position.y, FIGHT_SPEED)
	var far_path: Array = [twin.position]
	for k in FUSE_AT_TICK:
		alone.step([twin_pilot.fly(twin, alone)])
		far_path.append(twin.position)
	_meet(world, alone, "light_fighter_base", 3, far_path[SNAP_AT_TICK], SNAP_AT_TICK, SNAP_OFFSET_M, 900.0 * KMH)
	_meet(world, alone, "heavy_interceptor_base", -1, far_path[FUSE_AT_TICK], FUSE_AT_TICK, FUSE_OFFSET_M, 1000.0 * KMH)
	var packed := PackedFloat32Array()
	packed.resize(world.input_width())
	return {"world": world, "pilots": pilots, "packed": packed}


## Launches a missile southward so that, flying on its own path, it meets a
## point on a given tick, offset to the side.
static func _meet(world: RefCounted, wind_world: RefCounted, type_id: String, counted_to: int, point: Vector3, tick: int, offset: float, speed: float) -> void:
	var type_index: int = world.missile_type_index(type_id)
	var start_velocity := Vector3(0.0, -world.missile_types[type_index].ejection_speed, speed)
	# Flown alone from the height it will be launched at: the air there sets its path.
	var flown := Vector3.ZERO
	for attempt in 2:
		var probe := Vector3(0.0, point.y - flown.y, 0.0)
		var solo: RefCounted = _flat_world()
		solo.wind = wind_world.wind
		solo.launch_missile(solo.missile_type_index(type_id), -1, probe, start_velocity, Vector3.BACK)
		for k in tick:
			solo.step([])
		flown = solo.missiles[0].position - probe
	world.launch_missile(type_index, counted_to, point + Vector3(offset, 0.0, 0.0) - flown, start_velocity, Vector3.BACK)


## Each tick's inputs: every pilot flies level, jet 1 fires its burst, and
## jet 0 turns hard from 1.5 s.
static func _fight_inputs(fight: Dictionary) -> PackedFloat32Array:
	var world: RefCounted = fight.world
	var pilots: Array = fight.pilots
	if world.tick == TURN_TICK:
		pilots[0].level_turn(TURN_G, -1.0)
	var packed: PackedFloat32Array = fight.packed
	for j in world.jets.size():
		var input: RefCounted = pilots[j].fly(world.jets[j], world)
		input.buttons = FIRE_GUN if j == 1 and world.tick >= FIRE_FROM_TICK and world.tick < FIRE_UNTIL_TICK else 0
		input.write_to(packed, j * SimInput.FIELDS)
	return packed


## Everything the feedback found this tick, as numbers.
static func _signature(feedback: RefCounted, world: RefCounted) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.append(float(world.tick))
	out.append(float(feedback.events.size()))
	for event in feedback.events:
		_flatten(event, out)
	for cockpit in feedback.cockpits:
		_flatten(cockpit, out)
	var ids: Array = feedback.smoke.trails.keys()
	ids.sort()
	out.append(float(ids.size()))
	for id in ids:
		var trail: RefCounted = feedback.smoke.trails[id]
		out.append(float(id))
		out.append(float(trail.size()))
		if trail.size() > 0:
			_flatten(trail.position_at(trail.size() - 1, world.tick), out)
			out.append(trail.opacity_at(0, world.tick))
	out.append(float(feedback.damage.streams.size()))
	for stream in feedback.damage.streams:
		var puffs: RefCounted = stream.puffs
		_flatten([stream.jet, stream.part, stream.kind, puffs.size()], out)
		if puffs.size() > 0:
			_flatten(puffs.position_at(puffs.size() - 1, world.tick), out)
	return out


static func _flatten(value: Variant, out: PackedFloat64Array) -> void:
	match typeof(value):
		TYPE_DICTIONARY:
			var keys: Array = value.keys()
			keys.sort()
			for key in keys:
				_flatten(value[key], out)
		TYPE_ARRAY:
			out.append(float(value.size()))
			for item in value:
				_flatten(item, out)
		TYPE_VECTOR3:
			out.append(value.x)
			out.append(value.y)
			out.append(value.z)
		TYPE_BOOL:
			out.append(1.0 if value else 0.0)
		TYPE_INT, TYPE_FLOAT:
			out.append(float(value))


## The tick from which two runs' logs differ, or -1 if they never do.
static func _first_difference(a: Array, b: Array) -> int:
	for k in mini(a.size(), b.size()):
		if a[k] != b[k]:
			return int(a[k][0]) if a[k].size() > 0 else k
	if a.size() != b.size():
		return mini(a.size(), b.size())
	return -1


static func _count(feedback: RefCounted, world: RefCounted, stats: Dictionary) -> void:
	for event in feedback.events:
		stats.kinds[event.kind] = stats.kinds.get(event.kind, 0) + 1
		if event.kind == Feedback.Kind.BOOM:
			stats.boom_mach = maxf(stats.boom_mach, event.mach)
	for id in feedback.smoke.last_tick:
		if feedback.smoke.last_tick[id] == world.tick:
			stats.smoke_puffs += 1
	for stream in feedback.damage.streams:
		var puffs: RefCounted = stream.puffs
		if puffs.size() > 0 and puffs.ticks[puffs.size() - 1] == world.tick:
			stats.damage_puffs += 1
	var mine: Dictionary = feedback.cockpits[0]
	stats.max_strain = maxf(stats.max_strain, mine.strain)
	stats.max_g = maxf(stats.max_g, mine.g)
	stats.max_buffet = maxf(stats.max_buffet, mine.buffet)
	if feedback.cockpits[1].gun_rate > 0.0:
		stats.gun_ticks += 1


static func _audit_game() -> Array:
	var findings: Array = []
	for path in _scripts("res://game"):
		findings.append_array(_audit_text(path, FileAccess.get_file_as_string(path), path.begins_with("res://game/feedback/")))
	return findings


static func _scripts(dir: String) -> PackedStringArray:
	var found := PackedStringArray()
	var access: DirAccess = DirAccess.open(dir)
	if access == null:
		return found
	for file in access.get_files():
		if file.ends_with(".gd"):
			found.append(dir.path_join(file))
	for sub in access.get_directories():
		found.append_array(_scripts(dir.path_join(sub)))
	return found


## Every line of a script that reads a clock or starts a timer, or, in the
## feedback, uses random numbers or the frame's time. Comments don't count.
static func _audit_text(path: String, text: String, feedback: bool) -> Array:
	var findings: Array = []
	var lines: PackedStringArray = text.split("\n")
	for n in lines.size():
		var code: String = lines[n]
		var comment: int = code.find("#")
		if comment >= 0:
			code = code.substr(0, comment)
		for pattern in CLOCKS:
			if code.contains(pattern):
				findings.append("%s:%d %s" % [path, n + 1, pattern])
		if feedback:
			for pattern in FEEDBACK_ONLY:
				if code.contains(pattern):
					findings.append("%s:%d %s" % [path, n + 1, pattern])
	return findings
