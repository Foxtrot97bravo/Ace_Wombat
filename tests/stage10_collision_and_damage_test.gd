## Stage 10 gate, the collision and damage parts: swept collision against
## tight hitboxes (a fuselage capsule plus wing boxes) that nothing slips
## through, and damage that reads: a wing hit costs a little roll rate, an
## engine hit shaves peak afterburner thrust, and a part shot through ends the
## jet. The fuses, blasts and bombs in this stage are Kish's.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimInput = preload("res://sim/sim_input.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")
const Hitboxes = preload("res://sim/world/hitboxes.gd")
const CosmeticDamageJet = preload("res://tests/controls/cosmetic_damage_jet.gd")

const STAGE: String = "Stage 10: Collision, fuses and damage"
const TESTS: Array[String] = [
	"test_zero_tunneling",
	"test_readable_hits",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]

## Zero tunneling: passes at closing speeds above 2,800 km/h, each checked
## against a slow brute-force check that steps along the path 5 cm at a time.
const PASSES: int = 100000
const CLOSING_MIN: float = 2800.0 * KMH
const CLOSING_MAX: float = 6500.0 * KMH
const BRUTE_STEP_M: float = 0.05

## Readable hits: the True Star numbers (drafts), and how close is "about".
const WING_HIT_COST: float = 0.15
const ENGINE_HIT_COST: float = 0.20
const ABOUT: float = 0.03
const CORNER_SPEED: float = 650.0 * KMH
const ALTITUDE: float = 3000.0
const ROLL_TICKS: int = 180


# --- Zero tunneling ---

## Rounds pass the light fighter and the heavy interceptor at random: the jet
## at any attitude, moving at 150 to 400 m/s and turning at up to 4 rad/s
## (230°/s) about any axis, the round closing at 2,800 to 6,500 km/h from any
## direction, aimed through a point in or near a hitbox. Every hit the slow
## check finds, the sim's swept check must find too, no later in the tick.
func test_zero_tunneling() -> Dictionary:
	var jets: Array = [JetFactory.create("light_fighter"), JetFactory.create("heavy_interceptor")]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1010
	var found: int = 0
	var tunnelled: int = 0
	var late: int = 0
	var grazes: int = 0
	var other_part: int = 0
	var end_only_missed: int = 0
	var frozen_missed: int = 0
	var fastest: float = 0.0
	for n in PASSES:
		var jet: RefCounted = jets[n % 2]
		var from_rot: Quaternion = _random_rotation(rng)
		var from_pos := Vector3(0.0, 3000.0, 0.0)
		var jet_velocity: Vector3 = _random_direction(rng) * rng.randf_range(150.0, 400.0)
		var spin: Vector3 = _random_direction(rng) * rng.randf_range(0.0, 4.0)
		jet.position = from_pos + jet_velocity * DT
		jet.orientation = (from_rot * Quaternion(spin.normalized(), spin.length() * DT)).normalized()
		var closing: float = rng.randf_range(CLOSING_MIN, CLOSING_MAX)
		fastest = maxf(fastest, closing)
		var round_velocity: Vector3 = jet_velocity + _random_direction(rng) * closing
		var aim: Vector3 = _near_hitbox(jet.hitboxes, rng)
		var when: float = rng.randf_range(0.1, 0.9)
		var through: Vector3 = from_pos.lerp(jet.position, when) + from_rot.slerp(jet.orientation, when) * (aim - jet.center_of_mass)
		var p0: Vector3 = through - round_velocity * (when * DT)
		var p1: Vector3 = p0 + round_velocity * DT
		var swept: Vector2 = Rounds.hit_on(jet, p0, p1, from_pos, from_rot)
		var brute: Vector2 = _brute_force(jet, p0, p1, from_pos, from_rot)
		if brute.x >= 0.0:
			found += 1
			if swept.x < 0.0:
				tunnelled += 1
			elif swept.x > brute.x + 1e-6:
				late += 1
			elif int(swept.y) != int(brute.y):
				other_part += 1
			# Controls: only where the round ended the tick; or the path
			# against the jet frozen where it ended the tick.
			var end_local: Vector3 = jet.orientation.inverse() * (p1 - jet.position) + jet.center_of_mass
			if jet.hitboxes.part_at(end_local) < 0:
				end_only_missed += 1
			var a: Vector3 = jet.orientation.inverse() * (p0 - jet.position) + jet.center_of_mass
			if jet.hitboxes.first_hit(a, end_local, 0.0).x < 0.0:
				frozen_missed += 1
		elif swept.x >= 0.0:
			grazes += 1
	var passed: bool = tunnelled == 0 and late == 0 and found > PASSES / 4 and end_only_missed > 0 and frozen_missed > 0
	return {
		"name": "Zero tunneling",
		"passed": passed,
		"detail": "%d passes at %d to %d km/h closing: the slow check found %d hits and the swept check registered all of them (%d missed, %d late, %d on a different part where hitboxes overlap), plus %d grazes too shallow for a 5 cm step; controls: checking only where each round ended the tick missed %d of the hits, and sweeping against the jet frozen where it ended the tick missed %d, and both were caught" % [
			PASSES, roundi(CLOSING_MIN * 3.6), roundi(fastest * 3.6), found, tunnelled, late, other_part, grazes,
			end_only_missed, frozen_missed],
	}


