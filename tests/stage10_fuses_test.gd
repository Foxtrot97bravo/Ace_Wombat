## Stage 10 gate, the fuse parts: a missile's proximity fuse measures to the
## jet's hitboxes and goes off at the closest point of its pass, never before
## it and never after. A missile that strikes a jet sets its warhead off there
## (unarmed, it's a dud). Every pass is checked against a slow brute-force
## search of the same two flights, a point at a time.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const HitboxCheck = preload("res://tests/hitbox_check.gd")
const CentreFuseWorld = preload("res://tests/controls/centre_fuse_world.gd")

const STAGE: String = "Stage 10: Collision, fuses and damage"
const TESTS: Array[String] = [
	"test_fuse_finds_the_closest_point",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const SEED: int = 10010
## Passes for the closest-point test, and for its control.
const PASSES: int = 2000
const CONTROL_PASSES: int = 200
## How finely the slow check steps through a tick, and how closely its answer
## must agree with the sim's.
const BRUTE_STEPS: int = 64
const AGREE_M: float = 0.02
## The fuse looks ahead along the missile's course; on a turning target a
## second dip can come a little closer than the course showed. Going off at
## either of two dips within this much (m) of each other is going off at the
## closest point.
const SAME_DEPTH_M: float = 0.05
## Passes this close to the fuse's outer edge are left out of the in-or-out
## count: the two methods round differently there.
const EDGE_BAND_M: float = 0.01
## How much the distance must rise after a point for the slow check to count
## it as a stop: below this, a flat stretch's rounding.
const RISE_M: float = 0.00001
## Before a touch, the slow check looks again this far back (ticks), this
## finely, for a stop that grazes another part first.
const TOUCH_LOOKBACK: float = 0.1
const TOUCH_STEPS: int = 2000


# --- Passes ------------------------------------------------------------------

## One pass, set up from its own seed: a target jet (light fighter or heavy
## interceptor) flying straight, turning at 3 to 6 G or jinking, from 1,000 to
## 9,000 m at 500 to 1,000 km/h, and a missile fired with its seeker off from
## 600 to 900 m away along a line from any direction, aimed to pass the
## target's centre 0 to 14 m off. The missile's flight and the target's are
## each flown alone first (neither affects the other until the fuse goes off),
## for the slow check, then together in `world_script`'s world for the sim's
## own answer. Returns {"truth": the slow check's answer, "end": how the
## missile ended in the shared world, or {}}.
static func _pass(index: int, world_script: GDScript = SimWorld) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, index])
	var airframe: String = "light_fighter" if rng.randf() < 0.5 else "heavy_interceptor"
	var type_id: String = "light_fighter_base" if rng.randf() < 0.5 else "heavy_interceptor_base"
	var altitude: float = rng.randf_range(1000.0, 9000.0)
	var target_speed: float = rng.randf_range(500.0, 1000.0) * KMH
	var heading: float = rng.randf_range(-PI, PI)
	var move: int = [DronePilot.Move.STRAIGHT, DronePilot.Move.TURN, DronePilot.Move.JINK][rng.randi_range(0, 2)]
	var turn_g: float = rng.randf_range(3.0, 6.0)
	var turn_side: float = 1.0 if rng.randf() < 0.5 else -1.0
	var line := Vector3.FORWARD.rotated(Vector3.RIGHT, rng.randf_range(-0.7, 0.7)).rotated(Vector3.UP, rng.randf_range(-PI, PI))
	var launch_speed: float = rng.randf_range(900.0, 1440.0) * KMH
	var meet_at: float = rng.randf_range(600.0, 900.0)
	var offset: float = rng.randf_range(0.0, 14.0)
	var offset_angle: float = rng.randf_range(-PI, PI)
	# The missile alone: its whole flight, tick by tick.
	var missile_path: PackedVector3Array = _missile_alone(type_id, Vector3(0.0, altitude, 0.0), line * launch_speed, line)
	var meet_tick: int = 0
	while meet_tick < missile_path.size() - 1 and missile_path[meet_tick].distance_to(missile_path[0]) < meet_at:
		meet_tick += 1
	var meet: Vector3 = missile_path[meet_tick]
	var across: Vector3 = Missile.across_unit(Vector3.ZERO, line).rotated(line, offset_angle)
	var aim: Vector3 = meet + across * offset
	# The target alone: flown once to see how far it goes, then again from the
	# start that brings it to the aim point on time.
	var pilot_setup := [move, heading, target_speed, altitude, turn_g, turn_side, index]
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var guess: Array = _target_alone(airframe, aim - forward * target_speed * meet_tick * DT, pilot_setup, meet_tick)
	var start: Vector3 = aim - (guess[0][meet_tick] - guess[0][0])
	var target: Array = _target_alone(airframe, start, pilot_setup, missile_path.size() - 1)
	var edge: float = _edge_of(type_id)
	var truth: Dictionary = _slow_check(target[2], missile_path, target[0], target[1], edge)
	# Both together, in the world under test.
	var world: RefCounted = world_script.new()
	world.terrain.make_flat(-10000.0)
	var jet: RefCounted = _make_target(world, airframe, start, heading, target_speed)
	var pilot: RefCounted = _make_pilot(pilot_setup)
	var missile: RefCounted = world.launch_missile(world.missile_type_index(type_id), -1, missile_path[0],
		line * launch_speed, line)
	_seeker_off(missile)
	var end: Dictionary = {}
	var ticks: int = 0
	while ticks < missile_path.size() - 1 and end.is_empty():
		world.step([pilot.fly(jet)])
		ticks += 1
		for e in world.missile_ends:
			end = e
	var distance_at: Callable = func(t: float) -> float: return _distance_at(target[2], missile_path, target[0], target[1], t)
	return {"truth": truth, "end": end, "meet_tick": meet_tick, "type": world.missile_types[missile.type_index],
		"distance_at": distance_at}


