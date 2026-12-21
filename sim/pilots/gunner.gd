## A ground vehicle's gunner. It lays its vehicle's gun on the nearest enemy
## its crew has spotted and has in sight (sight.gd), through the same turret,
## gun and fire controls a player would use (DriveInput), and fires once the
## gun is laid. It knows only its own vehicle and its gun, and what its
## crew's sight gives it: where the enemy was seen and which way it was
## going. It never reaches the world.
##
## The gunner works out where to aim five times a second, as AI pilots
## re-check their decisions: it leads the target by its time of flight (and
## its own vehicle's motion, which every shot carries), and lifts the gun as
## its fire control says: it flies the shot out in steps, under gravity and
## its own drag (a shell's by Mach, as its bomb body flies; a round's as
## Stage 11's rounds fly), and lifts until the shot comes down on the
## target. It lays with human limits: the turret slews toward the aim no faster
## than it turns and slows as it closes, and every shell (or, firing rounds,
## every fifth of a second's laying) carries the gunner's own laying error, a
## Gaussian drawn from the shot's number, so a replay lays the same.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const GunType = preload("res://sim/bodies/gun_type.gd")

## Works out the aim this often (five times a second).
const AIM_TICKS: int = 24
## The turret and gun close on the aim with this time constant, s, while
## also turning with it at the rate it's moving, as a gunner tracks.
const LAY_SECONDS: float = 0.3
## The fire control flies a shot out in steps this long, s, and lifts the
## gun this many times over to bring it onto the target.
const FLIGHT_STEP_S: float = 0.02
const LIFT_PASSES: int = 3
## The aim's lead is worked out this many times over (each from the last's
## time of flight).
const LEAD_PASSES: int = 3
## The shot number's salt for the laying error, so it differs from spreads.
const LAY_SALT: int = 1 << 28

var vehicle: RefCounted
var sight: RefCounted
## What the gun is for: "vehicle" (shells) or "jet" (rounds).
var hunts: String = "vehicle"
## Its shell's drag numbers (mass, drag area, drag factor by Mach) or its
## rounds' drag per m, and the muzzle velocity.
var shell: RefCounted = null
var round_drag: float = 0.0
var muzzle_speed: float = 1000.0
## The gunner's laying error, radians (one standard deviation), how near the
## aim the gun must be laid to fire, and the farthest it fires, m.
var lay_error: float = 0.0004
var tolerance: float = 0.0005
var reach: float = 3500.0
## The aim the gunner is laying for: the turret's turn and the gun's lift,
## and whether it has a target.
var aim_turret: float = 0.0
var aim_pitch: float = 0.0
var has_target: bool = false
## How fast the aim is moving, from one working-out to the next, rad/s.
var aim_turret_rate: float = 0.0
var aim_pitch_rate: float = 0.0
## Whether where it's aiming is within the gun's reach.
var in_reach: bool = false
## What it last aimed at, for the tests: the point and its time of flight.
var aimed_at := Vector3.ZERO
var flight_time: float = 0.0
var _shot: int = 0
var _salt: int = 0
## Stagger offset so gunners don't all search on the same tick.
var _offset: int = 0
## Last contact the gunner aimed at, to skip the full scan when it is still valid.
var _last_seen: Dictionary = {}


## Sets the gunner up for its vehicle and its crew's sight. `shell_type` is
## the shell's BombType (for a gun firing shells), `round_type` the GunType
## (for one firing rounds); `salt` makes this gunner's laying errors its own.
func take_post(gunned: RefCounted, crew_sight: RefCounted, shell_type: RefCounted, round_type: RefCounted, salt: int) -> void:
	vehicle = gunned
	sight = crew_sight
	_salt = salt
	_offset = salt % AIM_TICKS
	var numbers: Dictionary = vehicle.gun
	lay_error = float(numbers.lay_error_mrad) * 0.001
	tolerance = float(numbers.lay_tolerance_mrad) * 0.001
	reach = float(numbers.reach_m)
	if vehicle.fires_shells:
		hunts = "vehicle"
		shell = shell_type
		muzzle_speed = float(numbers.muzzle_m_s)
	else:
		hunts = "jet"
		round_drag = round_type.drag_per_m
		muzzle_speed = round_type.muzzle_velocity


