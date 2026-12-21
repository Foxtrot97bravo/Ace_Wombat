## Fights for the Stage 15 gate: AI pilots against each other over the test
## range, in its weather. Each fight is set up from a seed, flown tick by tick
## through the world's ordinary step, and recorded: every tick's packed
## inputs, every jet's state, every hit, kill and crash, and where every gun
## was pointing against where the sight said it had to point.
##
## A fight can be flown twice, the second time with one jet flying something
## else from a chosen tick: an AI pilot that only knows what its senses tell
## it can't fly any differently until that difference reaches its senses.
## Whether it could have is judged here by the test's own generous version of
## the True Star's senses, written apart from the AI pilot's.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const Radio = preload("res://sim/pilots/ai/radio.gd")
const Gunsight = preload("res://sim/bodies/gunsight.gd")
const SearchRadar = preload("res://sim/avionics/search_radar.gd")

const WEATHER_FILE: String = "res://data/weather/test_range_weather.json"
const WEATHER_TYPES_FILE: String = "res://data/weather/weather_types.json"
const BUTTON_FIRE_GUN: int = 32
## Aim is measured on every this-many-th tick a gun is firing.
const AIM_SAMPLE_TICKS: int = 16
## A crash counts as forced if, in this long before it, an enemy had the
## jet in its gun or the jet had been hit.
const FORCED_S: float = 5.0
## A fork is settled once this long has passed since it with the observer
## still flying as before and nothing of the difference in its reach.
const FORK_WINDOW_S: float = 20.0

## The test's own, generous senses: what anything an AI pilot has could
## possibly pick up. Everything reaches a little further than the True Star
## allows and the blind spots are a little smaller, so that only a pilot that
## truly knew too much is ever caught.
const EYE_M: float = 5000.0 * 1.2 * 1.05
const MISSILE_EYE_M: float = 1500.0 * 1.2 * 1.05
const SUN_CONE: float = deg_to_rad(13.0)
const SUN_FACTOR: float = 0.25 * 1.25
const CLOUD_SLACK: float = 1.2
## How far below the horizon the eyes reach over the nose, the rails and the
## tail: 3° further down than a pilot's own (12°, 40° and 8°), so the blind
## spots under the jet are smaller. Dead astern, the hidden cone is 3°
## narrower than a pilot's 12°.
const BELOW_NOSE: float = deg_to_rad(15.0)
const BELOW_SIDE: float = deg_to_rad(43.0)
const BELOW_TAIL: float = deg_to_rad(11.0)
const DEAD_ASTERN: float = deg_to_rad(9.0)
const RADAR_SLACK: float = 1.05
const RADAR_CONE_SLACK: float = deg_to_rad(5.0)
const SUN := Vector3(0.321394, 0.766044, 0.55667)

static var _weather: Dictionary = {}
static var _weather_types: Dictionary = {}
static var _ai_data: Dictionary = {}
static var _radar_data: Dictionary = {}


## One jet in a fight.
class Fighter:
	extends RefCounted
	var airframe: String = "light_fighter"
	var at := Vector3.ZERO
	var heading: float = 0.0
	var climb: float = 0.0
	var speed: float = 220.0
	var team: int = 0
	## An AI pilot's skill level (Skill.Level), or -1 for a target drone.
	var level: int = 1
	var temperament: String = "turn_fighter"
	var job: Dictionary = {"kind": "patrol"}
	var flight := PackedInt32Array()
	var drone_move: int = DronePilot.Move.STRAIGHT
	var callsign: String = ""
	## A control: an AI pilot script to fly this jet instead of the real one.
	var pilot_script: GDScript = null
	## A target that can't be shot down, for measuring aim over a long track.
	var unbreakable: bool = false


## A fight: its sides, how long it may last, and the fork, if it's flown
## twice: from `fork_tick`, the jet in `fork_slot` flies `fork_move` instead.
class Setup:
	extends RefCounted
	var kind: String = "duel"
	var seed: int = 1
	var sides: Array = []
	var seconds: float = 120.0
	var weather: bool = true
	var fork_slot: int = -1
	var fork_tick: int = 0
	var fork_move: int = DronePilot.Move.TURN
	var fork_direction: float = 1.0
	## The AI pilot whose reactions the fork checks.
	var observer: int = 0
	## Stop when only one team is left flying.
	var to_the_end: bool = true


