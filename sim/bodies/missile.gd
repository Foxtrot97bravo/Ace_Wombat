## A missile in flight, run by game rules: a speed and a direction, moved by
## a few tuned numbers from its type. It drops clear of the rail with its jet's
## velocity and an ejection kick, then its motor adds speed for a few seconds.
## It loses speed as it flies (more in thick low air), climbing costs it speed
## and diving gives it back, every G it turns costs more, and the slower it
## goes the less it can turn. If it can't hold itself up, gravity bends its
## path down. The air carries it as it carries every jet: the rules run on its
## speed through the air, and the wind moves it over the ground. It ends only
## by hitting, fusing, crashing or running out of energy, never on a timer: it
## runs out of energy when its motor is out, it's too slow to hold itself up,
## and it's losing both height and speed.
##
## Stage 8: when locked it leads its target, steering for the point where the
## target will be when the missile can get there, so it cuts the target off
## instead of chasing its tail. The lock is lost for good if the target leaves
## the seeker cone. Heat-seekers can lock the sun (target == -2) or a flare
## (target == -3).
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")

enum End { NONE, HIT, FUSE, CRASH, OUT_OF_ENERGY }
## What it steers for: the line it was fired along, or (tests only) the
## hardest turn it can make about an axis.
enum Steer { HOLD_LINE, HARD_TURN }

const STATE_SIZE: int = 22
## The fuse can watch jets with an index below this (one bit each, exact in
## the saved state).
const WATCH_LIMIT: int = 52
const GRAVITY := Vector3(0.0, -SimConstants.GRAVITY, 0.0)
const SEA_LEVEL_DENSITY: float = 1.225
## How hard it steers back onto its line, per second of error.
const LINE_GAIN: float = 6.0
## What a hard turn asks for: more than any missile can turn, so it turns at
## its limit.
const HARD_TURN_ASK: float = 10000.0
## The same sun the rest of the sim uses.
const SUN_DIR := SimConstants.SUN

var type: RefCounted
var type_index: int = 0
var id: int = 0
## The jet that fired it, by its index in the world, or -1.
var launcher: int = -1
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## Ticks of motor left.
var motor_ticks: int = 0
## Ticks since it left the rail.
var age: int = 0
var launch_point := Vector3.ZERO
var armed: bool = false
var steer: int = Steer.HOLD_LINE
## HOLD_LINE: the line to hold. HARD_TURN: the axis to turn about.
var steer_axis := Vector3.FORWARD

## Stage 8: locked target jet index, or -1. -2 = sun, -3 = flare.
## Lock is lost for good if the target leaves the seeker cone.
var target: int = -1
var lock_lost: bool = false
var _world: RefCounted = null

## Stage 10: the jets the armed fuse was still closing on, inside its outer
## edge, at the end of the last tick: one bit per jet index (sim_world.gd).
var fuse_watch: int = 0

## Whether it lost speed through the air over the last tick, and the wind it
## flew in: set by step() and read right after it, so they're never stale for
## the sim and needn't be saved.
var _slowing: bool = false
var _wind := Vector3.ZERO


## Puts a missile off the rail: where it is, how fast it's going, and the line
## the jet's nose was on.
func launch(missile_id: int, missile_type: RefCounted, index: int, from_jet: int,
		at: Vector3, start_velocity: Vector3, line: Vector3) -> void:
	id = missile_id
	type = missile_type
	type_index = index
	launcher = from_jet
	position = at
	velocity = start_velocity
	motor_ticks = type.boost_ticks
	age = 0
	launch_point = at
	armed = false
	steer = Steer.HOLD_LINE
	steer_axis = line.normalized()
	target = -1
	lock_lost = false
	fuse_watch = 0
	_slowing = false
	_wind = Vector3.ZERO


func motor_lit() -> bool:
	return age > type.rail_drop_ticks


func burning() -> bool:
	return age > type.rail_drop_ticks and motor_ticks > 0


func burned_out() -> bool:
	return age > type.rail_drop_ticks and motor_ticks <= 0


## The way it's flying through the air: the way its body points.
func direction() -> Vector3:
	var air: Vector3 = velocity - _wind
	var speed: float = air.length()
	return air / speed if speed > 0.001 else steer_axis


## The wind where it is. The air carries a missile as it carries every jet.
func wind_here(world: RefCounted) -> Vector3:
	return Vector3.ZERO if world.wind.is_calm() else world.wind.wind_at(position, world.tick)


## How much the air here slows it, against sea-level air: 1 at sea level,
## less up high, by the type's thin-air effect.
func air_factor(altitude: float) -> float:
	return 1.0 - type.thin_air_effect + type.thin_air_effect * Atmosphere.density(altitude) / SEA_LEVEL_DENSITY


