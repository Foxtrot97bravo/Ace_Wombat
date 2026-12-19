## A missile in flight: a physical object from the moment it leaves the rail.
## It drops clear unguided, carrying its jet's velocity and an ejection kick,
## then lights its motor, boosts and coasts. Drag scales with the air, and
## every G it pulls costs drag of its own, so climbs and turns starve it. Its
## autopilot steers the way fins do, by turning the nose off the airflow, as
## far as the fins and the structure allow, and the fins' limit falls as the
## missile slows. It ends only by hitting, fusing, crashing or running out of
## energy, never on a timer: it runs out of energy when its motor is out, it
## can no longer hold itself up (pull 1 G), and it's losing both height and
## speed. A missile that's only falling isn't out of energy yet: falling, it
## picks up speed and can fly again.
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")

enum End { NONE, HIT, FUSE, CRASH, OUT_OF_ENERGY }
## What the autopilot steers for until Stage 8's seekers: the line the missile
## was fired along, or (tests only) the hardest turn it can make about an axis.
enum Steer { HOLD_LINE, HARD_TURN }

const STATE_SIZE: int = 22
const GRAVITY := Vector3(0.0, -SimConstants.GRAVITY, 0.0)
## How hard the autopilot steers back onto its line, per second of error.
const LINE_GAIN: float = 2.0
## What a hard turn asks for: more than any missile can pull, so it pulls its
## limit.
const HARD_TURN_ASK: float = 10000.0

var type: RefCounted
var type_index: int = 0
var id: int = 0
## The jet that fired it, by its index in the world, or -1.
var launcher: int = -1
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## A unit vector along the body, tip first.
var nose := Vector3.FORWARD
## kg left in the motor.
var propellant: float = 0.0
## Ticks since it left the rail.
var age: int = 0
var launch_point := Vector3.ZERO
var armed: bool = false
var steer: int = Steer.HOLD_LINE
## HOLD_LINE: the line to hold. HARD_TURN: the axis to turn about.
var steer_axis := Vector3.FORWARD

var _density: float = 1.225
var _sound: float = 340.0
var _wind := Vector3.ZERO
var _thrust: float = 0.0
var _mass: float = 0.0


## Puts a missile off the rail: where it is, how fast it's going and which way
## its nose points.
func launch(missile_id: int, missile_type: RefCounted, index: int, from_jet: int,
		at: Vector3, start_velocity: Vector3, start_nose: Vector3) -> void:
	id = missile_id
	type = missile_type
	type_index = index
	launcher = from_jet
	position = at
	velocity = start_velocity
	nose = start_nose.normalized()
	propellant = type.propellant_mass
	age = 0
	launch_point = at
	armed = false
	steer = Steer.HOLD_LINE
	steer_axis = nose


func motor_lit() -> bool:
	return age > type.rail_drop_ticks


func burning() -> bool:
	return age > type.rail_drop_ticks and propellant > 0.0


func burned_out() -> bool:
	return age > type.rail_drop_ticks and propellant <= 0.0


func mass() -> float:
	return type.dry_mass + propellant


## One tick.
func step(world: RefCounted) -> void:
	var dt: float = SimConstants.DT
	age += 1
	var lit: bool = age > type.rail_drop_ticks
	_thrust = type.thrust if lit and propellant > 0.0 else 0.0
	_mass = type.dry_mass + propellant
	var air: Vector2 = air_at(position.y)
	_density = air.x
	_sound = air.y
	_wind = Vector3.ZERO if world.wind.is_calm() else world.wind.wind_at(position, world.tick)
	var wanted: Vector3 = _nose_wanted(lit)
	# The midpoint rule, with the nose held where it is for the tick.
	var a1: Vector3 = _acceleration(velocity)
	var mid: Vector3 = velocity + a1 * (0.5 * dt)
	var a2: Vector3 = _acceleration(mid)
	position += mid * dt
	velocity += a2 * dt
	if _thrust > 0.0:
		propellant = maxf(propellant - type.burn_rate * dt, 0.0)
	# The nose follows the autopilot as fast as the airframe answers.
	nose = turned_toward(nose, wanted, minf(dt / type.response_time, 1.0))
	if not armed and position.distance_to(launch_point) >= type.arming_distance:
		armed = true


## Out of energy: the motor is out, it can no longer hold itself up, and it's
## losing both height and speed. Checked at the end of a tick.
func out_of_energy() -> bool:
	if velocity.y >= 0.0 or propellant > 0.0 or age <= type.rail_drop_ticks:
		return false
	# Plainly able to hold itself up with this tick's air? (The air at the end
	# of the tick differs by well under a percent.)
	var speed_squared: float = (velocity - _wind).length_squared()
	if 0.5 * _density * speed_squared * type.reference_area * type.normal_force_slope * type.max_alpha \
			> 1.05 * mass() * SimConstants.GRAVITY:
		return false
	if available_g() >= 1.0:
		return false
	return _acceleration(velocity).dot(velocity - _wind) < 0.0


## The G it could pull across its path right now: its fins' limit at this
## speed and height, or its structure's, whichever is less.
func available_g() -> float:
	var speed: float = (velocity - _wind).length()
	var per_rad: float = 0.5 * air_density(position.y) * speed * speed \
		* type.reference_area * type.normal_force_slope + (type.thrust if burning() else 0.0)
	return minf(type.g_limit, per_rad * type.max_alpha / (mass() * SimConstants.GRAVITY))