## Steps along the round's path a few centimetres at a time, with the jet
## where it is at each step, and asks whether the round is inside a hitbox:
## Vector2(fraction of the tick, part) at the first step that is, or (-1, -1).
static func _brute_force(jet: RefCounted, p0: Vector3, p1: Vector3, from_pos: Vector3, from_rot: Quaternion) -> Vector2:
	var travel: float = ((p1 - jet.position) - (p0 - from_pos)).length()
	var steps: int = maxi(1, ceili(travel / BRUTE_STEP_M))
	for k in steps + 1:
		var f: float = float(k) / steps
		var local: Vector3 = from_rot.slerp(jet.orientation, f).inverse() * (p0.lerp(p1, f) - from_pos.lerp(jet.position, f)) + jet.center_of_mass
		var part: int = jet.hitboxes.part_at(local)
		if part >= 0:
			return Vector2(f, part)
	return Vector2(-1.0, -1.0)


## A point in or within 1 m of one of the hitboxes, half the time the
## fuselage and half a wing.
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
	# Inside a wing: its corners blended, root to tip, leading to trailing
	# edge, top to bottom.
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


static func _random_rotation(rng: RandomNumberGenerator) -> Quaternion:
	return Quaternion(_random_direction(rng), rng.randf_range(0.0, TAU)).normalized()


# --- Readable hits ---

## For each airframe at corner speed and 3,000 m: the roll rate a full-stick
## roll reaches in 1.5 s, assists on and off, before and after a wing hit; the
## peak afterburner thrust before and after an engine hit; and which hits end
## the jet.
func test_readable_hits() -> Dictionary:
	var passed: bool = true
	var lines := PackedStringArray()
	for airframe in AIRFRAMES:
		var r: Dictionary = _readable(airframe, null)
		passed = passed and r.ok
		lines.append(r.text)
	var cosmetic: Dictionary = _readable("light_fighter", CosmeticDamageJet)
	var caught: bool = not cosmetic.costs_ok
	return {
		"name": "Readable hits",
		"passed": passed and caught,
		"detail": "%s (True Star: a wing hit about 15%% of roll rate, an engine hit about 20%% of peak afterburner thrust; within 3 points); control: damage only for show cost %s, and was %s" % [
			"; ".join(lines), cosmetic.costs, "caught" if caught else "NOT caught"],
	}


