## Stage 15 gate: AI pilots. Every test flies AI pilots in the world's own
## step, through their own SimInput, over the test range in its weather, and
## measures what they did.
##
## One batch of 1,000 fights serves three tests: duels from every geometry,
## bounces from where the pilot can't see (far astern, dead astern, out of the
## sun, out of the cloud bank, from behind a ridge), pairs with wingmen on the
## radio, and low-level fights over the ridges, the canyon and the mesas. Each
## fight is flown twice: as it happened, and with one jet flying something
## else from a moment in the fight (ai_fights.gd). The batch runs on two
## threads, each fight in a world of its own.
extends RefCounted

const STAGE: String = "Stage 15: AI pilots"
const TESTS: Array[String] = [
	"test_sensor_only", "test_no_psychic_reactions", "test_human_limits", "test_same_jet",
	"test_skill_ladder", "test_teamwork", "test_no_dumb_deaths",
]

const AIFights = preload("res://tests/ai_fights.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const Memory = preload("res://sim/pilots/ai/memory.gd")
const FightRead = preload("res://sim/pilots/ai/fight_read.gd")
const RadioCall = preload("res://sim/pilots/ai/radio_call.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Blast = preload("res://sim/bodies/blast.gd")
const XRayPilot = preload("res://tests/controls/xray_ai_pilot.gd")
const InstantReflexPilot = preload("res://tests/controls/instant_reflex_ai_pilot.gd")
const PerfectAimPilot = preload("res://tests/controls/perfect_aim_ai_pilot.gd")
const NudgingPilot = preload("res://tests/controls/nudging_ai_pilot.gd")
const LoneWolfPilot = preload("res://tests/controls/lone_wolf_ai_pilot.gd")
const GroundBlindPilot = preload("res://tests/controls/ground_blind_ai_pilot.gd")
const PeekingPilot = preload("res://tests/controls/peeking_ai_pilot.gd")

const THREADS: int = 2
const FIGHTS: int = 1000
const SUN := Vector3(0.321394, 0.766044, 0.55667)
const TEMPERAMENTS: Array[String] = ["turn_fighter", "boom_and_zoom", "missile_sniper", "loyal_wingman", "gun_duelist"]
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]

## The sensor-only audit. The brain's files: none may name any way into the
## world, the engine, files or other objects, or hold state shared between
## pilots; each may preload only the brain's own files and the plain input
## and constants. The moving map alone holds the terrain and structures,
## behind its one lookup.
const AI_DIR: String = "res://sim/pilots/ai/"
const BRAIN_FILES: Array[String] = [
	"brain.gd", "memory.gd", "decision.gd", "fight_read.gd", "maneuvers.gd", "hands.gd", "flight_command.gd",
	"skill.gd", "contact.gd", "picture.gd", "instruments.gd", "radio_call.gd", "moving_map.gd", "weapons.gd",
]
const FORBIDDEN: Array[String] = [
	"world", "jets", "missiles", "rounds", "structures", "terrain", "wind", "flares", "chaff",
	"vehicles", "trucks", "bombs", "rockets", "vehicle_sides",
	"Engine", "OS", "Time", "ProjectSettings", "ResourceLoader", "load", "FileAccess", "DirAccess",
	"instance_from_id", "ClassDB", "Expression", "Thread", "Mutex", "get_tree", "get_node", "JavaScriptBridge",
	"Gunsight", "SearchRadar", "SimWorld", "JetFactory", "Senses", "Radio", "senses", "radio",
	"set_script", "get_script", "Callable", "callv", "get_meta", "set_meta", "get_indexed", "set_indexed",
]
const MAP_ALLOWED: Array[String] = ["terrain", "structures"]
const PRELOAD_ALLOWED: Array[String] = ["res://sim/sim_input.gd", "res://sim/sim_constants.gd"]
const SKILL_ALLOWED: Array[String] = ["res://sim/data_files.gd"]
const WALK_ALLOWED_NATIVE: Array[String] = ["RandomNumberGenerator"]

## Human limits: the True Star's reaction times by skill, and the aim floors
## the Build plan's Decisions table holds until Kish's best tester's tracking
## is recorded, from data/pilots/ai_pilots.json.
const LEVEL_NAMES: Array[String] = ["Rookie", "Veteran", "Ace"]
## At least this many measurements of each, per skill level.
const MIN_REACTIONS: int = 50
const MIN_AIM_SAMPLES: int = 200
## The tracking task: runs per skill level, how long each, and when its
## samples start counting.
const TRACKING_RUNS: int = 6
const TRACKING_S: float = 30.0
const TRACKING_SETTLE_S: float = 5.0
const MIN_TRACKING_SAMPLES: int = 600

## The skill ladder: same-jet duels, nose to nose 6 km apart, 4 minutes each,
## close-in fighters on both sides (turn fighters and loyal wingmen; a boom-
## and-zoom pilot or a missile sniper avoids the knife fight by design), sides
## swapped every other duel. The higher skill wins a duel by killing the
## other first, or by doing it more damage when both survive; a draw counts
## against it.
const LADDER_DUELS: int = 10
const LADDER_WINS: int = 7
const LADDER_S: float = 240.0
## Teamwork: an Ace pair against a lone Veteran, 12 km apart nose to nose, 2
## minutes. A bracket: before either is within 1.5 km of the target, both are
## within 10 km of it and at least 90 degrees apart as it sees them.
const TEAM_FIGHTS: int = 10
const TEAM_NEEDED: int = 8
const TEAM_S: float = 120.0
const BRACKET_ANGLE: float = deg_to_rad(90.0)
const BRACKET_REACH_M: float = 10000.0
const BRACKET_BEFORE_M: float = 1500.0
## Same jet: this many recorded fights replayed from their packed inputs.
const REPLAYS: int = 12

var _batch: Array = []


# --- Fights ---

static func _fighter(level: int, team: int, at: Vector3, heading: float, temperament: String, airframe: String = "light_fighter") -> RefCounted:
	var f: RefCounted = AIFights.Fighter.new()
	f.level = level
	f.team = team
	f.at = at
	f.heading = heading
	f.temperament = temperament
	f.airframe = airframe
	return f


static func _ahead(heading: float) -> Vector3:
	return Vector3(sin(heading), 0.0, -cos(heading))


## The highest ground within 2 km of a point, from the test range's terrain.
static func _highest_near(at: Vector3) -> float:
	var terrain: RefCounted = TestWorlds.test_range_terrain()
	var top: float = -INF
	for i in 17:
		for j in 17:
			top = maxf(top, terrain.height_at(at.x + (i - 8) * 250.0, at.z + (j - 8) * 250.0))
	return top


static func _fork(setup: RefCounted, rng: RandomNumberGenerator, slot: int, observer: int, from_s: float, to_s: float) -> void:
	setup.fork_slot = slot
	setup.observer = observer
	setup.fork_tick = rng.randi_range(int(from_s * SimConstants.TICK_RATE), int(to_s * SimConstants.TICK_RATE))
	setup.fork_move = [DronePilot.Move.TURN, DronePilot.Move.CLIMB, DronePilot.Move.JINK, DronePilot.Move.STRAIGHT][rng.randi_range(0, 3)]
	setup.fork_direction = 1.0 if rng.randf() < 0.5 else -1.0


## The batch's fight for a seed: {"setup", "kind"}.
static func batch_fight(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + 101
	var roll: int = seed % 10
	if roll < 3:
		return _duel(seed, rng)
	if roll < 6:
		return _bounce(seed, rng)
	if roll < 8:
		return _pair(seed, rng)
	return _low(seed, rng)


## A duel from one of four geometries: nose to nose, crossing at the beam, one
## on the other's perch, or line abreast; anywhere from 1,500 to 6,000 m and
## never closer than 300 m to the ground around.
static func _duel(seed: int, rng: RandomNumberGenerator) -> Dictionary:
	var s: RefCounted = AIFights.Setup.new()
	s.seed = seed
	s.seconds = 50.0
	var alt: float = rng.randf_range(1500.0, 6000.0)
	var h: float = rng.randf_range(-PI, PI)
	var centre := Vector3(rng.randf_range(-4000.0, 6000.0), 0.0, rng.randf_range(-6000.0, 4000.0))
	var at_a := Vector3.ZERO
	var at_b := Vector3.ZERO
	var h_a: float = h
	var h_b: float = h
	match rng.randi_range(0, 3):
		0:
			var d: float = rng.randf_range(4000.0, 8000.0)
			var side: Vector3 = _ahead(h + PI * 0.5) * rng.randf_range(-800.0, 800.0)
			at_a = centre - _ahead(h) * d * 0.5
			at_b = centre + _ahead(h) * d * 0.5 + side
			h_b = h + PI
		1:
			var d: float = rng.randf_range(3000.0, 6000.0)
			at_a = centre - _ahead(h) * d
			at_b = centre - _ahead(h + PI * 0.5) * d
			h_b = h + PI * 0.5
		2:
			var off: float = rng.randf_range(-deg_to_rad(60.0), deg_to_rad(60.0))
			at_b = centre
			at_a = centre - _ahead(h + off) * rng.randf_range(1000.0, 2500.0)
		_:
			var d: float = rng.randf_range(1500.0, 3000.0)
			at_a = centre - _ahead(h + PI * 0.5) * d * 0.5
			at_b = centre + _ahead(h + PI * 0.5) * d * 0.5
	var floor_a: float = _highest_near(at_a) + 300.0
	var floor_b: float = _highest_near(at_b) + 300.0
	at_a.y = maxf(alt, floor_a)
	at_b.y = maxf(alt + rng.randf_range(-300.0, 300.0), floor_b)
	var airframe: String = AIRFRAMES[rng.randi_range(0, 1)]
	s.sides = [
		_fighter(rng.randi_range(0, 2), 0, at_a, h_a, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)], airframe),
		_fighter(rng.randi_range(0, 2), 1, at_b, h_b, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)], airframe),
	]
	var forked: int = rng.randi_range(0, 1)
	_fork(s, rng, forked, 1 - forked, 2.0, 12.0)
	return {"setup": s, "kind": "duel"}