## The air it flies through: density (kg/m³) and the speed of sound (m/s).
func air_at(altitude: float) -> Vector2:
	return Atmosphere.air(altitude)


func air_density(altitude: float) -> float:
	return air_at(altitude).x


func air_speed() -> float:
	return (velocity - _wind).length()


func mach_now() -> float:
	return (velocity - _wind).length() / Atmosphere.speed_of_sound(position.y)


## The angle between the nose and the airflow, radians.
func angle_of_attack() -> float:
	var air: Vector3 = velocity - _wind
	return nose.angle_to(air) if air.length_squared() > 1e-6 else 0.0


func _acceleration(v: Vector3) -> Vector3:
	var air: Vector3 = v - _wind
	var speed: float = air.length()
	var force: Vector3 = nose * _thrust
	if speed > 0.01:
		var along: Vector3 = air / speed
		var qs: float = 0.5 * _density * speed * speed * type.reference_area
		force -= along * (qs * type.drag_mach.at(speed / _sound))
		# Turned off the airflow, the body and fins push across the nose, on the
		# side it's turned to: lift, and the drag that comes with it.
		var across: Vector3 = along - nose * along.dot(nose)
		var s: float = across.length()
		if s > 1e-9:
			var a: float = atan2(s, along.dot(nose))
			if a > PI * 0.5:
				a = PI - a
			force -= across * (qs * type.normal_force_slope * minf(a, type.max_alpha) / s)
	return force / _mass + GRAVITY


## Where the autopilot wants the nose: off the airflow by the angle that gives
## the acceleration it's steering for, as far as the fins and the structure
## allow. Unguided off the rail, the nose just weathervanes into the airflow.
func _nose_wanted(lit: bool) -> Vector3:
	var air: Vector3 = velocity - _wind
	var speed: float = air.length()
	if speed < 1.0:
		return nose
	var along: Vector3 = air / speed
	if not lit:
		return along
	var ask: Vector3 = _steering(along, speed)
	var lateral: float = ask.length()
	if lateral < 1e-6:
		return along
	var per_rad: float = 0.5 * _density * speed * speed * type.reference_area * type.normal_force_slope + _thrust
	var limit: float = minf(type.max_alpha, type.g_limit * SimConstants.GRAVITY * _mass / per_rad)
	var a: float = minf(lateral * _mass / per_rad, limit)
	return along * cos(a) + ask * (sin(a) / lateral)


## The acceleration across its path the autopilot steers for.
func _steering(along: Vector3, speed: float) -> Vector3:
	match steer:
		Steer.HOLD_LINE:
			# Back onto the line, holding off gravity's pull across the path.
			var off: Vector3 = steer_axis - along * steer_axis.dot(along)
			if steer_axis.dot(along) < 0.0:
				off = across_unit(off, along)
			var sag: Vector3 = GRAVITY - along * GRAVITY.dot(along)
			return off * (LINE_GAIN * speed) - sag
		Steer.HARD_TURN:
			return across_unit(steer_axis.cross(along), along) * HARD_TURN_ASK
	return Vector3.ZERO


## v as a unit vector, or, if it's too short to point anywhere, any unit
## vector square to `along`.
static func across_unit(v: Vector3, along: Vector3) -> Vector3:
	var length: float = v.length()
	if length > 1e-9:
		return v / length
	var other: Vector3 = Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT
	return along.cross(other).normalized()


## Turns unit vector `from` toward unit vector `to` by a share of the angle
## between them.
static func turned_toward(from: Vector3, to: Vector3, share: float) -> Vector3:
	var c: float = clampf(from.dot(to), -1.0, 1.0)
	if c > 0.99999999:
		return to
	if c > -0.5:
		return from.lerp(to, share).normalized()
	var axis: Vector3 = from.cross(to)
	var s: float = axis.length()
	axis = across_unit(Vector3.ZERO, from) if s < 1e-12 else axis / s
	return from.rotated(axis, atan2(s, c) * share).normalized()


func write_state(out: PackedFloat64Array) -> void:
	for value in [float(id), float(type_index), float(launcher), float(age), propellant,
			1.0 if armed else 0.0, float(steer),
			position.x, position.y, position.z, velocity.x, velocity.y, velocity.z,
			nose.x, nose.y, nose.z, launch_point.x, launch_point.y, launch_point.z,
			steer_axis.x, steer_axis.y, steer_axis.z]:
		out.append(value)


## Reads the state write_state wrote. `type` must already be set.
func read_state(src: PackedFloat64Array, offset: int) -> int:
	id = int(src[offset])
	type_index = int(src[offset + 1])
	launcher = int(src[offset + 2])
	age = int(src[offset + 3])
	propellant = src[offset + 4]
	armed = src[offset + 5] != 0.0
	steer = int(src[offset + 6])
	position = Vector3(src[offset + 7], src[offset + 8], src[offset + 9])
	velocity = Vector3(src[offset + 10], src[offset + 11], src[offset + 12])
	nose = Vector3(src[offset + 13], src[offset + 14], src[offset + 15])
	launch_point = Vector3(src[offset + 16], src[offset + 17], src[offset + 18])
	steer_axis = Vector3(src[offset + 19], src[offset + 20], src[offset + 21])
	return offset + STATE_SIZE
