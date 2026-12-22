## An infantry squad's leader (Front Line piece 12): he takes his squad where
## the wave's commander (column.gd) tells him, through the squad's own
## controls (drive_input.gd), the same ones a player would use: on foot to a
## point, at a walk or a run, turning to face it and easing to a stop there;
## and he holds the buttons he's told to hold (cover, dig, spread out, get off
## the vehicle they ride, get on the one beside them). His squad's
## anti-tank weapon is the gunner's (gunner.gd), as a vehicle's gun is.
##
## He reads only his own squad: where it is, the way it faces and whether
## it's riding. Nothing else he does reaches the world.
##
## A leader is an input source like a driver: the tick history records his
## squad's controls, so replays and rewinds re-drive them.
extends RefCounted

const DriveInput = preload("res://sim/drive_input.gd")

## He counts his squad there once its middle is this near the point, m, and
## eases its pace down over this much more.
const THERE_M: float = 2.0
const EASE_M: float = 8.0
## He turns his men hard for this far off their way, radians, and less for
## less; turned more than a right angle off it, they turn before they go.
const TURN_FULL: float = 0.5
## Riding, his men get off a vehicle once it goes slower than this, m/s: once
## it has stopped.
const STOPPED_M_S: float = 0.5

## His squad (squad.gd).
var squad: RefCounted = null
## Where he is taking it, [x, z] on the ground, or null to stay where it is;
## and whether at a run.
var goal: Variant = null
var running: bool = false
## The buttons he holds.
var held: int = 0
var _drive := DriveInput.new()


## Takes charge of a squad.
func lead(body: RefCounted) -> RefCounted:
	squad = body
	return self


## Takes the squad to a point on the ground, at a run or a walk.
func go_to(x: float, z: float, run: bool) -> void:
	goal = Vector2(x, z)
	running = run


## Keeps the squad where it is.
func stay() -> void:
	goal = null


## How far the squad's middle is from where he's taking it, m (0 staying).
func distance_left() -> float:
	if goal == null:
		return 0.0
	return Vector2(squad.position.x, squad.position.z).distance_to(goal)


## Whether the squad is where he's taking it (or staying), on foot.
func there() -> bool:
	return squad.riding < 0 and distance_left() <= THERE_M


## This tick's controls: pace and turn toward the point, and the buttons held.
## The gunner lays the weapon over these.
func control() -> RefCounted:
	_drive.throttle = 0.0
	_drive.steer = 0.0
	_drive.brake = 0.0
	_drive.traverse = 0.0
	_drive.elevate = 0.0
	_drive.buttons = held
	if squad.wrecked or squad.riding >= 0 or goal == null:
		return _drive
	var to: Vector2 = goal - Vector2(squad.position.x, squad.position.z)
	var d: float = to.length()
	if d <= THERE_M:
		return _drive
	var off: float = wrapf(atan2(to.x, -to.y) - squad.heading, -PI, PI)
	_drive.steer = clampf(off / TURN_FULL, -1.0, 1.0)
	var pace: float = 1.0 if running else 0.5
	# Easing down toward a stop short of the point, so it gets there.
	_drive.throttle = pace * clampf((d - 0.5 * THERE_M) / EASE_M, 0.0, 1.0) * maxf(cos(off), 0.0)
	return _drive
