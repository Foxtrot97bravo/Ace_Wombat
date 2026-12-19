## The scripted test pilot. Flies a jet through the same controls a player
## uses (stick, rudder, throttle), closing loops on what the instruments show:
## angle of attack, G, bank, climb rate and airspeed. With assists off it
## flies the surfaces itself; with assists on it asks the fly-by-wire for G
## and roll rate, as a player does.
##
## Like a real test pilot, it knows its jet's published numbers: the lift peak
## and the elevator it takes to hold an angle of attack. It never reaches into
## the sim to set anything; it only moves controls.
extends RefCounted

const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

enum Mode { LEVEL, LEVEL_TURN, SUSTAINED_TURN, ALPHA_TURN, PATH, FIXED_STICK_TURN }

var mode: int = Mode.LEVEL
var target_speed: float = 0.0  # m/s; 0 leaves the throttle alone
var throttle: float = 1.0
var target_altitude: float = 0.0
var target_g: float = 1.0
var target_alpha: float = 0.0  # rad
var target_path: float = 0.0  # rad, flight path angle
var path_bank: float = 0.0  # rad, bank held while flying a path
var turn_direction: float = 1.0  # 1 right, -1 left
var fixed_stick: float = 0.0

var inputs := SimInput.new()
var _capture_altitude: bool = false
var _alpha_trim_error: float = 0.0
var _throttle_trim: float = 0.5
var _g_correction: float = 0.0
var _lift_peak: float = 0.4  # rad
var _last_alpha: float = 0.0
var _g_smooth: float = 1.0
var _g_ramp: float = 1.0  # level turns ease into their G at G_ONSET per second
const G_ONSET: float = 3.0


func _init(jet: RefCounted) -> void:
	_last_alpha = alpha_of(jet)
	_g_smooth = jet.load_factor
	var best: float = 0.0
	for i in 400:
		var a: float = i * 0.1
		var c: float = jet.lift.at(a)
		if c > best:
			best = c
			_lift_peak = deg_to_rad(a)


func lift_peak() -> float:
	return _lift_peak


## Wings level at an altitude.
func level(altitude: float, speed: float) -> void:
	mode = Mode.LEVEL
	target_altitude = altitude
	target_speed = speed


## A level turn at a fixed G.
func level_turn(g: float, direction: float, speed: float = 0.0) -> void:
	mode = Mode.LEVEL_TURN
	_capture_altitude = true
	target_g = g
	turn_direction = direction
	target_speed = speed


## A level turn holding the speed by pulling more or less: the best sustained turn.
func sustained_turn(speed: float, direction: float) -> void:
	mode = Mode.SUSTAINED_TURN
	_capture_altitude = true
	target_speed = speed
	turn_direction = direction
	throttle = 1.0


## A level turn at a fixed angle of attack: at the lift peak, the hardest pull.
func alpha_turn(alpha_rad: float, direction: float) -> void:
	mode = Mode.ALPHA_TURN
	_capture_altitude = true
	target_alpha = alpha_rad
	turn_direction = direction
	target_speed = 0.0


## Fly a flight path angle, wings at a bank.
func path(angle: float, bank: float = 0.0) -> void:
	mode = Mode.PATH
	target_path = angle
	path_bank = bank


## A level turn with the stick held still in pitch: the bank holds it level.
func fixed_stick_turn(stick: float, direction: float, speed: float) -> void:
	mode = Mode.FIXED_STICK_TURN
	_capture_altitude = true
	fixed_stick = stick
	turn_direction = direction
	target_speed = speed


static func bank_of(jet: RefCounted) -> float:
	var up: Vector3 = jet.orientation * Vector3.UP
	var right: Vector3 = jet.orientation * Vector3.RIGHT
	return atan2(-right.y, up.y)


## Angle of attack and sideslip against the air, as the instruments read them.
static func alpha_of(jet: RefCounted) -> float:
	var air: Vector3 = jet.orientation.inverse() * (jet.velocity - jet.wind)
	return atan2(-air.y, -air.z)


static func beta_of(jet: RefCounted) -> float:
	var air: Vector3 = jet.orientation.inverse() * (jet.velocity - jet.wind)
	return asin(clampf(air.x / maxf(air.length(), 0.01), -1.0, 1.0))


static func path_of(jet: RefCounted) -> float:
	return asin(clampf(jet.velocity.y / maxf(jet.velocity.length(), 0.01), -1.0, 1.0))


