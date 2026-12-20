## Stage 10, bombs and rockets against jets: a bomb or rocket whose path
## touches a jet's hitboxes bursts there, at the first touch along its path,
## with the jet moving and turning as it did that tick. The part it struck
## takes the direct hit and the rest of the jet the blast by distance. Its
## own launcher it passes. Every case is checked against a slow check worked
## out here, stepping along the path a few centimetres at a time.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Hitboxes = preload("res://sim/world/hitboxes.gd")
const HitboxCheck = preload("res://tests/hitbox_check.gd")
const JetBlindWorld = preload("res://tests/controls/jet_blind_world.gd")
const PartBlindWorld = preload("res://tests/controls/part_blind_world.gd")
const SelfStrikingWorld = preload("res://tests/controls/self_striking_world.gd")

const STAGE: String = "Stage 10: Collision, fuses and damage"
const TESTS: Array[String] = [
	"test_bombs_and_rockets_strike_jets",
]

const DT: float = 1.0 / 120.0
const SEED: int = 10050
const BLASTS_FILE: String = "res://data/stores/blasts.json"
const ROCKETS_FILE: String = "res://data/stores/rockets.json"
const GRAVITY: float = 9.81
## Cases of each kind, rocket and bomb.
const CASES: int = 150
## Ticks flown after the meeting tick before a case stops.
const AFTER: int = 6
## The slow check's step along the path relative to the jet (m).
const SLOW_STEP_M: float = 0.05
## How close to a part's surface a strike must be: the swept check grows the
## hitboxes by 1 mm (rounds.gd's BEND), and 32-bit numbers add a little.
const TOUCH_M: float = 0.002
## How closely each part's damage must match its distance's: within what
## TOUCH_M of distance makes.
const AGREE_GAP_M: float = 0.002


## One case: a light fighter or heavy interceptor flying at 3,000 m on any
## heading at 150 to 300 m/s, stick and rudder held anywhere up to half way
## so it rolls, pitches and yaws; and a rocket or bomb fired (by no jet, or
## by the jet itself when `own` is set) so that, flying 2 to 20 ticks, it
## would pass through a point in or within 1 m of one of the jet's hitboxes
## part way through a tick. A rocket comes from any side at 200 to 700 m/s
## with its motor burning; a bomb falls at 20 to 150 m/s, moving 0 to 250 m/s
## sideways. Flown in `world_script`'s world. Returns, tick by tick, where the
## jet and the body were at the start of each tick (the body's last entry is
## where it ended its last whole tick), the jet's centre of mass each tick,
## how the body ended {} or its end, the jet, and the first touch the slow
## check found {"tick", "share", "parts"}, or {}.
static func _case(kind: String, index: int, world_script: GDScript, own: bool = false, slow: bool = false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, kind, index])
	var airframe: String = "light_fighter" if rng.randf() < 0.5 else "heavy_interceptor"
	var heading: float = rng.randf_range(-PI, PI)
	var speed: float = rng.randf_range(150.0, 300.0)
	var input := SimInput.new()
	input.throttle = 1.0
	input.pitch = rng.randf_range(-0.5, 0.5)
	input.roll = rng.randf_range(-0.5, 0.5)
	input.yaw = rng.randf_range(-0.5, 0.5)
	var meet: int = rng.randi_range(2, 20)
	var when: float = rng.randf_range(0.1, 0.9)
	var aim_body: Vector3 = _near_hitbox(JetFactory.create(airframe).hitboxes, rng)
	var direction: Vector3 = _random_direction(rng)
	var launch_speed: float = rng.randf_range(200.0, 700.0)
	var sideways: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(0.0, 250.0)
	var falling: float = rng.randf_range(20.0, 150.0)
	# Where the jet will be: fly it alone first. The body doesn't touch it
	# before they meet, so it flies the same.
	var lone: Dictionary = _fly(airframe, heading, speed, input, SimWorld, meet + 1, {})
	var place: Vector3 = lone.positions[meet].lerp(lone.positions[meet + 1], when)
	var turn: Quaternion = (lone.orientations[meet] as Quaternion).slerp(lone.orientations[meet + 1], when)
	var aim: Vector3 = place + turn * (aim_body - lone.coms[meet])
	var t: float = (meet + when) * DT
	var drop := Vector3(0.0, 0.5 * GRAVITY * t * t, 0.0)
	var body: Dictionary = {"kind": kind, "own": own}
	if kind == "rocket":
		var rocket: Dictionary = DataFiles.load_json(ROCKETS_FILE)["rocket"]
		var push: float = float(rocket.motor_adds_m_s) / float(rocket.motor_s)
		body["at"] = aim - direction * (launch_speed * t + 0.5 * push * t * t) + drop
		body["velocity"] = direction * launch_speed
		body["axis"] = direction
	else:
		body["velocity"] = sideways + Vector3(0.0, -falling, 0.0)
		body["at"] = aim - body.velocity * t + drop
	var out: Dictionary = _fly(airframe, heading, speed, input, world_script, meet + 1 + AFTER, body, slow)
	out["airframe"] = airframe
	out["closing"] = (body.velocity - lone.velocity).length()
	return out


