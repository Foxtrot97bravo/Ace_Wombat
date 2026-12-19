## A target drone's pilot. It flies scripted moves (straight and level, steady
## turns, jinks, break turns, climbs and beaming) and reacts to a missile by
## beaming it and then breaking into it, all through the same SimInput a
## player uses: stick, rudder, throttle and buttons. It reads only what a
## pilot could read off the jet's instruments and the threats it's told about,
## and it never moves the jet any other way. A drone is an ordinary jet with
## this pilot at the controls, flying with the assists on as players do by
## default.
##
## The server runs drone pilots like any other input source, and the tick
## history records what they did, so replays and rewinds re-fly the recorded
## inputs.
extends RefCounted

const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

enum Move { STRAIGHT, TURN, JINK, BREAK, CLIMB, BEAM, PLAYBACK }

var move: int = Move.STRAIGHT
## STRAIGHT: the compass heading to hold, radians (0 north, east positive).
var heading: float = 0.0
## The altitude to hold in level moves, m.
var altitude: float = 3000.0
## The speed to hold with the throttle, m/s; 0 leaves the throttle where it is.
var speed: float = 0.0
var throttle: float = 0.8
## TURN: the G of a steady level turn. JINK: the G range of each jink.
var g: float = 4.0
var jink_g := Vector2(2.5, 6.0)
## TURN and BREAK: 1 turns right, -1 left.
var direction: float = 1.0
## CLIMB: the flight path angle, radians.
var climb_angle: float = deg_to_rad(30.0)
## JINK: seconds between changes, and the seed of their pattern.
var jink_period: float = 2.5
var jink_seed: int = 1
## PLAYBACK: a recording of inputs, SimInput.FIELDS per tick.
var recording := PackedFloat32Array()

## The threat this pilot has been told about: anything with a position and a
## velocity (a missile, from Stage 7). Reacts only when `reactive` is set.
var threat: Object = null
var reactive: bool = false
## Seen inside this range, the threat is reacted to after the reaction time:
## beamed, then broken into when it's this close in time.
var detect_range: float = 8000.0
var reaction_time: float = 0.6
var break_time_to_go: float = 3.0

var inputs := SimInput.new()
## What the reactive pilot is doing: the move it flies.
var flying: int = Move.STRAIGHT

var _ticks: int = 0
var _seen_at: int = -1
var _throttle_trim: float = 0.6
var _break_direction: float = 1.0
var _breaking: bool = false


## Starts a move afresh.
func start(new_move: int) -> void:
	move = new_move
	flying = new_move
	_ticks = 0
	_seen_at = -1
	_breaking = false


## This tick's controls. Call once per tick, before the world steps.
func fly(jet: RefCounted) -> RefCounted:
	var dt: float = SimConstants.DT
	_ticks += 1
	inputs.buttons = 0
	if move == Move.PLAYBACK:
		var at: int = (_ticks - 1) * SimInput.FIELDS
		if at + SimInput.FIELDS <= recording.size():
			inputs.read_from(recording, at)
		return inputs
	flying = move
	if reactive and threat != null:
		flying = _defence(jet, dt)
	var bank: float = bank_of(jet)
	var roll_target: float = 0.0
	var g_wanted: float = 1.0
	var full_pull: bool = false
	inputs.throttle = _speed_throttle(jet, dt) if speed > 0.0 else throttle
	match flying:
		Move.STRAIGHT:
			roll_target = clampf(1.5 * wrapf(heading - heading_of(jet), -PI, PI), -0.6, 0.6)
			g_wanted = _level_g(jet, roll_target)
		Move.BEAM:
			# Hold the threat square off a wing: turn with its bearing as it
			# moves, and close the rest of the error.
			var beam: float = _beam_heading(jet)
			var lead: float = atan(jet.velocity.length() * _bearing_rate(jet) / SimConstants.GRAVITY)
			roll_target = clampf(lead + 2.5 * wrapf(beam - heading_of(jet), -PI, PI), -1.3, 1.3)
			g_wanted = _level_g(jet, roll_target)
		Move.TURN:
			roll_target = direction * clampf(acos(1.0 / maxf(g, 1.0)) + 0.015 * jet.velocity.y
				+ 0.002 * (jet.position.y - altitude), 0.0, deg_to_rad(88.0))
			g_wanted = g
		Move.JINK:
			# Hard turns that reverse every period, each at its own G and a
			# little above or below level, so a gun can't settle on the drone.
			var segment: int = int(_ticks * dt / jink_period)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([jink_seed, segment])
			var side: float = 1.0 if segment % 2 == 0 else -1.0
			g_wanted = rng.randf_range(jink_g.x, jink_g.y)
			var lean: float = deg_to_rad(rng.randf_range(-12.0, 12.0))
			roll_target = side * clampf(acos(1.0 / maxf(g_wanted, 1.0)) + lean + 0.015 * jet.velocity.y
				+ 0.002 * (jet.position.y - altitude), 0.0, deg_to_rad(88.0))
		Move.BREAK:
			roll_target = direction * deg_to_rad(80.0)
			full_pull = absf(bank) > deg_to_rad(45.0)
			g_wanted = 1.0 / maxf(cos(bank), 0.3)
		Move.CLIMB:
			var path: float = path_of(jet)
			roll_target = 0.0
			g_wanted = cos(path) + jet.velocity.length() / SimConstants.GRAVITY * 0.8 * (climb_angle - path)
			inputs.throttle = 1.0
	if flying == Move.BREAK and reactive:
		roll_target = _break_direction * deg_to_rad(80.0)
	# Every bank wanted is within a right angle of level, so the roll always
	# goes through wings level, never over the top.
	var roll_error: float = roll_target - bank
	inputs.roll = clampf(2.5 * roll_error / jet.fbw_roll_rate_max, -1.0, 1.0)
	# Rolling a long way, unload, as a pilot does, so the pull doesn't fling
	# the jet up or down on the way round.
	if absf(roll_error) > deg_to_rad(25.0) and not full_pull:
		g_wanted = clampf(1.0 / maxf(cos(bank), 0.5), 0.5, maxf(g_wanted, 1.0))
	inputs.pitch = 1.0 if full_pull else clampf(_stick_for_g(jet, g_wanted), -1.0, 1.0)
	inputs.yaw = 0.0
	return inputs