## Works out this tick's controls. Call once per tick before stepping.
func fly(jet: RefCounted, world: RefCounted) -> RefCounted:
	var dt: float = SimConstants.DT
	var speed: float = jet.velocity.length()
	var climb: float = jet.velocity.y
	var g: float = jet.load_factor
	var bank: float = bank_of(jet)
	var stick_pitch: float = 0.0
	var bank_target: float = 0.0
	if _capture_altitude:
		_capture_altitude = false
		target_altitude = jet.position.y
		_g_correction = maxf(g, 1.0)
		_g_ramp = maxf(g, 1.0)
	var height_error: float = jet.position.y - target_altitude
	# The G the bank is set for: smoothed, so the wings don't chase every wobble.
	_g_smooth += (g - _g_smooth) * dt / 0.6
	g = _g_smooth

	match mode:
		Mode.LEVEL:
			var want_g: float = 1.0 + 0.004 * (target_altitude - jet.position.y) - 0.03 * climb
			stick_pitch = _hold_g(jet, clampf(want_g, -1.0, 3.0), speed, dt)
			bank_target = 0.0
		Mode.LEVEL_TURN:
			_g_ramp = move_toward(_g_ramp, target_g, G_ONSET * dt)
			stick_pitch = _hold_g(jet, _g_ramp, speed, dt)
			bank_target = turn_direction * _level_bank(g, climb, height_error)
		Mode.SUSTAINED_TURN:
			# Too fast: pull harder; too slow: ease off.
			# Drag answers G more strongly in thin, slow air, so the gains
			# scale with dynamic pressure.
			var speed_error: float = speed - target_speed
			var scale: float = clampf(jet.dynamic_pressure / 20000.0, 0.1, 2.0)
			_g_correction = clampf(_g_correction + 0.12 * scale * speed_error * dt, 1.0, 12.0)
			var want_g: float = clampf(_g_correction + 0.39 * scale * speed_error, 1.0, 12.0)
			stick_pitch = _hold_g(jet, want_g, speed, dt)
			bank_target = turn_direction * _level_bank(g, climb, height_error)
		Mode.ALPHA_TURN:
			# With assists on, full back stick is the hardest pull the computer allows.
			stick_pitch = 1.0 if jet.assists else _hold_alpha(jet, target_alpha, speed, dt)
			bank_target = turn_direction * _level_bank(g, climb, height_error)
		Mode.PATH:
			var gamma: float = path_of(jet)
			var want_g: float = cos(gamma) / maxf(cos(path_bank), 0.2) + speed / SimConstants.GRAVITY * 0.8 * (target_path - gamma)
			stick_pitch = _hold_g(jet, clampf(want_g, -2.0, 8.0), speed, dt)
			bank_target = path_bank
		Mode.FIXED_STICK_TURN:
			stick_pitch = fixed_stick
			bank_target = turn_direction * _level_bank(g, climb, height_error)

	var p: float = -jet.angular_velocity.z
	var bank_error: float = wrapf(bank_target - bank, -PI, PI)
	var stick_roll: float
	var stick_yaw: float
	if jet.assists:
		stick_roll = clampf(2.5 * bank_error / jet.fbw_roll_rate_max, -1.0, 1.0)
		stick_yaw = 0.0
	else:
		stick_roll = clampf(1.6 * bank_error - 0.25 * p, -1.0, 1.0)
		stick_yaw = clampf(4.0 * beta_of(jet), -1.0, 1.0)

	if target_speed > 0.0 and mode != Mode.SUSTAINED_TURN:
		_throttle_trim = clampf(_throttle_trim + 0.02 * (target_speed - speed) * dt, 0.0, 1.0)
		throttle = clampf(_throttle_trim + 0.05 * (target_speed - speed), 0.0, 1.0)

	inputs.pitch = clampf(stick_pitch, -1.0, 1.0)
	inputs.roll = stick_roll
	inputs.yaw = stick_yaw
	inputs.throttle = throttle
	return inputs


## Bank for a level turn at this G, nudged by the climb rate and height.
func _level_bank(g: float, climb: float, height_error: float) -> float:
	var base: float = acos(clampf(1.0 / maxf(g, 1.0001), -1.0, 1.0))
	return clampf(base + 0.015 * climb + 0.002 * height_error, 0.0, deg_to_rad(89.0))


## Pitch stick to hold a G: the angle of attack that should give it, then
## the elevator for that angle of attack, trimmed by what the G meter says.
func _hold_g(jet: RefCounted, g: float, speed: float, dt: float) -> float:
	if jet.assists:
		return (g - 1.0) / (jet.fbw_g_max - 1.0) if g >= 1.0 else (g - 1.0) / (1.0 - jet.fbw_g_min)
	var q: float = jet.dynamic_pressure
	if q < 1.0:
		return 0.0
	var needed_cl: float = g * jet.mass * SimConstants.GRAVITY / (q * jet.wing_area)
	var a: float = _alpha_for_lift(jet, needed_cl)
	_alpha_trim_error = clampf(_alpha_trim_error + 0.05 * (g - jet.load_factor) * dt, -0.15, 0.15)
	return _hold_alpha(jet, clampf(a + _alpha_trim_error, -0.3, _lift_peak - deg_to_rad(1.0)), speed, dt)


func _alpha_for_lift(jet: RefCounted, cl: float) -> float:
	var factor: float = jet.lift_mach.at(jet.mach)
	var lo: float = -15.0
	var hi: float = rad_to_deg(_lift_peak)
	for k in 30:
		var mid: float = 0.5 * (lo + hi)
		if jet.lift.at(mid) * factor < cl:
			lo = mid
		else:
			hi = mid
	return deg_to_rad(0.5 * (lo + hi))


## Pitch stick to hold an angle of attack: the elevator the pitch curve says
## trims it, plus feedback on the error and the pitch rate.
func _hold_alpha(jet: RefCounted, a: float, speed: float, dt: float) -> float:
	var a_deg: float = rad_to_deg(a)
	var rate: float = jet.angular_velocity.x
	var damping: float = jet.pitch_damping * rate * jet.chord / (2.0 * maxf(speed, 1.0))
	var trim: float = -(jet.pitch_static.at(a_deg) * jet.pitch_static_mach.at(jet.mach) + damping) / jet.pitch_per_elevator
	var now: float = alpha_of(jet)
	var alpha_rate: float = (now - _last_alpha) / dt
	_last_alpha = now
	var elevator: float = trim + 1.2 * (a - now) - 0.3 * alpha_rate
	return elevator / jet.elevator_max