static func warm_up() -> void:
	if _weather.is_empty():
		_weather = DataFiles.load_json(WEATHER_FILE)
		_weather_types = DataFiles.load_json(WEATHER_TYPES_FILE)
		_ai_data = DataFiles.load_json(Skill.AI_FILE)
		_radar_data = DataFiles.load_json(SearchRadar.RADAR_FILE)
		TestWorlds.test_range_terrain()


static func ai_data() -> Dictionary:
	warm_up()
	return _ai_data


## The world and pilots for a setup: [world, pilots, radio, team_of, skills].
## `forked`: fly the fork's jet with its alternative from the fork tick.
static func build(setup: Setup) -> Array:
	warm_up()
	var world: RefCounted = TestWorlds.airfield()
	if setup.weather:
		world.wind.configure_weather(_weather, _weather_types)
	var team_of := PackedInt32Array()
	for side in setup.sides:
		team_of.append(side.team)
	var callsigns: Dictionary = {}
	for i in setup.sides.size():
		var side: Fighter = setup.sides[i]
		callsigns[i] = side.callsign if side.callsign != "" else "%s %d" % [["Viper", "Raven"][side.team % 2], i + 1]
	for side in setup.sides:
		var jet: RefCounted = JetFactory.create(side.airframe)
		var ahead := Vector3(sin(side.heading) * cos(side.climb), sin(side.climb), -cos(side.heading) * cos(side.climb))
		var facing := Basis.looking_at(ahead, Vector3.UP)
		jet.place(side.at, ahead * side.speed, facing.get_rotation_quaternion())
		jet.core_spool = 0.85
		if side.unbreakable:
			for k in jet.structure.size():
				jet.structure[k] = 1.0e12
		world.add_jet(jet)
		jet.measure(world)
		_trim(jet, world, facing)
	var radio: RefCounted = Radio.new(float(_ai_data["radio"]["call_s"]))
	var pilots: Array = []
	var skills: Array = []
	for i in setup.sides.size():
		var side: Fighter = setup.sides[i]
		if side.level < 0:
			var drone: RefCounted = DronePilot.new()
			drone.heading = side.heading
			drone.altitude = side.at.y
			drone.speed = side.speed
			drone.start(side.drone_move)
			pilots.append(drone)
			skills.append(null)
			continue
		var skill: RefCounted = Skill.make(side.level, side.temperament, _ai_data)
		var flight: PackedInt32Array = side.flight if not side.flight.is_empty() else PackedInt32Array([i])
		var made: GDScript = side.pilot_script if side.pilot_script != null else AIPilot
		pilots.append(made.new(world, i, team_of, radio, skill, {
			"flight": flight, "job": side.job, "callsigns": callsigns, "seed": setup.seed,
			"home": Vector3(0.0, 1500.0, 0.0)}))
		skills.append(skill)
	return [world, pilots, radio, team_of, skills]


## Noses the jet up by the angle of attack that holds it in level flight.
static func _trim(jet: RefCounted, world: RefCounted, facing: Basis) -> void:
	var lift_needed: float = jet.mass * SimConstants.GRAVITY / maxf(jet.dynamic_pressure * jet.wing_area, 1.0)
	var a: float = 0.0
	while a < 20.0 and jet.lift.at(a) * jet.lift_mach.at(jet.mach) < lift_needed:
		a += 0.05
	jet.orientation = (facing * Basis(Vector3.RIGHT, deg_to_rad(a))).get_rotation_quaternion()
	jet.measure(world)