## A bounce: the attacker (slot 1) starts where the pilot (slot 0) can't see
## it, and it changes what it's doing while still hidden. Far astern beyond
## eye range and behind the radar; close in the cone the seat and tail hide;
## out of the sun; inside the valley fog; or low behind the ridge north of the
## pilot's valley.
static func _bounce(seed: int, rng: RandomNumberGenerator) -> Dictionary:
	var s: RefCounted = AIFights.Setup.new()
	s.seed = seed
	s.seconds = 40.0
	var h: float = rng.randf_range(-PI, PI)
	var me := Vector3.ZERO
	var them := Vector3.ZERO
	var h_them: float = h
	var variant: int = rng.randi_range(0, 4)
	match variant:
		0:
			me = Vector3(rng.randf_range(-3000.0, 5000.0), rng.randf_range(2500.0, 5500.0), rng.randf_range(-4000.0, 4000.0))
			them = me - _ahead(h) * rng.randf_range(7000.0, 9000.0) + _ahead(h + PI * 0.5) * rng.randf_range(-500.0, 500.0)
			them.y = me.y + rng.randf_range(-300.0, 300.0)
		1:
			me = Vector3(rng.randf_range(-3000.0, 5000.0), rng.randf_range(2500.0, 5500.0), rng.randf_range(-4000.0, 4000.0))
			var back: float = rng.randf_range(2500.0, 4000.0)
			them = me - _ahead(h) * back + _ahead(h + PI * 0.5) * rng.randf_range(-0.04, 0.04) * back
			them.y = me.y - rng.randf_range(0.0, 0.05) * back
		2:
			# Flying away from the sun, with the attacker high in it.
			h = atan2(SUN.x, -SUN.z) + PI + rng.randf_range(-0.35, 0.35)
			me = Vector3(rng.randf_range(-2000.0, 3000.0), rng.randf_range(2500.0, 3500.0), rng.randf_range(-2000.0, 3000.0))
			them = me + SUN * rng.randf_range(5200.0, 6500.0)
			var to_me: Vector3 = me - them
			h_them = atan2(to_me.x, -to_me.z)
		3:
			# East of the valley fog and heading away; the attacker inside it.
			h = PI * 0.5 + rng.randf_range(-0.25, 0.25)
			me = Vector3(rng.randf_range(500.0, 1500.0), rng.randf_range(800.0, 1000.0), rng.randf_range(-1500.0, 3000.0))
			them = Vector3(-2500.0 + rng.randf_range(-500.0, 500.0), rng.randf_range(650.0, 950.0), me.z + rng.randf_range(-1500.0, 1500.0))
			h_them = PI * 0.5 + rng.randf_range(-0.3, 0.3)
		_:
			# Low down the valley south of the ridge, heading west; the
			# attacker low in the valley north of it.
			h = -PI * 0.5 + rng.randf_range(-0.25, 0.25)
			me = Vector3(rng.randf_range(2000.0, 3200.0), rng.randf_range(450.0, 650.0), -2800.0)
			them = Vector3(rng.randf_range(2500.0, 4500.0), rng.randf_range(450.0, 650.0), -5200.0)
			h_them = -PI * 0.5 + rng.randf_range(-0.25, 0.25)
	var pilot: RefCounted = _fighter(rng.randi_range(0, 2), 0, me, h, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)])
	pilot.job = {"kind": "sweep", "point": me + _ahead(h) * 40000.0, "altitude": me.y}
	var attacker: RefCounted = _fighter(rng.randi_range(0, 2), 1, them, h_them, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)])
	attacker.job = {"kind": "sweep", "point": me, "altitude": me.y}
	s.sides = [pilot, attacker]
	_fork(s, rng, 1, 0, 2.0, 6.0)
	return {"setup": s, "kind": ["bounce far astern", "bounce dead astern", "bounce out of the sun", "bounce out of cloud", "bounce from behind a ridge"][variant]}


