## Stage 2 gate: the flight solver, raw physics with assists off (every jet
## here is built by _raw), flown by the scripted test pilot. The True Star's flight numbers are flown on the
## light fighter, the reference airframe; the heavy interceptor shows the
## shape differences.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const STAGE: String = "Stage 2: Flight solver"
const TESTS: Array[String] = [
	"test_honest_energy",
	"test_sustained_turn",
	"test_bleed",
	"test_speed_back",
	"test_dive",
	"test_altitude_turn_width",
	"test_nose_off_flight_path",
	"test_spool",
	"test_ordnance",
	"test_shapes_not_sliders",
	"test_stalls",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const REFERENCE: String = "light_fighter"
const INTERCEPTOR: String = "heavy_interceptor"

# True Star numbers (Draft), as the gates use them.
const SUSTAINED_360_S: float = 18.0
const SUSTAINED_TOLERANCE_S: float = 1.0
const BLEED_KMH_S: float = 70.0
const SPEED_BACK_RANGE_S := Vector2(12.0, 15.0)
const DIVE_KMH_PER_KM: float = 200.0
const TURN_WIDTH_RATIO: float = 1.5
const NOSE_OFF_PATH_DEG: float = 8.0
const SPOOL_S: float = 3.0
const SPOOL_TOLERANCE_S: float = 0.3
const BOMBS_TOP_SPEED_CUT: float = 0.08
const BOMBS_ROLL_CUT: float = 0.15
const STALL_ENTRIES: int = 1000


## A jet with assists off: the raw physics these gates test.
static func _raw(airframe: Variant) -> RefCounted:
	var jet: RefCounted = JetFactory.create_from_data(airframe) if airframe is Dictionary else JetFactory.create(String(airframe))
	jet.assists = false
	return jet


func _fly(world: RefCounted, pilot: RefCounted, seconds: float) -> void:
	var jet: RefCounted = world.jets[0]
	for i in roundi(seconds * 120.0):
		world.step([pilot.fly(jet, world)])


static func _energy(jet: RefCounted) -> float:
	return 0.5 * jet.mass * jet.velocity.length_squared() + jet.mass * SimConstants.GRAVITY * jet.position.y


## A dive and zoom climb: down to a 60° dive, then up to a 70° climb until the
## speed is spent, then level. Returns [energy change, largest drift].
func _dive_and_zoom(jet: RefCounted, throttle: float) -> Array:
	var world: RefCounted = TestWorlds.open_air(jet, 3000.0, 650.0 * KMH, false)
	jet.core_spool = throttle
	var pilot := TestPilot.new(jet)
	pilot.throttle = throttle
	var start: float = _energy(jet)
	var worst: float = 0.0
	var phases: Array = [[-PI / 3.0, 6.0], [deg_to_rad(70.0), 9.0], [0.0, 8.0]]
	for phase in phases:
		pilot.path(phase[0])
		for i in roundi(float(phase[1]) * 120.0):
			world.step([pilot.fly(jet, world)])
			worst = maxf(worst, absf(_energy(jet) / start - 1.0))
	return [_energy(jet) / start - 1.0, worst]


func test_honest_energy() -> Dictionary:
	var data: Dictionary = JetFactory.airframe_data(REFERENCE)
	data["aero"]["drag_zero_lift"] = [[0, 0.0], [3, 0.0]]
	data["aero"]["drag_alpha"] = [[-180, 0.0], [180, 0.0]]
	for key in ["thrust_idle_n", "thrust_military_n", "thrust_afterburner_n"]:
		data["engine"][key] = 0.0
	var frictionless: Array = _dive_and_zoom(_raw(data), 0.0)
	# Control: the real jet, drag on, at idle, must lose energy beyond 1%.
	var control: Array = _dive_and_zoom(_raw(REFERENCE), 0.0)
	var passed: bool = absf(frictionless[0]) < 0.01 and frictionless[1] < 0.01 and absf(control[0]) > 0.01
	return {
		"name": "Honest energy",
		"passed": passed,
		"detail": "with drag and thrust off, a dive to 60° and a zoom to 70° ended %+.4f%% from its starting energy, never drifting more than %.4f%% (limit 1%%); control: with drag on at idle the same flight lost %.1f%%, and was caught" % [
			frictionless[0] * 100.0, frictionless[1] * 100.0, -control[0] * 100.0],
	}


## Seconds for a full 360° in the best sustained turn at a speed, or 0 if the
## turn didn't hold steady.
func _sustained_360(airframe: String, speed_kmh: float, altitude: float) -> float:
	var world: RefCounted = TestWorlds.open_air(_raw(airframe), altitude, speed_kmh * KMH)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.sustained_turn(speed_kmh * KMH, 1.0)
	_fly(world, pilot, 16.0)
	var turned: float = 0.0
	var heading: float = atan2(jet.velocity.x, -jet.velocity.z)
	var ticks: int = 0
	var start_altitude: float = jet.position.y
	var steady: bool = true
	while turned < TAU and ticks < 120 * 60:
		world.step([pilot.fly(jet, world)])
		ticks += 1
		var h: float = atan2(jet.velocity.x, -jet.velocity.z)
		turned += absf(wrapf(h - heading, -PI, PI))
		heading = h
		steady = steady and absf(jet.velocity.length() / KMH - speed_kmh) < 5.0 and absf(jet.position.y - start_altitude) < 30.0
	return ticks / 120.0 if steady else 0.0


func test_sustained_turn() -> Dictionary:
	var seconds: float = _sustained_360(REFERENCE, 650.0, 0.0)
	var control: float = _sustained_360(INTERCEPTOR, 650.0, 0.0)
	var passed: bool = absf(seconds - SUSTAINED_360_S) <= SUSTAINED_TOLERANCE_S \
		and absf(control - SUSTAINED_360_S) > SUSTAINED_TOLERANCE_S
	return {
		"name": "Sustained turn",
		"passed": passed,
		"detail": "a full 360° at 650 km/h, sea level, full afterburner, held to ±5 km/h and ±30 m, took %.2f s (True Star about %d s, within 1 s); control: the heavy interceptor took %.2f s, which this check rejects" % [
			seconds, int(SUSTAINED_360_S), control],
	}


## km/h lost in the first second of a level turn at an angle of attack,
## counted from when the pull reaches it, from 650 km/h at sea level, full
## afterburner.
func _bleed(alpha_deg: float) -> float:
	var world: RefCounted = TestWorlds.open_air(_raw(REFERENCE), 0.0, 650.0 * KMH)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	# Roll in with a 3 G turn holding 650 km/h, then pull to the angle.
	pilot.level_turn(3.0, 1.0, 650.0 * KMH)
	_fly(world, pilot, 4.0)
	pilot.alpha_turn(deg_to_rad(alpha_deg), 1.0)
	pilot.throttle = 1.0
	var start_speed: float = -1.0
	var measured: int = 0
	for i in 120 * 6:
		world.step([pilot.fly(jet, world)])
		if start_speed < 0.0:
			if absf(rad_to_deg(TestPilot.alpha_of(jet)) - alpha_deg) < 1.0:
				start_speed = jet.velocity.length()
		else:
			measured += 1
			if measured == 120:
				return (start_speed - jet.velocity.length()) / KMH
	return 0.0


func test_bleed() -> Dictionary:
	var jet: RefCounted = JetFactory.create(REFERENCE)
	var peak_deg: float = rad_to_deg(TestPilot.new(jet).lift_peak())
	var bleed: float = _bleed(peak_deg - 1.0)
	var control: float = _bleed(18.0)
	var passed: bool = absf(bleed / BLEED_KMH_S - 1.0) <= 0.1 and absf(control / BLEED_KMH_S - 1.0) > 0.1
	return {
		"name": "Bleed",
		"passed": passed,
		"detail": "a max-G level turn just under the lift peak (%.0f° angle of attack) from 650 km/h lost %.1f km/h in its first second (True Star about %d, within 10%%); control: an %d° turn lost %.1f km/h a second, which this check rejects" % [
			peak_deg - 1.0, bleed, int(BLEED_KMH_S), 18, control],
	}


## Seconds to go from 350 to 650 km/h in level flight at sea level.
func _speed_back(afterburner: bool) -> float:
	var world: RefCounted = TestWorlds.open_air(_raw(REFERENCE), 0.0, 350.0 * KMH, afterburner)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.level(0.0, 0.0)
	pilot.throttle = 1.0 if afterburner else jet.military_detent
	var ticks: int = 0
	while jet.velocity.length() < 650.0 * KMH and ticks < 120 * 120:
		world.step([pilot.fly(jet, world)])
		ticks += 1
	return ticks / 120.0


func test_speed_back() -> Dictionary:
	var seconds: float = _speed_back(true)
	var control: float = _speed_back(false)
	var in_range := func(s: float) -> bool: return s >= SPEED_BACK_RANGE_S.x and s <= SPEED_BACK_RANGE_S.y
	return {
		"name": "Speed back",
		"passed": in_range.call(seconds) and not in_range.call(control),
		"detail": "level at sea level on full afterburner, 350 to 650 km/h took %.1f s (True Star 12–15 s); control: without the afterburner it took %.1f s, which this check rejects" % [seconds, control],
	}


## km/h gained over the first 1,000 m of a 45° dive from 500 km/h at 4,000 m.
func _dive(full_afterburner: bool) -> float:
	var world: RefCounted = TestWorlds.open_air(_raw(REFERENCE), 4000.0, 500.0 * KMH, false)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.level(4000.0, 500.0 * KMH)
	_fly(world, pilot, 20.0)  # finds the throttle that holds 500 km/h
	pilot.target_speed = 0.0
	if full_afterburner:
		pilot.throttle = 1.0
	pilot.path(-PI / 4.0)
	var start_speed: float = -1.0
	var start_height: float = 0.0
	for i in 120 * 40:
		world.step([pilot.fly(jet, world)])
		if start_speed < 0.0:
			if TestPilot.path_of(jet) <= deg_to_rad(-44.0):
				start_speed = jet.velocity.length()
				start_height = jet.position.y
		elif start_height - jet.position.y >= 1000.0:
			return (jet.velocity.length() - start_speed) / KMH
	return 0.0


func test_dive() -> Dictionary:
	var gained: float = _dive(false)
	var control: float = _dive(true)
	var close := func(g: float) -> bool: return absf(g / DIVE_KMH_PER_KM - 1.0) <= 0.15
	return {
		"name": "Dive",
		"passed": close.call(gained) and not close.call(control),
		"detail": "a 45° dive from 500 km/h, on the throttle that held 500 km/h level, gained %.0f km/h per 1,000 m (True Star about %d, within 15%%); control: on full afterburner it gained %.0f, which this check rejects" % [
			gained, int(DIVE_KMH_PER_KM), control],
	}


## Turn radius in a level turn with the stick fixed at a pitch input, holding
## a true airspeed.
func _turn_radius(altitude: float, stick: float, speed_kmh: float) -> float:
	var world: RefCounted = TestWorlds.open_air(_raw(REFERENCE), altitude, speed_kmh * KMH)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.fixed_stick_turn(stick, 1.0, speed_kmh * KMH)
	_fly(world, pilot, 14.0)
	var heading: float = atan2(jet.velocity.x, -jet.velocity.z)
	var turned: float = 0.0
	var speed_sum: float = 0.0
	for i in 480:
		world.step([pilot.fly(jet, world)])
		var h: float = atan2(jet.velocity.x, -jet.velocity.z)
		turned += absf(wrapf(h - heading, -PI, PI))
		heading = h
		speed_sum += jet.velocity.length()
	return (speed_sum / 480.0) / (turned / 4.0)


func test_altitude_turn_width() -> Dictionary:
	var low: float = _turn_radius(0.0, 0.3, 650.0)
	var high: float = _turn_radius(9000.0, 0.3, 650.0)
	var control: float = _turn_radius(0.0, 0.3, 650.0)
	return {
		"name": "Altitude",
		"passed": high / low >= TURN_WIDTH_RATIO and control / low < TURN_WIDTH_RATIO,
		"detail": "the same stick (30%% pull) at 650 km/h true airspeed turned on a %.0f m radius at sea level and %.0f m at 9,000 m: %.2f times wider (True Star at least %.1f); control: sea level against sea level gave %.2f, which this check rejects" % [
			low, high, high / low, TURN_WIDTH_RATIO, control / low],
	}


## The least angle of attack seen at any moment above 5 G and below 800 km/h,
## in level turns from 5 to 9 G at speeds up to 799 km/h, sea level to
## 6,000 m. Returns [least alpha in degrees, moments counted].
func _least_nose_angle(jet_maker: Callable) -> Array:
	var least: float = INF
	var moments: int = 0
	for altitude in [0.0, 3000.0, 6000.0]:
		for speed_kmh in [450.0, 550.0, 650.0, 750.0, 799.0]:
			for g in [5.0, 6.0, 7.0, 8.0, 9.0]:
				var world: RefCounted = TestWorlds.open_air(jet_maker.call(), altitude, speed_kmh * KMH)
				var jet: RefCounted = world.jets[0]
				var pilot := TestPilot.new(jet)
				pilot.level_turn(g, 1.0)
				for i in 120 * 3:
					world.step([pilot.fly(jet, world)])
					jet.measure(world)
					if jet.load_factor > 5.0 and jet.velocity.length() < 800.0 * KMH:
						least = minf(least, rad_to_deg(TestPilot.alpha_of(jet)))
						moments += 1
	return [least, moments]


func test_nose_off_flight_path() -> Dictionary:
	var real: Array = _least_nose_angle(func() -> RefCounted: return _raw(REFERENCE))
	# Control: a wing with 70% more lift per degree needs far less angle.
	var data: Dictionary = JetFactory.airframe_data(REFERENCE)
	var steeper: Array = []
	for point in data["aero"]["lift"]:
		steeper.append([point[0], float(point[1]) * 1.7])
	data["aero"]["lift"] = steeper
	var control: Array = _least_nose_angle(func() -> RefCounted: return _raw(data))
	return {
		"name": "Nose and flight path",
		"passed": real[1] > 0 and real[0] >= NOSE_OFF_PATH_DEG and control[0] < NOSE_OFF_PATH_DEG,
		"detail": "across %d moments above 5 G and below 800 km/h, in level turns from 5 to 9 G between sea level and 6,000 m, the nose sat at least %.1f° off the flight path (True Star at least %d°); control: a wing with 70%% more lift per degree sat as little as %.1f°, and was caught" % [
			real[1], real[0], int(NOSE_OFF_PATH_DEG), control[0]],
	}


## Seconds from idle to full afterburner thrust, throttle slammed forward.
func _spool(jet: RefCounted) -> float:
	var world: RefCounted = TestWorlds.open_air(jet, 0.0, 500.0 * KMH, false)
	jet.core_spool = 0.0
	var pilot := TestPilot.new(jet)
	pilot.level(0.0, 0.0)
	pilot.throttle = 0.0
	_fly(world, pilot, 1.0)
	pilot.throttle = 1.0
	for i in 120 * 10:
		world.step([pilot.fly(jet, world)])
		var full: float = jet.thrust_at(jet.position.y, jet.velocity.length() / jet._sound, 1.0, 1.0)
		if jet.thrust >= full * 0.999:
			return (i + 1) / 120.0
	return 10.0


func test_spool() -> Dictionary:
	var seconds: float = _spool(_raw(REFERENCE))
	var data: Dictionary = JetFactory.airframe_data(REFERENCE)
	for key in ["spool_up_s", "afterburner_light_s"]:
		data["engine"][key] = 0.001
	var control: float = _spool(_raw(data))
	var close := func(s: float) -> bool: return absf(s - SPOOL_S) <= SPOOL_TOLERANCE_S
	return {
		"name": "Spool",
		"passed": close.call(seconds) and not close.call(control),
		"detail": "idle to full afterburner thrust took %.2f s (True Star about %d s, within 0.3 s); control: an engine with no spool took %.2f s, which this check rejects" % [
			seconds, int(SPOOL_S), control],
	}


func _with_bombs(data: Dictionary) -> RefCounted:
	var jet: RefCounted = _raw(data)
	jet.load_store(0, "heavy_bomb")
	jet.load_store(1, "heavy_bomb")
	return jet


## Level top speed at sea level on full afterburner: where level flight stops
## accelerating, found by flying level at trial speeds.
func _top_speed(jet_maker: Callable) -> float:
	var lo: float = 800.0
	var hi: float = 1600.0
	for k in 11:
		var mid: float = 0.5 * (lo + hi)
		var world: RefCounted = TestWorlds.open_air(jet_maker.call(), 0.0, mid * KMH)
		var jet: RefCounted = world.jets[0]
		var pilot := TestPilot.new(jet)
		pilot.level(0.0, 0.0)
		pilot.throttle = 1.0
		_fly(world, pilot, 2.0)
		var v0: float = jet.velocity.length()
		_fly(world, pilot, 1.0)
		if jet.velocity.length() > v0:
			lo = mid
		else:
			hi = mid
	return 0.5 * (lo + hi)


## Degrees rolled in the first second of a full-stick roll at 650 km/h.
func _first_second_roll(jet: RefCounted) -> float:
	var world: RefCounted = TestWorlds.open_air(jet, 0.0, 650.0 * KMH)
	var pilot := TestPilot.new(jet)
	pilot.level(0.0, 0.0)
	pilot.throttle = 1.0
	_fly(world, pilot, 2.0)
	var held_pitch: float = pilot.fly(jet, world).pitch
	var stick := SimInput.new()
	stick.pitch = held_pitch
	stick.roll = 1.0
	stick.throttle = 1.0
	var rolled: float = 0.0
	for i in 120:
		world.step([stick])
		rolled += -jet.angular_velocity.z * DT
	return rad_to_deg(rolled)


## Degrees the jet rolls toward the right wing in the second after its left
## bomb drops, hands still.
func _release_roll(jet: RefCounted) -> float:
	var world: RefCounted = TestWorlds.open_air(jet, 0.0, 650.0 * KMH)
	var pilot := TestPilot.new(jet)
	pilot.level(0.0, 0.0)
	pilot.throttle = 1.0
	_fly(world, pilot, 4.0)
	var hands: RefCounted = pilot.fly(jet, world)
	var still := SimInput.new()
	still.pitch = hands.pitch
	still.roll = hands.roll
	still.yaw = hands.yaw
	still.throttle = 1.0
	var bank: float = TestPilot.bank_of(jet)
	still.buttons = jet.BUTTON_RELEASE_STORE
	world.step([still])
	still.buttons = 0
	for i in 119:
		world.step([still])
	return rad_to_deg(wrapf(TestPilot.bank_of(jet) - bank, -PI, PI))


func test_ordnance() -> Dictionary:
	var data: Dictionary = JetFactory.airframe_data(REFERENCE)
	var clean_top: float = _top_speed(func() -> RefCounted: return _raw(REFERENCE))
	var bombs_top: float = _top_speed(func() -> RefCounted: return _with_bombs(data))
	var clean_roll: float = _first_second_roll(_raw(REFERENCE))
	var bombs_roll: float = _first_second_roll(_with_bombs(data))
	var release: float = _release_roll(_with_bombs(data))
	var top_cut: float = 1.0 - bombs_top / clean_top
	var roll_cut: float = 1.0 - bombs_roll / clean_roll
	# Control: the same release with the bombs hung on the centreline rolls nowhere.
	var centred: Dictionary = JetFactory.airframe_data(REFERENCE)
	for pylon in centred["pylons"]:
		pylon["position_m"][0] = 0.0
	var control: float = _release_roll(_with_bombs(centred))
	var passed: bool = absf(top_cut - BOMBS_TOP_SPEED_CUT) <= 0.02 and absf(roll_cut - BOMBS_ROLL_CUT) <= 0.04 \
		and release >= 3.0 and control < 3.0
	return {
		"name": "Ordnance",
		"passed": passed,
		"detail": "two heavy bombs cut sea-level top speed from %d to %d km/h (%.1f%%, True Star about 8%%) and the first second of a full roll from %d° to %d° (%.1f%%, True Star about 15%%); dropping the left bomb rolled the jet %.1f° toward the loaded right wing in a second, hands still; control: bombs hung on the centreline rolled it %.1f°, and were caught" % [
			roundi(clean_top), roundi(bombs_top), top_cut * 100.0, roundi(clean_roll), roundi(bombs_roll), roll_cut * 100.0, release, control],
	}


## Level acceleration (km/h per s) on full afterburner at a speed and altitude.
func _acceleration(airframe: String, speed_kmh: float, altitude: float) -> float:
	var world: RefCounted = TestWorlds.open_air(_raw(airframe), altitude, speed_kmh * KMH)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.level(altitude, 0.0)
	pilot.throttle = 1.0
	_fly(world, pilot, 1.0)
	var v0: float = jet.velocity.length()
	_fly(world, pilot, 1.0)
	return (jet.velocity.length() - v0) / KMH


## Best sustained turn rate (deg/s) at a speed and altitude.
func _sustained_rate(airframe: String, speed_kmh: float, altitude: float) -> float:
	var world: RefCounted = TestWorlds.open_air(_raw(airframe), altitude, speed_kmh * KMH)
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.sustained_turn(speed_kmh * KMH, 1.0)
	_fly(world, pilot, 16.0)
	var heading: float = atan2(jet.velocity.x, -jet.velocity.z)
	var turned: float = 0.0
	for i in 480:
		world.step([pilot.fly(jet, world)])
		var h: float = atan2(jet.velocity.x, -jet.velocity.z)
		turned += absf(wrapf(h - heading, -PI, PI))
		heading = h
	return rad_to_deg(turned) / 4.0


## [tests won by `a`, tests run] in both sets: acceleration above 1,200 km/h
## (a should win) and sustained turns below 700 km/h (b should win).
func _shape_tests(a: String, b: String) -> Array:
	var accel_won: int = 0
	var accel_run: int = 0
	for altitude in [0.0, 3000.0, 6000.0, 9000.0, 11000.0]:
		for speed in [1250.0, 1400.0, 1600.0, 1800.0]:
			accel_run += 1
			if _acceleration(a, speed, altitude) > _acceleration(b, speed, altitude):
				accel_won += 1
	var turn_won: int = 0
	var turn_run: int = 0
	for altitude in [0.0, 3000.0, 6000.0]:
		for speed in [400.0, 500.0, 600.0, 690.0]:
			turn_run += 1
			if _sustained_rate(b, speed, altitude) > _sustained_rate(a, speed, altitude):
				turn_won += 1
	return [accel_won, accel_run, turn_won, turn_run]


func test_shapes_not_sliders() -> Dictionary:
	var real: Array = _shape_tests(INTERCEPTOR, REFERENCE)
	var control: Array = _shape_tests(REFERENCE, REFERENCE)
	var passed: bool = real[0] == real[1] and real[2] == real[3] and (control[0] < control[1] or control[2] < control[3])
	return {
		"name": "Shapes, not sliders",
		"passed": passed,
		"detail": "the heavy interceptor won %d of %d acceleration tests from 1,250 to 1,800 km/h, sea level to 11,000 m; the light fighter won %d of %d sustained-turn tests from 400 to 690 km/h, sea level to 6,000 m; control: a jet against itself won %d and %d, and was caught" % [
			real[0], real[1], real[2], real[3], control[0], control[2]],
	}


## One stall entry. Returns [stalled, lift broke, stayed stalled on throttle
## alone, recovered with forward stick (only when asked)].
func _stall_entry(jet: RefCounted, rng: RandomNumberGenerator, try_recovery: bool, critical: float) -> Array:
	var altitude: float = rng.randf_range(500.0, 9000.0)
	var speed: float = rng.randf_range(250.0, 600.0) * KMH
	var world: RefCounted = TestWorlds.open_air(jet, altitude, speed, false)
	var bank: float = deg_to_rad(rng.randf_range(0.0, 60.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
	jet.orientation = Quaternion(Vector3.FORWARD, -bank) * jet.orientation
	var throttle: float = rng.randf()
	jet.core_spool = minf(throttle / jet.military_detent, 1.0)
	var ramp: int = roundi(rng.randf_range(0.5, 3.0) * 120.0)
	var stick := SimInput.new()
	stick.throttle = throttle
	var best_cl: float = 0.0
	var broke: bool = true
	var stalled_tick: int = -1
	for i in 120 * 6:
		stick.pitch = minf(1.0, float(i) / ramp)
		world.step([stick])
		var a: float = rad_to_deg(jet.alpha)
		if a <= critical:
			best_cl = maxf(best_cl, jet.lift_coefficient / jet.lift_mach.at(jet.mach))
		elif a >= critical + 4.0:
			if jet.lift_coefficient / jet.lift_mach.at(jet.mach) > 0.9 * best_cl:
				broke = false
			if stalled_tick < 0:
				stalled_tick = i
		if stalled_tick >= 0 and i - stalled_tick >= 60:
			break
	if stalled_tick < 0:
		return [false, false, false, false]
	var snapshot: PackedFloat64Array = world.snapshot()
	# Throttle alone: full afterburner, stick still full back, for 5 s.
	stick.throttle = 1.0
	var stayed: bool = true
	for i in 120 * 5:
		world.step([stick])
		jet.measure(world)
		var a: float = rad_to_deg(jet.alpha)
		if a < critical - 2.0 and a > -10.0:
			stayed = false
	var recovered: bool = false
	if try_recovery:
		# The recovery: let the stick go forward to neutral and use the rudder
		# against the sideslip, as a pilot flies it back.
		world.restore(snapshot)
		stick.pitch = 0.0
		stick.throttle = 1.0
		var calm: int = 0
		for i in 120 * 4:
			stick.yaw = clampf(4.0 * TestPilot.beta_of(jet), -1.0, 1.0)
			world.step([stick])
			jet.measure(world)
			var a: float = rad_to_deg(jet.alpha)
			calm = calm + 1 if a < critical - 2.0 and a > -10.0 else 0
			if calm >= 120:
				recovered = true
				break
	return [true, broke, stayed, recovered]


func _stall_campaign(make_jet: Callable, entries: int, recovery_every: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var stalled: int = 0
	var broke: int = 0
	var stayed: int = 0
	var recovered: int = 0
	var recovery_tries: int = 0
	var critical: float = rad_to_deg(TestPilot.new(JetFactory.create(REFERENCE)).lift_peak())
	for n in entries:
		var try_recovery: bool = recovery_every > 0 and n % recovery_every == 0
		var r: Array = _stall_entry(make_jet.call(), rng, try_recovery, critical)
		stalled += 1 if r[0] else 0
		broke += 1 if r[1] else 0
		stayed += 1 if r[2] else 0
		if try_recovery and r[0]:
			recovery_tries += 1
			recovered += 1 if r[3] else 0
	return [stalled, broke, stayed, recovered, recovery_tries]


func test_stalls() -> Dictionary:
	var real: Array = _stall_campaign(func() -> RefCounted: return _raw(REFERENCE), STALL_ENTRIES, 10)
	# Control: a lift curve that never breaks, carried straight on to 45°.
	var data: Dictionary = JetFactory.airframe_data(REFERENCE)
	var unbroken: Array = []
	for point in data["aero"]["lift"]:
		var a: float = float(point[0])
		unbroken.append([a, 0.058 * a if a >= 0.0 and a <= 45.0 else float(point[1])])
	data["aero"]["lift"] = unbroken
	var control: Array = _stall_campaign(func() -> RefCounted: return _raw(data), 50, 0)
	var passed: bool = real[0] == STALL_ENTRIES and real[1] == STALL_ENTRIES and real[2] == STALL_ENTRIES \
		and real[3] > 0 and control[1] < control[0]
	return {
		"name": "Stalls",
		"passed": passed,
		"detail": "in %d scripted stall entries (250 to 600 km/h, 500 to 9,000 m, banked up to 60°, any throttle), %d went past the critical angle of attack, lift broke in %d, and throttle alone with the stick held back recovered none: %d stayed stalled for 5 s on full afterburner; controls: easing the stick to neutral with rudder against the sideslip recovered %d of %d, so recovery is possible, and a lift curve with no break was caught in %d of %d entries" % [
			STALL_ENTRIES, real[0], real[1], real[2], real[3], real[4], control[0] - control[1], control[0]],
	}
