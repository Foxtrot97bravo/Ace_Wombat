## Stage 3 gate: controls and Hardcore. The fly-by-wire assists fly the same
## physics for the pilot and never add energy; Hardcore is the raw jet.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")

const STAGE: String = "Stage 3: Controls and Hardcore"
const TESTS: Array[String] = [
	"test_assists_never_cheat",
	"test_limiter",
	"test_hands_off",
	"test_stall_recovery",
	"test_hardcore_departs",
	"test_hardcore_adverse_yaw",
	"test_hardcore_roll_overshoot",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const REFERENCE: String = "light_fighter"
const CRITICAL_ALPHA_DEG: float = 26.0  # the light fighter's lift peak

# True Star numbers (Draft).
const ALPHA_LIMIT_DEG: float = 25.0
const RECOVERY_S: float = 5.0  # "3–5 s": within 5 s
const OVERSHOOT_RANGE := Vector2(5.0, 15.0)


static func _jet(assists: bool, data: Dictionary = {}) -> RefCounted:
	var jet: RefCounted = JetFactory.create_from_data(data) if not data.is_empty() else JetFactory.create(REFERENCE)
	jet.assists = assists
	return jet


static func _energy(jet: RefCounted) -> float:
	return 0.5 * jet.mass * jet.velocity.length_squared() + jet.mass * SimConstants.GRAVITY * jet.position.y


static func _stall_speed(altitude: float) -> float:
	# 1 G stall speed of the light fighter: lift peak 1.5 at low Mach.
	var jet: RefCounted = JetFactory.create(REFERENCE)
	return sqrt(2.0 * jet.mass * SimConstants.GRAVITY / (Atmosphere.density(altitude) * jet.wing_area * 1.5))


## A maneuver flown with assists on by the test pilot: level turns at a G,
## reversing direction at intervals, at idle so what's lost is what the drag
## took. Returns [energy lost, the computer's surface commands each tick].
func _assisted_maneuver(g: float, speed_kmh: float, altitude: float, seconds: float, reverse_every: float) -> Array:
	var jet: RefCounted = _jet(true)
	var world: RefCounted = TestWorlds.open_air(jet, altitude, speed_kmh * KMH, false)
	jet.core_spool = 0.0
	var pilot := TestPilot.new(jet)
	pilot.level_turn(g, 1.0)
	pilot.throttle = 0.0
	var commands := PackedVector3Array()
	var start: float = _energy(jet)
	var ticks: int = roundi(seconds * 120.0)
	var reverse_ticks: int = roundi(reverse_every * 120.0)
	for i in ticks:
		if reverse_ticks > 0 and i > 0 and i % reverse_ticks == 0:
			pilot.turn_direction = -pilot.turn_direction
		world.step([pilot.fly(jet, world)])
		commands.append(jet.surface_commands)
	return [start - _energy(jet), commands]


## The same maneuver in Hardcore: the raw jet's stick moved exactly as the
## computer moved the surfaces. Returns the energy lost.
func _raw_replay(commands: PackedVector3Array, speed_kmh: float, altitude: float, data: Dictionary = {}) -> float:
	var jet: RefCounted = _jet(false, data)
	var world: RefCounted = TestWorlds.open_air(jet, altitude, speed_kmh * KMH, false)
	jet.core_spool = 0.0
	var stick := SimInput.new()
	stick.throttle = 0.0
	var start: float = _energy(jet)
	for c in commands:
		stick.pitch = clampf(c.x / jet.elevator_max, -1.0, 1.0)
		stick.roll = clampf(c.y / jet.aileron_max, -1.0, 1.0)
		stick.yaw = clampf(c.z / jet.rudder_max, -1.0, 1.0)
		world.step([stick])
	return start - _energy(jet)


## Assists never cheat: the computer only moves the surfaces. Fly a
## maneuver with assists on, then fly the raw jet with its stick moved
## exactly as the computer moved the surfaces: if the assists added anything
## that isn't a surface movement, the two would bleed different energy.
func test_assists_never_cheat() -> Dictionary:
	var maneuvers: Array = [[6.0, 750.0, 0.0, 6.0, 0.0], [4.0, 600.0, 3000.0, 8.0, 2.0], [3.0, 500.0, 6000.0, 8.0, 0.0], [5.0, 800.0, 1000.0, 8.0, 2.5]]
	var slick: Dictionary = JetFactory.airframe_data(REFERENCE)
	for key in ["drag_zero_lift", "drag_alpha"]:
		var scaled: Array = []
		for point in slick["aero"][key]:
			scaled.append([point[0], float(point[1]) * 0.95])
		slick["aero"][key] = scaled
	var worst: float = 0.0
	var worst_control: float = INF
	var lines: PackedStringArray = []
	for m in maneuvers:
		var assisted: Array = _assisted_maneuver(m[0], m[1], m[2], m[3], m[4])
		var raw: float = _raw_replay(assisted[1], m[1], m[2])
		var difference: float = absf(raw / assisted[0] - 1.0)
		worst = maxf(worst, difference)
		# Control: the same surface movements on a jet with 5% less drag.
		var cheat: float = _raw_replay(assisted[1], m[1], m[2], slick)
		worst_control = minf(worst_control, absf(cheat / assisted[0] - 1.0))
		lines.append("%d G at %d km/h%s: %.1f MJ" % [int(m[0]), int(m[1]), " with reversals" if m[4] > 0.0 else "", assisted[0] / 1e6])
	return {
		"name": "Assists never cheat",
		"passed": worst <= 0.02 and worst_control > 0.02,
		"detail": "flown with assists on, then flown in Hardcore with the stick moved exactly as the computer moved the surfaces, the same maneuvers bled energy within %.4f%% of each other (limit 2%%; %s); control: the same surface movements on a jet with 5%% less drag bled at least %.1f%% less, and were caught" % [
			worst * 100.0, ", ".join(lines), worst_control * 100.0],
	}


## Full-stick pulls from random flight above stall speed. Returns [highest
## alpha in degrees, pulls that stalled, pulls that reached the limit, pulls].
func _full_stick_pulls(assists: bool, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	var highest: float = -INF
	var stalled: int = 0
	var reached: int = 0
	for n in count:
		var altitude: float = rng.randf_range(0.0, 10000.0)
		var slowest: float = _stall_speed(altitude) * 1.1
		var speed: float = rng.randf_range(slowest, maxf(slowest + 1.0, 1200.0 * KMH))
		var jet: RefCounted = _jet(assists)
		var world: RefCounted = TestWorlds.open_air(jet, altitude, speed, false)
		jet.orientation = Quaternion(Vector3.FORWARD, deg_to_rad(rng.randf_range(-60.0, 60.0))) * jet.orientation
		var stick := SimInput.new()
		stick.throttle = rng.randf()
		jet.core_spool = minf(stick.throttle / jet.military_detent, 1.0)
		stick.pitch = 1.0
		var peak: float = -INF
		for i in 480:
			world.step([stick])
			peak = maxf(peak, rad_to_deg(TestPilot.alpha_of(jet)))
		highest = maxf(highest, peak)
		stalled += 1 if peak > CRITICAL_ALPHA_DEG else 0
		reached += 1 if peak >= ALPHA_LIMIT_DEG - 0.5 else 0
	return [highest, stalled, reached, count]


func test_limiter() -> Dictionary:
	var real: Array = _full_stick_pulls(true, 1000)
	var control: Array = _full_stick_pulls(false, 100)
	var passed: bool = real[1] == 0 and real[0] <= ALPHA_LIMIT_DEG + 1.0 and control[1] > 0
	return {
		"name": "Limiter",
		"passed": passed,
		"detail": "in %d full-stick pulls held 4 s, from sea level to 10,000 m and 1.1 times stall speed to 1,200 km/h, with assists on, the angle of attack never passed %.2f° (limit about %d°, wing stalls past %d°): %d reached the limit and none stalled; control: in Hardcore, %d of %d pulls stalled, and were caught" % [
			real[3], real[0], int(ALPHA_LIMIT_DEG), int(CRITICAL_ALPHA_DEG), real[2], control[1], control[3]],
	}


## Random hard maneuvers, then hands off. Returns [slowest settle in seconds
## (99 if a jet never settled), maneuvers].
func _hands_off(assists: bool, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var slowest: float = 0.0
	for n in count:
		var altitude: float = rng.randf_range(500.0, 9000.0)
		var speed: float = maxf(rng.randf_range(400.0, 1000.0) * KMH, _stall_speed(altitude) * 1.5)
		var jet: RefCounted = _jet(assists)
		var world: RefCounted = TestWorlds.open_air(jet, altitude, speed, false)
		var stick := SimInput.new()
		stick.throttle = rng.randf_range(0.5, 1.0)
		stick.pitch = rng.randf_range(0.2, 1.0)
		stick.roll = rng.randf_range(-1.0, 1.0)
		for i in 240:
			world.step([stick])
		stick.pitch = 0.0
		stick.roll = 0.0
		stick.yaw = 0.0
		var steady: int = 0
		var settled: float = 99.0
		for i in 120 * 4:
			world.step([stick])
			jet.measure(world)
			var calm: bool = absf(jet.load_factor - 1.0) < 0.1 and absf(jet.angular_velocity.z) < deg_to_rad(5.0)
			steady = steady + 1 if calm else 0
			if steady >= 60:
				settled = (i - 59) / 120.0
				break
		slowest = maxf(slowest, settled)
	return [slowest, count]


func test_hands_off() -> Dictionary:
	var real: Array = _hands_off(true, 200)
	var control: Array = _hands_off(false, 50)
	return {
		"name": "Hands off",
		"passed": real[0] <= 2.0 and control[0] > 2.0,
		"detail": "after %d random pulls and rolls, letting go of the stick with assists on settled every jet into steady 1 G flight (G within 0.1, roll stopped) within %.2f s (limit 2 s); control: in Hardcore the slowest of %d took %s, and was caught" % [
			real[1], real[0], control[1], "longer than 4 s" if control[0] >= 99.0 else "%.2f s" % control[0]],
	}


## Under control: unstalled, little sideslip, no spin.
static func _under_control(jet: RefCounted) -> bool:
	var alpha_deg: float = rad_to_deg(TestPilot.alpha_of(jet))
	return alpha_deg < ALPHA_LIMIT_DEG + 0.5 and alpha_deg > -15.0 \
		and absf(TestPilot.beta_of(jet)) < deg_to_rad(5.0) \
		and absf(jet.angular_velocity.z) < deg_to_rad(30.0) and absf(jet.angular_velocity.y) < deg_to_rad(15.0)


## Seconds from a stall to flying under control for a full second, hands off,
## or 99 if not within 10 s. The clock starts at the stall.
func _time_to_recover(world: RefCounted, jet: RefCounted, stick: RefCounted) -> float:
	stick.pitch = 0.0
	stick.roll = 0.0
	stick.yaw = 0.0
	var steady: int = 0
	for i in 120 * 10:
		world.step([stick])
		steady = steady + 1 if _under_control(jet) else 0
		if steady >= 120:
			return (i - 119) / 120.0
	return 99.0


## A jet in a stall: the wing past its critical angle of attack, below or at
## stall speed, climbing or level, with sideslip, bank and rotation. Returns
## the recovery time.
func _placed_stall(assists: bool, rng: RandomNumberGenerator) -> float:
	var jet: RefCounted = _jet(assists)
	var altitude: float = rng.randf_range(1000.0, 9000.0)
	var world: RefCounted = TestWorlds.open_air(jet, altitude, _stall_speed(altitude) * rng.randf_range(0.7, 1.0), false)
	var climb: float = deg_to_rad(rng.randf_range(0.0, 30.0))
	var a: float = deg_to_rad(rng.randf_range(30.0, 60.0))
	var b: float = deg_to_rad(rng.randf_range(-10.0, 10.0))
	var bank: float = deg_to_rad(rng.randf_range(-90.0, 90.0))
	jet.velocity = Vector3(0.0, sin(climb), -cos(climb)) * jet.velocity.length()
	jet.orientation = Quaternion(Vector3.RIGHT, climb) * Quaternion(Vector3.FORWARD, bank) * Quaternion(Vector3.UP, b) * Quaternion(Vector3.RIGHT, a)
	jet.angular_velocity = Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
	jet.fbw_last_alpha = TestPilot.alpha_of(jet)
	jet.fbw_alpha_command = jet.fbw_last_alpha
	var stick := SimInput.new()
	stick.throttle = rng.randf()
	jet.core_spool = minf(stick.throttle / jet.military_detent, 1.0)
	return _time_to_recover(world, jet, stick)


## [recovered in time, fastest, slowest, entries] over 100 stalls.
func _recoveries(assists: bool) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var within: int = 0
	var fastest: float = INF
	var slowest: float = 0.0
	var entries: int = 0
	for n in 100:
		var t: float = _placed_stall(assists, rng)
		entries += 1
		fastest = minf(fastest, t)
		slowest = maxf(slowest, t)
		within += 1 if t <= RECOVERY_S else 0
	return [within, fastest, slowest, entries]


func test_stall_recovery() -> Dictionary:
	var real: Array = _recoveries(true)
	var control: Array = _recoveries(false)
	return {
		"name": "Recovery",
		"passed": real[3] == 100 and real[0] == 100 and control[0] < control[3],
		"detail": "%d of %d stalls with assists on (30° to 60° angle of attack, 70%% to 100%% of stall speed, level to 30° climb, banked to 90°, with sideslip and rotation, sea level to 9,000 m) recovered to controlled flight, hands off, in %.2f to %.2f s (True Star 3–5 s); control: the raw jet, hands off, recovered %d of %d in time, and was caught" % [
			real[0], real[3], real[1], real[2], control[0], control[3]],
	}


## Full back stick with full roll at low speed. Returns departures: sideslip
## past 20° within 4 s.
func _departures(assists: bool) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 606
	var departed: int = 0
	for n in 100:
		var jet: RefCounted = _jet(assists)
		var altitude: float = rng.randf_range(2000.0, 8000.0)
		var world: RefCounted = TestWorlds.open_air(jet, altitude, maxf(rng.randf_range(300.0, 500.0) * KMH, _stall_speed(altitude) * 1.2), false)
		var stick := SimInput.new()
		stick.throttle = rng.randf_range(0.3, 1.0)
		stick.pitch = 1.0
		stick.roll = 1.0 if rng.randf() < 0.5 else -1.0
		for i in 480:
			world.step([stick])
			if absf(TestPilot.beta_of(jet)) > deg_to_rad(20.0):
				departed += 1
				break
	return departed


func test_hardcore_departs() -> Dictionary:
	var raw: int = _departures(false)
	var assisted: int = _departures(true)
	return {
		"name": "Hardcore departs",
		"passed": raw >= 50 and assisted == 0,
		"detail": "full back stick with full roll at 300 to 500 km/h, past the limit in Hardcore, departed %d of 100 times (sideslip past 20°); control: the same inputs with assists on departed %d times" % [raw, assisted],
	}


## The sideslip a full-stick roll builds in its first second at 300 km/h,
## signed so positive means the nose swung against the roll.
func _roll_sideslip(assists: bool, direction: float) -> float:
	var jet: RefCounted = _jet(assists)
	var world: RefCounted = TestWorlds.open_air(jet, 2000.0, 300.0 * KMH, false)
	var pilot := TestPilot.new(jet)
	pilot.level(2000.0, 300.0 * KMH)
	for i in 240:
		world.step([pilot.fly(jet, world)])
	var stick := SimInput.new()
	stick.pitch = pilot.inputs.pitch
	stick.throttle = pilot.inputs.throttle
	stick.roll = direction
	var most: float = 0.0
	for i in 120:
		world.step([stick])
		var against: float = TestPilot.beta_of(jet) * direction
		if absf(against) > absf(most):
			most = against
	return rad_to_deg(most)


func test_hardcore_adverse_yaw() -> Dictionary:
	var right: float = _roll_sideslip(false, 1.0)
	var left: float = _roll_sideslip(false, -1.0)
	var assisted: float = maxf(absf(_roll_sideslip(true, 1.0)), absf(_roll_sideslip(true, -1.0)))
	return {
		"name": "Hardcore adverse yaw",
		"passed": right > 2.0 and left > 2.0 and assisted < 2.0,
		"detail": "an uncoordinated full-stick roll at 300 km/h in Hardcore swung the nose against the roll by %.1f° rolling right and %.1f° rolling left; control: with assists on, the computer held the sideslip under %.1f°" % [right, left, assisted],
	}


## Degrees the jet keeps rolling after the stick is released from a
## full-rate roll at 650 km/h, sea level.
func _roll_overshoot(jet: RefCounted) -> float:
	var world: RefCounted = TestWorlds.open_air(jet, 0.0, 650.0 * KMH)
	var pilot := TestPilot.new(jet)
	pilot.level(0.0, 0.0)
	pilot.throttle = 1.0
	for i in 240:
		world.step([pilot.fly(jet, world)])
	var stick := SimInput.new()
	stick.pitch = pilot.inputs.pitch
	stick.throttle = 1.0
	stick.roll = 1.0
	for i in 180:
		world.step([stick])
	stick.roll = 0.0
	var rolled: float = 0.0
	for i in 240:
		world.step([stick])
		var p: float = -jet.angular_velocity.z
		rolled += p * DT
		if absf(p) < deg_to_rad(1.0):
			break
	return rad_to_deg(rolled)


func test_hardcore_roll_overshoot() -> Dictionary:
	var raw: float = _roll_overshoot(_jet(false))
	var assisted: float = _roll_overshoot(_jet(true))
	var heavy: Dictionary = JetFactory.airframe_data(REFERENCE)
	heavy["inertia_kg_m2"][2] = float(heavy["inertia_kg_m2"][2]) * 4.0
	var control: float = _roll_overshoot(_jet(false, heavy))
	var in_range := func(d: float) -> bool: return d >= OVERSHOOT_RANGE.x and d <= OVERSHOOT_RANGE.y
	return {
		"name": "Hardcore roll overshoot",
		"passed": in_range.call(raw) and not in_range.call(control),
		"detail": "released from a full-rate roll at 650 km/h, the Hardcore jet rolled on %.1f° (True Star 5°–15°); with assists on, the computer stopped it in %.1f°; control: a jet with four times the roll inertia rolled on %.1f°, which this check rejects" % [raw, assisted, control],
	}