## Flies a jet for `ticks` ticks in a new world of `world_script`'s kind, with
## `body` fired at the start if it's given, recording where the jet and the
## body were. With `slow`, runs the slow check on each tick as it goes, while
## the jet's centre of mass is the one the sim used that tick.
static func _fly(airframe: String, heading: float, speed: float, input: RefCounted, world_script: GDScript,
		ticks: int, body: Dictionary, slow: bool = false) -> Dictionary:
	var world: RefCounted = world_script.new()
	world.terrain.make_flat(0.0)
	var jet: RefCounted = JetFactory.create(airframe)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	jet.place(Vector3(0.0, 3000.0, 0.0), forward * speed, Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, 0.05))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	var out: Dictionary = {"positions": [jet.position], "orientations": [jet.orientation], "coms": [],
		"bodies": [], "end": {}, "touch": {}, "jet": jet, "velocity": jet.velocity}
	if not body.is_empty():
		var from_jet: int = 0 if body.own else -1
		if body.kind == "rocket":
			world.fire_rocket(world.rocket_type_index("rocket"), from_jet, body.at, body.velocity, body.axis)
		else:
			world.drop_bomb(world.bomb_type_index("heavy_bomb"), from_jet, body.at, body.velocity)
	for k in ticks:
		var flying: Array = world.rockets if not body.is_empty() and body.kind == "rocket" else world.bombs
		if not body.is_empty():
			if flying.is_empty():
				break
			out.bodies.append(flying[0].position)
		world.step([input])
		out.positions.append(jet.position)
		out.orientations.append(jet.orientation)
		out.coms.append(jet.center_of_mass)
		var ends: Array = world.rocket_ends if not body.is_empty() and body.kind == "rocket" else world.bomb_ends
		if not body.is_empty() and not ends.is_empty():
			out.end = ends[0]
			break
		if slow and not body.is_empty() and out.touch.is_empty():
			out.touch = _slow_touch(jet, out.bodies[k], flying[0].position, out.positions[k], out.positions[k + 1],
				out.orientations[k], out.orientations[k + 1], k)
	if not body.is_empty() and out.end.is_empty():
		var flying: Array = world.rockets if body.kind == "rocket" else world.bombs
		if not flying.is_empty():
			out.bodies.append(flying[0].position)
	return out


## The slow check for one tick: steps along the body's path from p0 to p1 a
## few centimetres at a time (measured against the jet), with the jet where it
## was at each step (moving and turning steadily through the tick, as the sim
## has it), and asks the plain hitbox check (hitbox_check.gd) whether the body
## is inside a part: {"tick", "share", "parts"} at the first step that is, or
## {}.
static func _slow_touch(jet: RefCounted, p0: Vector3, p1: Vector3, j0: Vector3, j1: Vector3, r0: Quaternion,
		r1: Quaternion, tick: int) -> Dictionary:
	# Quick check: does the body come anywhere near the jet's centre?
	var a: Vector3 = p0 - j0
	var closing: Vector3 = (p1 - j1) - a
	var span: float = closing.length_squared()
	var s: float = 0.0 if span == 0.0 else clampf(-a.dot(closing) / span, 0.0, 1.0)
	if (a + closing * s).length() > jet.hitboxes.bound + jet.center_of_mass.length() + 0.5:
		return {}
	var steps: int = maxi(1, ceili(closing.length() / SLOW_STEP_M))
	for n in steps + 1:
		var f: float = float(n) / steps
		var d: PackedFloat64Array = HitboxCheck.part_distances_from(jet, p0.lerp(p1, f) - j0.lerp(j1, f), r0.slerp(r1, f))
		var parts: Array = []
		for part in d.size():
			if d[part] <= 0.0:
				parts.append(part)
		if not parts.is_empty():
			return {"tick": tick, "share": f, "parts": parts}
	return {}