## A pair on the radio: a lead and its wingman against one or two, 10 km
## apart nose to nose. The wingman is the pilot watched; the enemy lead
## changes what it's doing.
static func _pair(seed: int, rng: RandomNumberGenerator) -> Dictionary:
	var s: RefCounted = AIFights.Setup.new()
	s.seed = seed
	s.seconds = 50.0
	var alt: float = rng.randf_range(3000.0, 5500.0)
	var lead: RefCounted = _fighter(rng.randi_range(1, 2), 0, Vector3(0.0, alt, 5000.0), 0.0, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)])
	var wing: RefCounted = _fighter(rng.randi_range(0, 2), 0, Vector3(600.0, alt, 5300.0), 0.0, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)])
	lead.flight = PackedInt32Array([0, 1])
	wing.flight = PackedInt32Array([0, 1])
	var x: float = rng.randf_range(-1500.0, 1500.0)
	var bandit: RefCounted = _fighter(rng.randi_range(0, 2), 1, Vector3(x, alt + rng.randf_range(-400.0, 400.0), -5000.0), PI, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)])
	s.sides = [lead, wing, bandit]
	if rng.randf() < 0.5:
		var second: RefCounted = _fighter(rng.randi_range(0, 2), 1, Vector3(x + 600.0, bandit.at.y, -5300.0), PI, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)])
		bandit.flight = PackedInt32Array([2, 3])
		second.flight = PackedInt32Array([2, 3])
		s.sides.append(second)
	_fork(s, rng, 2, 1, 2.0, 10.0)
	return {"setup": s, "kind": "pair"}


## Low over the ridges, the canyon and the mesas: each jet starts 300 to
## 600 m over the highest ground within 2 km of it, nose to nose 5 km apart.
static func _low(seed: int, rng: RandomNumberGenerator) -> Dictionary:
	var s: RefCounted = AIFights.Setup.new()
	s.seed = seed
	s.seconds = 50.0
	var centre := Vector3(rng.randf_range(1500.0, 8500.0), 0.0, rng.randf_range(-6500.0, 3000.0))
	if rng.randf() < 0.3:
		centre = Vector3(rng.randf_range(-7000.0, -5000.0), 0.0, rng.randf_range(-8000.0, 4000.0))
	var h: float = rng.randf_range(-PI, PI)
	var at_a: Vector3 = centre - _ahead(h) * 2500.0
	var at_b: Vector3 = centre + _ahead(h) * 2500.0
	at_a.y = _highest_near(at_a) + rng.randf_range(300.0, 600.0)
	at_b.y = _highest_near(at_b) + rng.randf_range(300.0, 600.0)
	s.sides = [
		_fighter(rng.randi_range(0, 2), 0, at_a, h, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)]),
		_fighter(rng.randi_range(0, 2), 1, at_b, h + PI, TEMPERAMENTS[rng.randi_range(0, TEMPERAMENTS.size() - 1)]),
	]
	var forked: int = rng.randi_range(0, 1)
	_fork(s, rng, forked, 1 - forked, 2.0, 12.0)
	return {"setup": s, "kind": "low"}


## Flies one fight as it happened and again forked, and keeps what the tests
## need: every crash and whether it was forced, every aim sample by skill,
## and the fork's verdict.
static func fly_fight(item: Dictionary) -> Dictionary:
	var setup: RefCounted = item["setup"]
	var record: Dictionary = AIFights.fly(setup)
	var skills: Array = record["skills"]
	var out := {"seed": setup.seed, "kind": item["kind"], "crashes": [], "aim": {}, "fork": {}, "ticks": record["ticks"]}
	for c in record["crashes"]:
		var level: int = skills[c[1]].level if skills[c[1]] != null else -1
		out["crashes"].append([c[0], c[1], level, AIFights.forced(record, c)])
	for a in record["aim"]:
		var level: int = skills[a[1]].level
		var acc: Array = out["aim"].get(level, [0.0, 0])
		acc[0] += a[2] * a[2]
		acc[1] += 1
		out["aim"][level] = acc
	if setup.fork_slot >= 0 and skills[setup.observer] != null:
		var forked: Dictionary = AIFights.fly(setup, true, record)
		var c: Dictionary = forked["compare"]
		out["fork"] = {"parted": c["parted"], "could_know": c["could_know"], "how": c["how"],
			"reaction": c["reaction"], "level": skills[setup.observer].level, "fork_tick": setup.fork_tick,
			"own_moved": c["own_moved"]}
	return out


# --- Running fights on threads ---

