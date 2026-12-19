## The scripted test pilot on approach. Flies a glide path down to an aim
## point, flares onto a runway (or flies straight onto a carrier deck), then
## rolls out and brakes to a stop, or goes to full power for a bolter.
##
## Like the rest of the test pilot, it reads the instruments and the view out
## of the window (where the runway is) and only moves the controls.
extends "res://tests/test_pilot.gd"

enum Phase { APPROACH, FLARE, ROLLOUT, STOPPED }

## The flare starts this many seconds of approach sink above the runway.
const FLARE_LEAD: float = 2.0
## Floating in the flare, the pilot eases the jet down at no more than this
## sink rate (m/s) to the hold-off height (m) and holds it off there.
const HOLD_OFF_SINK: float = 1.5
const HOLD_OFF_HEIGHT: float = 1.0

var phase: int = Phase.APPROACH
## Where the glide path meets the surface.
var aim := Vector3.ZERO
## The landing direction, level.
var runway_heading := Vector3.FORWARD
var glide: float = deg_to_rad(3.0)
var approach_speed: float = 0.0
## Flare onto the runway; a carrier landing flies the glide path into the deck.
var flare: bool = true
## True: track the centreline, crabbing into any crosswind. False: hold the
## nose on the runway heading, wings level, and let the wind do what it does.
var crab: bool = true
## True: idle and brakes after touchdown. False: full power at touchdown, for
## a bolter or a touch-and-go.
var stop: bool = true
## The body point flown down the glide path: the main wheels for a runway,
## the hook for a carrier.
var guide_point := Vector3.ZERO
## Above zero: a low pass. The glide path levels off this high over the aim
## point's height, and the jet flies on past without landing.
var pass_height: float = 0.0
var touchdown_tick: int = -1

var _flare_height: float = 10.0
var _rollout_time: float = 0.0
var _rollout_pitch: float = 0.0
var _decrab_rudder: float = 0.0


func _init(jet: RefCounted) -> void:
	super(jet)
	var main: Dictionary = jet.gear[jet.gear.size() - 1]
	guide_point = Vector3(0.0, main.attach.y - main.stroke, main.attach.z)


## Sets up an approach and starts flying it.
func approach(aim_point: Vector3, heading: Vector3, speed: float, glide_deg: float = 3.0) -> void:
	aim = aim_point
	runway_heading = Vector3(heading.x, 0.0, heading.z).normalized()
	approach_speed = speed
	target_speed = speed
	glide = deg_to_rad(glide_deg)
	phase = Phase.APPROACH
	_flare_height = FLARE_LEAD * speed * sin(glide)
	# A pilot knows roughly what power an approach takes.
	_throttle_trim = 0.1


## Where a body point is over the surface below it: [height, surface name].
static func height_of(jet: RefCounted, world: RefCounted, body_point: Vector3) -> Array:
	var p: Vector3 = jet.world_point(body_point)
	var surface: Array = world.structures.surface_at(p.x, p.z, world.terrain)
	return [p.y - float(surface[0]), surface[1]]


## The signed angle from the runway heading to a level direction, positive
## to the right.
func angle_from_runway(direction: Vector3) -> float:
	var level := Vector3(direction.x, 0.0, direction.z)
	if level.length() < 0.001:
		return 0.0
	level = level.normalized()
	var right: Vector3 = runway_heading.cross(Vector3.UP)
	return atan2(level.dot(right), level.dot(runway_heading))