## Whether a body's end on the jet is right: it burst on the path the body flew
## that tick, on the surface of the part it named (within TOUCH_M, by the plain
## hitbox check), with the jet where it was at that moment; and each part took
## the direct hit if it's the part struck, else the blast's damage of its
## distance, counted the blast's way (a rocket's thrown forward, a bomb's up
## and out). Returns {"on_path", "on_part", "damage"} (each true or false).
static func _judge_strike(run: Dictionary, path: Array, blasts: Dictionary) -> Dictionary:
	var end: Dictionary = run.end
	var k: int = end.tick
	var jet: RefCounted = run.jet
	var place: Vector3 = (run.positions[k] as Vector3).lerp(run.positions[k + 1], end.share)
	var turn: Quaternion = (run.orientations[k] as Quaternion).slerp(run.orientations[k + 1], end.share)
	var on_path: bool = k + 1 < path.size() and end.at.distance_to((path[k] as Vector3).lerp(path[k + 1], end.share)) <= 0.001
	var d: PackedFloat64Array = HitboxCheck.part_distances_from(jet, end.at - place, turn)
	var on_part: bool = int(end.part) >= 0 and int(end.part) < d.size() and d[int(end.part)] <= TOUCH_M
	var blast: Dictionary = blasts[end.bomb.type.id]
	var toward: Vector3 = place - end.at
	var stretch: float = 1.0
	if blast.has("up_share") and toward.y > 0.0:
		var steep: float = toward.y / toward.length()
		stretch = sqrt(1.0 - steep * steep + (steep / float(blast.up_share)) * (steep / float(blast.up_share)))
	if blast.has("back_share") and toward.length() > 0.0:
		var back: float = toward.dot(end.way) / toward.length()
		if back < 0.0:
			var share: float = float(blast.back_share)
			stretch *= sqrt(1.0 - back * back + (back / share) * (back / share))
	var handed: PackedFloat64Array = end.damage.jets.get(0, PackedFloat64Array())
	var damage: bool = handed.size() == d.size()
	for part in mini(handed.size(), d.size()):
		if part == int(end.part):
			damage = damage and handed[part] == float(blast.direct_hit)
		else:
			damage = damage and handed[part] >= _falloff(blast, (d[part] + AGREE_GAP_M) * stretch) - 1e-9 \
					and handed[part] <= _falloff(blast, maxf(d[part] - AGREE_GAP_M, 0.0) * stretch) + 1e-9
	return {"on_path": on_path, "on_part": on_part, "damage": damage}


## Bombs and rockets strike jets (not in the gate): in 150 rocket and 150 bomb
## cases aimed in or near a light fighter's or heavy interceptor's hitboxes,
## the jet rolling, pitching and yawing at 3,000 m, every one whose path the
## slow check finds touching the jet bursts on it, no later than the slow
## check's touch: on the path the body flew, on the surface of the part it
## names. That part takes the direct hit and the rest of the jet the blast of
## its distance. Fired by the jet itself, they pass it unharmed. Controls: a
## world whose bombs and rockets fly through jets, one whose strikes forget
## which part they struck, and one whose bombs and rockets can strike their
## own launcher are all caught.
func test_bombs_and_rockets_strike_jets() -> Dictionary:
	var blasts: Dictionary = DataFiles.load_json(BLASTS_FILE)
	var counts: Dictionary = {"cases": 0, "touched": 0, "struck": 0, "rockets": 0, "bombs": 0, "missed": 0, "late": 0,
		"off_path": 0, "off_part": 0, "damage_wrong": 0, "grazes": 0, "phantom": 0, "own_struck": 0}
	var parts_struck: Array = [0, 0, 0, 0]
	var fastest: float = 0.0
	var flew_through: int = 0
	var forgot_part: int = 0
	var struck_own: int = 0
	for kind in ["rocket", "bomb"]:
		for i in CASES:
			counts.cases += 1
			# The slow check, flown in a world whose bodies pass through jets.
			var blind: Dictionary = _case(kind, i, JetBlindWorld, false, true)
			var touch: Dictionary = blind.touch
			var run: Dictionary = _case(kind, i, SimWorld)
			fastest = maxf(fastest, run.closing)
			var on_jet: bool = not run.end.is_empty() and int(run.end.jet) == 0
			if not touch.is_empty():
				counts.touched += 1
				if blind.end.is_empty() or int(blind.end.jet) != 0:
					flew_through += 1
			if on_jet:
				var judged: Dictionary = _judge_strike(run, blind.bodies, blasts)
				if not judged.on_path:
					counts.off_path += 1
				if not judged.on_part:
					counts.off_part += 1
				if not judged.damage:
					counts.damage_wrong += 1
				if touch.is_empty():
					if judged.on_part:
						counts.grazes += 1
					else:
						counts.phantom += 1
				elif int(run.end.tick) > int(touch.tick) or (int(run.end.tick) == int(touch.tick) and float(run.end.share) > float(touch.share) + 1e-6):
					counts.late += 1
				counts.struck += 1
				counts[kind + "s"] += 1
				parts_struck[int(run.end.part)] += 1
				# Control: strikes that forget which part they struck.
				var forgetful: Dictionary = _case(kind, i, PartBlindWorld)
				if not forgetful.end.is_empty() and int(forgetful.end.jet) == 0 \
						and not _judge_strike(forgetful, blind.bodies, blasts).damage:
					forgot_part += 1
			elif not touch.is_empty():
				counts.missed += 1
			# Fired by the jet itself: it passes unharmed.
			var own: Dictionary = _case(kind, i, SimWorld, true)
			var unharmed: bool = own.jet.structure == own.jet.part_strength
			if (not own.end.is_empty() and int(own.end.jet) == 0) or not unharmed:
				counts.own_struck += 1
			if not touch.is_empty():
				var selfish: Dictionary = _case(kind, i, SelfStrikingWorld, true)
				if not selfish.end.is_empty() and int(selfish.end.jet) == 0:
					struck_own += 1
	var wrong: int = counts.missed + counts.late + counts.off_path + counts.off_part + counts.damage_wrong + counts.phantom \
			+ counts.own_struck
	var caught: bool = flew_through > 0 and forgot_part > 0 and struck_own > 0
	return {
		"name": "Bombs and rockets strike jets",
		"passed": wrong == 0 and counts.rockets > 0 and counts.bombs > 0 and counts.touched > CASES / 2 and caught,
		"detail": "in %d rocket and %d bomb cases aimed in or near a light fighter's or heavy interceptor's hitboxes (the jet at 3,000 m and 150 to 300 m/s, rolling, pitching and yawing; closing at up to %d km/h), the slow check (5 cm steps) found %d touching the jet, and every one burst on it at or before that touch (%d flew through, %d late); %d rockets and %d bombs struck in all (centre %d, engine %d, left wing %d, right wing %d), each on the path it flew (%d off it), on the surface of the part it named, by the plain hitbox check (%d off it, %d phantom hits), plus %d grazes too shallow for a 5 cm step; each struck part took the direct hit and the rest of the jet the blast of its distance (%d wrong, to %.0f mm); fired by the jet itself, %d struck it or hurt it; controls: bombs and rockets that fly through jets flew through %d of the %d touches, strikes that forget the part struck handed out the wrong damage in %d, and bombs and rockets that can strike their own jet struck it in %d (%s)" % [
			CASES, CASES, roundi(fastest * 3.6), counts.touched, counts.missed, counts.late, counts.rockets, counts.bombs,
			parts_struck[Hitboxes.Part.CENTRE], parts_struck[Hitboxes.Part.ENGINE], parts_struck[Hitboxes.Part.LEFT_WING],
			parts_struck[Hitboxes.Part.RIGHT_WING], counts.off_path, counts.off_part, counts.phantom, counts.grazes,
			counts.damage_wrong, AGREE_GAP_M * 1000.0, counts.own_struck, flew_through, counts.touched, forgot_part,
			struck_own, "all caught" if caught else "NOT all caught"],
	}