## Static state built once, before the threads start, so no thread builds it.
static func _warm() -> void:
	AIFights.warm_up()
	Blast.zones("default")
	var s: RefCounted = AIFights.Setup.new()
	s.sides = [_fighter(1, 0, Vector3(0.0, 3000.0, 0.0), 0.0, "turn_fighter")]
	AIFights.build(s)


## `worker` called on every item, on THREADS threads; results in item order.
static func parallel(items: Array, worker: Callable) -> Array:
	_warm()
	var slices: Array = []
	for k in THREADS:
		slices.append([])
	for i in items.size():
		slices[i % THREADS].append([i, items[i]])
	var threads: Array = []
	for k in THREADS:
		var thread := Thread.new()
		thread.start(_run_slice.bind(slices[k], worker))
		threads.append(thread)
	var out: Array = []
	out.resize(items.size())
	for thread in threads:
		for done in thread.wait_to_finish():
			out[done[0]] = done[1]
	return out


static func _run_slice(slice: Array, worker: Callable) -> Array:
	var done: Array = []
	for pair in slice:
		done.append([pair[0], worker.call(pair[1])])
	return done


func _the_batch() -> Array:
	if _batch.is_empty():
		var items: Array = []
		for seed in range(1, FIGHTS + 1):
			items.append(batch_fight(seed))
		_batch = parallel(items, fly_fight)
	return _batch


## The same fights with one seat flown by `pilot_script`: the observer's when
## `observer_seat`, else every AI seat.
static func _with_pilot(items: Array, pilot_script: GDScript, observer_seat: bool) -> Array:
	for item in items:
		var setup: RefCounted = item["setup"]
		for i in setup.sides.size():
			if (observer_seat and i == setup.observer) or (not observer_seat and setup.sides[i].level >= 0):
				setup.sides[i].pilot_script = pilot_script
	return items


# --- Sensor-only ---

## The brain's files name no way into the world and preload only the brain's
## own files; the moving map alone holds the terrain and structures. Then the
## live brains, walked object by object through everything they hold in real
## fights, reach nothing but their own parts and the plain input. Control: a
## brain that keeps the world and reads the jets out of it is found both ways.
func test_sensor_only() -> Dictionary:
	var found: Array = []
	for file in BRAIN_FILES:
		found.append_array(audit_file(AI_DIR + file))
	var wiring: Array = _audit_wiring()
	found.append_array(wiring)
	var reached: Array = []
	var walked: int = 0
	for seed in [3, 4, 6, 8]:
		var walk: Array = _walk_fight(batch_fight(seed), null)
		walked += int(walk[0])
		reached.append_array(walk[1])
	var control_file: Array = audit_file("res://tests/controls/peeking_brain.gd")
	var control_walk: Array = _walk_fight(batch_fight(3), PeekingPilot)
	var caught: bool = not control_file.is_empty() and not (control_walk[1] as Array).is_empty()
	return {
		"name": "Sensor-only",
		"passed": found.is_empty() and reached.is_empty() and walked > 0 and caught,
		"detail": "the %d brain files name no way into the world and preload only their own files (%s); the AI pilot hands its brain nothing but pictures; %d live brains in duels, bounces and pairs, walked through everything they held every 5 s, reached only their own parts (%s); control: a brain that keeps the world and reads the jets from it was found in its code (%s) and in what it held (%s), and was %s" % [
			BRAIN_FILES.size(), "found " + "; ".join(PackedStringArray(found)) if not found.is_empty() else "nothing found",
			walked, "reached " + "; ".join(PackedStringArray(reached.slice(0, 4))) if not reached.is_empty() else "nothing else",
			"; ".join(PackedStringArray(control_file.slice(0, 3))) if not control_file.is_empty() else "NOT found",
			"; ".join(PackedStringArray((control_walk[1] as Array).slice(0, 2))) if not (control_walk[1] as Array).is_empty() else "NOT found",
			"caught" if caught else "NOT caught"],
	}


## What in one file's code names a way out of the pilot's own picture.
static func audit_file(path: String) -> Array:
	var raw: String = FileAccess.get_file_as_string(path)
	var out: Array = []
	var name: String = path.get_file()
	var allowed_preloads: Array = PRELOAD_ALLOWED.duplicate()
	for file in BRAIN_FILES:
		allowed_preloads.append(AI_DIR + file)
	if name == "skill.gd":
		allowed_preloads.append_array(SKILL_ALLOWED)
	var preload_re := RegEx.create_from_string("preload\\(\\s*\"([^\"]*)\"\\s*\\)")
	for m in preload_re.search_all(raw):
		var target: String = m.get_string(1)
		if not allowed_preloads.has(target) and not target.begins_with("res://tests/controls/peeking") and not (path.begins_with("res://tests/") and target == AI_DIR + "brain.gd"):
			out.append("%s preloads %s" % [name, target])
	var code: String = _code_only(raw)
	var static_re := RegEx.create_from_string("\\bstatic\\s+var\\b")
	if static_re.search(code) != null:
		out.append("%s keeps state shared by every pilot (static var)" % name)
	var dynamic_re := RegEx.create_from_string("\\.call\\s*\\(")
	if dynamic_re.search(code) != null:
		out.append("%s calls methods by name" % name)
	var ident_re := RegEx.create_from_string("[A-Za-z_][A-Za-z0-9_]*")
	var named: Dictionary = {}
	for m in ident_re.search_all(code):
		var word: String = m.get_string()
		if FORBIDDEN.has(word) and not (name == "moving_map.gd" and MAP_ALLOWED.has(word)):
			named[word] = true
	for word in named:
		out.append("%s names %s" % [name, word])
	return out


## Code with its comments and strings taken out.
static func _code_only(raw: String) -> String:
	var out := ""
	for line in raw.split("\n"):
		var kept := ""
		var quote: String = ""
		var i: int = 0
		while i < line.length():
			var ch: String = line[i]
			if quote != "":
				if ch == "\\":
					i += 2
					continue
				if ch == quote:
					quote = ""
				i += 1
				continue
			if ch == "\"" or ch == "'":
				quote = ch
				kept += " "
				i += 1
				continue
			if ch == "#":
				break
			kept += ch
			i += 1
		out += kept + "\n"
	return out