## A missile type's fuse outer edge, from its data.
static func _edge_of(type_id: String) -> float:
	var world: RefCounted = SimWorld.new()
	return world.missile_types[world.missile_type_index(type_id)].fuse_radius


## Turns a missile's seeker off, so it holds its line whatever it passes:
## these tests aim the passes themselves.
static func _seeker_off(missile: RefCounted) -> void:
	if "lock_lost" in missile:
		missile.lock_lost = true


## A missile flown alone in open air: where it was at the start of each tick,
## and after the last.
static func _missile_alone(type_id: String, at: Vector3, velocity: Vector3, line: Vector3) -> PackedVector3Array:
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(-10000.0)
	var missile: RefCounted = world.launch_missile(world.missile_type_index(type_id), -1, at, velocity, line)
	_seeker_off(missile)
	var path := PackedVector3Array([missile.position])
	for i in 120 * 3:
		world.step([])
		if not world.missile_ends.is_empty():
			break
		path.append(missile.position)
	return path


static func _make_target(world: RefCounted, airframe: String, at: Vector3, heading: float, speed: float) -> RefCounted:
	var jet: RefCounted = JetFactory.create(airframe)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	jet.place(at, forward * speed, Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, 0.04))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	return jet


static func _make_pilot(setup: Array) -> RefCounted:
	var pilot: RefCounted = DronePilot.new()
	pilot.heading = setup[1]
	pilot.speed = setup[2]
	pilot.altitude = setup[3]
	pilot.g = setup[4]
	pilot.direction = setup[5]
	pilot.jink_seed = setup[6]
	pilot.start(setup[0])
	return pilot


## The target flown alone for `ticks`: [positions, orientations, the jet],
## at the start of each tick and after the last.
static func _target_alone(airframe: String, at: Vector3, setup: Array, ticks: int) -> Array:
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(-10000.0)
	var jet: RefCounted = _make_target(world, airframe, at, setup[1], setup[2])
	var pilot: RefCounted = _make_pilot(setup)
	var places := PackedVector3Array([jet.position])
	var turns: Array = [jet.orientation]
	for i in ticks:
		world.step([pilot.fly(jet)])
		places.append(jet.position)
		turns.append(jet.orientation)
	return [places, turns, jet]


# --- The slow check ----------------------------------------------------------