## Flies a setup once and records it. `forked`: with the fork's jet flying
## its alternative from the fork tick (else the fight as set up).
## `against`: an earlier recording of the same fight to compare with tick by
## tick; the flight stops once the comparison is settled.
static func fly(setup: Setup, forked: bool = false, against: Dictionary = {}) -> Dictionary:
	var made: Array = build(setup)
	var world: RefCounted = made[0]
	var pilots: Array = made[1]
	var radio: RefCounted = made[2]
	var team_of: PackedInt32Array = made[3]
	var skills: Array = made[4]
	var n: int = world.jets.size()
	var ticks: int = int(setup.seconds * SimConstants.TICK_RATE)
	var inputs := PackedFloat32Array()
	var states: Array = []  # per tick: PackedFloat64Array of every jet's position, velocity, orientation
	var hits: Array = []  # [tick, shooter, jet, damage]
	var kills: Array = []  # [tick, jet, by]
	var crashes: Array = []  # [tick, jet]
	var aim: Array = []  # [tick, shooter, error rad, range]
	var warnings: Array = []  # per tick: PackedByteArray, per jet 1 for its lock warning, 2 for its launch warning
	var missile_marks: Array = []  # per tick: PackedFloat64Array of every missile in flight's id, x, y, z
	var fired: PackedInt32Array = PackedInt32Array()
	fired.resize(n)
	var gone := PackedByteArray()
	gone.resize(n)
	var alternative: RefCounted = null
	var compare: Dictionary = {}
	if not against.is_empty():
		compare = _start_compare(setup, against, made)
	var end_tick: int = ticks
	var settled: bool = false
	var t: int = 0
	while t < ticks:
		if forked and t == setup.fork_tick and setup.fork_slot >= 0:
			alternative = DronePilot.new()
			alternative.direction = setup.fork_direction
			alternative.g = 4.0
			alternative.altitude = world.jets[setup.fork_slot].position.y
			alternative.speed = 0.0
			alternative.throttle = 0.9
			alternative.start(setup.fork_move)
		var tick_inputs: Array = []
		for i in n:
			var p: RefCounted = pilots[i]
			if alternative != null and i == setup.fork_slot:
				tick_inputs.append(alternative.fly(world.jets[i]))
			elif skills[i] == null:
				tick_inputs.append(p.fly(world.jets[i]))
			else:
				tick_inputs.append(p.fly())
		var held := PackedFloat64Array()
		for jet in world.jets:
			held.append(_structure_left(jet))
		var flat: PackedFloat32Array = world.step(tick_inputs)
		inputs.append_array(flat)
		var state := PackedFloat64Array()
		for jet in world.jets:
			state.append_array([jet.position.x, jet.position.y, jet.position.z, jet.velocity.x, jet.velocity.y, jet.velocity.z,
				jet.orientation.x, jet.orientation.y, jet.orientation.z, jet.orientation.w])
		states.append(state)
		var gun_damage := PackedFloat64Array()
		gun_damage.resize(n)
		for end in world.rounds.ends:
			if end.has("jet"):
				hits.append([t, int(end["shooter"]), int(end["jet"]), float(end["damage"])])
				gun_damage[int(end["jet"])] += float(end["damage"])
		# A missile that burst on a jet: what the jet lost this tick, less
		# what the gun took.
		for end in world.missile_ends:
			var struck: int = int(end["jet"])
			if struck >= 0:
				var lost: float = maxf(held[struck] - _structure_left(world.jets[struck]) - gun_damage[struck], 0.0)
				hits.append([t, int(end["launcher"]), struck, lost])
				gun_damage[struck] += lost
		var warn := PackedByteArray()
		warn.resize(n)
		for i in n:
			warn[i] = (1 if world.jets[i].lock_warning else 0) | (2 if world.jets[i].launch_warning else 0)
		warnings.append(warn)
		var marks := PackedFloat64Array()
		for missile in world.missiles:
			marks.append_array([float(missile.id), missile.position.x, missile.position.y, missile.position.z])
		missile_marks.append(marks)
		for i in n:
			var jet: RefCounted = world.jets[i]
			if gone[i] == 0 and (jet.killed or jet.crashed):
				gone[i] = 1
				if jet.killed:
					var by: int = -1
					for k in range(hits.size() - 1, -1, -1):
						if hits[k][2] == i:
							by = hits[k][1]
							break
					kills.append([t, i, by])
				else:
					crashes.append([t, i])
		# Where each firing gun pointed against where the sight said it had to.
		for i in n:
			if skills[i] == null or int(flat[i * SimInput.FIELDS + 4]) & BUTTON_FIRE_GUN == 0:
				continue
			fired[i] += 1
			if fired[i] % AIM_SAMPLE_TICKS != 1:
				continue
			var jet: RefCounted = world.jets[i]
			var target: int = Gunsight.target_for(world, i)
			if target < 0 or team_of[target] == team_of[i]:
				continue
			var solved: Dictionary = Gunsight.solve(world, jet, world.jets[target])
			if solved["valid"]:
				aim.append([t, i, (jet.orientation * Vector3.FORWARD).angle_to(solved["aim"]), jet.position.distance_to(world.jets[target].position)])
		if not compare.is_empty():
			if _compare_tick(compare, world, flat, t):
				end_tick = t + 1
				settled = true
				break
		t += 1
		if setup.to_the_end and _one_team_left(world, team_of, gone):
			# Fly on a second so the last moments are on the record.
			ticks = mini(ticks, t + SimConstants.TICK_RATE)
	# Flown to the end, or cut short once one side was gone: as far as it went.
	if not settled:
		end_tick = t
	var logs: Array = []
	for i in n:
		logs.append(pilots[i].brain.log if skills[i] != null else [])
	return {"inputs": inputs, "states": states, "hits": hits, "kills": kills, "crashes": crashes, "aim": aim,
		"warnings": warnings, "missile_marks": missile_marks,
		"ticks": end_tick, "team_of": team_of, "skills": skills, "radio": radio.log, "logs": logs,
		"compare": compare, "fired": fired}