## The AI pilot wires the senses to the world and the brain to the senses'
## pictures alone: the brain is built from its skill, slot, team and setup,
## and fed only the picture.
static func _audit_wiring() -> Array:
	var code: String = _code_only(FileAccess.get_file_as_string(AI_DIR + "ai_pilot.gd"))
	var out: Array = []
	var built := RegEx.create_from_string("Brain\\.new\\(([^)]*)\\)")
	var m: RegExMatch = built.search(code)
	if m == null or "world" in m.get_string(1):
		out.append("ai_pilot.gd builds its brain from more than its skill, slot, team and setup")
	var fed := RegEx.create_from_string("brain\\.fly\\(([^)]*)\\)")
	for f in fed.search_all(code):
		if f.get_string(1).strip_edges() != "picture":
			out.append("ai_pilot.gd feeds its brain %s" % f.get_string(1))
	return out


## Flies a fight (with `pilot_script` in every AI seat, if given), walking every
## AI brain every 5 s: [brains walked, what they reached they shouldn't].
static func _walk_fight(item: Dictionary, pilot_script: GDScript) -> Array:
	var setup: RefCounted = item["setup"]
	if pilot_script != null:
		_with_pilot([item], pilot_script, false)
	var made: Array = AIFights.build(setup)
	var world: RefCounted = made[0]
	var pilots: Array = made[1]
	var skills: Array = made[4]
	var walked: int = 0
	var reached: Array = []
	for t in int(20.0 * SimConstants.TICK_RATE):
		var tick_inputs: Array = []
		for i in pilots.size():
			tick_inputs.append(pilots[i].fly() if skills[i] != null else pilots[i].fly(world.jets[i]))
		world.step(tick_inputs)
		if t % (5 * SimConstants.TICK_RATE) == SimConstants.TICK_RATE:
			for i in pilots.size():
				if skills[i] == null:
					continue
				walked += 1
				for r in walk(pilots[i].brain):
					if not reached.has(r):
						reached.append(r)
	return [walked, reached]


