## Stage 12 gate: weather. Wind, turbulence and storm cells are forces in the
## flight solver; storms buffet the airframe; cloud makes low-visibility
## corridors; and nothing about the weather runs on a timer.
##
## Heat-seeker range inside storm cloud is measured below.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const WindField = preload("res://sim/air/wind_field.gd")
const WindBlindJet = preload("res://tests/controls/wind_blind_jet.gd")
const ShakenMeterJet = preload("res://tests/controls/shaken_meter_jet.gd")
const ClockGustWind = preload("res://tests/controls/clock_gust_wind.gd")
const SoakingWeatherWind = preload("res://tests/controls/soaking_weather_wind.gd")
const HazeOnlyWind = preload("res://tests/controls/haze_only_wind.gd")
const VaporBlindWorld = preload("res://tests/controls/vapor_blind_world.gd")
const SimWorld = preload("res://sim/sim_world.gd")

const STAGE: String = "Stage 12: Weather"
const TESTS: Array[String] = [
	"test_wind_is_physical",
	"test_storms_buffet",
	"test_no_timers",
	"test_cloud_hides",
	"test_vapor_range",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]
## Every weather flight is flown at the True Star's corner speed (about
## 650 km/h, a draft) at 3,000 m.
const CORNER_SPEED: float = 650.0 * KMH
const ALTITUDE: float = 3000.0
const THROTTLE: float = 0.8

## Wind test: the gate's crosswind, and the drift it should give in 10 s.
const CROSSWIND: float = 40.0 * KMH
const DRIFT_M: float = 110.0
const DRIFT_TOLERANCE: float = 0.05
const DRIFT_TICKS: int = 1200
## A jet in a steady wind flies exactly as it does in still air: its heading
## stays this close to the still-air flight's, degrees.
const HEADING_TOLERANCE_DEG: float = 0.1

## Storm test: the True Star storm buffet (about +/-0.5 G, a draft). "About"
## is within 20%. The buffet is the swing of the G meter about its average
## that holds 95% of the time inside the cloud.
const BUFFET_G: float = 0.5
const BUFFET_TOLERANCE: float = 0.2
const BUFFET_PERCENTILE: float = 0.95
## Crossings through the storm, each on its own line: every 60 degrees round,
## 1 km left of centre, through it and 1 km right.
const CROSSINGS: int = 6
const CROSSING_OFFSET_M: float = 1000.0
## Each crossing starts this far outside the storm's rough air, m.
const RUN_IN_M: float = 1000.0

## No-timers test: the same flight 37.5 s later, 90 s long. Drifting, the
## weather moves with this steady wind; the air carried along must match to
## within float rounding of positions (32-bit, about a millimetre here).
const LATER_TICKS: int = 4500
const TIMER_FLIGHT_TICKS: int = 10800
const STEADY_WIND := Vector3(8.0, 0.0, -4.0)
const SAME_AIR_M_S: float = 0.001

## Cloud test: sight through cloud is blocked below this, and clear is exactly 1.
const BLOCKED: float = 0.02


# --- Wind is physical ---

## Each airframe, assists on and off, flies 10 s hands off: once in still air
## and once in a steady 40 km/h crosswind, from the same state in the air.
## In the wind the jet is carried sideways with the air and otherwise flies
## exactly as it does in still air: its nose stays on the same heading while
## its track drifts downwind.
func test_wind_is_physical() -> Dictionary:
	var passed: bool = true
	var drift_lo: float = INF
	var drift_hi: float = -INF
	var worst_turn: float = 0.0
	for airframe in AIRFRAMES:
		for assists in [true, false]:
			var still: RefCounted = _wind_run(airframe, null, assists, Vector3.ZERO)
			var windy: RefCounted = _wind_run(airframe, null, assists, Vector3(CROSSWIND, 0.0, 0.0))
			var drift: float = windy.position.x - still.position.x
			var turn: float = _heading_gap(windy, still)
			drift_lo = minf(drift_lo, drift)
			drift_hi = maxf(drift_hi, drift)
			worst_turn = maxf(worst_turn, turn)
			passed = passed and absf(drift - DRIFT_M) <= DRIFT_M * DRIFT_TOLERANCE and turn <= HEADING_TOLERANCE_DEG
	# Control: a jet whose aerodynamics forget the wind.
	var blind_still: RefCounted = _wind_run("light_fighter", WindBlindJet, true, Vector3.ZERO)
	var blind_windy: RefCounted = _wind_run("light_fighter", WindBlindJet, true, Vector3(CROSSWIND, 0.0, 0.0))
	var blind_drift: float = blind_windy.position.x - blind_still.position.x
	var blind_turn: float = _heading_gap(blind_windy, blind_still)
	var blind_caught: bool = absf(blind_drift - DRIFT_M) > DRIFT_M * DRIFT_TOLERANCE or blind_turn > HEADING_TOLERANCE_DEG
	return {
		"name": "Wind is physical",
		"passed": passed and blind_caught,
		"detail": "in a 40 km/h crosswind, both jets with assists on and off drifted %s m sideways in 10 s hands off (gate 110 m, within 5%%), and flew as they do in still air: noses within %.4f° of the still-air heading; control: a jet whose aerodynamics forget the wind drifted %.1f m but swung %.2f° toward its track, and was %s" % [
			_span(drift_lo, drift_hi, 1), worst_turn, blind_drift, blind_turn, "caught" if blind_caught else "NOT caught"],
	}