func fly_landing(jet: RefCounted, world: RefCounted) -> RefCounted:
	var dt: float = SimConstants.DT
	var speed: float = jet.velocity.length()
	var gamma: float = path_of(jet)
	var bank: float = bank_of(jet)
	var right: Vector3 = runway_heading.cross(Vector3.UP)
	var cross_track: float = (jet.position - aim).dot(right)
	var cross_rate: float = Vector3(jet.velocity.x, 0.0, jet.velocity.z).dot(right)
	var nose_error: float = angle_from_runway(jet.orientation * Vector3.FORWARD)
	var guide: Array = height_of(jet, world, guide_point)
	var height: float = guide[0]

	if jet.weight_on_wheels and phase < Phase.ROLLOUT:
		phase = Phase.ROLLOUT
		touchdown_tick = world.tick
		_rollout_pitch = asin(clampf((jet.orientation * Vector3.FORWARD).y, -1.0, 1.0))
	if phase == Phase.APPROACH and flare and height < _flare_height:
		phase = Phase.FLARE

	var stick_pitch: float = 0.0
	var stick_roll: float = 0.0
	var stick_yaw: float = 0.0
	var brakes: bool = false

	if phase == Phase.APPROACH or phase == Phase.FLARE:
		# Vertical: a flight path angle down the glide path. Then the flare,
		# flown as a pilot flies it: power to idle and the nose raised toward
		# the landing attitude (the approach angle of attack). The pilot lets
		# the jet sink no faster than gently down to a metre or so, holds it
		# off there without climbing, and waits for it to settle onto its
		# wheels as the speed bleeds away. Carry too much speed and it floats.
		if phase == Phase.APPROACH:
			var point: Vector3 = jet.world_point(guide_point)
			var distance: float = (aim - point).dot(runway_heading)
			var high: float = (point.y - aim.y) - maxf(distance * tan(glide), pass_height)
			var gamma_wanted: float = -glide - clampf(0.003 * high, -0.04, 0.04)
			_hold_speed(speed, dt)
			var path_rate: float = clampf(1.2 * (gamma_wanted - gamma), -0.1, 0.1)
			stick_pitch = _path_rate_stick(jet, path_rate, gamma, bank, speed, dt)
		else:
			throttle = 0.0
			var pitch: float = asin(clampf((jet.orientation * Vector3.FORWARD).y, -1.0, 1.0))
			var sink_allowed: float = clampf((height - HOLD_OFF_HEIGHT) / FLARE_LEAD, 0.0, HOLD_OFF_SINK)
			var gamma_floor: float = -asin(sink_allowed / maxf(speed, 1.0))
			if jet.assists and jet.gear_down:
				var path_rate: float = clampf(1.0 * (jet.approach_alpha - pitch), -0.1, 0.1)
				if gamma > gamma_floor:
					path_rate = minf(path_rate, 1.0 * (gamma_floor - gamma))
				stick_pitch = path_rate / jet.fbw_landing_rate_max
			else:
				# By hand: the angle of attack that puts the nose on the landing
				# attitude, or less if that would hold the jet up.
				var alpha_wanted: float = jet.approach_alpha - gamma
				if gamma > gamma_floor:
					var g: float = cos(gamma) + speed * (gamma_floor - gamma) / SimConstants.GRAVITY
					var needed_cl: float = g * jet.mass * SimConstants.GRAVITY / maxf(jet.dynamic_pressure * jet.wing_area, 1.0)
					alpha_wanted = minf(alpha_wanted, _alpha_for_lift(jet, needed_cl))
				stick_pitch = _hold_alpha(jet, alpha_wanted, speed, dt)

		# Lateral: track the centreline (the jet crabs into any wind), or hold
		# the nose on the runway heading and drift.
		var bank_wanted: float
		if crab:
			var cross_rate_wanted: float = clampf(-0.15 * cross_track, -8.0, 8.0)
			bank_wanted = clampf(0.05 * (cross_rate_wanted - cross_rate), -0.35, 0.35)
		else:
			bank_wanted = clampf(-1.5 * nose_error, -0.17, 0.17)
		var low: bool = phase == Phase.FLARE and height < 3.0
		if low:
			bank_wanted = clampf(bank_wanted, -0.09, 0.09)
		stick_roll = _roll_stick(jet, bank_wanted - bank)
		# Kick out the crab just before touchdown: pedal lines the nose up with
		# the runway while the bank holds the track. With assists on, the
		# pedals ask for sideslip, so the pilot asks for as much as the crab;
		# by hand, the pilot feeds in rudder until the nose comes round.
		if crab and phase == Phase.FLARE and height < 4.0:
			_decrab_rudder = clampf(_decrab_rudder - 2.0 * nose_error * dt, -1.0, 1.0)
			stick_yaw = -4.0 * nose_error + _decrab_rudder
			if jet.assists:
				var air_track: float = angle_from_runway(jet.velocity - jet.wind)
				stick_yaw += -air_track / jet.fbw_sideslip_per_pedal
			stick_yaw = clampf(stick_yaw, -1.0, 1.0)
		elif not jet.assists:
			stick_yaw = clampf(4.0 * beta_of(jet), -1.0, 1.0)
	elif phase == Phase.ROLLOUT:
		_rollout_time += dt
		throttle = 0.0 if stop else jet.military_detent
		# Lower the nose gently onto its wheel, then keep it there.
		var pitch: float = asin(clampf((jet.orientation * Vector3.FORWARD).y, -1.0, 1.0))
		var pitch_wanted: float = maxf(_rollout_pitch - deg_to_rad(4.0) * _rollout_time, 0.0)
		stick_pitch = clampf(3.0 * (pitch_wanted - pitch) - 1.0 * jet.angular_velocity.x, -0.1, 1.0)
		stick_roll = clampf(-2.0 * bank + 0.3 * jet.angular_velocity.z, -1.0, 1.0)
		var heading_wanted: float = clampf(-0.02 * cross_track, -0.1, 0.1)
		stick_yaw = clampf(-4.0 * (nose_error - heading_wanted), -1.0, 1.0)
		brakes = stop and (pitch < deg_to_rad(3.0) or _rollout_time > 3.0)
		if stop and speed < 0.2:
			phase = Phase.STOPPED
	else:
		throttle = 0.0
		brakes = true

	inputs.pitch = clampf(stick_pitch, -1.0, 1.0)
	inputs.roll = stick_roll
	inputs.yaw = stick_yaw
	inputs.throttle = throttle
	inputs.buttons = (inputs.buttons & ~jet.BUTTON_BRAKES) | (jet.BUTTON_BRAKES if brakes else 0)
	return inputs


func _hold_speed(speed: float, dt: float) -> void:
	_throttle_trim = clampf(_throttle_trim + 0.02 * (target_speed - speed) * dt, 0.0, 1.0)
	throttle = clampf(_throttle_trim + 0.05 * (target_speed - speed), 0.0, 1.0)


## Pitch stick for a flight path rate. With assists on and the gear down the
## stick asks for exactly that; in Hardcore the pilot pulls the G it takes.
func _path_rate_stick(jet: RefCounted, path_rate: float, gamma: float, bank: float, speed: float, dt: float) -> float:
	if jet.assists and jet.gear_down:
		return path_rate / jet.fbw_landing_rate_max
	var g: float = cos(gamma) / maxf(cos(bank), 0.5) + speed * path_rate / SimConstants.GRAVITY
	return _hold_g(jet, g, speed, dt)


func _roll_stick(jet: RefCounted, bank_error: float) -> float:
	if jet.assists:
		return clampf(2.5 * bank_error / jet.fbw_roll_rate_max, -1.0, 1.0)
	return clampf(1.6 * bank_error + 0.25 * jet.angular_velocity.z, -1.0, 1.0)