## The reactive pilot: beam the threat once it's seen and reacted to, break
## into it when it's close in time; otherwise fly the scripted move.
func _defence(jet: RefCounted, dt: float) -> int:
	var chosen: int = _choose_defence(jet, dt)
	_breaking = chosen == Move.BREAK
	return chosen


func _choose_defence(jet: RefCounted, dt: float) -> int:
	var to_threat: Vector3 = threat.position - jet.position
	var distance: float = to_threat.length()
	if distance < 1.0:
		return move
	var closing: float = -(threat.velocity - jet.velocity).dot(to_threat / distance)
	if distance > detect_range or closing <= 0.0:
		return move
	if _seen_at < 0:
		_seen_at = _ticks
	if (_ticks - _seen_at) * dt < reaction_time:
		return move
	if distance / closing < break_time_to_go:
		if not _breaking:
			# Break toward the side the threat comes from, so it has to turn
			# hardest to follow. The side is chosen once, as the break starts.
			var right: Vector3 = jet.orientation * Vector3.RIGHT
			_break_direction = 1.0 if to_threat.dot(right) >= 0.0 else -1.0
		return Move.BREAK
	return Move.BEAM


## The heading that puts the threat square off a wing, on the side nearer
## the jet's own heading.
func _beam_heading(jet: RefCounted) -> float:
	if threat == null:
		return heading_of(jet)
	var to_threat: Vector3 = threat.position - jet.position
	var bearing: float = atan2(to_threat.x, -to_threat.z)
	var right: float = wrapf(bearing + PI * 0.5, -PI, PI)
	var left: float = wrapf(bearing - PI * 0.5, -PI, PI)
	var now: float = heading_of(jet)
	return right if absf(wrapf(right - now, -PI, PI)) <= absf(wrapf(left - now, -PI, PI)) else left


## How fast the threat's compass bearing swings, radians a second.
func _bearing_rate(jet: RefCounted) -> float:
	if threat == null:
		return 0.0
	var r: Vector3 = threat.position - jet.position
	var v: Vector3 = threat.velocity - jet.velocity
	var flat: float = r.x * r.x + r.z * r.z
	if flat < 1.0:
		return 0.0
	return (v.x * -r.z + v.z * r.x) / flat


## The G that holds level flight at a bank, nudged toward the altitude.
func _level_g(jet: RefCounted, bank: float) -> float:
	var climb_wanted: float = clampf(0.12 * (altitude - jet.position.y), -40.0, 40.0)
	return 1.0 / maxf(cos(bank), 0.25) + 0.04 * (climb_wanted - jet.velocity.y)


## With the assists on, the stick asks for G: centre is 1 G, full back the
## G limit, full forward the negative limit.
static func _stick_for_g(jet: RefCounted, wanted: float) -> float:
	if wanted >= 1.0:
		return (wanted - 1.0) / (jet.fbw_g_max - 1.0)
	return (wanted - 1.0) / (1.0 - jet.fbw_g_min)


func _speed_throttle(jet: RefCounted, dt: float) -> float:
	var error: float = speed - jet.velocity.length()
	_throttle_trim = clampf(_throttle_trim + 0.01 * error * dt, 0.0, 1.0)
	return clampf(_throttle_trim + 0.04 * error, 0.0, 1.0)


static func bank_of(jet: RefCounted) -> float:
	var up: Vector3 = jet.orientation * Vector3.UP
	var right: Vector3 = jet.orientation * Vector3.RIGHT
	return atan2(-right.y, up.y)


## Compass heading of the flight path: 0 north (-Z), east positive.
static func heading_of(jet: RefCounted) -> float:
	return atan2(jet.velocity.x, -jet.velocity.z)


static func path_of(jet: RefCounted) -> float:
	return asin(clampf(jet.velocity.y / maxf(jet.velocity.length(), 0.01), -1.0, 1.0))