## One tick. The rules run on its velocity through the air, with the wind
## held for the tick, and the wind is added back to move it over the ground.
func step(world: RefCounted) -> void:
	_world = world
	var dt: float = SimConstants.DT
	age += 1
	var lit: bool = age > type.rail_drop_ticks
	var burning_now: bool = lit and motor_ticks > 0
	_wind = wind_here(world)
	var air: Vector3 = velocity - _wind
	var speed: float = air.length()
	var way: Vector3 = air / speed if speed > 0.001 else steer_axis
	var pull_along: float = GRAVITY.dot(way)
	var pull_across: Vector3 = GRAVITY - way * pull_along
	# The turn it makes: what it steers for, as far as its speed allows. Off
	# the rail it doesn't steer at all.
	var turn := Vector3.ZERO
	if lit:
		var ask: Vector3 = _steering(way, speed)
		var limit: float = type.turn_limit(speed) * SimConstants.GRAVITY
		var asked: float = ask.length()
		turn = ask if asked <= limit else ask * (limit / asked)
	var turn_g: float = turn.length() / SimConstants.GRAVITY
	var along: float = -type.speed_loss * air_factor(position.y) * speed - type.turn_speed_loss * turn_g + pull_along
	if burning_now:
		along += type.boost
	var new_speed: float = speed + along * dt
	var new_way: Vector3 = way
	if new_speed < 0.0:
		# Stalled going up: it tips over and falls back the way it came.
		new_way = -way
		new_speed = -new_speed
	else:
		new_way = (way + (turn + pull_across) * (dt / maxf(speed, 1.0))).normalized()
	_slowing = new_speed < speed and new_way.dot(way) > 0.0
	var old_velocity: Vector3 = velocity
	velocity = new_way * new_speed + _wind
	position += (old_velocity + velocity) * (0.5 * dt)
	if burning_now:
		motor_ticks -= 1
	if not armed and position.distance_to(launch_point) >= type.arming_distance:
		armed = true


## Out of energy: the motor is out, it's too slow through the air to hold
## itself up, and it's losing both height and speed. Checked at the end of a
## tick.
func out_of_energy() -> bool:
	if velocity.y >= 0.0 or not _slowing or not burned_out():
		return false
	return type.turn_limit(air_speed()) < 1.0


## The G it could turn right now.
func available_g() -> float:
	return type.turn_limit(air_speed())


## Its speed through the air, as of its last tick.
func air_speed() -> float:
	return (velocity - _wind).length()


func mach_now() -> float:
	return air_speed() / Atmosphere.speed_of_sound(position.y)


## The turn it steers for, across its path.
## Stage 8: lead pursuit when locked on a jet. Sun (target == -2) and flare
## (target == -3) pull toward that point. Lock is lost for good if the aim
## leaves the seeker cone. After lock loss it flies straight.
func _steering(way: Vector3, speed: float) -> Vector3:
	if lock_lost:
		return Vector3.ZERO
	# Sun lock for heat-seekers.
	if target == -2 and type.seeker == "heat":
		var aim: Vector3 = SUN_DIR
		if way.dot(aim) < type.seeker_cone_cos:
			lock_lost = true
			target = -1
			return Vector3.ZERO
		var off: Vector3 = aim - way * aim.dot(way)
		var sag: Vector3 = GRAVITY - way * GRAVITY.dot(way)
		return off * (LINE_GAIN * speed) - sag
	# Flare lock: pull toward the hottest flare still in the seeker cone.
	if target == -3 and type.seeker == "heat" and _world != null:
		var best_flare_pos: Vector3 = position
		var found: bool = false
		var best_heat: float = -1.0
		for f in _world.flares:
			var to_f: Vector3 = f.position - position
			var dist_f: float = to_f.length()
			if dist_f < 1.0:
				continue
			if way.dot(to_f / dist_f) < type.seeker_cone_cos:
				continue
			if float(f.heat) > best_heat:
				best_heat = float(f.heat)
				best_flare_pos = f.position
				found = true
		if not found:
			lock_lost = true
			target = -1
			return Vector3.ZERO
		var to_flare: Vector3 = best_flare_pos - position
		var dist_f: float = to_flare.length()
		if dist_f > 1.0:
			var aim_f: Vector3 = to_flare / dist_f
			if way.dot(aim_f) < type.seeker_cone_cos:
				lock_lost = true
				target = -1
				return Vector3.ZERO
			var off_f: Vector3 = aim_f - way * aim_f.dot(way)
			var sag_f: Vector3 = GRAVITY - way * GRAVITY.dot(way)
			return off_f * (LINE_GAIN * speed) - sag_f
	if target >= 0 and _world != null:
		var jet: RefCounted = _world.jets[target]
		if jet.crashed:
			lock_lost = true
			target = -1
			return Vector3.ZERO
		var to_target: Vector3 = jet.position - position
		var dist: float = to_target.length()
		if dist > 1.0:
			var dir: Vector3 = to_target / dist
			if way.dot(dir) < type.seeker_cone_cos:
				lock_lost = true
				target = -1
				return Vector3.ZERO
			var aim_point: Vector3 = lead_point(jet, speed)
			var aim: Vector3 = (aim_point - position).normalized()
			var off: Vector3 = aim - way * aim.dot(way)
			var sag: Vector3 = GRAVITY - way * GRAVITY.dot(way)
			return off * (LINE_GAIN * speed) - sag
	match steer:
		Steer.HOLD_LINE:
			var off: Vector3 = steer_axis - way * steer_axis.dot(way)
			if steer_axis.dot(way) < 0.0:
				off = across_unit(off, way)
			var sag: Vector3 = GRAVITY - way * GRAVITY.dot(way)
			return off * (LINE_GAIN * speed) - sag
		Steer.HARD_TURN:
			return across_unit(steer_axis.cross(way), way) * HARD_TURN_ASK
	return Vector3.ZERO