func _wind_run(airframe: String, script: GDScript, assists: bool, wind: Vector3) -> RefCounted:
	var jet: RefCounted = _make_jet(airframe, script)
	var world: RefCounted = TestWorlds.open_air(jet, ALTITUDE, CORNER_SPEED, false)
	if wind != Vector3.ZERO:
		world.wind.configure([{"altitude": 0.0, "wind": [wind.x, wind.y, wind.z]}])
	var stick: float = _start(jet, world, Vector3(0.0, ALTITUDE, 0.0), 0.0, wind, assists)
	var input := SimInput.new()
	input.pitch = stick
	input.throttle = THROTTLE
	for t in DRIFT_TICKS:
		world.step([input])
	return jet


## The angle between two jets' headings, degrees.
static func _heading_gap(a: RefCounted, b: RefCounted) -> float:
	var fa: Vector3 = a.orientation * Vector3.FORWARD
	var fb: Vector3 = b.orientation * Vector3.FORWARD
	return absf(rad_to_deg(wrapf(atan2(fa.x, -fa.z) - atan2(fb.x, -fb.z), -PI, PI)))


# --- Storms buffet ---

## Each airframe crosses a storm cell six times at corner speed, hands off the
## pitch: with assists off the stick stays where it was trimmed, with assists
## on it stays centred and the fly-by-wire holds 1 G. The pilot only keeps the
## wings level and the speed up. The buffet is read off the G meter inside
## the cloud.
func test_storms_buffet() -> Dictionary:
	var weather: Dictionary = _storm_weather()
	var types: Dictionary = DataFiles.load_json(WindField.TYPES_FILE)
	var passed: bool = true
	var lines := PackedStringArray()
	for airframe in AIRFRAMES:
		var off: float = _buffet(airframe, null, false, weather, types)
		var on: float = _buffet(airframe, null, true, weather, types)
		passed = passed and _shows(off) and on <= 0.5 * off
		lines.append("%s ±%.2f G with assists off, ±%.2f G with them on (cut %d%%)" % [
			JetFactory.airframe_data(airframe).get("name", airframe), off, on, roundi(100.0 * (1.0 - on / off))])
	# Control 1: a storm with its gusts taken out: cloud and drafts only.
	var smooth_types: Dictionary = types.duplicate(true)
	smooth_types["storm_cell"]["turbulence_rms_m_s"] = 0.0
	var smooth_off: float = _buffet("light_fighter", null, false, weather, smooth_types)
	var smooth_caught: bool = not _shows(smooth_off)
	# Control 2: the storm faked as a shake laid over the G meter.
	var shaken_off: float = _buffet("light_fighter", ShakenMeterJet, false, weather, types)
	var shaken_on: float = _buffet("light_fighter", ShakenMeterJet, true, weather, types)
	var shaken_caught: bool = not (_shows(shaken_off) and shaken_on <= 0.5 * shaken_off)
	return {
		"name": "Storms buffet",
		"passed": passed and smooth_caught and shaken_caught,
		"detail": "crossing a storm cell at corner speed and 3,000 m: %s (gate: about ±0.5 G with assists off, within 20%%, and assists cut it at least in half); controls: a storm with no gusts buffeted ±%.2f G and was %s; a storm faked as a shake on the G meter showed ±%.2f G with assists off and ±%.2f G with them on, and was %s" % [
			"; ".join(lines), smooth_off, "caught" if smooth_caught else "NOT caught",
			shaken_off, shaken_on, "caught" if shaken_caught else "NOT caught"],
	}