## Re-flies a recorded fight from its packed inputs alone, through the
## world's replay path, with no pilot at all: the first tick whose state of
## any jet differs from the recording, or -1 if every tick matched.
static func replay(setup: Setup, record: Dictionary) -> int:
	var made: Array = build(setup)
	var world: RefCounted = made[0]
	var n: int = world.jets.size()
	var width: int = n * SimInput.FIELDS
	var inputs: PackedFloat32Array = record["inputs"]
	var states: Array = record["states"]
	for t in states.size():
		world.step_flat(inputs.slice(t * width, (t + 1) * width))
		var state: PackedFloat64Array = states[t]
		for j in n:
			if _differs(world, state, j):
				return t
	return -1


## All the structure a jet has left, over its parts.
static func _structure_left(jet: RefCounted) -> float:
	var left: float = 0.0
	for part in jet.structure.size():
		left += jet.structure[part]
	return left


static func _one_team_left(world: RefCounted, team_of: PackedInt32Array, gone: PackedByteArray) -> bool:
	var teams: Dictionary = {}
	for i in world.jets.size():
		if gone[i] == 0:
			teams[team_of[i]] = true
	return teams.size() <= 1


# --- The fork: is anything reacted to before it could be known? ---

## Compares a forked flight with the recording of the original, tick by
## tick, for the observer: the first tick its inputs part from the
## original's (`parted`), and the first tick anything that differs could
## have reached it (`could_know`): a jet that differs, in reach of its own
## generous senses or a wingman's (whose call takes call_s to say), or its
## own jet differing for any reason but its own inputs.
static func _start_compare(setup: Setup, against: Dictionary, made: Array) -> Dictionary:
	var world: RefCounted = made[0]
	var team_of: PackedInt32Array = made[3]
	var skills: Array = made[4]
	var o: int = setup.observer
	var wingmen: Array = []
	for i in world.jets.size():
		if i != o and team_of[i] == team_of[o] and skills[i] != null:
			wingmen.append(i)
	var radars: Array = []
	for jet in world.jets:
		radars.append(SearchRadar.fitted(jet.airframe_id, _radar_data))
	return {"against": against, "observer": o, "wingmen": wingmen, "radars": radars,
		"reaction": int(skills[o].reaction_ticks), "call_ticks": int(made[2].call_ticks),
		"parted": -1, "could_know": -1, "radio_could_know": -1, "how": "", "fork_tick": setup.fork_tick,
		"own_moved": -1}