func _readable(airframe: String, script: GDScript) -> Dictionary:
	var roll_costs: Array = []
	for assists in [true, false]:
		var clean: float = _roll_rate(airframe, script, assists, -1)
		var hit: float = _roll_rate(airframe, script, assists, Hitboxes.Part.LEFT_WING)
		roll_costs.append([clean, hit, 1.0 - hit / clean])
	var jet: RefCounted = _make_jet(airframe, script)
	var peak: float = jet.thrust_at(0.0, 0.0, 1.0, 1.0)
	_hit_part(jet, Hitboxes.Part.ENGINE)
	var peak_hit: float = jet.thrust_at(0.0, 0.0, 1.0, 1.0)
	var engine_cost: float = 1.0 - peak_hit / peak
	var costs_ok: bool = absf(engine_cost - ENGINE_HIT_COST) <= ABOUT
	for c in roll_costs:
		costs_ok = costs_ok and absf(c[2] - WING_HIT_COST) <= ABOUT
	# Which hits end the jet: a wing or engine hit doesn't; a centre, wing or
	# engine shot through does.
	var ends_ok: bool = true
	for part in 4:
		var j: RefCounted = _make_jet(airframe, script)
		_hit_part(j, part)
		ends_ok = ends_ok and not j.killed
		j.take_hit(part, j.part_strength[part])
		ends_ok = ends_ok and j.killed
	var text: String = "%s: roll rate %.0f°/s to %.0f°/s with assists on (%.1f%% less), %.0f°/s to %.0f°/s with them off (%.1f%% less), peak afterburner thrust %.1f kN to %.1f kN (%.1f%% less), %s" % [
		JetFactory.airframe_data(airframe).get("name", airframe),
		rad_to_deg(roll_costs[0][0]), rad_to_deg(roll_costs[0][1]), 100.0 * roll_costs[0][2],
		rad_to_deg(roll_costs[1][0]), rad_to_deg(roll_costs[1][1]), 100.0 * roll_costs[1][2],
		peak / 1000.0, peak_hit / 1000.0, 100.0 * engine_cost,
		"a hit part flies on and a part shot through ends the jet" if ends_ok else "WRONG parts end the jet"]
	var costs: String = "%.1f%% of roll rate and %.1f%% of thrust" % [100.0 * roll_costs[0][2], 100.0 * engine_cost]
	return {"ok": costs_ok and ends_ok, "costs_ok": costs_ok, "text": text, "costs": costs}


## The highest roll rate a full right-stick roll reaches in 1.5 s, rad/s,
## with a part hit first (or none, -1).
func _roll_rate(airframe: String, script: GDScript, assists: bool, part: int) -> float:
	var jet: RefCounted = _make_jet(airframe, script)
	var world: RefCounted = TestWorlds.open_air(jet, ALTITUDE, CORNER_SPEED, false)
	jet.assists = assists
	jet.core_spool = 1.0
	var a_deg: float = rad_to_deg(jet.alpha)
	var trim: float = -(jet.pitch_static.at(a_deg) * jet.pitch_static_mach.at(jet.mach)) / jet.pitch_per_elevator
	if not assists:
		jet.elevator = trim
	if part >= 0:
		_hit_part(jet, part)
	var input := SimInput.new()
	input.pitch = 0.0 if assists else trim / jet.elevator_max
	input.roll = 1.0
	input.throttle = 0.8
	var best: float = 0.0
	for t in ROLL_TICKS:
		world.step([input])
		best = maxf(best, -jet.angular_velocity.z)
	return best


## Enough damage to a part to count as hit, a little past the threshold.
static func _hit_part(jet: RefCounted, part: int) -> void:
	jet.take_hit(part, jet.part_strength[part] * (jet.hit_fraction + 0.05))


static func _make_jet(airframe: String, script: GDScript) -> RefCounted:
	if script == null:
		return JetFactory.create(airframe)
	var jet: RefCounted = script.new()
	jet.configure(JetFactory.airframe_data(airframe), DataFiles.load_json(JetFactory.STORES_FILE))
	return jet