static func _shows(buffet: float) -> bool:
	return absf(buffet - BUFFET_G) <= BUFFET_G * BUFFET_TOLERANCE


static func _storm_weather() -> Dictionary:
	return {"layers": [], "turbulence_seed": 3, "features": [{"type": "storm_cell", "centre_m": [0.0, 0.0]}]}


## The buffet over all six crossings: the swing of the G meter about its
## average inside the cloud that holds 95% of the time, G.
func _buffet(airframe: String, script: GDScript, assists: bool, weather: Dictionary, types: Dictionary) -> float:
	var samples := PackedFloat64Array()
	for k in CROSSINGS:
		samples.append_array(_cross(airframe, script, assists, weather, types, k * 60.0, (k % 3 - 1) * CROSSING_OFFSET_M))
	var mean: float = 0.0
	for g in samples:
		mean += g
	mean /= samples.size()
	var swings: Array = []
	for g in samples:
		swings.append(absf(g - mean))
	swings.sort()
	return swings[int(BUFFET_PERCENTILE * (swings.size() - 1))]


## One straight crossing of the storm; returns the G meter's readings inside
## the cloud.
func _cross(airframe: String, script: GDScript, assists: bool, weather: Dictionary, types: Dictionary, heading_deg: float, offset: float) -> PackedFloat64Array:
	var jet: RefCounted = _make_jet(airframe, script)
	var world: RefCounted = TestWorlds.open_air(jet, ALTITUDE, CORNER_SPEED, false)
	world.wind.configure_weather(weather, types)
	var storm: RefCounted = world.wind.features[0]
	var heading: float = deg_to_rad(heading_deg)
	var along := Vector3(sin(heading), 0.0, -cos(heading))
	var right := Vector3(cos(heading), 0.0, sin(heading))
	var out_m: float = storm.radius + storm.edge + RUN_IN_M
	var centre := Vector3(storm.centre.x, ALTITUDE, storm.centre.y)
	var stick: float = _start(jet, world, centre - along * out_m + right * offset, heading, Vector3.ZERO, assists)
	var rider := _Rider.new(stick)
	var readings := PackedFloat64Array()
	for t in int(2.0 * out_m / CORNER_SPEED / DT):
		world.step([rider.fly(jet)])
		if storm.inside_cloud(jet.position, world.tick):
			readings.append(jet.load_factor)
	return readings


## Rides out rough air: the pitch stick stays put, the wings are kept level and
## the speed held, as a pilot riding out a storm does.
class _Rider extends RefCounted:
	var stick: float
	var input := SimInput.new()
	var _throttle_trim: float = THROTTLE

	func _init(pitch_stick: float) -> void:
		stick = pitch_stick

	func fly(jet: RefCounted) -> RefCounted:
		var bank: float = TestPilot.bank_of(jet)
		var p: float = -jet.angular_velocity.z
		input.pitch = stick
		if jet.assists:
			input.roll = clampf(2.5 * -bank / jet.fbw_roll_rate_max, -1.0, 1.0)
		else:
			input.roll = clampf(1.6 * -bank - 0.25 * p, -1.0, 1.0)
		input.yaw = 0.0
		var error: float = CORNER_SPEED - jet.airspeed
		_throttle_trim = clampf(_throttle_trim + 0.02 * error * DT, 0.0, 1.0)
		input.throttle = clampf(_throttle_trim + 0.05 * error, 0.0, 1.0)
		return input


# --- No weather effect runs on a timer ---

