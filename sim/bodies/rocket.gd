## A rocket off a pod: a bomb with a motor. It leaves the pod pointing along
## the jet's nose, turned a little off it by its own spread, and for its
## type's motor_ticks its motor pushes it along that line (its axis) while
## gravity and drag work on it as on a bomb. Then it coasts like a bomb until
## it strikes the ground, a structure, a truck or a jet (sim_world.gd), never
## on a timer.
extends "res://sim/bodies/bomb.gd"

const GunType = preload("res://sim/bodies/gun_type.gd")

## Rockets draw their spread the way rounds do (gun_type.gd), from their own
## number, offset so rocket 5 and round 5 don't spread alike.
const SPREAD_SALT: int = 1 << 30

## The way it pointed leaving the pod, which its motor pushes along.
var axis := Vector3.FORWARD
## Ticks of motor left.
var burn: int = 0


## Fires it from a pod: where it is, how fast it's going, and the way it
## points.
func fire(rocket_id: int, rocket_type: RefCounted, index: int, from_jet: int, at: Vector3, start_velocity: Vector3,
		pointing: Vector3) -> void:
	drop(rocket_id, rocket_type, index, from_jet, at, start_velocity)
	axis = pointing.normalized()
	burn = rocket_type.motor_ticks


## A bomb's acceleration, plus the motor's push along its axis while it burns.
func acceleration(air: Vector3, altitude: float) -> Vector3:
	var a: Vector3 = super(air, altitude)
	if burn > 0:
		a += axis * type.motor_push
	return a


## One tick as a bomb's, the motor burning through it if any is left.
func step(world: RefCounted) -> void:
	super(world)
	if burn > 0:
		burn -= 1


func write_state(out: PackedFloat64Array) -> void:
	super(out)
	for value in [axis.x, axis.y, axis.z, float(burn)]:
		out.append(value)


func read_state(src: PackedFloat64Array, offset: int) -> int:
	var at: int = super(src, offset)
	axis = Vector3(src[at], src[at + 1], src[at + 2])
	burn = int(src[at + 3])
	return at + 4


## How far a rocket leaves its pod turned off the nose, radians right and up:
## a Gaussian spread of `sigma`, drawn from the rocket's number alone so a
## replay spreads every rocket the same.
static func spread(rocket_id: int, sigma: float) -> Vector2:
	return GunType.spread(rocket_id + SPREAD_SALT, sigma)