## The two flights, point by point: in each tick the missile moves in a
## straight line and the jet moves straight and turns steadily, as in the sim.
## Each tick near the pass is stepped BRUTE_STEPS times. The first touch is
## traced back to its moment by bisection; the first point where the distance
## stops falling inside the outer edge, and the closest point of all, are each
## narrowed down by a ternary search. Times are in ticks from launch. Returns
## {"contact": first touch, or -1; "low": first stop inside the edge, or -1;
## "low_miss": the distance there; "closest": the least distance of the pass}.
static func _slow_check(jet: RefCounted, path: PackedVector3Array, places: PackedVector3Array, turns: Array,
		edge: float) -> Dictionary:
	var reach: float = jet.hitboxes.bound + jet.center_of_mass.length() + 20.0
	var times := PackedFloat64Array()
	var ds := PackedFloat64Array()
	var ticks: int = mini(path.size(), places.size()) - 1
	for k in ticks:
		if path[k].distance_to(places[k]) > reach + 30.0 and path[k + 1].distance_to(places[k + 1]) > reach + 30.0:
			continue
		for i in BRUTE_STEPS:
			var t: float = k + float(i) / BRUTE_STEPS
			times.append(t)
			ds.append(_distance_at(jet, path, places, turns, t))
	var out: Dictionary = {"contact": -1.0, "low": -1.0, "low_miss": 0.0, "closest": INF, "at": 0.0}
	# A stop is the lowest point of a dip: the distance falls to it, and then
	# rises by RISE_M before it falls below it again.
	var seeking_low: bool = true
	var run: float = INF
	var run_i: int = -1
	for i in ds.size():
		if ds[i] < out.closest:
			out.closest = ds[i]
			out.at = times[i]
		if out.contact < 0.0 and ds[i] <= 0.0:
			out.contact = _first_touch(jet, path, places, turns, times[maxi(i - 1, 0)], times[i])
		if seeking_low:
			if ds[i] < run:
				run = ds[i]
				run_i = i
			elif ds[i] > run + RISE_M:
				var low: Vector2 = _narrow(jet, path, places, turns, times[maxi(run_i - 1, 0)], times[mini(run_i + 1, ds.size() - 1)])
				if low.y < out.closest:
					out.closest = low.y
					out.at = low.x
				if low.y <= 0.0 and out.contact < 0.0:
					# It touched between steps.
					out.contact = _first_touch(jet, path, places, turns, times[maxi(run_i - 1, 0)], low.x)
				if out.low < 0.0 and low.y <= edge and low.y > 0.0 and (out.contact < 0.0 or low.x < out.contact):
					out.low = low.x
					out.low_miss = low.y
				seeking_low = false
				run = ds[i]
		else:
			if ds[i] > run:
				run = ds[i]
			elif ds[i] < run - RISE_M:
				seeking_low = true
				run = ds[i]
				run_i = i
	if out.contact >= 0.0 and out.low < 0.0:
		# Just before a touch, look again, far more finely, for a stop that
		# grazes another part first.
		var t0: float = maxf(out.contact - TOUCH_LOOKBACK, 0.0)
		var low_run: float = INF
		var low_t: float = t0
		for i in TOUCH_STEPS + 1:
			var t: float = t0 + (out.contact - t0) * i / TOUCH_STEPS
			var d: float = _distance_at(jet, path, places, turns, t)
			if d < low_run:
				low_run = d
				low_t = t
			elif d > low_run + RISE_M and low_run > 0.0 and low_run <= edge:
				out.low = low_t
				out.low_miss = low_run
				break
	out.closest = maxf(out.closest, 0.0)
	return out


## The least distance between two times, by ternary search: Vector2(time, distance).
static func _narrow(jet: RefCounted, path: PackedVector3Array, places: PackedVector3Array, turns: Array,
		lo: float, hi: float) -> Vector2:
	for n in 60:
		var a: float = lo + (hi - lo) / 3.0
		var b: float = hi - (hi - lo) / 3.0
		if _distance_at(jet, path, places, turns, a) <= _distance_at(jet, path, places, turns, b):
			hi = b
		else:
			lo = a
	var t: float = 0.5 * (lo + hi)
	return Vector2(t, _distance_at(jet, path, places, turns, t))


## The first moment of touching, between a time clear of the jet and one
## touching it, by bisection.
static func _first_touch(jet: RefCounted, path: PackedVector3Array, places: PackedVector3Array, turns: Array,
		clear: float, touch: float) -> float:
	if _distance_at(jet, path, places, turns, clear) <= 0.0:
		return clear
	for n in 50:
		var mid: float = 0.5 * (clear + touch)
		if _distance_at(jet, path, places, turns, mid) <= 0.0:
			touch = mid
		else:
			clear = mid
	return touch


## The missile's distance from the jet's hitboxes at time t (ticks from launch).
static func _distance_at(jet: RefCounted, path: PackedVector3Array, places: PackedVector3Array, turns: Array, t: float) -> float:
	var k: int = mini(int(t), path.size() - 2)
	var u: float = t - k
	# Lerped as an offset from the jet's centre, so the rounding of big world
	# coordinates doesn't wobble it from step to step.
	var offset: Vector3 = (path[k] - places[k]).lerp(path[k + 1] - places[k + 1], u)
	var turn: Quaternion = (turns[k] as Quaternion).slerp(turns[k + 1], u)
	return HitboxCheck.distance_from(jet, offset, turn)