## Through a cloud bank and into a storm cell, the light fighter flies the
## same 90 s three ways.
## 1. With the weather standing still, once from the start of the clock and
##    once 37.5 s later: the two flights must match to the last bit, so
##    nothing about the weather, or the jet's ride through it, reads a clock.
## 2. With the weather drifting on a steady wind: the air at every point the
##    jet passed must be the same as the air 37.5 s later at the point the
##    wind has carried it to, so the weather only moves with the air.
## 3. A fresh copy of the weather answers every question the jet asked of it,
##    last first: the answers must be the same, so nothing about the weather
##    remembers how long the jet has spent in it.
func test_no_timers() -> Dictionary:
	var still: Dictionary = _still_weather()
	var drifting: Dictionary = _drifting_weather()
	var first: Dictionary = _timer_flight(WindField, still, 0, Vector3.ZERO)
	var later: Dictionary = _timer_flight(WindField, still, LATER_TICKS, Vector3.ZERO)
	var identical: bool = _identical(first, later)
	var drift_flight: Dictionary = _timer_flight(WindField, drifting, 0, STEADY_WIND)
	var carried: Dictionary = _carried_gap(WindField, drifting, drift_flight)
	var misses: int = _replay_misses(WindField, drifting, drift_flight)
	var met_weather: bool = first.rough_ticks > 0 and first.cloud_ticks > 0 and drift_flight.rough_ticks > 0
	# Control 1: a storm that jolts on the clock.
	var clock_first: Dictionary = _timer_flight(ClockGustWind, still, 0, Vector3.ZERO)
	var clock_later: Dictionary = _timer_flight(ClockGustWind, still, LATER_TICKS, Vector3.ZERO)
	var clock_caught: bool = not _identical(clock_first, clock_later)
	var clock_g: float = 0.0
	for i in clock_first.g.size():
		clock_g = maxf(clock_g, absf(clock_first.g[i] - clock_later.g[i]))
	# Control 2: weather that gets rougher the longer the jet stays in it.
	var soak_flight: Dictionary = _timer_flight(SoakingWeatherWind, drifting, 0, STEADY_WIND)
	var soak_misses: int = _replay_misses(SoakingWeatherWind, drifting, soak_flight)
	var soak_caught: bool = soak_misses > 0
	var passed: bool = identical and carried.worst <= SAME_AIR_M_S and carried.sight_misses == 0 and misses == 0 \
		and met_weather and clock_caught and soak_caught
	return {
		"name": "No weather effect runs on a timer",
		"passed": passed,
		"detail": "through a cloud bank and a storm cell (%.0f s in rough air, %.0f s in cloud): with the weather standing still, the same flight 37.5 s later was %s; drifting on a steady wind, the air at all %d points the jet passed matched the air 37.5 s later where the wind had carried them to within %.5f m/s, with the same visibility at %d of them; a fresh copy of the weather gave all %d answers again, last first, with %d different; controls: a storm that jolts every 6 s by the clock changed the later flight by up to %.2f G and was %s; weather that gets rougher the longer you stay in it answered %d of %d differently and was %s" % [
			first.rough_ticks * DT, first.cloud_ticks * DT, "identical to the last bit" if identical else "DIFFERENT",
			carried.points, carried.worst, carried.points - carried.sight_misses, 2 * drift_flight.felt.size(), misses,
			clock_g, "caught" if clock_caught else "NOT caught",
			soak_misses, 2 * soak_flight.felt.size(), "caught" if soak_caught else "NOT caught"],
	}


## The same bank and storm with no wind: nothing drifts.
static func _still_weather() -> Dictionary:
	var weather: Dictionary = _drifting_weather()
	weather["layers"] = []
	return weather


## A steady wind at every height, a cloud bank lying east to west across the
## jet's path at 3,000 m, and a storm cell beyond it: both drift with the wind.
static func _drifting_weather() -> Dictionary:
	return {
		"layers": [{"altitude": 0.0, "wind": [STEADY_WIND.x, STEADY_WIND.y, STEADY_WIND.z]}],
		"turbulence_seed": 11,
		"features": [
			{"type": "cloud_bank", "name": "bank", "centre_m": [0.0, ALTITUDE, 9000.0], "size_m": [3000.0, 800.0, 16000.0], "heading_deg": 90.0},
			{"type": "storm_cell", "name": "storm", "centre_m": [0.0, 0.0]},
		],
	}


