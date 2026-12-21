## An AI pilot's maneuver library: real fighter maneuvers, each turned into
## a FlightCommand for the hands from where the pilot is and where it
## believes the other jet is. Lead, pure and lag pursuit; gun tracking; high
## and low yo-yos; break turns, jinks and scissors; extensions and climbs;
## notching and cranking; and the moves of a flight: formation, cover,
## bracketing, patrols, searches and the trip home. Recovering from a dive at
## the ground is here too.
extends RefCounted

const FlightCommand = preload("res://sim/pilots/ai/flight_command.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

enum Move {
	PURSUIT_LEAD, PURSUIT_PURE, PURSUIT_LAG, GUN_TRACK, HIGH_YO_YO, LOW_YO_YO,
	BREAK, JINK, SCISSORS, EXTEND, CLIMB, NOTCH, CRANK,
	SEARCH, FORMATION, COVER, BRACKET, PATROL, RTB, FLY_TO, RECOVER,
}
const NAMES: Array[String] = [
	"lead pursuit", "pure pursuit", "lag pursuit", "gun tracking", "high yo-yo", "low yo-yo",
	"break turn", "jink", "scissors", "extension", "climb", "notch", "crank",
	"search", "formation", "cover", "bracket", "patrol", "heading home", "flying to a point", "recovering",
]

## A speed that keeps a fighter's turn alive, m/s: below it, an energy
## fighter rebuilds before it fights on.
const FIGHT_SPEED: float = 190.0
## Slower than this, a fighter always has the power up.
const MIN_FIGHT_SPEED: float = 130.0
## An attacker never throttles back below this to sit behind a slow jet: it
## keeps the speed that out-turns it.
const KEEP_SPEED: float = 180.0
const CRUISE_SPEED: float = 230.0

var move: int = Move.PATROL
var ticks_in: int = 0
## An energy fighter's corner speed, as it reads it off its jet; below 0 the
## pilot doesn't fly by it.
var corner: float = -1.0
var _rng := RandomNumberGenerator.new()
var _jink_left: int = 0
var _jink_side: float = 1.0
var _jink_angle: float = 2.0
var _jink_g: float = 6.0


func _init(seed_value: int = 1) -> void:
	_rng.seed = seed_value


## Switches to a move, starting it afresh if it's a new one.
func start(new_move: int) -> void:
	if new_move != move:
		move = new_move
		ticks_in = 0
		_jink_left = 0


func tick() -> void:
	ticks_in += 1


# --- Pursuit and guns ---

## Chase a target: lead points the nose ahead of it, pure at it, lag behind
## it. The throttle holds a closing speed that falls as the range does.
func pursuit(own: RefCounted, at: Vector3, moving: Vector3, turning: Vector3, mode: int, g_max: float) -> RefCounted:
	var cmd: RefCounted = FlightCommand.new()
	var rel: Vector3 = at - own.position
	var r: float = rel.length()
	var speed: float = maxf(own.velocity.length(), 100.0)
	var point: Vector3 = at
	match mode:
		Move.PURSUIT_LEAD:
			var t: float = clampf(r / speed, 0.0, 2.0) * 0.6
			point = at + moving * t + turning * (0.5 * t * t)
		Move.PURSUIT_LAG:
			# A point behind it, so the turn comes round onto its tail.
			var back: Vector3 = moving.normalized() if moving.length() > 1.0 else Vector3.ZERO
			point = at - back * clampf(r * 0.5, 250.0, 1200.0)
	cmd.aim = _toward(own.position, point)
	cmd.g_max = g_max
	var closure: float = -(moving - own.velocity).dot(rel / maxf(r, 1.0))
	cmd.throttle = energy_throttle(own, r, closure, corner) if corner > 0.0 else closing_throttle(own, r, closure, moving.length())
	return cmd


## Put the pipper on the target: point the gun line along `aim`, which turns
## at `aim_turn`, with fine corrections.
func gun_track(own: RefCounted, aim: Vector3, aim_turn: Vector3, r: float, closure: float, g_max: float, target_speed: float = -1.0) -> RefCounted:
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = aim
	cmd.aim_turn = aim_turn
	cmd.precise = true
	cmd.pull = 1.4
	cmd.g_max = g_max
	cmd.g_min = -1.5
	cmd.throttle = energy_throttle(own, r, closure, corner) if corner > 0.0 else closing_throttle(own, r, closure, target_speed)
	return cmd


## Coming in too fast on a turning target: rather than fly past it, pull
## up out of its plane, keeping the nose on a point behind it. The climb
## trades the extra speed for height and tightens the turn over the top;
## the nose comes back down behind it once the closure is gone.
func high_yo_yo(own: RefCounted, at: Vector3, moving: Vector3, g_max: float) -> RefCounted:
	var rel: Vector3 = at - own.position
	var r: float = rel.length()
	var speed: float = own.velocity.length()
	var path: Vector3 = own.velocity / maxf(speed, 1.0)
	var up: Vector3 = Vector3.UP - path * path.dot(Vector3.UP)
	up = up.normalized() if up.length() > 0.1 else own.orientation * Vector3.UP
	var back: Vector3 = moving.normalized() if moving.length() > 1.0 else path
	var lag_point: Vector3 = at - back * clampf(r * 0.6, 150.0, 600.0)
	var to_lag: Vector3 = _toward(own.position, lag_point)
	var lift: float = deg_to_rad(30.0)
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = (to_lag * cos(lift) + up * sin(lift)).normalized()
	cmd.g_max = minf(g_max, maxf(own.g_available * 0.65, 3.0))
	var fast: float = (corner + 20.0) if corner > 0.0 else FIGHT_SPEED + 30.0
	cmd.throttle = 0.3 if speed > fast else 1.0
	return cmd


## Lagging behind a turning target: drop the nose inside its turn to cut
## across and gain speed, then pull up into it.
func low_yo_yo(own: RefCounted, at: Vector3, moving: Vector3, turning: Vector3, g_max: float) -> RefCounted:
	var r: float = own.position.distance_to(at)
	var t: float = clampf(r / maxf(own.velocity.length(), 100.0), 0.0, 2.0) * 0.7
	var point: Vector3 = at + moving * t + turning * (0.5 * t * t) - Vector3.UP * (0.3 * r)
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = _toward(own.position, point)
	cmd.g_max = g_max
	cmd.throttle = 1.0
	return cmd


# --- Defence ---

## Break turn: the lift onto the threat, as hard as the jet will pull.
func break_turn(own: RefCounted, threat: Vector3, g_max: float) -> RefCounted:
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = _toward(own.position, threat)
	cmd.pull = 3.0
	cmd.g_max = g_max
	cmd.throttle = 1.0
	return cmd


## Jinks: under a gun, hard pulls that change plane every second or so, so
## the gun can't settle.
func jink(own: RefCounted, threat: Vector3, g_max: float) -> RefCounted:
	var path: Vector3 = own.velocity.normalized() if own.velocity.length() > 1.0 else own.orientation * Vector3.FORWARD
	if _jink_left <= 0:
		_jink_left = _rng.randi_range(144, 240)
		_jink_side = -_jink_side
		_jink_angle = _rng.randf_range(0.6, 1.3)
		_jink_g = _rng.randf_range(maxf(g_max - 2.5, 4.0), g_max)
	_jink_left -= 1
	var to_threat: Vector3 = _toward(own.position, threat)
	var across: Vector3 = to_threat - path * path.dot(to_threat)
	if across.length() < 1e-3:
		across = own.orientation * Vector3.UP
	across = across.normalized().rotated(path, _jink_side * _jink_angle)
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = (path + across * 0.6).normalized()
	cmd.pull = 3.0
	cmd.g_max = _jink_g
	cmd.throttle = 1.0
	return cmd


## Scissors: slow and close, turn into the attacker every time it crosses,
## throttle back, and make it fly out in front.
func scissors(own: RefCounted, threat: Vector3, g_max: float) -> RefCounted:
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = _toward(own.position, threat)
	cmd.pull = 3.0
	cmd.g_max = g_max
	cmd.throttle = 0.2
	return cmd


## Extend: unload, full power, run away from `away_from` to rebuild speed.
## Low, it stays low; with height to spare, it dives a little for speed.
func extend(own: RefCounted, away_from: Vector3, floor_agl: float) -> RefCounted:
	var away: Vector3 = own.position - away_from
	away.y = 0.0
	if away.length() < 1.0:
		away = own.velocity
		away.y = 0.0
	away = away.normalized()
	var path: float = -0.09 if own.agl > floor_agl + 1500.0 else 0.03
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = (away + Vector3.UP * path).normalized()
	cmd.g_max = 3.0
	cmd.throttle = 1.0
	return cmd


## Climb on the heading flown, steeper with speed to spare.
func climb(own: RefCounted) -> RefCounted:
	var ahead: Vector3 = own.velocity
	ahead.y = 0.0
	if ahead.length() < 1.0:
		ahead = own.orientation * Vector3.FORWARD
		ahead.y = 0.0
	ahead = ahead.normalized()
	var angle: float = 0.42 if own.velocity.length() > 220.0 else 0.17
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = (ahead * cos(angle) + Vector3.UP * sin(angle)).normalized()
	cmd.g_max = 4.0
	cmd.throttle = 1.0
	return cmd


## Notch: put the threat square off a wing, down low with the ground
## behind, so a radar looking down at the jet sees it crossing the clutter.
func notch(own: RefCounted, threat: Vector3, floor_agl: float) -> RefCounted:
	var heading: Vector3 = _beam(own, threat, PI * 0.5)
	var path: float = -0.17 if own.agl > floor_agl + 300.0 else 0.0
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = (heading + Vector3.UP * path).normalized()
	cmd.g_max = 6.0
	cmd.throttle = 1.0
	return cmd


## Crank: turn the target out toward the edge of the radar's cone, keeping
## it on the screen while closing more slowly.
func crank(own: RefCounted, target: Vector3) -> RefCounted:
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = _beam(own, target, deg_to_rad(50.0))
	cmd.g_max = 4.0
	cmd.throttle = 0.9
	return cmd


# --- Getting about ---

## Fly toward a point at an altitude and a speed.
func fly_to(own: RefCounted, point: Vector3, altitude: float, speed: float) -> RefCounted:
	var to: Vector3 = point - own.position
	to.y = 0.0
	if to.length() < 1.0:
		to = own.velocity
		to.y = 0.0
	var path: float = clampf((altitude - own.position.y) * 0.004, -0.35, 0.35)
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = (to.normalized() * cos(path) + Vector3.UP * sin(path)).normalized()
	cmd.g_max = 4.0
	cmd.throttle = speed_throttle(own, speed)
	return cmd


## Fly a slot on a lead: `slot` is in the lead's axes (x right, y up, z
## back), held by aiming a little ahead of it and matching speed.
func formation(own: RefCounted, lead_at: Vector3, lead_moving: Vector3, slot: Vector3) -> RefCounted:
	var speed: float = lead_moving.length()
	var ahead: Vector3 = lead_moving / maxf(speed, 1.0)
	var flat := Vector3(ahead.x, 0.0, ahead.z)
	if flat.length() < 0.1:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var right: Vector3 = flat.cross(Vector3.UP).normalized()
	var spot: Vector3 = lead_at + right * slot.x + Vector3.UP * slot.y - flat * slot.z
	var gap: Vector3 = spot - own.position
	var along: float = gap.dot(ahead)
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = _toward(own.position, spot + lead_moving * 2.5)
	cmd.g_max = 5.0
	cmd.throttle = speed_throttle(own, speed + clampf(along * 0.12, -60.0, 80.0))
	return cmd


## Orbit a point at an altitude.
func patrol(own: RefCounted, centre: Vector3, radius: float, altitude: float) -> RefCounted:
	var out: Vector3 = own.position - centre
	out.y = 0.0
	if out.length() < 1.0:
		out = Vector3.RIGHT
	var d: float = out.length()
	out = out / d
	var round: Vector3 = Vector3.UP.cross(out)
	var heading: Vector3 = (round - out * clampf((d - radius) / radius, -1.0, 1.0)).normalized()
	var path: float = clampf((altitude - own.position.y) * 0.004, -0.3, 0.3)
	var cmd: RefCounted = FlightCommand.new()
	cmd.aim = (heading * cos(path) + Vector3.UP * sin(path)).normalized()
	cmd.g_max = 3.0
	cmd.throttle = speed_throttle(own, CRUISE_SPEED)
	return cmd


## Pull out of a dive at the ground: wings level, the hardest pull the jet
## allows, full power.
func recover(own: RefCounted) -> RefCounted:
	var cmd: RefCounted = FlightCommand.new()
	cmd.use_aim = false
	cmd.bank = 0.0
	cmd.g = own.g_max
	cmd.g_max = own.g_max
	cmd.g_min = 0.0
	cmd.throttle = 1.0
	return cmd


# --- Throttle ---

## The throttle that closes on a target at a speed suited to the range:
## fast from afar, a gentle overtake at gun range.
static func closing_throttle(own: RefCounted, r: float, closure: float, target_speed: float = -1.0) -> float:
	if r > 2500.0:
		return 1.0
	var wanted: float = clampf((r - 400.0) * 0.08, -10.0, 150.0)
	var t: float = 1.0 if closure <= wanted else 0.9 - 0.02 * (closure - wanted)
	var speed: float = own.velocity.length()
	if target_speed > 0.0 and r < 2000.0:
		# Close behind a slower jet, match its speed with a little overtake,
		# or the turn carries the attacker wide of it.
		var match_speed: float = maxf(target_speed + clampf((r - 500.0) / 10.0, 10.0, 60.0), KEEP_SPEED)
		t = minf(t, clampf(0.75 + 0.02 * (match_speed - speed), 0.05, 1.0))
	if speed < MIN_FIGHT_SPEED:
		t = maxf(t, 0.95)
	return clampf(t, 0.05, 1.0)


## An energy fighter's throttle behind a target: it holds its corner speed,
## where its jet turns fastest, with full power under it; it eases off only
## when it's closing too fast at short range, and lets geometry do the rest.
static func energy_throttle(own: RefCounted, r: float, closure: float, corner_speed: float) -> float:
	var speed: float = own.velocity.length()
	if r > 2500.0:
		return 1.0
	var t: float = 1.0 if speed < corner_speed - 15.0 else speed_throttle(own, corner_speed)
	var wanted: float = clampf((r - 500.0) * 0.15, -20.0, 100.0)
	var excess: float = closure - wanted
	if excess < -10.0 and own.g < 3.0:
		# Not closing as it wants while flying near straight: the target is
		# running, not turning, so speed past the corner costs nothing. Power
		# up and run it down.
		t = 1.0
	if excess > 20.0 and r < 1200.0 and speed > corner_speed - 25.0:
		t = minf(t, clampf(0.6 - 0.02 * (excess - 20.0), 0.05, 0.6))
	return clampf(t, 0.05, 1.0)


static func speed_throttle(own: RefCounted, speed: float) -> float:
	return clampf(0.7 + 0.012 * (speed - own.velocity.length()), 0.1, 1.0)


static func _toward(from: Vector3, to: Vector3) -> Vector3:
	var d: Vector3 = to - from
	return d.normalized() if d.length() > 0.01 else Vector3.FORWARD


## The level heading that puts `point` `angle` off the nose, on whichever
## side is nearer the heading flown now.
static func _beam(own: RefCounted, point: Vector3, angle: float) -> Vector3:
	var to: Vector3 = point - own.position
	to.y = 0.0
	if to.length() < 1.0:
		to = Vector3.FORWARD
	to = to.normalized()
	var a: Vector3 = to.rotated(Vector3.UP, angle)
	var b: Vector3 = to.rotated(Vector3.UP, -angle)
	var now: Vector3 = own.velocity
	now.y = 0.0
	return a if a.dot(now) >= b.dot(now) else b
