## A Rival Squadron match (Prototype missions): you and three AI wingmen
## against the Rival Squadron's four AI Aces, everyone in the same jet with
## clean pylons, until one side has no jet left flying. It puts the eight
## jets at their starts, gives every jet but yours its AI pilot (yours too in
## a match with no player), flies them each tick through the world's own
## controls, and keeps the match's log: who went down, to whom and how.
extends RefCounted

const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const Radio = preload("res://sim/pilots/ai/radio.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const FILE: String = "res://data/missions/rival_squadron.json"
const LEVELS: Array[String] = ["rookie", "veteran", "ace"]
## A jet that goes down within this long of its last hit went down to it.
const HIT_COUNTS_S: float = 10.0

var data: Dictionary = {}
## The match's world slots: yours, your three wingmen, then the four Aces.
var slots := PackedInt32Array()
## Every world slot's side: yours 0; the Aces', and any other jet's, 1.
var team_of := PackedInt32Array()
## The AI pilot at each of `slots`, in order (null for yours when you fly it).
var pilots: Array = []
## Slot -> callsign, and slot -> livery colour.
var callsigns: Dictionary = {}
var liveries: Dictionary = {}
var radio: RefCounted
## Who went down: [tick, slot, by (a slot, or -1), "gun", "missile" or "ground"].
var log: Array = []
var _last_hit: Dictionary = {}
var _down: Dictionary = {}


func _init(with_data: Dictionary = {}) -> void:
	data = with_data if not with_data.is_empty() else DataFiles.load_json(FILE)


## Sets up a match in `world` on the eight jets at `at_slots` (yours first,
## then your wingmen, then the Aces). `ai_for_you`: an AI Ace flies your seat
## too, for a match with no player. `seed` varies the pilots' hands.
func set_up(world: RefCounted, at_slots: PackedInt32Array, seed: int, ai_for_you: bool = false) -> void:
	slots = at_slots
	log = []
	_last_hit = {}
	_down = {}
	team_of = PackedInt32Array()
	for j in world.jets.size():
		team_of.append(1)
	for k in 4:
		team_of[slots[k]] = 0
	var ai: Dictionary = DataFiles.load_json(Skill.AI_FILE)
	radio = Radio.new(float(ai["radio"]["call_s"]))
	var yours: Dictionary = data["yours"]
	var members: Array = [{"callsign": yours["callsign"], "level": "ace", "temperament": "turn_fighter", "livery": [1.0, 0.85, 0.3], "lines": {}}]
	members.append_array(yours["wingmen"])
	for ace in data["aces"]:
		var m: Dictionary = (ace as Dictionary).duplicate()
		m["level"] = "ace"
		members.append(m)
	callsigns = {}
	liveries = {}
	for k in 8:
		callsigns[slots[k]] = String(members[k]["callsign"])
		var c: Array = members[k]["livery"]
		liveries[slots[k]] = Color(float(c[0]), float(c[1]), float(c[2]))
	# Two flights nose to nose: yours from the south flying north, the
	# Aces from the north flying south.
	var at_start: Array = data["start_centre"]
	var centre := Vector3(float(at_start[0]), float(data["start_altitude_m"]), float(at_start[2]))
	var half: float = float(data["start_apart_m"]) * 0.5
	var speed: float = float(data["start_speed_m_s"])
	for k in 8:
		var heading: float = 0.0 if k < 4 else PI
		var forward := Vector3(sin(heading), 0.0, -cos(heading))
		var right := Vector3(cos(heading), 0.0, sin(heading))
		var offset: Array = data["offsets_m"][k % 4]
		var at: Vector3 = centre - forward * half + right * float(offset[0]) + Vector3.UP * float(offset[1]) - forward * float(offset[2])
		_place(world, world.jets[slots[k]], at, forward, speed)
	pilots = []
	for k in 8:
		if k == 0 and not ai_for_you:
			pilots.append(null)
			continue
		var m: Dictionary = members[k]
		var first: int = k - k % 2
		var skill: RefCounted = Skill.make(LEVELS.find(String(m["level"])), String(m["temperament"]), ai)
		pilots.append(AIPilot.new(world, slots[k], team_of, radio, skill, {
			"flight": PackedInt32Array([slots[first], slots[first + 1]]),
			"job": {"kind": "patrol", "centre": centre, "radius": 4000.0, "altitude": centre.y},
			"callsigns": callsigns, "seed": seed * 31 + k, "home": centre, "lines": m.get("lines", {})}))


## Writes this tick's controls for every AI-flown jet of the match into
## `packed` (the world's input layout). Call before the world steps.
func fly(packed: PackedFloat32Array) -> void:
	for k in pilots.size():
		if pilots[k] != null:
			pilots[k].fly().write_to(packed, slots[k] * SimInput.FIELDS)


## Call after each world step: notes who went down, to whom and how. True
## once one side has no jet left flying.
func after_step(world: RefCounted) -> bool:
	for end in world.rounds.ends:
		if end.has("jet"):
			_last_hit[int(end["jet"])] = [int(end["shooter"]), "gun", world.tick]
	for end in world.missile_ends:
		if int(end["jet"]) >= 0:
			_last_hit[int(end["jet"])] = [int(end["launcher"]), "missile", world.tick]
	for k in 8:
		var slot: int = slots[k]
		var jet: RefCounted = world.jets[slot]
		if _down.has(slot) or not (jet.killed or jet.crashed):
			continue
		_down[slot] = true
		var hit: Variant = _last_hit.get(slot)
		if hit != null and (world.tick - int(hit[2])) * SimConstants.DT < HIT_COUNTS_S:
			log.append([world.tick, slot, int(hit[0]), String(hit[1])])
		else:
			log.append([world.tick, slot, -1, "ground"])
	return winner() >= 0


## The side that won: 0 yours, 1 the Aces, 2 nobody (both went down
## together), or -1 while both still fly.
func winner() -> int:
	var flying := [0, 0]
	for k in 8:
		if not _down.has(slots[k]):
			flying[0 if k < 4 else 1] += 1
	if flying[0] > 0 and flying[1] > 0:
		return -1
	if flying[0] > 0:
		return 0
	if flying[1] > 0:
		return 1
	return 2


## A jet at its start: clean pylons, the engine at cruise, nosed up by the
## angle of attack that holds it level.
static func _place(world: RefCounted, jet: RefCounted, at: Vector3, forward: Vector3, speed: float) -> void:
	for pylon in jet.pylons.size():
		jet.load_store(pylon, "")
	var facing := Basis.looking_at(forward, Vector3.UP)
	jet.place(at, forward * speed, facing.get_rotation_quaternion())
	jet.core_spool = 0.85
	jet.measure(world)
	var lift_needed: float = jet.mass * SimConstants.GRAVITY / maxf(jet.dynamic_pressure * jet.wing_area, 1.0)
	var alpha: float = 0.0
	while alpha < 20.0 and jet.lift.at(alpha) * jet.lift_mach.at(jet.mach) < lift_needed:
		alpha += 0.05
	jet.orientation = (facing * Basis(Vector3.RIGHT, deg_to_rad(alpha))).get_rotation_quaternion()
	jet.measure(world)