## Flies the light fighter north from 14 km south of the storm, assists on,
## riding out the weather; the clock starts at `start_tick`, and the jet
## starts as far downwind as the wind has carried the air by then.
func _timer_flight(wind_script: GDScript, weather: Dictionary, start_tick: int, wind: Vector3) -> Dictionary:
	var jet: RefCounted = _make_jet("light_fighter", null)
	var world: RefCounted = TestWorlds.open_air(jet, ALTITUDE, CORNER_SPEED, false)
	world.wind = wind_script.new()
	world.wind.configure_weather(weather)
	world.tick = start_tick
	var carried: Vector3 = wind * (start_tick * DT)
	var stick: float = _start(jet, world, Vector3(0.0, ALTITUDE, 14000.0) + carried, 0.0, wind, true)
	var rider := _Rider.new(stick)
	var g := PackedFloat64Array()
	var sight := PackedFloat64Array()
	var felt := PackedVector3Array()
	var asked_at := PackedVector3Array()
	var asked_tick := PackedInt64Array()
	var seen_at := PackedVector3Array()
	var rough_ticks: int = 0
	var cloud_ticks: int = 0
	for t in TIMER_FLIGHT_TICKS:
		asked_at.append(jet.position)
		asked_tick.append(world.tick)
		world.step([rider.fly(jet)])
		felt.append(jet.wind)
		g.append(jet.load_factor)
		seen_at.append(jet.position)
		var seen: float = world.wind.visibility_at(jet.position, world.tick)
		sight.append(seen)
		if jet.turbulence > 0.0:
			rough_ticks += 1
		if seen < world.wind.clear_visibility:
			cloud_ticks += 1
	return {
		"g": g, "sight": sight, "felt": felt, "asked_at": asked_at, "asked_tick": asked_tick, "seen_at": seen_at,
		"rough_ticks": rough_ticks, "cloud_ticks": cloud_ticks,
		"end": jet.position,
	}


## True when two flights match to the last bit: every G reading, every
## visibility and where they ended.
static func _identical(a: Dictionary, b: Dictionary) -> bool:
	return a.g == b.g and a.sight == b.sight and a.end == b.end


## For every point a flight asked about the air: the air there against the
## air 37.5 s later where the steady wind has carried that point. Returns the
## worst difference (m/s), how many points, and at how many the visibility
## differed.
static func _carried_gap(wind_script: GDScript, weather: Dictionary, flight: Dictionary) -> Dictionary:
	var wind: RefCounted = wind_script.new()
	wind.configure_weather(weather)
	var shift: Vector3 = STEADY_WIND * (LATER_TICKS * DT)
	var worst: float = 0.0
	var sight_misses: int = 0
	for i in flight.felt.size():
		var at: Vector3 = flight.asked_at[i]
		var tick: int = flight.asked_tick[i]
		worst = maxf(worst, wind.wind_at(at, tick).distance_to(wind.wind_at(at + shift, tick + LATER_TICKS)))
		if wind.visibility_at(at, tick) != wind.visibility_at(at + shift, tick + LATER_TICKS):
			sight_misses += 1
	return {"worst": worst, "points": flight.felt.size(), "sight_misses": sight_misses}


## Asks a fresh copy of the weather every question the flight asked, last
## first; returns how many answers came back different.
static func _replay_misses(wind_script: GDScript, weather: Dictionary, flight: Dictionary) -> int:
	var fresh: RefCounted = wind_script.new()
	fresh.configure_weather(weather)
	var misses: int = 0
	for i in range(flight.felt.size() - 1, -1, -1):
		if fresh.wind_at(flight.asked_at[i], flight.asked_tick[i]) != flight.felt[i]:
			misses += 1
		if fresh.visibility_at(flight.seen_at[i], flight.asked_tick[i] + 1) != flight.sight[i]:
			misses += 1
	return misses


# --- Cloud hides ---