## This tick's turret, gun and fire controls, into a DriveInput (its other
## controls are the driver's).
func control(tick: int, drive: RefCounted) -> void:
	if vehicle.wrecked or not vehicle.has_gun:
		drive.traverse = 0.0
		drive.elevate = 0.0
		drive.buttons &= ~DriveInput.FIRE
		return
	if tick % AIM_TICKS == _offset:
		_aim(tick)
	if not has_target:
		drive.traverse = 0.0
		drive.elevate = 0.0
		drive.buttons &= ~DriveInput.FIRE
		return
	# This shot's laying error.
	var off: Vector2 = GunType.spread(_shot * 7919 + _salt + LAY_SALT, lay_error)
	# The aim as it is now, carried on at the rate it's moving.
	var since: float = (tick % AIM_TICKS) * SimConstants.DT
	var turn_off: float = wrapf(aim_turret + aim_turret_rate * since + off.x - vehicle.turret, -PI, PI)
	var lift_off: float = aim_pitch + aim_pitch_rate * since + off.y - vehicle.gun_pitch
	drive.traverse = clampf((turn_off / LAY_SECONDS + aim_turret_rate) / vehicle.traverse_rate, -1.0, 1.0)
	drive.elevate = clampf((lift_off / LAY_SECONDS + aim_pitch_rate) / vehicle.elevate_rate, -1.0, 1.0)
	var laid: bool = absf(turn_off) <= tolerance and absf(lift_off) <= tolerance and in_reach
	if laid and (not vehicle.fires_shells or vehicle.reload_left == 0):
		drive.buttons |= DriveInput.FIRE
		if vehicle.fires_shells:
			_shot += 1
	else:
		drive.buttons &= ~DriveInput.FIRE


## Picks the nearest enemy of the kind it hunts that the crew has spotted and
## has in sight, and works out the turret turn and gun lift that would put a
## shot on it, leading it. The crew last saw it up to a fifth of a second
## ago, so it's carried on from where they saw it, the way it was going, by
## the time since, before the lead.
func _aim(tick: int) -> void:
	var from: Vector3 = vehicle.gun_pivot()
	var best: Dictionary = {}
	# Keep the last target if it is still spotted, still the right kind, and still in reach.
	if not _last_seen.is_empty():
		var still: bool = false
		for seen in sight.spotted():
			if is_same(seen, _last_seen) and engages(seen) and from.distance_to(seen.at) <= reach:
				still = true
				best = seen
				break
		if still:
			_last_seen = best
		else:
			_last_seen = {}
	if _last_seen.is_empty():
		var nearest: float = INF
		for seen in sight.spotted():
			if not engages(seen):
				continue
			var d: float = from.distance_to(seen.at)
			if d < nearest:
				nearest = d
				best = seen
		_last_seen = best
	var had_target: bool = has_target
	var was_turret: float = aim_turret
	var was_pitch: float = aim_pitch
	has_target = not best.is_empty()
	if not has_target:
		aim_turret_rate = 0.0
		aim_pitch_rate = 0.0
		return
	if not vehicle.fires_shells:
		_shot += 1
	# Where it is now, from where and when the crew last saw it.
	var age: float = maxf(0.0, (tick - int(best.get("tick", tick))) * SimConstants.DT)
	var now_at: Vector3 = best.at + best.heading * age
	# Where it will be when the shot gets there, from where the gun will
	# have carried the shot: the target's motion less its own.
	var relative: Vector3 = lead_for(best)
	var target: Vector3 = now_at
	var t: float = 0.0
	var prev: float = -1.0
	var lift: float = 0.0
	for pass_number in 8:
		target = now_at + relative * t
		var solved: Vector2 = _lift_for(target - from, from.y)
		lift = solved.x
		t = solved.y
		if absf(t - prev) < 0.01:
			break
		prev = t
	target = now_at + relative * t
	flight_time = t
	aimed_at = target
	in_reach = from.distance_to(target) <= reach
	var level := Vector3(target.x - from.x, 0.0, target.z - from.z)
	var way: Vector3 = level.normalized() * cos(lift) + Vector3.UP * sin(lift) if level.length() > 1e-6 else Vector3.UP
	var local: Vector3 = vehicle.orientation().inverse() * way
	aim_turret = atan2(local.x, -local.z)
	aim_pitch = clampf(asin(clampf(local.y, -1.0, 1.0)), vehicle.lowest, vehicle.highest)
	var every: float = AIM_TICKS * SimConstants.DT
	aim_turret_rate = wrapf(aim_turret - was_turret, -PI, PI) / every if had_target else 0.0
	aim_pitch_rate = (aim_pitch - was_pitch) / every if had_target else 0.0