## The damage at a blast distance, from the blast's data.
static func _falloff(blast: Dictionary, distance: float) -> float:
	var full_within: float = float(blast.full_within_m)
	var edge: float = float(blast.edge_m)
	if distance <= full_within:
		return float(blast.full)
	if distance >= edge:
		return 0.0
	return float(blast.full) * (edge - distance) / (edge - full_within)


## A point in or within 1 m of one of the hitboxes (body axes), half the time
## the fuselage and half a wing (as the Zero tunneling test aims).
static func _near_hitbox(boxes: RefCounted, rng: RandomNumberGenerator) -> Vector3:
	var spread := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	if rng.randf() < 0.5:
		var k: int = rng.randi_range(0, boxes.capsules.size() + boxes.blocks.size() - 1)
		if k < boxes.capsules.size():
			var c: Dictionary = boxes.capsules[k]
			var along: Vector3 = c.from.lerp(c.to, rng.randf())
			return along + _random_direction(rng) * (c.radius * sqrt(rng.randf())) + spread
		var b: Dictionary = boxes.blocks[k - boxes.capsules.size()]
		var h: Vector3 = b.half
		return b.centre + Vector3(rng.randf_range(-h.x, h.x), rng.randf_range(-h.y, h.y), rng.randf_range(-h.z, h.z)) + spread
	var corners: PackedVector3Array = boxes.wings[rng.randi_range(0, boxes.wings.size() - 1)].corners
	var s: float = rng.randf()
	var u: float = rng.randf()
	var v: float = rng.randf()
	var p := Vector3.ZERO
	for end in 2:
		for zi in 2:
			for yi in 2:
				p += corners[end * 4 + zi * 2 + yi] * ((s if end == 1 else 1.0 - s) * (u if zi == 1 else 1.0 - u) * (v if yi == 1 else 1.0 - v))
	return p + spread


static func _random_direction(rng: RandomNumberGenerator) -> Vector3:
	var z: float = rng.randf_range(-1.0, 1.0)
	var a: float = rng.randf_range(0.0, TAU)
	var r: float = sqrt(1.0 - z * z)
	return Vector3(r * cos(a), r * sin(a), z)