## The low-visibility corridors: sight lines through the cloud bank and the
## storm cell are blocked, lines over them are clear, and inside cloud sight
## fades with distance as the cloud's visibility says. A minute later, after
## both have drifted on the wind, they still hide what's behind them.
func test_cloud_hides() -> Dictionary:
	var weather: Dictionary = _drifting_weather()
	var real: Dictionary = _sight_checks(WindField, weather)
	var haze: Dictionary = _sight_checks(HazeOnlyWind, weather)
	return {
		"name": "Cloud hides jets",
		"passed": real.failed == 0 and haze.failed > 0,
		"detail": "%d of %d sight checks right: through 3 km of cloud bank %.1f%% of a sight line gets through, over its top %.0f%%; inside it, %s; through the storm cell %.1f%%, over its top %.0f%%; still blocked after drifting a minute; visibility %.0f m in the bank, %.0f m in the storm, %.0f m outside; control: plain distance fog got %d checks wrong and was %s" % [
			real.total - real.failed, real.total, 100.0 * real.through_bank, 100.0 * real.over_bank, real.inside,
			100.0 * real.through_storm, 100.0 * real.over_storm, real.vis_bank, real.vis_storm, real.vis_clear,
			haze.failed, "caught" if haze.failed > 0 else "NOT caught"],
	}


static func _sight_checks(wind_script: GDScript, weather: Dictionary) -> Dictionary:
	var wind: RefCounted = wind_script.new()
	wind.configure_weather(weather)
	var bank: RefCounted = wind.features[0]
	var storm: RefCounted = wind.features[1]
	var result: Dictionary = {"failed": 0, "total": 0}
	var c: Vector3 = bank.centre
	# Across the bank's 3 km width, at its middle height, and 600 m over its top.
	var south := Vector3(c.x, c.y, c.z + 2500.0)
	var north := Vector3(c.x, c.y, c.z - 2500.0)
	var lift := Vector3(0.0, bank.half.y + 600.0, 0.0)
	result.through_bank = wind.sight(south, north, 0)
	result.over_bank = wind.sight(south + lift, north + lift, 0)
	_check(result, result.through_bank < BLOCKED)
	_check(result, result.over_bank == 1.0)
	# Inside the bank, along its length: sight fades as e^(-3.912 d / visibility).
	var parts := PackedStringArray()
	for d in [50.0, 100.0, 250.0, 500.0]:
		var seen: float = wind.sight(c, c + Vector3(d, 0.0, 0.0), 0)
		var expected: float = exp(-3.912 * d / bank.visibility)
		_check(result, absf(seen - expected) < 1e-6)
		parts.append("%.0f m %.0f%%" % [d, 100.0 * seen])
	result.inside = ", ".join(parts)
	# Through the storm at 3,000 m, and over its top.
	var s: Vector2 = storm.centre
	var west := Vector3(s.x - storm.radius - 1000.0, ALTITUDE, s.y)
	var east := Vector3(s.x + storm.radius + 1000.0, ALTITUDE, s.y)
	var high := Vector3(0.0, storm.top + 1000.0 - ALTITUDE, 0.0)
	result.through_storm = wind.sight(west, east, 0)
	result.over_storm = wind.sight(west + high, east + high, 0)
	_check(result, result.through_storm < BLOCKED)
	_check(result, result.over_storm == 1.0)
	# A minute later both have drifted: lines through where they are now.
	var later: int = 7200
	var drifted: Vector3 = bank.centre_at(later)
	_check(result, wind.sight(Vector3(drifted.x, drifted.y, drifted.z + 2500.0), Vector3(drifted.x, drifted.y, drifted.z - 2500.0), later) < BLOCKED)
	var sd: Vector2 = storm.centre_at(later)
	_check(result, wind.sight(Vector3(sd.x - storm.radius - 1000.0, ALTITUDE, sd.y), Vector3(sd.x + storm.radius + 1000.0, ALTITUDE, sd.y), later) < BLOCKED)
	# Visibility inside each, and outside both.
	result.vis_bank = wind.visibility_at(c, 0)
	result.vis_storm = wind.visibility_at(Vector3(s.x, ALTITUDE, s.y), 0)
	result.vis_clear = wind.visibility_at(Vector3(30000.0, ALTITUDE, 30000.0), 0)
	_check(result, result.vis_bank == bank.visibility)
	_check(result, result.vis_storm == storm.visibility)
	_check(result, result.vis_clear == wind.clear_visibility)
	return result


static func _check(result: Dictionary, ok: bool) -> void:
	result.total += 1
	if not ok:
		result.failed += 1


# --- Shared ---

static func _make_jet(airframe: String, script: GDScript) -> RefCounted:
	if script == null:
		return JetFactory.create(airframe)
	var jet: RefCounted = script.new()
	jet.configure(JetFactory.airframe_data(airframe), DataFiles.load_json(JetFactory.STORES_FILE))
	return jet