## Where a locked missile aims: the first point the target reaches that the
## missile can also reach, flying straight at its current speed. A target
## standing still is aimed at where it is. If no such point exists, because
## the target is faster and opening, the missile aims where the target is.
func lead_point(jet: RefCounted, speed: float) -> Vector3:
	var to_target: Vector3 = jet.position - position
	var closing_speed: float = maxf(speed, 10.0)
	var a: float = jet.velocity.dot(jet.velocity) - closing_speed * closing_speed
	var b: float = 2.0 * to_target.dot(jet.velocity)
	var c: float = to_target.dot(to_target)
	var t: float = -1.0
	if absf(a) < 1e-4:
		if absf(b) > 1e-4:
			var linear: float = -c / b
			if linear > 0.0:
				t = linear
	else:
		var disc: float = b * b - 4.0 * a * c
		if disc >= 0.0:
			var root: float = sqrt(disc)
			var t1: float = (-b - root) / (2.0 * a)
			var t2: float = (-b + root) / (2.0 * a)
			if t1 > 0.0 and t2 > 0.0:
				t = minf(t1, t2)
			elif t1 > 0.0:
				t = t1
			elif t2 > 0.0:
				t = t2
	if t <= 0.0:
		return jet.position
	return jet.position + jet.velocity * t


## v as a unit vector, or, if it's too short to point anywhere, any unit
## vector square to `along`.
static func across_unit(v: Vector3, along: Vector3) -> Vector3:
	var length: float = v.length()
	if length > 1e-9:
		return v / length
	var other: Vector3 = Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT
	return along.cross(other).normalized()


func write_state(out: PackedFloat64Array) -> void:
	for value in [float(id), float(type_index), float(launcher), float(age), float(motor_ticks),
			1.0 if armed else 0.0, float(steer),
			position.x, position.y, position.z, velocity.x, velocity.y, velocity.z,
			launch_point.x, launch_point.y, launch_point.z, steer_axis.x, steer_axis.y, steer_axis.z,
			float(target), 1.0 if lock_lost else 0.0, float(fuse_watch)]:
		out.append(value)


## Whether the fuse was still closing on jet j at the end of the last tick.
func watching(j: int) -> bool:
	return j < WATCH_LIMIT and (fuse_watch >> j) & 1 == 1


## Reads the state write_state wrote. `type` must already be set.
func read_state(src: PackedFloat64Array, offset: int) -> int:
	id = int(src[offset])
	type_index = int(src[offset + 1])
	launcher = int(src[offset + 2])
	age = int(src[offset + 3])
	motor_ticks = int(src[offset + 4])
	armed = src[offset + 5] != 0.0
	steer = int(src[offset + 6])
	position = Vector3(src[offset + 7], src[offset + 8], src[offset + 9])
	velocity = Vector3(src[offset + 10], src[offset + 11], src[offset + 12])
	launch_point = Vector3(src[offset + 13], src[offset + 14], src[offset + 15])
	steer_axis = Vector3(src[offset + 16], src[offset + 17], src[offset + 18])
	target = int(src[offset + 19])
	lock_lost = src[offset + 20] != 0.0
	fuse_watch = int(src[offset + 21])
	return offset + STATE_SIZE