## How one pass came out, against the slow check: "contact" (it touches the
## jet: the sim must go off at the first touch, at 0 m), "inside" (its closest
## point is inside the outer edge: the sim must go off at a point the slow
## check also puts within 2 cm of that closest distance, and say how far it
## was), "outside" (the sim must not go off), or "edge" (too close to the outer
## edge to call). Returns [kind, agreed, the sim's distance or -1, the slow
## check's distance, how far the sim's moment was from the closest point's,
## in ticks].
static func _judge(result: Dictionary) -> Array:
	var truth: Dictionary = result.truth
	var end: Dictionary = result.end
	var edge: float = result.type.fuse_radius
	var went_off: bool = not end.is_empty() and end.how == Missile.End.FUSE and end.jet == 0
	var when: float = (end.tick + end.share) if went_off else -1.0
	var miss: float = end.miss if went_off else -1.0
	if truth.contact >= 0.0:
		var apart: float = absf(when - truth.contact) if went_off else INF
		return ["contact", went_off and miss == 0.0 and apart <= 0.01, miss, 0.0, apart]
	if absf(truth.closest - edge) < EDGE_BAND_M:
		return ["edge", true, miss, truth.closest, 0.0]
	if truth.closest < edge:
		if not went_off:
			return ["inside", false, miss, truth.closest, INF]
		var there: float = result.distance_at.call(when)
		var agreed: bool = absf(there - truth.closest) <= SAME_DEPTH_M and absf(miss - there) <= AGREE_M
		return ["inside", agreed, miss, there, absf(when - truth.at)]
	return ["outside", not went_off, miss, truth.closest, 0.0]


# --- Tests -------------------------------------------------------------------

## The fuse finds the closest point (not in the gate; the base the fuse zones
## stand on): in 2,000 passes from every direction, at targets flying
## straight, turning and jinking, a missile that touches the jet goes off at
## the first touch, at 0 m; one whose closest point to the hitboxes is inside
## the outer edge goes off there, at that distance, to within 2 cm, even when
## it first passes a part on its way closer to another; one that stays outside
## the edge never goes off. Control: the old fuse, which measured
## to the jet's centre and went off at the end of the first tick it found the
## jet inside the edge, is caught.
func test_fuse_finds_the_closest_point() -> Dictionary:
	var counts: Dictionary = {"contact": 0, "inside": 0, "outside": 0, "edge": 0}
	var wrong: Dictionary = {"contact": 0, "inside": 0, "outside": 0, "edge": 0}
	var worst_m: float = 0.0
	var worst_ticks: float = 0.0
	for i in PASSES:
		var verdict: Array = _judge(_pass(i))
		counts[verdict[0]] += 1
		if not verdict[1]:
			wrong[verdict[0]] += 1
		elif verdict[0] == "inside":
			worst_m = maxf(worst_m, absf(verdict[2] - verdict[3]))
			worst_ticks = maxf(worst_ticks, verdict[4])
	var control_wrong: int = 0
	for i in CONTROL_PASSES:
		if not _judge(_pass(i, CentreFuseWorld))[1]:
			control_wrong += 1
	var all_wrong: int = wrong.contact + wrong.inside + wrong.outside
	var caught: bool = control_wrong > 0
	return {
		"name": "Fuse finds the closest point",
		"passed": all_wrong == 0 and counts.contact > 100 and counts.inside > 100 and counts.outside > 100 and caught,
		"detail": "in %d passes from every direction at targets flying straight, turning and jinking: %d touched the jet and %d of them went off at the first touch, at 0 m; %d came closest inside the outer edge and %d went off at that closest point (saying how far to within %.4f m of the slow check, limit %.2f m; moments up to %.3f ticks apart where two dips run within 5 cm of each other); %d stayed outside it and %d went off; %d were within %.2f m of the edge, too close to call; control: the old fuse, measuring to the jet's centre and going off at the end of the first tick inside the edge, got %d of %d passes wrong (%s)" % [
			PASSES, counts.contact, counts.contact - wrong.contact, counts.inside, counts.inside - wrong.inside,
			worst_m, AGREE_M, worst_ticks, counts.outside, wrong.outside, counts.edge, EDGE_BAND_M,
			control_wrong, CONTROL_PASSES, "caught" if caught else "NOT caught"],
	}