## Puts a jet level at a point with its nose on a compass heading, moving
## through the air at corner speed (so over the ground at that plus the wind),
## trimmed: the elevator holds its angle of attack. Returns the pitch stick
## that holds that trim (centred with assists on).
static func _start(jet: RefCounted, world: RefCounted, at: Vector3, heading: float, wind: Vector3, assists: bool) -> float:
	var level: Quaternion = jet.orientation  # nose north, up by the trim angle of attack
	var along := Vector3(sin(heading), 0.0, -cos(heading))
	jet.place(at, along * CORNER_SPEED + wind, Quaternion(Vector3.UP, -heading) * level)
	jet.assists = assists
	jet.core_spool = 1.0
	jet.measure(world)
	var a_deg: float = rad_to_deg(jet.alpha)
	var trim: float = -(jet.pitch_static.at(a_deg) * jet.pitch_static_mach.at(jet.mach)) / jet.pitch_per_elevator
	if assists:
		return 0.0
	jet.elevator = trim
	return trim / jet.elevator_max


static func _span(lo: float, hi: float, places: int) -> String:
	var fmt: String = "%." + str(places) + "f"
	var a: String = fmt % lo
	var b: String = fmt % hi
	return a if a == b else "%s to %s" % [a, b]


# --- Heat-seeker range inside storm cloud ---

## Clear air: a heat-seeker locks a jet at 8 km.
## A storm on that line cuts the lock to about 4 km (45–55%). A full cell is
## opaque, so this one is a narrow tower: enough cloud to halve the reach.
## Control (vapor_blind_world) ignores cloud and locks at 8 km inside the storm.
func test_vapor_range() -> Dictionary:
	var clear: float = _lock_range(null, false)
	var storm: float = _lock_range(null, true)
	var control: float = _lock_range(VaporBlindWorld, true)
	var storm_ratio: float = storm / clear if clear > 0.0 else 0.0
	var ok: bool = clear >= 7500.0 and storm_ratio >= 0.45 and storm_ratio <= 0.55 and control >= 7500.0
	return {
		"name": "Heat-seeker range inside storm cloud",
		"passed": ok,
		"detail": "clear air locks at %.1f km; the storm locks at %.1f km (%.0f%%); control locks at %.1f km inside the storm and was %s" % [
			clear / 1000.0, storm / 1000.0, 100.0 * storm_ratio, control / 1000.0,
			"caught" if control >= 7500.0 else "NOT caught"],
	}


## Returns the farthest range (m) at which a heat-seeker still acquires the target.
## storm=true places a narrow storm on the line between them.
static func _lock_range(world_script: GDScript, storm: bool) -> float:
	var world: RefCounted = world_script.new() if world_script != null else SimWorld.new()
	world.terrain.make_flat(0.0)
	if storm:
		# 18 m radius at the target end of every shot. The chord is about 36 m
		# of storm cloud, which cuts a 12 km heat-seeker to just under 5 km:
		# 4 km still locks, 6 km does not.
		var weather: Dictionary = {
			"layers": [],
			"features": [{
				"type": "storm_cell",
				"name": "seeker storm",
				"centre_m": [7500.0, 0.0],
				"radius_m": 18.0,
				"base_m": 2000.0,
				"top_m": 5000.0,
				"drift_m_s": [0.0, 0.0, 0.0],
			}],
		}
		world.wind.configure_weather(weather)
	var target: RefCounted = _make_jet("light_fighter", null)
	target.place(Vector3(8000.0, 3000.0, 0.0), Vector3.ZERO, Quaternion.IDENTITY)
	target.core_spool = 1.0
	target.afterburner = 1.0
	world.add_jet(target)
	var type_index: int = world.missile_type_index("light_fighter_base")
	var best: float = 0.0
	for range_m in [2000.0, 4000.0, 6000.0, 8000.0]:
		world.missiles.clear()
		var missile: RefCounted = world.launch_missile(type_index, -1, Vector3(8000.0 - range_m, 3000.0, 0.0), Vector3(200.0, 0.0, 0.0), Vector3.RIGHT)
		missile.target = -1
		missile.lock_lost = false
		world.step([])
		if missile.target >= 0:
			best = range_m
	return best
