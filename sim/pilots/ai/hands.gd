## An AI pilot's hands: they turn what a maneuver asks for into stick,
## rudder and throttle, through the same controls a player has, with the
## assists on as players fly by default. They move like a person's hands:
## they lag a little behind what the pilot means to do, they shake a little,
## and they never snap to a perfect correction.
extends RefCounted

const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

## Rolling further than this, the pilot unloads while it rolls.
const ROLL_UNLOAD: float = deg_to_rad(55.0)

var inputs := SimInput.new()
var lag_s: float = 0.1
var tremor: float = 0.015
var _rng := RandomNumberGenerator.new()
var _pitch: float = 0.0
var _roll: float = 0.0
var _yaw: float = 0.0
var _throttle: float = 0.8
var _shake := Vector2.ZERO
## A pilot tracking a target takes out an error that stays: the aim it holds
## off a little to make up for it, built up and slowly let go.
var _held := Vector3.ZERO
const HOLD_GAIN: float = 1.2
const HOLD_LET_GO_S: float = 2.0


func _init(hand_lag_s: float = 0.1, hand_tremor: float = 0.015, seed_value: int = 1) -> void:
	lag_s = hand_lag_s
	tremor = hand_tremor
	_rng.seed = seed_value


## The controls for this tick: the command, flown from what the instruments
## show now. Buttons are the brain's to set.
##
## Pointing the nose works as a pilot flies it: work out which way and how
## hard the flight path has to turn, put the lift there by rolling, and pull
## the G that turns it, with what holds the jet up against gravity added in.
func fly(own: RefCounted, cmd: RefCounted) -> RefCounted:
	var dt: float = SimConstants.DT
	var g0: float = SimConstants.GRAVITY
	var body_up: Vector3 = own.orientation * Vector3.UP
	var body_right: Vector3 = own.orientation * Vector3.RIGHT
	var nose: Vector3 = own.orientation * Vector3.FORWARD
	var roll_error: float = 0.0
	var g_wanted: float = 1.0
	var yaw_wanted: float = cmd.yaw
	if cmd.use_aim:
		var aim: Vector3 = cmd.aim.normalized()
		var off: float = nose.angle_to(aim)
		var axis: Vector3 = nose.cross(aim)
		if axis.length() < 0.05 and off > 1.5:
			# Dead astern: any way round will do, so pull the way the lift
			# already points.
			axis = body_right
		var turn: Vector3 = cmd.aim_turn
		if axis.length() > 1e-9:
			turn += axis.normalized() * (cmd.pull * off)
		if cmd.precise and off < deg_to_rad(5.0) and axis.length() > 1e-9:
			_held = _held * (1.0 - dt / HOLD_LET_GO_S) + axis.normalized() * (off * dt)
			turn += _held * HOLD_GAIN
		else:
			_held = Vector3.ZERO
		var v: Vector3 = own.velocity
		var speed: float = maxf(v.length(), 30.0)
		var path: Vector3 = v / speed if v.length() > 1.0 else nose
		var across: Vector3 = turn.cross(path) * speed
		across -= path * across.dot(path)
		var lift: Vector3 = across + Vector3.UP * g0
		lift -= path * lift.dot(path)
		var needed: float = lift.length() / g0
		if needed > 1e-4:
			var lift_dir: Vector3 = lift / (needed * g0)
			roll_error = atan2(lift_dir.dot(body_right), lift_dir.dot(body_up))
		# Little lift wanted: no point rolling far for it.
		if needed < 0.6:
			roll_error *= needed / 0.6
		if absf(roll_error) < deg_to_rad(75.0):
			g_wanted = needed * cos(roll_error)
		else:
			g_wanted = clampf(body_up.y, 0.0, 1.0)
		if cmd.precise and off < deg_to_rad(3.0):
			var sideways: float = atan2(aim.dot(body_right), aim.dot(nose))
			yaw_wanted = clampf(0.8 * sideways / maxf(own.sideslip_per_pedal, 0.01), -0.5, 0.5)
	else:
		roll_error = wrapf(cmd.bank - bank_of(own.orientation), -PI, PI)
		g_wanted = cmd.g
		if absf(roll_error) > ROLL_UNLOAD:
			g_wanted = clampf(g_wanted, 0.5, maxf(body_up.y, 1.0))
	g_wanted = clampf(g_wanted, maxf(cmd.g_min, own.g_min), minf(cmd.g_max, own.g_max))
	var roll_gain: float = 4.0 if cmd.precise else 3.0
	var roll_wanted: float = clampf(roll_gain * roll_error / maxf(own.roll_rate_max, 0.1), -1.0, 1.0)
	var pitch_wanted: float = stick_for_g(own, g_wanted)
	# Human hands: they follow what the pilot means with a lag, and shake.
	var follow: float = dt / (lag_s + dt)
	_shake.x = _shake.x * 0.985 + _rng.randfn(0.0, 1.0) * tremor * 0.17
	_shake.y = _shake.y * 0.985 + _rng.randfn(0.0, 1.0) * tremor * 0.17
	_pitch += (pitch_wanted - _pitch) * follow
	_roll += (roll_wanted - _roll) * follow
	_yaw += (yaw_wanted - _yaw) * follow
	_throttle += (clampf(cmd.throttle, 0.0, 1.0) - _throttle) * minf(follow * 2.0, 1.0)
	inputs.pitch = clampf(_pitch + _shake.x, -1.0, 1.0)
	inputs.roll = clampf(_roll + _shake.y, -1.0, 1.0)
	inputs.yaw = clampf(_yaw, -1.0, 1.0)
	inputs.throttle = clampf(_throttle, 0.0, 1.0)
	return inputs


## Where the hands hold the stick side to side now, -1 to 1, without the
## shake.
func stick_roll() -> float:
	return _roll


## With the assists on, the stick asks for G: centre is 1 G, full back the
## G limit, full forward the negative limit.
static func stick_for_g(own: RefCounted, wanted: float) -> float:
	if wanted >= 1.0:
		return (wanted - 1.0) / maxf(own.g_max - 1.0, 0.1)
	return (wanted - 1.0) / maxf(1.0 - own.g_min, 0.1)


static func bank_of(orientation: Quaternion) -> float:
	var up: Vector3 = orientation * Vector3.UP
	var right: Vector3 = orientation * Vector3.RIGHT
	return atan2(-right.y, up.y)
