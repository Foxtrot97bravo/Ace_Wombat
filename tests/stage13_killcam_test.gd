## Stage 13 gate: the killcam and the telemetry card. Every death reads from
## its killcam, played from tick history; every number on the telemetry card
## comes from the flight data, every tick of it.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const SimInput = preload("res://sim/sim_input.gd")
const TickHistory = preload("res://sim/tick_history.gd")
const Gunsight = preload("res://sim/bodies/gunsight.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const Killcam = preload("res://game/killcam.gd")
const Telemetry = preload("res://sim/telemetry.gd")
const VictimCamKillcam = preload("res://tests/controls/victim_cam_killcam.gd")
const SampledPathKillcam = preload("res://tests/controls/sampled_path_killcam.gd")
const LastSeenBurstKillcam = preload("res://tests/controls/last_seen_burst_killcam.gd")
const SampledTelemetry = preload("res://tests/controls/sampled_telemetry.gd")

const STAGE: String = "Stage 13: Killcam and telemetry card"
const TESTS: Array[String] = [
	"test_killcam_shows_the_cause",
	"test_telemetry_card",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const FIRE_GUN: int = 32
const FIRE_MISSILE: int = 16
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]

## 100 scripted deaths: 40 gun passes, 30 missile shots, then 30 jets into
## the ground.
const DEATHS: int = 100
const GUN_DEATHS: int = 40
const MISSILE_DEATHS: int = 30
## Gun passes run in for 2 s before the trigger, so every death has a full
## 3 s of history behind it.
const SETTLE_TICKS: int = 240
const FIRE_LIMIT_TICKS: int = 900
const DIVE_LIMIT_TICKS: int = 3600
## Missile shots run in for 3 s from far enough behind that the missile arms,
## then press the missile button once every 2.5 s until the magazine runs dry.
const MISSILE_SETTLE_TICKS: int = 360
const MISSILE_RANGE_M := Vector2(800.0, 1500.0)
const SHOT_EVERY_TICKS: int = 300
const SHOTS_LIMIT_TICKS: int = 1500
## The killcam's view: what's within this angle of where it looks, and this
## close, is on screen. Both the cause and the jet that died must be on screen
## for nearly all of the killcam, and at the end.
const VIEW_DEG: float = 35.0
const VIEW_RANGE_M: float = 4000.0
const IN_VIEW_SHARE: float = 0.95


# --- The killcam ---

## Each death is flown only through the controls, recorded in tick history,
## and handed to the killcam, which flies the last 3 s again on its own. It
## must name the cause and the jet behind it, find the same hits or the same
## impact the live flight had, and keep the cause and the jet that died on
## screen.
func test_killcam_shows_the_cause() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1313
	var deaths: int = 0
	var guns: int = 0
	var missiles: int = 0
	var grounds: int = 0
	var read_right: int = 0
	var worst_view: float = 1.0
	var control_wrong: int = 0
	var sampled_wrong: int = 0
	var last_seen_wrong: int = 0
	var attempts: int = 0
	var problem: String = ""
	var hits_matched: int = 0
	while deaths < DEATHS and attempts < 3 * DEATHS:
		attempts += 1
		var run: Dictionary
		if deaths < GUN_DEATHS:
			run = _gun_death(rng)
		elif deaths < GUN_DEATHS + MISSILE_DEATHS:
			run = _missile_death(rng)
		else:
			run = _ground_death(rng)
		if run.death < 0:
			continue
		deaths += 1
		match run.kind:
			Killcam.Cause.GUN:
				guns += 1
			Killcam.Cause.MISSILE:
				missiles += 1
			_:
				grounds += 1
		var cam: RefCounted = Killcam.new().build(run.history, run.make, 0, run.death)
		var check: Dictionary = _reads(cam, run)
		worst_view = minf(worst_view, check.view)
		hits_matched += check.hits
		if check.ok:
			read_right += 1
		elif problem == "":
			problem = "; first wrong: %s" % check.why
		var control: RefCounted = VictimCamKillcam.new()
		_copy(cam, control)
		control._frame()
		if not _reads(control, run).ok:
			control_wrong += 1
		if run.kind == Killcam.Cause.MISSILE:
			if not _reads(SampledPathKillcam.new().build(run.history, run.make, 0, run.death), run).ok:
				sampled_wrong += 1
			if not _reads(LastSeenBurstKillcam.new().build(run.history, run.make, 0, run.death), run).ok:
				last_seen_wrong += 1
	var passed: bool = deaths == DEATHS and missiles == MISSILE_DEATHS and read_right == deaths and control_wrong > 0 \
		and sampled_wrong > 0 and last_seen_wrong > 0
	return {
		"name": "Every killcam shows the cause",
		"passed": passed,
		"detail": "%d of %d scripted deaths (%d gun passes from trail, %d missile shots from trail, %d jets flown into the ground with a chaser on them; %d runs ended without a death and were flown again) read right from their killcam: the right cause and the right jet behind it; the same %d hits, the same missile path and the same point it went off at, or the same impact the live flight had, re-flown from tick history; and the cause and the jet that died on screen %s and at the end%s; controls: a death cam that chases the jet that died got %d of them wrong, and was %s; a killcam that keeps every 4th point of the missile's path got %d of the %d missile deaths wrong, and one that puts the burst where it last saw the missile got %d wrong, and were %s" % [
			read_right, deaths, guns, missiles, grounds, attempts - deaths, hits_matched, "for the whole 3 s" if worst_view >= 1.0 else "for at least %.0f%% of the 3 s" % (100.0 * worst_view), problem,
			control_wrong, "caught" if control_wrong > 0 else "NOT caught",
			sampled_wrong, missiles, last_seen_wrong, "caught" if sampled_wrong > 0 and last_seen_wrong > 0 else "NOT both caught"],
	}


## How a killcam reads against the live run: {"ok", "why", "view": the share
## of frames with the cause on screen, "hits": hits matched}.
func _reads(cam: RefCounted, run: Dictionary) -> Dictionary:
	var why: String = ""
	var matched: int = 0
	if cam.cause != run.kind:
		why = "it said %s, not %s" % [Killcam.CAUSE_NAMES[cam.cause], Killcam.CAUSE_NAMES[run.kind]]
	elif cam.killer != 1:
		why = "it blamed jet %d" % cam.killer
	elif run.kind == Killcam.Cause.GUN:
		if cam.hits.size() != run.hits.size():
			why = "it found %d hits, the flight had %d" % [cam.hits.size(), run.hits.size()]
		else:
			for i in run.hits.size():
				if cam.hits[i].at == run.hits[i].at and cam.hits[i].tick == run.hits[i].tick:
					matched += 1
			if matched != run.hits.size():
				why = "%d of its hits were not where the flight's were" % (run.hits.size() - matched)
	elif run.kind == Killcam.Cause.MISSILE:
		if cam.missile_id != run.missile_id:
			why = "it followed missile %d, not missile %d" % [cam.missile_id, run.missile_id]
		elif cam.fuse_at != run.fuse_at or cam.fuse_distance != run.fuse_distance:
			why = "it had the missile go off %.3f m from where it did, %.2f m from the jet, not %.2f m" % [
				cam.fuse_at.distance_to(run.fuse_at), cam.fuse_distance, run.fuse_distance]
		elif cam.missile_path != run.missile_path:
			why = "its missile path wasn't the flight's (%d points, the flight's %d)" % [cam.missile_path.size(), run.missile_path.size()]
	elif cam.impact != run.impact:
		why = "its impact was %.2f m from the flight's" % cam.impact.distance_to(run.impact)
	var shown: int = 0
	var last_shown: bool = false
	for k in cam.frames.size():
		var on: bool = _on_screen(cam.camera[k], cam.cause_points(k))
		if on:
			shown += 1
		last_shown = on
	var view: float = float(shown) / maxf(cam.frames.size(), 1.0)
	if why == "" and (view < IN_VIEW_SHARE or not last_shown):
		why = "the cause was on screen for %.0f%% of it%s" % [100.0 * view, "" if last_shown else ", and not at the end"]
	if why == "" and cam.frames.size() != Killcam.TICKS:
		why = "it was %d ticks long" % cam.frames.size()
	return {"ok": why == "", "why": why, "view": view, "hits": matched}


static func _on_screen(shot: Array, points: Array) -> bool:
	var eye: Vector3 = shot[0]
	var look: Vector3 = (shot[1] - eye).normalized()
	for point in points:
		var to: Vector3 = point - eye
		if to.length() > VIEW_RANGE_M or rad_to_deg(look.angle_to(to)) > VIEW_DEG:
			return false
	return true


static func _copy(from: RefCounted, to: RefCounted) -> void:
	for field in ["victim", "death_tick", "cause", "killer", "frames", "hits", "missile_id", "missile_path", "fuse_at", "fuse_distance", "impact"]:
		to.set(field, from.get(field))


## A gun pass: a shooter in trail behind its target, both level, at a random
## heading, height, speed, range and pair of airframes, holds the trigger
## until the target dies.
func _gun_death(rng: RandomNumberGenerator) -> Dictionary:
	var pair: Array = [AIRFRAMES[rng.randi() % 2], AIRFRAMES[rng.randi() % 2]]
	var world: RefCounted = _world(pair, -10000.0)
	var speed: float = rng.randf_range(550.0, 850.0) * KMH
	var heading: float = rng.randf_range(0.0, TAU)
	var target: RefCounted = world.jets[0]
	var shooter: RefCounted = world.jets[1]
	_place(world, target, Vector3(0.0, rng.randf_range(1500.0, 6000.0), 0.0), speed, heading, 0.0)
	_sit_in_trail(world, shooter, target, rng.randf_range(200.0, 400.0))
	var target_pilot := TestPilot.new(target)
	target_pilot.level(target.position.y, speed)
	var shooter_pilot := TestPilot.new(shooter)
	shooter_pilot.level(shooter.position.y, speed)
	var history := TickHistory.new(600)
	history.record(world.snapshot(), PackedFloat32Array())
	var hits: Array = []
	var death: int = -1
	for tick in SETTLE_TICKS + FIRE_LIMIT_TICKS:
		var trigger: RefCounted = shooter_pilot.fly(shooter, world)
		trigger.buttons = FIRE_GUN if tick >= SETTLE_TICKS else 0
		var packed: PackedFloat32Array = world.step([target_pilot.fly(target, world), trigger])
		history.record(world.snapshot(), packed)
		for end in world.rounds.ends:
			if end.how == Rounds.End.HIT and end.jet == 0:
				hits.append({"tick": world.tick, "at": end.at})
		if target.killed or target.crashed:
			death = world.tick
			break
	var window: Array = []
	for hit in hits:
		if hit.tick > death - Killcam.TICKS:
			window.append(hit)
	return {"kind": Killcam.Cause.GUN, "death": death, "history": history, "hits": window,
		"make": func() -> RefCounted: return _world(pair, -10000.0)}


## A missile shot: a shooter in trail behind its target, both level, at a
## random heading, height, speed, range and pair of airframes, presses the
## missile button once every 2.5 s until the target dies or the magazine runs
## dry. Only the button is scripted; everything after launch is the sim's own.
## The live path of the missile that killed it is kept the way the killcam
## keeps it: where it was after each tick of the last 3 s, then where it went
## off.
func _missile_death(rng: RandomNumberGenerator) -> Dictionary:
	var pair: Array = [AIRFRAMES[rng.randi() % 2], AIRFRAMES[rng.randi() % 2]]
	var world: RefCounted = _world(pair, -10000.0)
	var speed: float = rng.randf_range(550.0, 850.0) * KMH
	var heading: float = rng.randf_range(0.0, TAU)
	var target: RefCounted = world.jets[0]
	var shooter: RefCounted = world.jets[1]
	_place(world, target, Vector3(0.0, rng.randf_range(1500.0, 6000.0), 0.0), speed, heading, 0.0)
	_sit_in_trail(world, shooter, target, rng.randf_range(MISSILE_RANGE_M.x, MISSILE_RANGE_M.y))
	var target_pilot := TestPilot.new(target)
	target_pilot.level(target.position.y, speed)
	var shooter_pilot := TestPilot.new(shooter)
	shooter_pilot.level(shooter.position.y, speed)
	var history := TickHistory.new(600)
	history.record(world.snapshot(), PackedFloat32Array())
	var paths: Dictionary = {}
	var death: int = -1
	var killing: Dictionary = {}
	for tick in MISSILE_SETTLE_TICKS + SHOTS_LIMIT_TICKS:
		var trigger: RefCounted = shooter_pilot.fly(shooter, world)
		var since: int = tick - MISSILE_SETTLE_TICKS
		trigger.buttons = FIRE_MISSILE if since >= 0 and since % SHOT_EVERY_TICKS == 0 else 0
		var packed: PackedFloat32Array = world.step([target_pilot.fly(target, world), trigger])
		history.record(world.snapshot(), packed)
		for missile in world.missiles:
			if not paths.has(missile.id):
				paths[missile.id] = []
			paths[missile.id].append({"tick": world.tick, "at": missile.position})
		if target.killed or target.crashed:
			death = world.tick
			for end in world.missile_ends:
				if end.how == Missile.End.FUSE and end.jet == 0:
					killing = end
			break
	if death < 0 or killing.is_empty():
		return {"death": -1}
	var path := PackedVector3Array()
	for point in paths.get(killing.id, []):
		if point.tick > death - Killcam.TICKS:
			path.append(point.at)
	path.append(killing.at)
	return {"kind": Killcam.Cause.MISSILE, "death": death, "history": history, "missile_id": killing.id,
		"fuse_at": killing.at, "fuse_distance": killing.miss, "missile_path": path,
		"make": func() -> RefCounted: return _world(pair, -10000.0)}


## A jet dives into flat ground, a chaser behind and above it that pulls out.
func _ground_death(rng: RandomNumberGenerator) -> Dictionary:
	var pair: Array = [AIRFRAMES[rng.randi() % 2], AIRFRAMES[rng.randi() % 2]]
	var world: RefCounted = _world(pair, 0.0)
	var speed: float = rng.randf_range(500.0, 800.0) * KMH
	var dive: float = -deg_to_rad(rng.randf_range(20.0, 35.0))
	var heading: float = rng.randf_range(0.0, TAU)
	var victim: RefCounted = world.jets[0]
	var chaser: RefCounted = world.jets[1]
	_place(world, victim, Vector3(0.0, rng.randf_range(900.0, 2000.0), 0.0), speed, heading, dive)
	var along: Vector3 = victim.velocity.normalized()
	_place(world, chaser, victim.position - along * rng.randf_range(400.0, 800.0) + Vector3.UP * 150.0, speed, heading, dive)
	var victim_pilot := TestPilot.new(victim)
	victim_pilot.path(dive)
	victim_pilot.target_speed = speed
	var chaser_pilot := TestPilot.new(chaser)
	chaser_pilot.path(dive)
	chaser_pilot.target_speed = speed
	var pulled_out: bool = false
	var history := TickHistory.new(600)
	history.record(world.snapshot(), PackedFloat32Array())
	var death: int = -1
	for tick in DIVE_LIMIT_TICKS:
		if not pulled_out and chaser.position.y < 1000.0:
			chaser_pilot.path(deg_to_rad(15.0))
			pulled_out = true
		var packed: PackedFloat32Array = world.step([victim_pilot.fly(victim, world), chaser_pilot.fly(chaser, world)])
		history.record(world.snapshot(), packed)
		if victim.crashed:
			death = world.tick
			break
		if chaser.crashed:
			break
	return {"kind": Killcam.Cause.TERRAIN, "death": death, "history": history, "impact": victim.position,
		"make": func() -> RefCounted: return _world(pair, 0.0)}


## A world over flat ground at a height, with jets of these airframes in order.
static func _world(airframes: Array, ground: float) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(ground)
	for airframe in airframes:
		world.add_jet(JetFactory.create(airframe))
	return world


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
## low enough and far enough across that its trimmed gun line (its gun is
## off the centreline) lies along the gunsight's aim.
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


# --- The telemetry card ---

## An 8 s sortie for jet 0: in trail behind a target, firing the gun in two
## bursts and two missiles, while a third jet comes head-on firing two
## missiles at it; then a hard turn. The card is kept tick by tick; the same
## numbers are worked out here from the raw flight data, recorded every tick.
## Every number must match exactly.
func test_telemetry_card() -> Dictionary:
	var real: Dictionary = _sortie(Telemetry)
	var sampled: Dictionary = _sortie(SampledTelemetry)
	var wrong: Array = _differences(real.card, real.raw)
	var control_wrong: Array = _differences(sampled.card, sampled.raw)
	var c: Dictionary = real.card
	return {
		"name": "Telemetry card matches the flight data",
		"passed": wrong.is_empty() and not control_wrong.is_empty() and c.rounds > 0 and c.missiles > 0 and real.raw.near_miss_m < INF,
		"detail": "every number matched the raw flight data exactly%s: %d rounds fired, %d hits; %d missiles fired, %d hits; average engagement speed %.1f km/h over %.1f s; most G %.2f; closest near miss %.1f m; control: a card that reads the sim every other tick, as a 60 frame-a-second display would, got %s wrong, and was %s" % [
			"" if wrong.is_empty() else " EXCEPT " + ", ".join(wrong), c.rounds, c.round_hits, c.missiles, c.missile_hits,
			c.engagement_speed_kmh, c.engaged_s, c.max_g, c.near_miss_m, ", ".join(control_wrong) if not control_wrong.is_empty() else "nothing",
			"caught" if not control_wrong.is_empty() else "NOT caught"],
	}


static func _differences(card: Dictionary, raw: Dictionary) -> Array:
	var wrong: Array = []
	for key in ["rounds", "round_hits", "missiles", "missile_hits", "engagement_speed_kmh", "max_g", "near_miss_m"]:
		if card[key] != raw[key]:
			wrong.append(key.replace("_", " "))
	return wrong


func _sortie(card_script: GDScript) -> Dictionary:
	var world: RefCounted = _world(["light_fighter", "light_fighter", "light_fighter"], -10000.0)
	var speed: float = 650.0 * KMH
	var me: RefCounted = world.jets[0]
	var target: RefCounted = world.jets[1]
	var enemy: RefCounted = world.jets[2]
	_place(world, target, Vector3(0.0, 3000.0, 0.0), speed, 0.0, 0.0)
	_sit_in_trail(world, me, target, 300.0)
	_place(world, enemy, Vector3(30.0, 3030.0, -5000.0), speed, PI, 0.0)
	var pilots: Array = [TestPilot.new(me), TestPilot.new(target), TestPilot.new(enemy)]
	pilots[0].level(me.position.y, speed)
	pilots[1].level(3000.0, speed)
	pilots[2].level(3030.0, speed)
	var card: RefCounted = card_script.new()
	card.start(world)
	var rounds_before: int = me.rounds_fired
	var seen: Dictionary = {}
	var my_missiles: int = 0
	var round_hits: int = 0
	var missile_hits: int = 0
	var max_g: float = -INF
	var speed_sum: float = 0.0
	var engaged: int = 0
	var passes: Dictionary = {}
	var fused_on_me: Dictionary = {}
	var missile_from: Dictionary = {}
	var me_from: Vector3 = me.position
	var alive: bool = true
	for tick in 960:
		if tick == 600:
			pilots[0].level_turn(4.0, 1.0, speed)
		var inputs: Array = []
		for j in 3:
			inputs.append(pilots[j].fly(world.jets[j], world))
			inputs[j].buttons = 0
		if (tick >= 60 and tick < 240) or (tick >= 300 and tick < 420):
			inputs[0].buttons |= FIRE_GUN
		if tick == 100 or tick == 400:
			inputs[0].buttons |= FIRE_MISSILE
		if tick == 30 or tick == 200:
			inputs[2].buttons |= FIRE_MISSILE
		world.step(inputs)
		card.record(world)
		# The raw flight data, every tick.
		for missile in world.missiles:
			if missile.launcher == 0 and not seen.has(missile.id):
				my_missiles += 1
			seen[missile.id] = true
		for end in world.rounds.ends:
			if end.how == Rounds.End.HIT and end.shooter == 0 and end.jet != 0:
				round_hits += 1
		var ended: Dictionary = {}
		for end in world.missile_ends:
			ended[end.id] = end
			if end.how == Missile.End.FUSE and end.launcher == 0 and end.jet >= 0 and end.jet != 0:
				missile_hits += 1
			if end.how == Missile.End.FUSE and end.jet == 0:
				fused_on_me[end.id] = true
				passes.erase(end.id)
		var paths: Array = []
		for missile in world.missiles:
			paths.append([missile.id, missile.launcher, missile.position, 1.0])
		for id in ended:
			paths.append([id, ended[id].launcher, ended[id].at, ended[id].share])
		for p in paths:
			if not missile_from.has(p[0]):
				missile_from[p[0]] = p[2]
				continue
			if p[1] != 0 and alive and not fused_on_me.has(p[0]):
				var r0: Vector3 = missile_from[p[0]] - me_from
				var closing: Vector3 = (p[2] - me_from.lerp(me.position, p[3])) - r0
				var span: float = closing.length_squared()
				var t: float = 0.0 if span == 0.0 else clampf(-r0.dot(closing) / span, 0.0, 1.0)
				passes[p[0]] = minf(passes.get(p[0], INF), (r0 + closing * t).length())
			missile_from[p[0]] = p[2]
		for id in ended:
			missile_from.erase(id)
		if alive:
			max_g = maxf(max_g, me.load_factor)
			for j in [1, 2]:
				var other: RefCounted = world.jets[j]
				if not other.crashed and not other.killed and me.position.distance_to(other.position) <= Telemetry.ENGAGED_M:
					engaged += 1
					speed_sum += me.airspeed
					break
			alive = not (me.killed or me.crashed)
		me_from = me.position
	var near: float = INF
	for id in passes:
		near = minf(near, passes[id])
	var raw: Dictionary = {
		"rounds": me.rounds_fired - rounds_before, "round_hits": round_hits, "missiles": my_missiles,
		"missile_hits": missile_hits, "engagement_speed_kmh": speed_sum / engaged * 3.6 if engaged > 0 else 0.0,
		"max_g": max_g, "near_miss_m": near,
	}
	return {"card": card.card(0), "raw": raw}