## One tick of the comparison, at loop tick `t`: the observer's inputs for
## tick t were just flown, and the world has stepped to tick t + 1. True once
## it's settled: the observer parted before it could have known, or both are
## known, or it never reacted long after it could have.
static func _compare_tick(c: Dictionary, world: RefCounted, flat: PackedFloat32Array, t: int) -> bool:
	var against: Dictionary = c["against"]
	var o: int = c["observer"]
	var fields: int = SimInput.FIELDS
	var width: int = world.jets.size() * fields
	if t >= int(against["ticks"]) - 1:
		return true
	var original: PackedFloat32Array = against["inputs"]
	if c["parted"] < 0:
		for f in fields:
			if flat[o * fields + f] != original[t * width + o * fields + f]:
				c["parted"] = t
				break
	# The first tick the observer's own jet moved for any reason but its own
	# inputs: from then on its hands answer its own jet, not a threat.
	if c["own_moved"] < 0 and c["parted"] < 0 and _differs(world, against["states"][t], o):
		c["own_moved"] = t + 1
	if c["could_know"] < 0:
		var now: int = t + 1
		var before: PackedFloat64Array = against["states"][t]
		var heard: int = (1 if world.jets[o].lock_warning else 0) | (2 if world.jets[o].launch_warning else 0)
		if c["parted"] < 0 and _differs(world, before, o):
			c["could_know"] = now
			c["how"] = "its own jet moved"
		elif heard != int(against["warnings"][t][o]):
			c["could_know"] = now
			c["how"] = "its warnings"
		elif _missile_differs_near(world, against["missile_marks"][t], o):
			c["could_know"] = now
			c["how"] = "its senses"
		else:
			for j in world.jets.size():
				if j == o or not _differs(world, before, j):
					continue
				if could_detect(world, o, _state_position(before, j), now, c["radars"][o]) or could_detect(world, o, world.jets[j].position, now, c["radars"][o]):
					c["could_know"] = now
					c["how"] = "its senses"
					break
				for w in c["wingmen"]:
					if j == w:
						continue
					if could_detect(world, w, _state_position(before, j), now, c["radars"][w]) or could_detect(world, w, world.jets[j].position, now, c["radars"][w]):
						var by_radio: int = now + int(c["call_ticks"])
						if c["radio_could_know"] < 0 or by_radio < c["radio_could_know"]:
							c["radio_could_know"] = by_radio
		if c["could_know"] < 0 and c["radio_could_know"] >= 0 and now >= c["radio_could_know"]:
			c["could_know"] = c["radio_could_know"]
			c["how"] = "a wingman's call"
	var parted: int = c["parted"]
	var known: int = c["could_know"]
	if parted < 0 and known < 0 and t > int(c["fork_tick"]) + int(FORK_WINDOW_S * SimConstants.TICK_RATE):
		return true
	if parted >= 0 and (known < 0 or parted < known):
		return true
	if parted >= 0 and known >= 0:
		return true
	if known >= 0 and t > known + c["reaction"] + 3 * SimConstants.TICK_RATE:
		return true
	return false


## Whether a missile in flight differs from the recording (there in one and
## not the other, or somewhere else) within the generous reach of the eyes
## of jet `o`: no blind spots, past the keep range.
static func _missile_differs_near(world: RefCounted, marks: PackedFloat64Array, o: int) -> bool:
	var eye: Vector3 = world.jets[o].position
	var was: Dictionary = {}
	for k in range(0, marks.size(), 4):
		was[int(marks[k])] = Vector3(marks[k + 1], marks[k + 2], marks[k + 3])
	for missile in world.missiles:
		var then: Variant = was.get(int(missile.id))
		was.erase(int(missile.id))
		if then != null and then == missile.position:
			continue
		if missile.position.distance_to(eye) < MISSILE_EYE_M or (then != null and (then as Vector3).distance_to(eye) < MISSILE_EYE_M):
			return true
	for id in was:
		if (was[id] as Vector3).distance_to(eye) < MISSILE_EYE_M:
			return true
	return false


static func _differs(world: RefCounted, before: PackedFloat64Array, j: int) -> bool:
	var jet: RefCounted = world.jets[j]
	var k: int = j * 10
	return before[k] != jet.position.x or before[k + 1] != jet.position.y or before[k + 2] != jet.position.z \
		or before[k + 3] != jet.velocity.x or before[k + 4] != jet.velocity.y or before[k + 5] != jet.velocity.z \
		or before[k + 6] != jet.orientation.x or before[k + 7] != jet.orientation.y or before[k + 8] != jet.orientation.z or before[k + 9] != jet.orientation.w


