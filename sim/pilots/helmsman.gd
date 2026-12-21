## A ship's helmsman (Prototype missions: Front Line): sails a ship through
## its controls only (drive_input.gd), the throttle and the rudder, as a
## driver drives a vehicle. It either sails a route of [x, z] points to its
## end, or keeps station on a spot set from a guide ship (another ship it
## sails with), whether the guide is moving or holding its own spot.
##
## It steers for a point a little way ahead of it, along the route or ahead
## of its station, through the circle that point needs, which its rudder can
## turn no tighter than its tactical diameter; a point behind it, it turns
## hard over toward. It holds a speed with its throttle, the push that holds
## that speed against the water's drag and a little more to close any gap,
## and slows in time to stop where it's going, going astern to stop sooner
## than the drag alone would. Close enough to a still station, it stops
## there.
extends RefCounted

const DriveInput = preload("res://sim/drive_input.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

## The point it steers for: this many seconds ahead at its speed, but no
## nearer and no farther than these (m).
const AIM_SECONDS: float = 20.0
const AIM_NEAREST_M: float = 150.0
const AIM_FARTHEST_M: float = 800.0
## The throttle it adds per m/s it's short of the speed it wants, and takes
## off per m/s it's over, going astern (harder: a heavy ship slows slowly).
const THROTTLE_GAIN: float = 0.5
const SLOWING_GAIN: float = 3.0
## It plans its stops on going astern at this share of what its propellers
## push astern at a standstill, to stop with room to spare.
const STOP_SHARE: float = 0.6
## A still station: within this many metres it stops there; keeping station
## on a moving guide, it closes a gap along the guide's way at this many m/s
## per metre (no faster than its cruising speed).
const HOLD_M: float = 60.0
const CLOSE_PER_M: float = 0.02
## A guide slower than this (m/s) counts as holding its spot.
const STILL_M_S: float = 0.5

var drive := DriveInput.new()
## The speed it cruises at (m/s).
var speed: float = 8.0
## Sailing a route: its line (a road driver's, for the geometry), and how
## far along it the ship is.
var route := PackedVector2Array()
var along: float = 0.0
var _line: RefCounted = RoadDriver.new()
## Keeping station: the guide ship, and the station: metres to the guide's
## right (x) and ahead of it (y); the station turns as the guide turns.
var guide: RefCounted = null
var offset := Vector2.ZERO


## Sails a route of [x, z] points to its end, from wherever along it its ship
## is nearest.
func sail_route(points: Array, ship: RefCounted) -> void:
	guide = null
	var line: Array = RoadDriver.line_of(points)
	route = line[0]
	_line.follow_line(line, ship)
	along = _line.along


## Keeps station on a guide ship: `right` metres to its right and `ahead`
## metres ahead of it (behind and left if negative).
func keep_station(on: RefCounted, right: float, ahead: float) -> void:
	guide = on
	offset = Vector2(right, ahead)
	route = PackedVector2Array()


## Where its station is now, on the map: [x, z].
func station() -> Vector2:
	var h: float = guide.heading
	var forward := Vector2(sin(h), -cos(h))
	var right := Vector2(cos(h), sin(h))
	return Vector2(guide.ground_x, guide.ground_z) + right * offset.x + forward * offset.y


## Works out this tick's controls for its ship. Returns the DriveInput.
func control(ship: RefCounted) -> RefCounted:
	drive.clear()
	if ship.wrecked:
		return drive
	var here := Vector2(ship.ground_x, ship.ground_z)
	var v: float = ship.speed
	var aim := Vector2.ZERO
	var wanted: float = 0.0
	if guide != null:
		var spot: Vector2 = station()
		var moving: bool = not guide.wrecked and absf(guide.speed) > STILL_M_S
		if moving:
			# Ahead of its station along the guide's way, at the guide's speed,
			# closing any gap along it.
			var way := Vector2(sin(guide.heading), -cos(guide.heading))
			var reach: float = clampf(AIM_SECONDS * absf(v), AIM_NEAREST_M, AIM_FARTHEST_M)
			aim = spot + way * reach
			wanted = _station_speed(guide.speed, (spot - here).dot(way))
		else:
			var gap: float = here.distance_to(spot)
			if gap <= HOLD_M:
				_hold_still(ship, v)
				return drive
			aim = spot
			wanted = minf(speed, _stopping_speed(ship, gap - HOLD_M * 0.5))
	elif route.size() >= 2:
		along = _line.nearest_along(here)
		var reach: float = clampf(AIM_SECONDS * absf(v), AIM_NEAREST_M, AIM_FARTHEST_M)
		aim = _line.point_at(along + reach)
		var left: float = _line.length() - along
		wanted = minf(speed, _stopping_speed(ship, left))
		if left <= HOLD_M * 0.5:
			_hold_still(ship, v)
			return drive
	else:
		_hold_still(ship, v)
		return drive
	_steer_for(ship, here, aim)
	_throttle_for(ship, v, wanted)
	return drive


## The speed that keeps station on a moving guide: the guide's, and a little
## more for each metre its station is ahead of it along the guide's way (less
## if behind), no faster than it cruises.
func _station_speed(guide_speed: float, behind: float) -> float:
	return clampf(guide_speed + CLOSE_PER_M * behind, 0.0, speed)


## The fastest it can be going and still stop within `room` metres, going
## astern at STOP_SHARE of its push astern at a standstill.
func _stopping_speed(ship: RefCounted, room: float) -> float:
	var slowing: float = STOP_SHARE * ship.astern_share * ship.thrust_most / ship.mass_moving
	return sqrt(2.0 * slowing * maxf(room, 0.0))


## Rudder for the circle that reaches a point from where it is and the way it
## faces: hard over toward a point behind it.
func _steer_for(ship: RefCounted, here: Vector2, aim: Vector2) -> void:
	var to_aim: Vector2 = aim - here
	var off: float = wrapf(atan2(to_aim.x, -to_aim.y) - ship.heading, -PI, PI)
	if absf(off) > PI * 0.5:
		drive.steer = 1.0 if off >= 0.0 else -1.0
		return
	var curvature: float = 2.0 * sin(off) / maxf(to_aim.length(), 1.0)
	drive.steer = clampf(curvature * ship.turn_radius, -1.0, 1.0)


## Throttle for a speed: the push that holds it against the water's drag,
## and a little more for each m/s it's short, or less, going astern, for each
## m/s it's over.
func _throttle_for(ship: RefCounted, v: float, wanted: float) -> void:
	var hold: float = 0.0
	if wanted > 0.0:
		hold = ship.water_drag * wanted * wanted / minf(ship.power / wanted, ship.thrust_most)
	var short: float = wanted - v
	drive.throttle = clampf(hold + (THROTTLE_GAIN if short >= 0.0 else SLOWING_GAIN) * short, -1.0, 1.0)


## Stops where it is: the push that takes all its way off this tick, as far
## as its propellers have it (astern going ahead, ahead going astern).
func _hold_still(ship: RefCounted, v: float) -> void:
	drive.steer = 0.0
	if v == 0.0:
		drive.throttle = 0.0
		return
	var needed: float = ship.water_drag * v * absf(v) - v * ship.mass_moving / SimConstants.DT
	var most: float = minf(ship.power / maxf(absf(v), 0.01), ship.thrust_most)
	if needed < 0.0:
		most *= ship.astern_share
	drive.throttle = clampf(needed / most, -1.0, 1.0)
