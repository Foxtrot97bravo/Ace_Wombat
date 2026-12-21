## A ship (Prototype missions: Front Line): the carrier, a destroyer, a patrol
## boat, a landing craft or the supply ship (res://data/naval/ships.json). It's
## a vehicle that sails: it moves only through its own controls
## (drive_input.gd), read from the sim's packed inputs, its throttle working
## its engines and its steering its rudder, and it's in the world's vehicles,
## so whatever strikes, sees or hits a vehicle does a ship too.
##
## Its engines push it through the water: the power reaching its propellers
## over its speed, never more than they push at a standstill, and a share of
## both going astern. The water's drag holds it back, growing with the square
## of its speed, and the water it carries along with its hull makes it slower
## to get going and to stop. So its top speed is where its power balances the
## drag: nothing caps it. With its engines stopped, it coasts to a stop.
##
## Its rudder turns it only while it moves, through its tactical diameter at
## full rudder, whatever its speed, and a share of that circle's tightness at
## less.
##
## It sits level on the water, its box the hull above the waterline. The
## terrain is flat at the sea's surface over the sea, so where the ground
## rises above it is the shore: a ship whose bow (its stern going astern)
## would reach the shore runs aground there and stops, and stays put until it
## backs off. A landing craft runs up onto a beach that way on purpose. A ship
## with no structure left sinks: a wreck that stops where it is.
extends "res://sim/bodies/vehicle.gd"

## The sea's surface: the terrain is flat at it over the sea.
const SEA_LEVEL: float = 0.0
## A knot, m/s.
const KNOT: float = 1852.0 / 3600.0

## The most its propellers push at a standstill (N), and the share of that
## and of its power going astern.
var thrust_most: float = 0.0
var astern_share: float = 0.4
## The water's drag: newtons per (m/s)², from its power and top speed.
var water_drag: float = 0.0
## Its displacement with the water it carries along (kg).
var mass_moving: float = 1.0
## Half its tactical diameter (m).
var turn_radius: float = 450.0
## How many vehicles it carries (a landing craft's), and whether it ran
## aground this tick.
var carries: int = 0
var aground: bool = false


func configure(ship_id: String, data: Dictionary) -> RefCounted:
	# A truck drone's box and structure (truck.gd), not a ground vehicle's
	# numbers.
	id = ship_id
	name = String(data.get("name", ship_id))
	var size: Array = data["size_m"]
	half = Vector3(float(size[0]), float(size[1]), float(size[2])) * 0.5
	strength = float(data["structure"])
	structure = strength
	wrecked = false
	mass = float(data["displacement_t"]) * 1000.0
	power = float(data["power_mw"]) * 1.0e6
	thrust_most = float(data["bollard_kn"]) * 1000.0
	astern_share = float(data["astern_share"])
	var top_speed: float = float(data["top_speed_kn"]) * KNOT
	water_drag = power / (top_speed * top_speed * top_speed)
	mass_moving = mass * (1.0 + float(data["added_mass_share"]))
	turn_radius = float(data["tactical_diameter_m"]) * 0.5
	carries = int(data.get("carries", 0))
	speed = 0.0
	aground = false
	return self


## Puts it whole and still on the water at a point, facing a heading.
func place(world: RefCounted, x: float, z: float, toward: float) -> void:
	park(Vector3(x, SEA_LEVEL, z), toward)
	ground_x = x
	ground_z = z
	speed = 0.0
	up = Vector3.UP
	aground = false
	was_position = position
	was_orientation = orientation()


## Its speed after a tick at a throttle: the engines' push, the water's drag.
## The drag stops it, and never pushes it back the other way.
func sail_speed(v: float, throttle: float, dt: float) -> float:
	var push: float = 0.0
	if throttle > 0.0:
		push = throttle * minf(power / maxf(absf(v), CREEP), thrust_most)
	elif throttle < 0.0:
		push = throttle * astern_share * minf(power / maxf(absf(v), CREEP), thrust_most)
	var next: float = v + (push - water_drag * v * absf(v)) / mass_moving * dt
	if v != 0.0 and signf(next) != signf(v) and signf(push) != signf(next):
		return 0.0
	return next


## How fast its rudder turns it (rad/s, clockwise from above) at a speed:
## through its tactical diameter at full rudder, either way.
func rudder_turn(rudder: float, v: float) -> float:
	return rudder * v / turn_radius


## Whether the ground at its leading end, if it were at (x, z) facing
## `ahead`, is the shore: higher than the sea. Its bow leads going ahead, its
## stern going astern.
func ashore(world: RefCounted, x: float, z: float, ahead: Vector3, v: float) -> bool:
	var lead: float = half.z if v >= 0.0 else -half.z
	return world.terrain.height_at(x + ahead.x * lead, z + ahead.z * lead) > SEA_LEVEL


## Sails one tick on the controls at `offset` in the packed inputs.
func drive(flat: PackedFloat32Array, offset: int, dt: float, world: RefCounted) -> void:
	was_position = position
	was_orientation = orientation()
	if wrecked:
		speed = 0.0
		return
	controls.read_from(flat, offset)
	controls.clamp_ranges()
	if has_gun:
		_work_gun(dt)
	var v: float = sail_speed(speed, controls.throttle, dt)
	# It moves along the way it faced as the tick began, and turns as it goes.
	var ahead: Vector3 = level_ahead()
	var to_x: float = ground_x + ahead.x * v * dt
	var to_z: float = ground_z + ahead.z * v * dt
	if v != 0.0 and ashore(world, to_x, to_z, ahead, v):
		aground = true
		speed = 0.0
		return
	aground = false
	speed = v
	if v != 0.0:
		heading = wrapf(heading + rudder_turn(controls.steer, v) * dt, -PI, PI)
		ground_x = to_x
		ground_z = to_z
		position = Vector3(ground_x, SEA_LEVEL, ground_z)