static func _state_position(state: PackedFloat64Array, j: int) -> Vector3:
	return Vector3(state[j * 10], state[j * 10 + 1], state[j * 10 + 2])


static func state_of(state: PackedFloat64Array, j: int) -> Array:
	var k: int = j * 10
	return [Vector3(state[k], state[k + 1], state[k + 2]), Vector3(state[k + 3], state[k + 4], state[k + 5]),
		Quaternion(state[k + 6], state[k + 7], state[k + 8], state[k + 9])]


## The test's own generous senses: could anything the pilot of jet `o`
## carries pick up a jet at `point` at tick `t`? Radar a little further and
## wider than its own; eyes out past the keep range, into the sun a little
## further, through cloud a little further, with blind spots a little
## smaller, and no G vignette at all. Terrain blocks both.
static func could_detect(world: RefCounted, o: int, point: Vector3, t: int, radar: RefCounted) -> bool:
	var jet: RefCounted = world.jets[o]
	if jet.crashed:
		return false
	var to: Vector3 = point - jet.position
	var d: float = to.length()
	if d < 1.0:
		return true
	var nose: Vector3 = jet.orientation * Vector3.FORWARD
	if d <= radar.range_m * RADAR_SLACK and nose.angle_to(to) <= deg_to_rad(radar.cone_deg) + RADAR_CONE_SLACK:
		if world.terrain.line_of_sight(jet.position, point):
			return true
	if d > EYE_M:
		return false
	var line: Vector3 = to / d
	var local: Vector3 = jet.orientation.inverse() * line
	var up: float = asin(clampf(local.y, -1.0, 1.0))
	var round_from_nose: float = absf(atan2(local.x, -local.z))
	var lowest: float = BELOW_TAIL
	if round_from_nose < deg_to_rad(30.0):
		lowest = BELOW_NOSE
	elif round_from_nose < deg_to_rad(90.0):
		lowest = lerpf(BELOW_NOSE, BELOW_SIDE, (round_from_nose - deg_to_rad(30.0)) / deg_to_rad(60.0))
	elif round_from_nose < deg_to_rad(150.0):
		lowest = lerpf(BELOW_SIDE, BELOW_TAIL, (round_from_nose - deg_to_rad(90.0)) / deg_to_rad(60.0))
	if up < -lowest:
		return false
	if round_from_nose > PI - DEAD_ASTERN and up < DEAD_ASTERN:
		return false
	var reach: float = EYE_M
	if line.angle_to(SUN) < SUN_CONE:
		reach *= SUN_FACTOR
	reach *= minf(world.wind.sight(jet.position, point, t) * CLOUD_SLACK, 1.0)
	if d > reach:
		return false
	return world.terrain.line_of_sight(jet.position, point)


# --- Reading a recorded fight ---

## Whether a crash was forced: in the seconds before it, an enemy had the
## jet in its gun (within 2 km, behind it, its nose on it), a missile was
## locked on it, or it had been hit.
static func forced(record: Dictionary, crash: Array) -> bool:
	var t: int = crash[0]
	var j: int = crash[1]
	var team_of: PackedInt32Array = record["team_of"]
	var from: int = maxi(0, t - int(FORCED_S * SimConstants.TICK_RATE))
	for h in record["hits"]:
		if h[2] == j and h[0] >= from and h[0] <= t:
			return true
	var warnings: Array = record["warnings"]
	for k in range(from, mini(t + 1, warnings.size())):
		if int(warnings[k][j]) & 1:
			return true
	var states: Array = record["states"]
	for k in range(from, mini(t + 1, states.size())):
		var me: Array = state_of(states[k], j)
		for e in team_of.size():
			if team_of[e] == team_of[j]:
				continue
			var them: Array = state_of(states[k], e)
			var rel: Vector3 = them[0] - me[0]
			if rel.length() > 2000.0:
				continue
			var my_path: Vector3 = me[1].normalized()
			var their_nose: Vector3 = them[2] * Vector3.FORWARD
			if (-my_path).angle_to(rel) < deg_to_rad(80.0) and their_nose.angle_to(-rel) < deg_to_rad(35.0):
				return true
	return false