## Whether the gunner takes on a contact: one of the kind it hunts, that the
## crew has in sight now.
func engages(seen: Dictionary) -> bool:
	return seen.kind == hunts and seen.in_sight


## The motion to lead a contact by: its own as the crew saw it, less the
## gunner's vehicle's, which every shot carries.
func lead_for(seen: Dictionary) -> Vector3:
	return seen.heading - vehicle.velocity()


## The gun's lift above level that brings a shot onto a point (`to`, from
## the gun), and the shot's time of flight there: Vector2(lift, seconds).
## Each pass flies the shot out as far as the point, along the line to it,
## and lifts by how far above or below that line it passes.
func _lift_for(to: Vector3, height: float) -> Vector2:
	var across: float = Vector2(to.x, to.z).length()
	var distance: float = to.length()
	var sight_line: float = atan2(to.y, across)
	var lift: float = sight_line
	var t: float = 0.0
	for pass_number in LIFT_PASSES:
		var reached: Vector2 = _fly_out(lift, sight_line, distance, height)
		t = reached.y
		lift = clampf(lift - atan2(reached.x, distance), -PI * 0.49, PI * 0.49)
	return Vector2(lift, t)


## Flies a shot out at a lift until it has gone `distance` m along a line of
## sight at `sight_line` above level: how far above that line it is then,
## and the time: Vector2(m above, seconds). Drag pulls back along its motion,
## k |v| v: a shell's k from its drag area and its factor at the Mach it's
## slowed to, a round's its drag per metre, in the air at the gun.
func _fly_out(lift: float, sight_line: float, distance: float, height: float) -> Vector2:
	var sound: float = Atmosphere.speed_of_sound(height)
	var density: float = Atmosphere.density(height)
	var ux: float = cos(sight_line)
	var uy: float = sin(sight_line)
	var x: float = 0.0
	var y: float = 0.0
	var vx: float = muzzle_speed * cos(lift)
	var vy: float = muzzle_speed * sin(lift)
	var t: float = 0.0
	var dt: float = FLIGHT_STEP_S
	var g: float = SimConstants.GRAVITY
	while t < 60.0:
		var speed: float = sqrt(vx * vx + vy * vy)
		var k: float = _drag_k(speed, sound, density)
		var mx: float = vx - k * speed * vx * dt * 0.5
		var my: float = vy - (g + k * speed * vy) * dt * 0.5
		var along_now: float = x * ux + y * uy
		var along_next: float = (x + mx * dt) * ux + (y + my * dt) * uy
		if along_next >= distance and along_next > along_now:
			# The last part step, to exactly `distance` along the line.
			var part: float = dt * (distance - along_now) / (along_next - along_now)
			var px: float = x + mx * part
			var py: float = y + my * part
			return Vector2(-px * uy + py * ux, t + part)
		var mid_speed: float = sqrt(mx * mx + my * my)
		var km: float = _drag_k(mid_speed, sound, density)
		x += mx * dt
		y += my * dt
		vx -= km * mid_speed * mx * dt
		vy -= (g + km * mid_speed * my) * dt
		t += dt
	return Vector2(-x * uy + y * ux, t)


func _drag_k(speed: float, sound: float, density: float) -> float:
	if shell == null:
		return round_drag * density / 1.225
	return 0.5 * density * shell.drag_area * shell.drag_mach.at(speed / sound) / shell.mass
