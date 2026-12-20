## Stage 10 gate, the fuse parts: a missile's proximity fuse measures to the
## jet's hitboxes and goes off at the closest point of its pass, never before
## it and never after, and its blast hands each part damage by the True Star's
## zones: a direct hit on the part it touches, heavy shrapnel within 3 m, a
## glancing rattle out to the fuse's outer edge, and nothing past it. A missile
## that strikes a jet unarmed is a dud. Every pass is checked against a slow
## brute-force search of the same two flights, a point at a time.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const Blast = preload("res://sim/bodies/blast.gd")
const HitboxCheck = preload("res://tests/hitbox_check.gd")
const CentreFuseWorld = preload("res://tests/controls/centre_fuse_world.gd")
const BlindBlastWorld = preload("res://tests/controls/blind_blast_world.gd")

const STAGE: String = "Stage 10: Collision, fuses and damage"
const TESTS: Array[String] = [
	"test_fuse_finds_the_closest_point",
	"test_fuse_zones",
	"test_forward_cone",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const SEED: int = 10010
## The passes both fuse tests share, and each control's share.
const PASSES: int = 10000
const CONTROL_PASSES: int = 300
## How long each flight is followed past the meeting point.
const AFTER_TICKS: int = 60
## A part this close to a zone's edge is left out of the zone count: the sim
## and the slow check round differently there.
const ZONE_BAND_M: float = 0.01
## The pity-blast control's fuse and blast reach.
const PITY_REACH_M: float = 10.0

var _batch: Array = []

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
## Passes whose closest point has the jet this close (degrees) to the edge of
## the fuse's forward cone are too close to call: the sim points the missile
## the way it flies at the end of the tick, the slow check the way it flew
## through the tick.
const CONE_BAND_DEG: float = 0.5
## How many passes that came closest with the jet behind the missile the
## Forward cone control flies again with a fuse that sees all round.
const CONE_CONTROLS: int = 50
## A path this close to a hitbox touches it: the sim's swept checks grow the
## hitboxes by this much (rounds.gd, fuse.gd), so a graze can't slip between
## the straight pieces they cut a turning jet's path into. A pass that comes
## within twice this without touching is too close to call.
const TOUCH_M: float = 0.001
## How much the distance must rise after a point for the slow check to count
## it as a stop: below this, a flat stretch's rounding.
const RISE_M: float = 0.00001
## The slow check halves a step to look for a touch inside it down to this
## long (ticks), and allows this much (m) for the rounding of the distance.
const TOUCH_TICKS: float = 0.000001
const ROUNDING_M: float = 0.00002
## The slow check skips a tick whose distance can't come within this far (m)
## of the fuse's outer edge: a pass whose closest point lies there is a clean
## miss by more than the edge band.
const SKIP_M: float = 1.0


# --- Passes ------------------------------------------------------------------

## One pass, set up from its own seed: a target jet (light fighter or heavy
## interceptor) flying straight, turning at 3 to 6 G or jinking, from 1,000 to
## 9,000 m at 500 to 1,000 km/h, and a missile fired with its seeker off from
## 400 to 650 m away along a line from any direction, aimed to pass the
## target's centre 0 to 14 m off. The missile's flight and the target's are
## each flown alone first (neither affects the other until the fuse goes off),
## for the slow check, then together in `world_script`'s world for the sim's
## own answer, with `tune` applied to its missile type. Returns the slow
## check's verdict on the fuse (_judge) and on the blast (_zones).
static func _pass(index: int, world_script: GDScript = SimWorld, tune: Callable = Callable(), keep: bool = false) -> Dictionary:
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
	var meet_at: float = rng.randf_range(400.0, 650.0)
	var offset: float = rng.randf_range(0.0, 14.0)
	var offset_angle: float = rng.randf_range(-PI, PI)
	# The missile alone from a first guess at a launch point, to see when it
	# has flown meet_at.
	var guess_at := Vector3(0.0, altitude - line.y * meet_at, 0.0)
	var guess: PackedVector3Array = _missile_alone(type_id, guess_at, line * launch_speed, line, 120 * 3)
	var meet_tick: int = 0
	while meet_tick < guess.size() - 1 and guess[meet_tick].distance_to(guess[0]) < meet_at:
		meet_tick += 1
	# The target alone, then the missile again from the launch point that
	# brings it past the target's centre `offset` off at the meeting tick.
	var pilot_setup := [move, heading, target_speed, altitude, turn_g, turn_side, index]
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var start: Vector3 = Vector3(0.0, altitude, 0.0) - forward * target_speed * meet_tick * DT
	var target: Array = _target_alone(airframe, start, pilot_setup, meet_tick + AFTER_TICKS)
	var across: Vector3 = Missile.across_unit(Vector3.ZERO, line).rotated(line, offset_angle)
	var launch: Vector3 = guess_at + (target[0][meet_tick] - across * offset) - guess[meet_tick]
	var missile_path: PackedVector3Array = _missile_alone(type_id, launch, line * launch_speed, line, meet_tick + AFTER_TICKS)
	var edge: float = _edge_of(type_id)
	var truth: Dictionary = _slow_check(target[2], missile_path, target[0], target[1], edge)
	# Both together, in the world under test.
	var world: RefCounted = world_script.new()
	world.terrain.make_flat(-10000.0)
	var jet: RefCounted = _make_target(world, airframe, start, heading, target_speed)
	var pilot: RefCounted = _make_pilot(pilot_setup)
	var type_index: int = world.missile_type_index(type_id)
	if tune.is_valid():
		tune.call(world.missile_types[type_index])
	var missile: RefCounted = world.launch_missile(type_index, -1, launch, line * launch_speed, line)
	_seeker_off(missile)
	var end: Dictionary = {}
	var ticks: int = 0
	while ticks < missile_path.size() - 1 and end.is_empty():
		world.step([pilot.fly(jet)])
		ticks += 1
		for e in world.missile_ends:
			end = e
	var result: Dictionary = {"truth": truth, "end": end, "edge": edge, "cone": _cone_of(type_id),
		"distance_at": func(t: float) -> float: return _distance_at(target[2], missile_path, target[0], target[1], t),
		"angle_at": func(t: float) -> float: return _angle_at(target[2], missile_path, target[0], target[1], t)}
	var lost := PackedFloat64Array()
	for p in jet.structure.size():
		lost.append(jet.part_strength[p] - jet.structure[p])
	var out: Dictionary = {"fuse": _judge(result), "zones": _zones(result, type_id, jet, lost, target[0], target[1])}
	if keep:
		# For looking into one pass by hand: the slow check and the sim's answer.
		out["result"] = result
	return out


## A missile type's fuse outer edge, from its data.
static func _edge_of(type_id: String) -> float:
	var world: RefCounted = SimWorld.new()
	return world.missile_types[world.missile_type_index(type_id)].fuse_radius


## A missile type's fuse forward cone (degrees from the nose), from its data.
static func _cone_of(type_id: String) -> float:
	var world: RefCounted = SimWorld.new()
	return world.missile_types[world.missile_type_index(type_id)].fuse_cone_deg


## Turns a missile's seeker off, so it holds its line whatever it passes:
## these tests aim the passes themselves.
static func _seeker_off(missile: RefCounted) -> void:
	if "lock_lost" in missile:
		missile.lock_lost = true


## A missile flown alone in open air for up to `ticks`: where it was at the
## start of each tick, and after the last.
static func _missile_alone(type_id: String, at: Vector3, velocity: Vector3, line: Vector3, ticks: int) -> PackedVector3Array:
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(-10000.0)
	var missile: RefCounted = world.launch_missile(world.missile_type_index(type_id), -1, at, velocity, line)
	_seeker_off(missile)
	var path := PackedVector3Array([missile.position])
	for i in ticks:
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
## Each tick near the pass is stepped BRUTE_STEPS times. A touch can't hide
## between two steps: the distance can change no faster than the missile
## moves against the jet's turning frame, so a step is halved until that
## rules a touch out or pins down the first moment of one. The closest point
## of all is the lowest dip the steps show, narrowed down by a ternary search.
## Times are in ticks from launch. Returns {"contact": first touch, or -1;
## "closest": the least distance of the pass; "at": its moment}.
static func _slow_check(jet: RefCounted, path: PackedVector3Array, places: PackedVector3Array, turns: Array,
		edge: float) -> Dictionary:
	var reach: float = jet.hitboxes.bound + jet.center_of_mass.length() + 20.0
	var times := PackedFloat64Array()
	var ds := PackedFloat64Array()
	var fastest := PackedFloat64Array()
	var ticks: int = mini(path.size(), places.size()) - 1
	for k in ticks:
		if path[k].distance_to(places[k]) > reach + 30.0 and path[k + 1].distance_to(places[k + 1]) > reach + 30.0:
			continue
		var speed: float = _fastest(path, places, turns, k)
		# A tick the distance can't fall through to within SKIP_M of the
		# outer edge, however fast it changes, holds nothing to call: no touch,
		# and no closest point the fuse could go off at.
		var d0: float = _distance_at(jet, path, places, turns, float(k))
		var d1: float = _distance_at(jet, path, places, turns, float(k + 1))
		if 0.5 * (d0 + d1 - speed) > edge + SKIP_M:
			continue
		for i in BRUTE_STEPS:
			var t: float = k + float(i) / BRUTE_STEPS
			times.append(t)
			ds.append(_distance_at(jet, path, places, turns, t))
			fastest.append(speed)
	var out: Dictionary = {"contact": -1.0, "closest": INF, "at": 0.0}
	# A stop is the lowest point of a dip: the distance falls to it, and then
	# rises by RISE_M before it falls below it again.
	var seeking_low: bool = true
	var run: float = INF
	var run_i: int = -1
	for i in ds.size():
		if ds[i] < out.closest:
			out.closest = ds[i]
			out.at = times[i]
		if out.contact < 0.0:
			var follows: bool = i > 0 and times[i] - times[i - 1] < 1.5 / BRUTE_STEPS
			if follows:
				out.contact = _touch_between(jet, path, places, turns, times[i - 1], ds[i - 1], times[i], ds[i],
						maxf(fastest[i - 1], fastest[i]))
			elif ds[i] <= TOUCH_M:
				out.contact = times[i]
		if seeking_low:
			if ds[i] < run:
				run = ds[i]
				run_i = i
			elif ds[i] > run + RISE_M:
				var low: Vector2 = _narrow(jet, path, places, turns, times[maxi(run_i - 1, 0)], times[mini(run_i + 1, ds.size() - 1)])
				if low.y < out.closest:
					out.closest = low.y
					out.at = low.x
				seeking_low = false
				run = ds[i]
		else:
			if ds[i] > run:
				run = ds[i]
			elif ds[i] < run - RISE_M:
				seeking_low = true
				run = ds[i]
				run_i = i
	if out.contact >= 0.0:
		out.closest = 0.0
		out.at = out.contact
	out.closest = maxf(out.closest, 0.0)
	return out


## The fastest the missile's distance from the jet's hitboxes can change in
## tick k, in m per tick: its speed against the jet, plus the jet's turn
## sweeping it round the jet's centre (1% over, for rounding).
static func _fastest(path: PackedVector3Array, places: PackedVector3Array, turns: Array, k: int) -> float:
	var from: Vector3 = path[k] - places[k]
	var to: Vector3 = path[k + 1] - places[k + 1]
	var turned: float = (turns[k] as Quaternion).angle_to(turns[k + 1])
	return ((to - from).length() + turned * maxf(from.length(), to.length())) * 1.01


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


## The first moment the missile touches the jet in a step from time a, clear
## of it at distance da, to time b at db, or -1 if it doesn't: the step is
## halved until the distance's fastest change (`speed`, m per tick) can't
## carry it down to a touch and back, or the first touch is pinned down to
## TOUCH_TICKS.
static func _touch_between(jet: RefCounted, path: PackedVector3Array, places: PackedVector3Array, turns: Array,
		a: float, da: float, b: float, db: float, speed: float) -> float:
	if db > TOUCH_M and (da - TOUCH_M) + (db - TOUCH_M) > speed * (b - a) + ROUNDING_M:
		return -1.0
	if b - a <= TOUCH_TICKS:
		return b if db <= TOUCH_M else -1.0
	var mid: float = 0.5 * (a + b)
	var dm: float = _distance_at(jet, path, places, turns, mid)
	var first: float = _touch_between(jet, path, places, turns, a, da, mid, dm, speed)
	if first >= 0.0 or dm <= TOUCH_M:
		return first
	return _touch_between(jet, path, places, turns, mid, dm, b, db, speed)


## How far round from the missile's nose the jet is at time t (degrees): the
## angle between the way the missile flew through that tick (its seeker off,
## in calm air) and the way to the jet's nearest hitbox point.
static func _angle_at(jet: RefCounted, path: PackedVector3Array, places: PackedVector3Array, turns: Array, t: float) -> float:
	var k: int = mini(int(t), path.size() - 2)
	var u: float = t - k
	var offset: Vector3 = (path[k] - places[k]).lerp(path[k + 1] - places[k + 1], u)
	var turn: Quaternion = (turns[k] as Quaternion).slerp(turns[k + 1], u)
	var to_jet: Vector3 = HitboxCheck.nearest_from(jet, offset, turn) - offset
	var nose: Vector3 = (path[k + 1] - path[k]).normalized()
	if to_jet.length() <= 0.0:
		return 0.0
	return rad_to_deg(acos(clampf(to_jet.normalized().dot(nose), -1.0, 1.0)))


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
## point is inside the outer edge with the jet inside the fuse's forward cone:
## the sim must go off at a point the slow check also puts within 2 cm of that
## closest distance, and say how far it was), "behind" (its closest point is
## inside the outer edge but with the jet behind the missile, outside the
## cone: the sim must not go off there; if it goes off on another dip, a later
## one or an earlier one within 5 cm of the closest, the jet must be in the
## cone then), "outside" (the sim must not go
## off), or "edge" (too close to the outer edge, or to the cone's edge, to
## call). Returns [kind, agreed, the sim's distance or -1, the slow check's
## distance, how far the sim's moment was from the closest point's, in
## ticks].
static func _judge(result: Dictionary) -> Array:
	var truth: Dictionary = result.truth
	var end: Dictionary = result.end
	var edge: float = result.edge
	var went_off: bool = not end.is_empty() and end.how == Missile.End.FUSE and end.jet == 0
	var when: float = (end.tick + end.share) if went_off else -1.0
	var miss: float = end.miss if went_off else -1.0
	if truth.contact >= 0.0:
		var apart: float = absf(when - truth.contact) if went_off else INF
		return ["contact", went_off and miss == 0.0 and apart <= 0.01, miss, 0.0, apart]
	if absf(truth.closest - edge) < EDGE_BAND_M or truth.closest <= 2.0 * TOUCH_M:
		return ["edge", true, miss, truth.closest, 0.0]
	if truth.closest < edge:
		var angle: float = result.angle_at.call(truth.at)
		if absf(angle - result.cone) < CONE_BAND_DEG:
			return ["edge", true, miss, truth.closest, 0.0]
		if angle > result.cone:
			if not went_off:
				return ["behind", true, miss, truth.closest, 0.0]
			# It may go off on another dip, with the jet in the cone there: a
			# later one, or an earlier one within SAME_DEPTH_M of the closest
			# (two dips that near count as the closest point).
			var there: float = result.distance_at.call(when)
			var seen: bool = result.angle_at.call(when) < result.cone - CONE_BAND_DEG
			var dip: bool = when > truth.at or there - truth.closest <= SAME_DEPTH_M
			return ["behind", seen and dip and absf(miss - there) <= AGREE_M, miss, there, when - truth.at]
		if not went_off:
			return ["inside", false, miss, truth.closest, INF]
		var there: float = result.distance_at.call(when)
		var agreed: bool = absf(there - truth.closest) <= SAME_DEPTH_M and absf(miss - there) <= AGREE_M
		return ["inside", agreed, miss, there, absf(when - truth.at)]
	return ["outside", not went_off, miss, truth.closest, 0.0]


## How the blast's damage came out, against the zones worked out here: each
## part's distance from the burst, measured the plain way (hitbox_check.gd)
## with the target where the slow check had it at the moment of the burst,
## gives the damage it should have lost (the direct hit for the part the
## missile touched; the zone damage otherwise; never more than the part had).
## A pass with no burst must leave every part untouched. Returns {"burst",
## "parts": parts checked, "wrong", "boundary": parts too near a zone's edge to
## call, "direct", "heavy", "glancing", "none": parts in each zone, "clean": a
## pass with no burst and no damage, "dirty": a pass with no burst but damage}.
static func _zones(result: Dictionary, type_id: String, jet: RefCounted, lost: PackedFloat64Array,
		places: PackedVector3Array, turns: Array) -> Dictionary:
	var out: Dictionary = {"burst": false, "parts": 0, "wrong": 0, "boundary": 0, "direct": 0, "heavy": 0,
		"glancing": 0, "none": 0, "clean": 0, "dirty": 0}
	var end: Dictionary = result.end
	var any_loss: bool = false
	for p in lost.size():
		any_loss = any_loss or lost[p] > 0.0
	if end.is_empty() or end.how != Missile.End.FUSE or end.jet != 0:
		out[("dirty" if any_loss else "clean")] = 1
		return out
	out.burst = true
	var z: Dictionary = Blast.zones(type_id)
	var heavy_within: float = float(z.heavy_within_m)
	var edge: float = result.edge
	var when: float = end.tick + end.share
	var k: int = int(when)
	var u: float = when - k
	var d: PackedFloat64Array = HitboxCheck.part_distances_from(jet,
		end.at - (places[k] as Vector3).lerp(places[k + 1], u), (turns[k] as Quaternion).slerp(turns[k + 1], u))
	for p in lost.size():
		var expected: float = 0.0
		var zone: String = "none"
		if end.miss <= 0.0 and p == end.part:
			# The struck part must really be on the burst point.
			if d[p] > 0.01:
				out.wrong += 1
				out.parts += 1
				continue
			expected = float(z.direct_hit)
			zone = "direct"
		else:
			if absf(d[p] - heavy_within) < ZONE_BAND_M or absf(d[p] - edge) < ZONE_BAND_M:
				out.boundary += 1
				continue
			if d[p] <= heavy_within:
				expected = float(z.heavy)
				zone = "heavy"
			elif d[p] <= edge:
				expected = float(z.glancing)
				zone = "glancing"
		expected = minf(expected, jet.part_strength[p])
		out.parts += 1
		out[zone] += 1
		if absf(lost[p] - expected) > 1e-6:
			out.wrong += 1
	return out


# --- Tests -------------------------------------------------------------------

## The 10,000 passes, flown once for both tests.
func _passes() -> Array:
	if _batch.is_empty():
		for i in PASSES:
			_batch.append(_pass(i))
	return _batch


## The fuse finds the closest point (not in the gate; the base the fuse zones
## stand on): in 10,000 passes from every direction, at targets flying
## straight, turning and jinking, a missile that touches the jet goes off at
## the first touch, at 0 m; one whose closest point to the hitboxes is inside
## the outer edge goes off there, at that distance, to within 2 cm, even when
## it first passes a part on its way closer to another; one that stays outside
## the edge never goes off. Control: the old fuse, which measured to the jet's
## centre and went off at the end of the first tick it found the jet inside the
## edge, is caught.
func test_fuse_finds_the_closest_point() -> Dictionary:
	var counts: Dictionary = {"contact": 0, "inside": 0, "behind": 0, "outside": 0, "edge": 0}
	var wrong: Dictionary = {"contact": 0, "inside": 0, "behind": 0, "outside": 0, "edge": 0}
	var worst_m: float = 0.0
	var worst_ticks: float = 0.0
	for result in _passes():
		var verdict: Array = result.fuse
		counts[verdict[0]] += 1
		if not verdict[1]:
			wrong[verdict[0]] += 1
		elif verdict[0] == "inside":
			worst_m = maxf(worst_m, absf(verdict[2] - verdict[3]))
			worst_ticks = maxf(worst_ticks, verdict[4])
	var control_wrong: int = 0
	for i in CONTROL_PASSES:
		if not _pass(i, CentreFuseWorld).fuse[1]:
			control_wrong += 1
	var all_wrong: int = wrong.contact + wrong.inside + wrong.outside
	var caught: bool = control_wrong > 0
	return {
		"name": "Fuse finds the closest point",
		"passed": all_wrong == 0 and counts.contact > 100 and counts.inside > 100 and counts.outside > 100 and caught,
		"detail": "in %d passes from every direction at targets flying straight, turning and jinking: %d touched the jet and %d of them went off at the first touch, at 0 m; %d came closest inside the outer edge with the jet in the fuse's forward cone and %d went off at that closest point (saying how far to within %.4f m of the slow check, limit %.2f m; moments up to %.3f ticks apart where two dips run within 5 cm of each other); %d came closest with the jet behind the missile (the Forward cone test's); %d stayed outside the edge and %d went off; %d were within %.2f m of the edge, %.1f° of the cone's edge, or grazed a hitbox within 2 mm, too close to call; control: the old fuse, measuring to the jet's centre and going off at the end of the first tick inside the edge, got %d of %d passes wrong (%s)" % [
			PASSES, counts.contact, counts.contact - wrong.contact, counts.inside, counts.inside - wrong.inside,
			worst_m, AGREE_M, worst_ticks, counts.behind, counts.outside, wrong.outside, counts.edge, EDGE_BAND_M,
			CONE_BAND_DEG, control_wrong, CONTROL_PASSES, "caught" if caught else "NOT caught"],
	}


## Fuse zones (gate): in the same 10,000 passes, every burst hands each part of
## the jet exactly its zone's damage by that part's distance from the burst
## (direct hit on the part touched, heavy within 3 m, glancing out to the
## outer edge, nothing past it), and every pass that stays outside the fuse is
## a clean miss: no damage at all. Controls: a fuse with pity explosions, going
## off at its closest point out to 10 m and rattling everything that near, and
## a blast blind to distance, which hands every part of the jet heavy damage,
## are caught.
func test_fuse_zones() -> Dictionary:
	var totals: Dictionary = {"bursts": 0, "parts": 0, "wrong": 0, "boundary": 0, "direct": 0, "heavy": 0,
		"glancing": 0, "none": 0, "clean": 0, "dirty": 0}
	for result in _passes():
		var z: Dictionary = result.zones
		totals.bursts += 1 if z.burst else 0
		for key in ["parts", "wrong", "boundary", "direct", "heavy", "glancing", "none", "clean", "dirty"]:
			totals[key] += z[key]
	var pity_dirty: int = 0
	var blind_wrong: int = 0
	var widen: Callable = func(type: RefCounted) -> void: type.fuse_radius = PITY_REACH_M
	for i in CONTROL_PASSES:
		var pity: Dictionary = _pass(i, SimWorld, widen).zones
		pity_dirty += pity.dirty + pity.wrong
		blind_wrong += _pass(i, BlindBlastWorld).zones.wrong
	var caught: bool = pity_dirty > 0 and blind_wrong > 0
	var passed: bool = totals.wrong == 0 and totals.dirty == 0 and totals.direct > 100 and totals.heavy > 100 \
		and totals.glancing > 100 and totals.none > 100 and totals.clean > 100 and caught
	var z0: Dictionary = Blast.zones("default")
	return {
		"name": "Fuse zones",
		"passed": passed,
		"detail": "in the same %d passes, %d bursts handed %d parts exactly their zone's damage by their distance from the burst (%d wrong): %d took the direct hit (%.0f, more than any part holds), %d heavy shrapnel within %.0f m (%.0f), %d a glancing rattle out to the 6 m outer edge (%.0f), %d past it nothing; %d parts within %.2f m of a zone's edge were too close to call; all %d passes that stayed outside the fuse were clean misses (%d had any damage); controls: a fuse with pity explosions out to %.0f m did damage the zones don't allow %d times, and a blast blind to distance got %d parts wrong; %s" % [
			PASSES, totals.bursts, totals.parts, totals.wrong, totals.direct, float(z0.direct_hit), totals.heavy,
			float(z0.heavy_within_m), float(z0.heavy), totals.glancing, float(z0.glancing), totals.none,
			totals.boundary, ZONE_BAND_M, totals.clean + totals.dirty, totals.dirty, PITY_REACH_M, pity_dirty,
			blind_wrong, "both caught" if caught else "NOT caught"],
	}


## Forward cone (gate): a missile that has flown past its target never fuses.
## The fuse is blind behind the missile, outside its forward cone (120° from
## the nose: blind within 60° of straight back). In the same 10,000 passes,
## every pass that came closest inside the outer edge with the jet behind the
## missile didn't go off there; any that went off did so on another dip, with
## the jet in the cone there. Control: the same passes flown with a fuse that
## sees all round are caught going off on the jet behind them.
func test_forward_cone() -> Dictionary:
	var behind: int = 0
	var wrong: int = 0
	var elsewhere: int = 0
	var behind_passes: Array[int] = []
	var passes: Array = _passes()
	for i in passes.size():
		var verdict: Array = passes[i].fuse
		if verdict[0] != "behind":
			continue
		behind += 1
		behind_passes.append(i)
		if not verdict[1]:
			wrong += 1
		elif verdict[2] >= 0.0:
			elsewhere += 1
	var cone: float = _cone_of("light_fighter_base")
	var blind_tune := func(t: RefCounted) -> void: t.fuse_cone_cos = -1.0
	var control_caught: int = 0
	var control_tried: int = 0
	for i in behind_passes.slice(0, CONE_CONTROLS):
		control_tried += 1
		if not _pass(i, SimWorld, blind_tune).fuse[1]:
			control_caught += 1
	var caught: bool = control_caught > 0
	return {
		"name": "Forward cone",
		"passed": wrong == 0 and behind >= 30 and caught,
		"detail": "in the same %d passes, %d came closest inside the outer edge with the jet behind the missile, more than %.0f° from its nose (the fuse is blind within %.0f° of straight back): %d went off on the jet behind it; %d went off on another dip with the jet in the cone there (a later dip, or one within 5 cm of the closest), and the rest flew on as clean misses; control: flown again with a fuse that sees all round, %d of %d went off on the jet behind them (%s)" % [
			PASSES, behind, cone, 180.0 - cone, wrong, elsewhere, control_caught, control_tried,
			"caught" if caught else "NOT caught"],
	}