## Everything a brain can reach through what it holds: anything not one of
## the brain's own parts or the plain input, as "path: what".
static func walk(brain: Object) -> Array:
	var allowed: Dictionary = {AI_DIR + "brain.gd": true, "res://sim/sim_input.gd": true}
	for file in BRAIN_FILES:
		allowed[AI_DIR + file] = true
	var inner: Array = [Memory.Belief, FightRead.Enemy]
	var seen: Dictionary = {}
	var stack: Array = [[brain, "brain"]]
	var out: Array = []
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var v: Variant = item[0]
		var at: String = item[1]
		if v is Object:
			if not is_instance_valid(v):
				continue
			var id: int = v.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			var script: Script = v.get_script()
			if script == null:
				if not WALK_ALLOWED_NATIVE.has(v.get_class()):
					out.append("%s: a %s" % [at, v.get_class()])
				continue
			var path: String = script.resource_path
			var known: bool = allowed.has(path) or inner.has(script)
			if not known and v == brain and script.get_base_script() != null and allowed.has(script.get_base_script().resource_path):
				known = true
			if not known:
				out.append("%s: %s" % [at, path if path != "" else "an object"])
				continue
			if path == AI_DIR + "moving_map.gd":
				continue
			for prop in v.get_property_list():
				if prop["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
					stack.append([v.get(prop["name"]), at + "." + String(prop["name"])])
		elif v is Array:
			for i in (v as Array).size():
				stack.append([v[i], "%s[%d]" % [at, i]])
		elif v is Dictionary:
			for k in v:
				stack.append([k, at + "{key}"])
				stack.append([v[k], "%s[%s]" % [at, str(k)]])
	return out


# --- No psychic reactions ---

## In every one of the 1,000 fights, the watched pilot's controls never part
## from how it flew the first time before the difference could have reached
## it: its own jet moving, a jet in reach of the test's own generous senses,
## or a wingman's call once it's been said. Control: x-ray senses in the
## same pilot's seat in the bounces are caught reacting to what couldn't be
## seen.
func test_no_psychic_reactions() -> Dictionary:
	var batch: Array = _the_batch()
	var forks: int = 0
	var reacted: int = 0
	var hidden: int = 0
	var early: Array = []
	var by_how: Dictionary = {}
	for fight in batch:
		var f: Dictionary = fight["fork"]
		if f.is_empty():
			continue
		forks += 1
		var parted: int = f["parted"]
		var known: int = f["could_know"]
		if known < 0 or known > int(f["fork_tick"]) + SimConstants.TICK_RATE:
			hidden += 1
		if parted >= 0:
			reacted += 1
			by_how[f["how"]] = int(by_how.get(f["how"], 0)) + 1
			if known < 0 or parted < known:
				early.append("fight %d (%s) parted at %.2f s, %s" % [fight["seed"], fight["kind"], parted / 120.0,
					"nothing could have reached it" if known < 0 else "%.2f s before it could know" % ((known - parted) / 120.0)])
	var control_items: Array = []
	for seed in range(1, FIGHTS + 1):
		if seed % 10 >= 3 and seed % 10 < 6 and control_items.size() < 40:
			control_items.append(batch_fight(seed))
	var control: Array = parallel(_with_pilot(control_items, XRayPilot, true), fly_fight)
	var control_early: int = 0
	for fight in control:
		var f: Dictionary = fight["fork"]
		if not f.is_empty() and f["parted"] >= 0 and (f["could_know"] < 0 or f["parted"] < f["could_know"]):
			control_early += 1
	var caught: bool = control_early > 0
	var hows := PackedStringArray()
	for how in by_how:
		hows.append("%d through %s" % [by_how[how], how])
	return {
		"name": "No psychic reactions",
		"passed": forks == FIGHTS and early.is_empty() and caught,
		"detail": "%d fights replayed with one jet flying something else from a moment in them, %d of them while it was out of every sense the watched pilot has; the pilot flew differently in %d (%s), every time after the difference could have reached it; %d reacted early%s; control: x-ray senses in the same seat reacted before they could have known in %d of %d bounces, and were %s" % [
			forks, hidden, reacted, ", ".join(hows), early.size(), (": " + "; ".join(PackedStringArray(early.slice(0, 3)))) if not early.is_empty() else "",
			control_early, control.size(), "caught" if caught else "NOT caught"],
	}


# --- Human limits ---

## Reaction: in the batch, every time the watched pilot flew differently
## because of something its senses or a wingman's call could pick up (its own
## jet unmoved till then), it did so no sooner than its skill's True Star
## reaction time after the test's generous senses say it first could have. Aim: the way a tester's tracking
## is recorded, each skill level tracks a target drone in a steady 4 G turn
## from 600 m behind it for 30 s, six times, firing, and its gun line's error from the
## gunsight's true solution, sampled every 16th tick it fires after the
## first 5 s, has an RMS no tighter than its aim floor; across the batch's
## fights its firing aim is no tighter either. Controls: a pilot with no
## reaction time, and one that aims along the world's own true solution with
## no human error, are both caught.
func test_human_limits() -> Dictionary:
	var batch: Array = _the_batch()
	var data: Dictionary = AIFights.ai_data()
	var floors: Array = []
	var reaction_ticks: Array = []
	for level in 3:
		var skill: RefCounted = Skill.make(level, "turn_fighter", data)
		floors.append(skill.aim_floor_mrad * 0.001)
		reaction_ticks.append(skill.reaction_ticks)
	var margins: Array = [[], [], []]
	var fight_aim: Array = [[0.0, 0], [0.0, 0], [0.0, 0]]
	var own_first: int = 0
	var quickest: Array = ["", "", ""]
	for fight in batch:
		var f: Dictionary = fight["fork"]
		if not f.is_empty() and _reacted_to_senses(f):
			var margin: int = int(f["parted"]) - int(f["could_know"])
			var level: int = f["level"]
			if margins[level].is_empty() or margin < margins[level].min():
				quickest[level] = "fight %d, %s" % [fight["seed"], fight["kind"]]
			margins[level].append(margin)
		elif not f.is_empty() and f["parted"] >= 0 and f["could_know"] >= 0:
			own_first += 1
		for level in fight["aim"]:
			fight_aim[level][0] += fight["aim"][level][0]
			fight_aim[level][1] += fight["aim"][level][1]
	var tracking_items: Array = []
	for level in 3:
		for k in TRACKING_RUNS:
			tracking_items.append({"level": level, "seed": k + 1, "script": null})
	for k in TRACKING_RUNS:
		tracking_items.append({"level": 2, "seed": k + 1, "script": PerfectAimPilot})
	var tracked: Array = parallel(tracking_items, tracking_task)
	var track: Array = [[0.0, 0], [0.0, 0], [0.0, 0]]
	var cheat: Array = [0.0, 0]
	for i in tracked.size():
		var item: Dictionary = tracking_items[i]
		var acc: Array = cheat if item["script"] != null else track[item["level"]]
		acc[0] += tracked[i][0]
		acc[1] += tracked[i][1]
	var ok: bool = true
	var parts := PackedStringArray()
	for level in 3:
		var m: Array = margins[level]
		var least: int = m.min() if not m.is_empty() else -1
		var tracking_rms: float = sqrt(track[level][0] / maxf(track[level][1], 1.0))
		var fight_rms: float = sqrt(fight_aim[level][0] / maxf(fight_aim[level][1], 1.0))
		var good: bool = m.size() >= MIN_REACTIONS and least >= reaction_ticks[level] \
			and track[level][1] >= MIN_TRACKING_SAMPLES and tracking_rms >= floors[level] \
			and fight_aim[level][1] >= MIN_AIM_SAMPLES and fight_rms >= floors[level]
		ok = ok and good
		parts.append("%s: quickest of %d reactions %.3f s (True Star %.2f s; %s); tracking aim %.1f mrad RMS over %d samples and fight aim %.1f mrad over %d (floor %.0f mrad)" % [
			LEVEL_NAMES[level], m.size(), least / 120.0, reaction_ticks[level] / 120.0, quickest[level], tracking_rms * 1000.0, track[level][1],
			fight_rms * 1000.0, fight_aim[level][1], floors[level] * 1000.0])
	# Control: no reaction time.
	var reflex_items: Array = []
	for seed in range(1, FIGHTS + 1):
		if seed % 10 < 3 and reflex_items.size() < 40:
			reflex_items.append(batch_fight(seed))
	var reflex: Array = parallel(_with_pilot(reflex_items, InstantReflexPilot, true), fly_fight)
	var too_quick: int = 0
	for fight in reflex:
		var f: Dictionary = fight["fork"]
		if not f.is_empty() and _reacted_to_senses(f) and int(f["parted"]) - int(f["could_know"]) < reaction_ticks[f["level"]]:
			too_quick += 1
	var cheat_rms: float = sqrt(cheat[0] / maxf(cheat[1], 1.0))
	var caught: bool = too_quick > 0 and cheat[1] > 0 and cheat_rms < floors[2]
	return {
		"name": "Human limits",
		"passed": ok and caught,
		"detail": "%s; %d more forks moved the pilot's own jet before its controls changed, so its hands may have been answering its own jet, and aren't counted; controls: a pilot with no reaction time reacted faster than its skill allows in %d of %d duels, and an Ace that aims along the world's own true solution with no human error tracked to %.1f mrad RMS over %d samples, under the Ace floor; both were %s" % [
			"; ".join(parts), own_first, too_quick, reflex.size(), cheat_rms * 1000.0, cheat[1], "caught" if caught else "NOT caught"],
	}


## A fork the pilot answered that only its senses or a wingman's call could
## explain: it flew differently after the difference reached them, and its own
## jet hadn't moved for any other reason by then.
static func _reacted_to_senses(f: Dictionary) -> bool:
	if int(f["parted"]) < 0 or int(f["could_know"]) < 0 or f["how"] == "its own jet moved":
		return false
	return int(f["own_moved"]) < 0 or int(f["own_moved"]) > int(f["parted"])


## The tracking task: an AI pilot of a skill level 600 m behind a target
## drone holding a steady 4 G turn at 220 m/s, 3,500 m up, for 30 s. The drone
## can't be shot down, so the track runs the whole time, as a towed target's
## would. Returns [sum of squared aim errors, samples] after the first 5 s.
static func tracking_task(item: Dictionary) -> Array:
	var s: RefCounted = AIFights.Setup.new()
	s.seed = item["seed"]
	s.seconds = TRACKING_S
	s.weather = false
	s.to_the_end = false
	var rng := RandomNumberGenerator.new()
	rng.seed = int(item["seed"]) * 31 + 9
	var h: float = rng.randf_range(-PI, PI)
	var drone: RefCounted = _fighter(-1, 1, Vector3(0.0, 3500.0, 0.0), h, "turn_fighter")
	drone.drone_move = DronePilot.Move.TURN
	drone.unbreakable = true
	var shooter: RefCounted = _fighter(item["level"], 0, Vector3(0.0, 3500.0, 0.0) - _ahead(h) * 600.0, h, "turn_fighter")
	if item["script"] != null:
		shooter.pilot_script = item["script"]
	s.sides = [shooter, drone]
	var r: Dictionary = AIFights.fly(s)
	var sum: float = 0.0
	var n: int = 0
	for a in r["aim"]:
		if a[1] == 0 and a[0] >= TRACKING_SETTLE_S * SimConstants.TICK_RATE:
			sum += a[2] * a[2]
			n += 1
	return [sum, n]


# --- Same jet ---

## AI fights recorded as they're flown, then re-flown from their packed
## inputs alone, through the world's own replay path with no pilot at all:
## every jet in every fight is where it was, to the tick. Control: a pilot
## that gives its jet a small push besides its controls can't be re-flown.
func test_same_jet() -> Dictionary:
	var items: Array = []
	for seed in range(1, FIGHTS + 1):
		if seed % 10 != 3 and seed % 10 != 4 and seed % 10 != 5 and items.size() < REPLAYS:
			items.append(batch_fight(seed))
	var results: Array = parallel(items, _record_and_replay)
	var matched: int = 0
	var ticks: int = 0
	var off := PackedStringArray()
	for r in results:
		ticks += int(r[1])
		if int(r[0]) < 0:
			matched += 1
		else:
			off.append("fight %d at tick %d" % [r[2], r[0]])
	var control: Array = parallel(_with_pilot([batch_fight(1), batch_fight(2)], NudgingPilot, false), _record_and_replay)
	var caught: bool = int(control[0][0]) >= 0 and int(control[1][0]) >= 0
	return {
		"name": "Same jet",
		"passed": matched == items.size() and caught,
		"detail": "%d of %d AI fights (%d ticks) re-flew from their recorded inputs alone to the tick%s; control: a pilot that pushes its jet besides its controls parted from its recording at ticks %d and %d, and was %s" % [
			matched, items.size(), ticks, (", off in " + ", ".join(off)) if not off.is_empty() else "", control[0][0], control[1][0], "caught" if caught else "NOT caught"],
	}


static func _record_and_replay(item: Dictionary) -> Array:
	var setup: RefCounted = item["setup"]
	var record: Dictionary = AIFights.fly(setup)
	return [AIFights.replay(setup, record), (record["states"] as Array).size(), setup.seed]


# --- Skill ladder ---

## Same-jet duels: Aces against Veterans and Veterans against Rookies, ten
## each. Control: a Rookie put in the higher seat against a Veteran.
func test_skill_ladder() -> Dictionary:
	var items: Array = []
	for pair in [[2, 1], [1, 0], [0, 1]]:
		for k in LADDER_DUELS:
			items.append({"high": pair[0], "low": pair[1], "seed": k + 1})
	var results: Array = parallel(items, ladder_duel)
	var tally: Dictionary = {}
	for r in results:
		var key: String = "%d-%d" % [r["high"], r["low"]]
		var t: Dictionary = tally.get(key, {"wins": 0, "losses": 0, "draws": 0, "kills": 0, "dealt": 0.0, "taken": 0.0})
		t[r["outcome"]] += 1
		t["kills"] += r["kills"]
		t["dealt"] += r["dealt"]
		t["taken"] += r["taken"]
		tally[key] = t
	var ace: Dictionary = tally["2-1"]
	var vet: Dictionary = tally["1-0"]
	var ctl: Dictionary = tally["0-1"]
	var caught: bool = int(ctl["wins"]) < LADDER_WINS
	return {
		"name": "Skill ladder",
		"passed": int(ace["wins"]) >= LADDER_WINS and int(vet["wins"]) >= LADDER_WINS and caught,
		"detail": "4-minute same-jet duels: Aces beat Veterans in %d of %d (%d lost, %d drawn; %d kills; damage %.0f dealt to %.0f taken) and Veterans beat Rookies in %d of %d (%d lost, %d drawn; %d kills; damage %.0f to %.0f), gate at least %d; a win is a kill, or more damage done when both survive, and a draw counts as not winning; control: a Rookie in the higher seat beat Veterans in %d of %d, and was %s" % [
			ace["wins"], LADDER_DUELS, ace["losses"], ace["draws"], ace["kills"], ace["dealt"], ace["taken"],
			vet["wins"], LADDER_DUELS, vet["losses"], vet["draws"], vet["kills"], vet["dealt"], vet["taken"], LADDER_WINS,
			ctl["wins"], LADDER_DUELS, "caught" if caught else "NOT caught"],
	}


## One ladder duel: the two skill levels nose to nose 6 km apart, the higher
## in slot 0 on odd seeds and slot 1 on even ones.
static func ladder_duel(item: Dictionary) -> Dictionary:
	var seed: int = item["seed"]
	var s: RefCounted = AIFights.Setup.new()
	s.seed = seed
	s.seconds = LADDER_S
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7 + 3
	var alt: float = rng.randf_range(2500.0, 5000.0)
	var temperament: String = ["turn_fighter", "loyal_wingman"][seed % 2]
	var hi_slot: int = seed % 2
	var a: RefCounted = _fighter(item["high"] if hi_slot == 0 else item["low"], 0, Vector3(0.0, alt, 3000.0), 0.0, temperament)
	var b: RefCounted = _fighter(item["low"] if hi_slot == 0 else item["high"], 1,
		Vector3(rng.randf_range(-600.0, 600.0), alt + rng.randf_range(-300.0, 300.0), -3000.0), PI, temperament)
	s.sides = [a, b]
	var r: Dictionary = AIFights.fly(s)
	var lo_slot: int = 1 - hi_slot
	var damage := [0.0, 0.0]
	for h in r["hits"]:
		damage[h[1]] += h[3]
	var gone := [false, false]
	for k in r["kills"]:
		gone[k[1]] = true
	for c in r["crashes"]:
		gone[c[1]] = true
	var outcome: String = "draws"
	if gone[lo_slot] and not gone[hi_slot]:
		outcome = "wins"
	elif gone[hi_slot] and not gone[lo_slot]:
		outcome = "losses"
	elif damage[hi_slot] > damage[lo_slot]:
		outcome = "wins"
	elif damage[lo_slot] > damage[hi_slot]:
		outcome = "losses"
	return {"high": item["high"], "low": item["low"], "outcome": outcome, "kills": (r["kills"] as Array).size(),
		"dealt": damage[hi_slot], "taken": damage[lo_slot]}


# --- Teamwork ---

## An Ace pair against a lone Veteran: the pair splits so the target sits
## between them before either gets close. Control: a pair of Aces who never
## learned to bracket.
func test_teamwork() -> Dictionary:
	var items: Array = []
	for k in TEAM_FIGHTS:
		items.append({"seed": k + 1, "script": null})
	for k in TEAM_FIGHTS:
		items.append({"seed": k + 1, "script": LoneWolfPilot})
	var results: Array = parallel(items, team_fight)
	var brackets: int = 0
	var calls: int = 0
	var control: int = 0
	var widest := PackedStringArray()
	for i in results.size():
		var r: Dictionary = results[i]
		if i < TEAM_FIGHTS:
			brackets += 1 if r["bracket"] else 0
			calls += 1 if r["called"] else 0
			widest.append("%.0f°" % rad_to_deg(r["widest"]))
		else:
			control += 1 if r["bracket"] else 0
	var caught: bool = control < TEAM_NEEDED
	return {
		"name": "Teamwork shows",
		"passed": brackets >= TEAM_NEEDED and caught,
		"detail": "an Ace pair against a lone Veteran bracketed it in %d of %d fights (gate at least %d), calling \"Bracket\" in %d; the widest split before either was within 1.5 km: %s; pressure shots use missiles, which Kish builds, so brackets alone are counted here; control: a pair that never learned to bracket split that wide in %d of %d, and was %s" % [
			brackets, TEAM_FIGHTS, TEAM_NEEDED, calls, ", ".join(widest), control, TEAM_FIGHTS, "caught" if caught else "NOT caught"],
	}


static func team_fight(item: Dictionary) -> Dictionary:
	var seed: int = item["seed"]
	var s: RefCounted = AIFights.Setup.new()
	s.seed = seed
	s.seconds = TEAM_S
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 101 + 5
	var alt: float = rng.randf_range(3000.0, 5000.0)
	var lead: RefCounted = _fighter(2, 0, Vector3(0.0, alt, 6000.0), 0.0, "turn_fighter")
	var wing: RefCounted = _fighter(2, 0, Vector3(600.0, alt, 6300.0), 0.0, "turn_fighter")
	lead.flight = PackedInt32Array([0, 1])
	wing.flight = PackedInt32Array([0, 1])
	var bandit: RefCounted = _fighter(1, 1, Vector3(rng.randf_range(-1500.0, 1500.0), alt + rng.randf_range(-500.0, 500.0), -6000.0), PI, "turn_fighter")
	if item["script"] != null:
		lead.pilot_script = item["script"]
		wing.pilot_script = item["script"]
	s.sides = [lead, wing, bandit]
	var r: Dictionary = AIFights.fly(s)
	var called: bool = false
	for c in r["radio"]:
		if c.kind == RadioCall.Kind.BRACKET:
			called = true
	var widest: float = 0.0
	for k in range(0, (r["states"] as Array).size(), 12):
		var st: PackedFloat64Array = r["states"][k]
		var at: Vector3 = AIFights.state_of(st, 2)[0]
		var a: Vector3 = AIFights.state_of(st, 0)[0] - at
		var b: Vector3 = AIFights.state_of(st, 1)[0] - at
		if a.length() < BRACKET_BEFORE_M or b.length() < BRACKET_BEFORE_M:
			break
		a.y = 0.0
		b.y = 0.0
		if a.length() < BRACKET_REACH_M and b.length() < BRACKET_REACH_M:
			widest = maxf(widest, a.angle_to(b))
	return {"bracket": widest >= BRACKET_ANGLE, "called": called, "widest": widest}


# --- No dumb deaths ---

## In the batch, every jet that hit the ground did so with an enemy's gun on
## it or just after being hit. Control: ground-blind pilots in the low-level
## fights are caught flying into terrain unforced.
func test_no_dumb_deaths() -> Dictionary:
	var batch: Array = _the_batch()
	var crashes: int = 0
	var unforced: Array = []
	var by_kind: Dictionary = {}
	for fight in batch:
		by_kind[fight["kind"]] = int(by_kind.get(fight["kind"], 0)) + 1
		for c in fight["crashes"]:
			crashes += 1
			if not c[3]:
				unforced.append("fight %d (%s): %s at %.1f s" % [fight["seed"], fight["kind"], LEVEL_NAMES[c[2]] if c[2] >= 0 else "drone", c[0] / 120.0])
	var control_items: Array = []
	for seed in range(1, FIGHTS + 1):
		if seed % 10 >= 8 and control_items.size() < 30:
			control_items.append(batch_fight(seed))
	var control: Array = parallel(_with_pilot(control_items, GroundBlindPilot, false), fly_fight)
	var blind: int = 0
	for fight in control:
		for c in fight["crashes"]:
			if not c[3]:
				blind += 1
	var caught: bool = blind > 0
	var kinds := PackedStringArray()
	for kind in by_kind:
		kinds.append("%d %s" % [by_kind[kind], kind])
	return {
		"name": "No dumb deaths",
		"passed": batch.size() == FIGHTS and unforced.is_empty() and caught,
		"detail": "%d fights (%s): %d jets hit the ground, %d of them unforced%s; control: ground-blind pilots in %d low-level fights flew into terrain unforced %d times, and were %s" % [
			batch.size(), ", ".join(kinds), crashes, unforced.size(), (": " + "; ".join(PackedStringArray(unforced.slice(0, 4)))) if not unforced.is_empty() else "",
			control.size(), blind, "caught" if caught else "NOT caught"],
	}
