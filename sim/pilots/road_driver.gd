## A ground vehicle's driver: it follows a route, a road's centre line or
## several joined, at a speed, through the same DriveInput a player would
## use. The throttle and brakes hold its speed, slowing for the bends ahead
## and to keep its gap behind the vehicle in front; the steering keeps it on
## the line, aiming at a point a little way along it, as drivers do. Told to
## keep to a verge (lane), it drives the same way on a line that far to the
## right of the route (to the left if less than zero), off the road, and
## plans for the grip of open ground there. A wreck on its way ahead
## (wrecks.gd) it steers round, out to whichever side of it puts it least far
## from its line on dry ground, and back once past. It reads
## only what a driver could: its own vehicle's speed, place and heading, the
## road ahead and the wrecks and ground on it, and the vehicle in front of
## it. It never moves the vehicle any other way.
##
## Drivers are input sources like pilots: the tick history records what they
## did, so replays and rewinds re-drive the recorded inputs.
extends RefCounted

const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Native = preload("res://sim/native.gd")

## It takes bends at no more than this share of its grip sideways, and looks
## for them this far ahead, at least, or as far as it needs to slow for them.
const BEND_GRIP_SHARE: float = 0.35
const BEND_LOOK_M: float = 60.0
## How hard it works the throttle and the brakes on a speed error (per m/s),
## and how fast the throttle it needs to hold a speed builds up.
const THROTTLE_GAIN: float = 0.25
const TRIM_RATE: float = 0.08
const BRAKE_GAIN: float = 0.3
## Over its speed by more than this, m/s, it brakes.
const BRAKE_OVER: float = 0.8
## Following: it closes on the vehicle ahead at most this much faster than
## it, m/s per metre of gap to make up.
const CLOSING_GAIN: float = 0.25
## It plans to stop at the end of its route braking at this share of its
## grip.
const STOP_GRIP_SHARE: float = 0.25
## Fallen behind the vehicle it follows, it may go this much faster than its
## speed, as a share of it, to close up again.
const CATCH_UP_SHARE: float = 0.15
## With the point it aims at behind it (a route that now runs back the way it
## came), it turns about, hard over and no faster than this, m/s.
const TURN_ABOUT_SPEED: float = 4.0
## Wrecks: it looks this far ahead for them at least, m, or as far as it
## needs to stop and this much more; passes them with this much room either
## side of its vehicle, m; and looks again every this many ticks.
const WRECK_LOOK_M: float = 60.0
const WRECK_MARGIN_M: float = 30.0
const WRECK_ROOM_M: float = 2.0
const WRECK_CHECK_TICKS: int = 12
## nearest_along's grid over the route's segments: its cells' size, m, and
## how many rings of cells it searches before falling back to every segment.
const GRID_CELL_M: float = 250.0
const GRID_RINGS: int = 24
## The parts of control and nearest_along the native follower
## (route_follower.cpp) does as this script does them: a driver whose script
## changes any works them in GDScript.
const NATIVE_CONTROL_PARTS: Array = ["_project", "bend", "point_at", "heading_at", "length", "_find",
		"_steer_for", "_turns_of", "_build_grid"]

## One native follower for every driver, set up with these numbers, or null
## without the module; and whether it has been looked for.
static var _follower: Object = null
static var _follower_sought: bool = false

var drive := DriveInput.new()
## The speed it drives at, m/s, when nothing slows it.
var speed: float = 10.0
## How far ahead along the route it aims: this many seconds at its speed, but
## never nearer or farther than these, m.
var aim_seconds: float = 1.6
var aim_nearest: float = 12.0
var aim_farthest: float = 60.0
## The vehicle in front of it, and the gap to keep behind it, m (front of
## this one to the back of that one, along the route).
var leader: RefCounted = null
var leader_driver: RefCounted = null
var gap: float = 40.0
## A line along the route it stops at with its front, or INF.
var stop_at: float = INF
## Whether it has pulled off the road (pull_off).
var pulled_off: bool = false
## How far to the right of the route's line it drives, m (left if less than
## zero): 0 on the road, out on a verge otherwise.
var lane: float = 0.0
## The world whose wrecks and ground it sees on its way (column.gd hands it
## over), or null for a driver that minds none. How far it has swerved off
## its lane round a wreck, m (right if more than zero), and how far along it
## holds that till.
var world: RefCounted = null
var swerve: float = 0.0
var _swerve_until: float = -INF
var _wreck_check: int = 0

## The route: points (x, z) and each one's distance along it. Setting the
## points drops the bends worked out for the old ones.
var route := PackedVector2Array():
	set(value):
		route = value
		_turns = PackedFloat64Array()
var _along := PackedFloat64Array()
## How sharply the route turns at each of its points, 1/m (bend), worked out
## once for the route (0 at its ends).
var _turns := PackedFloat64Array()
## How far along the route it is: its last place, projected on the line.
var along: float = 0.0
var _trim: float = 0.0
var _segment: int = 0
## The route's segments by grid cell (Vector2i -> PackedInt32Array), built the
## first time nearest_along is asked after the route was set.
var _grid: Dictionary = {}
## Whether its script changes a part of control: 1 or 0, or -1 until asked.
var _parts_changed: int = -1


## Sets the route from [x, z] points, and finds where along it a vehicle is.
func follow(points: Array, vehicle: RefCounted) -> void:
	follow_line(line_of(points), vehicle)


## A route's line from [x, z] points: [its points, each one's distance along
## it, how sharply it turns at each]. Drivers on the same route can share one
## (follow_line).
static func line_of(points: Array) -> Array:
	var at := PackedVector2Array()
	var alongs := PackedFloat64Array()
	at.resize(points.size())
	alongs.resize(points.size())
	var total: float = 0.0
	for i in points.size():
		var p := Vector2(float(points[i][0]), float(points[i][1]))
		if i > 0:
			total += p.distance_to(at[i - 1])
		at[i] = p
		alongs[i] = total
	return [at, alongs, _turns_of(at)]


## How sharply a route turns at each of its points: the turn there over the
## spans beside it, 1/m; 0 at its ends.
static func _turns_of(at: PackedVector2Array) -> PackedFloat64Array:
	var turns := PackedFloat64Array()
	turns.resize(at.size())
	for i in range(1, at.size() - 1):
		var a: Vector2 = at[i] - at[i - 1]
		var b: Vector2 = at[i + 1] - at[i]
		var turn: float = absf(wrapf(atan2(b.x, -b.y) - atan2(a.x, -a.y), -PI, PI))
		turns[i] = turn / maxf((a.length() + b.length()) * 0.5, 1e-6)
	return turns


## Sets the route from a line (line_of), and finds where along it a vehicle is:
## natively, where the module is loaded and its script works it out as this
## one does, to the same answer.
func follow_line(line: Array, vehicle: RefCounted) -> void:
	route = line[0]
	_along = line[1]
	if line.size() > 2:
		_turns = line[2]
	_grid = {}
	_segment = 0
	if route.size() >= 2 and _along.size() == route.size() and _follows_natively():
		var out: PackedFloat64Array = _follower.nearest(route, _along, vehicle.ground_x, vehicle.ground_z, along,
				_segment)
		along = out[0]
		_segment = int(out[1])
	else:
		along = _project(Vector2(vehicle.ground_x, vehicle.ground_z), 0, route.size() - 1)
	_trim = 0.0
	swerve = 0.0
	_swerve_until = -INF
	# Drivers look for wrecks on ticks of their own, by where they start, so
	# a column's drivers don't all look on the same tick.
	_wreck_check = 1 + posmod(int(vehicle.ground_x) * 7 + int(vehicle.ground_z) * 13, WRECK_CHECK_TICKS)


## The route's length, m.
func length() -> float:
	return _along[_along.size() - 1] if not _along.is_empty() else 0.0


## The point on the route a distance along it (held at its ends).
func point_at(distance: float) -> Vector2:
	if distance <= 0.0:
		return route[0]
	if distance >= length():
		return route[route.size() - 1]
	var i: int = _find(distance)
	var span: float = _along[i + 1] - _along[i]
	return route[i].lerp(route[i + 1], (distance - _along[i]) / maxf(span, 1e-9))


## The way the route runs at a distance along it: a heading, radians from
## north, clockwise.
func heading_at(distance: float) -> float:
	var i: int = _find(clampf(distance, 0.0, length() - 1e-6))
	var d: Vector2 = route[i + 1] - route[i]
	return atan2(d.x, -d.y)


## The tightest bend between two distances along the route: its curvature,
## 1/m, from how much the route turns at each point over the spans beside it.
func bend(from: float, to: float) -> float:
	if _turns.size() != route.size():
		_turns = _turns_of(route)
	var tightest: float = 0.0
	var i: int = maxi(_find(clampf(from, 0.0, length() - 1e-6)), 1)
	while i < route.size() - 1 and _along[i] <= to:
		tightest = maxf(tightest, _turns[i])
		i += 1
	return tightest


## Works out this tick's controls for its vehicle. Returns the DriveInput.
## Natively where the module is loaded and its script works them as this one
## does, to the same answers.
func control(vehicle: RefCounted) -> RefCounted:
	_mind_wrecks(vehicle)
	if route.size() >= 2 and _along.size() == route.size() and _follows_natively():
		return _control_natively(vehicle)
	var here := Vector2(vehicle.ground_x, vehicle.ground_z)
	along = _project(here, maxi(_segment - 2, 0), mini(_segment + 4, route.size() - 1))
	var v: float = vehicle.speed
	var line: float = lane + swerve
	var grip: float = float(vehicle.cover("road" if line == 0.0 else "ground")["grip"]) * SimConstants.GRAVITY
	# The speed it wants: its own, slowed for the bends it can see coming and
	# to keep its gap.
	var stopping: float = v * v / (2.0 * maxf(grip * 0.5, 0.5))
	var curve: float = bend(along, along + maxf(BEND_LOOK_M, stopping + BEND_LOOK_M * 0.5))
	var wanted: float = speed
	if leader != null and leader_driver != null:
		var room: float = leader_driver.along - along - (leader.half.z + vehicle.half.z) - gap
		wanted = minf(speed * (1.0 + CATCH_UP_SHARE), maxf(leader.speed + CLOSING_GAIN * room, 0.0))
		# Closed up behind a vehicle that has stopped: it stops too.
		if room <= 0.5 and leader.speed < 0.5:
			wanted = 0.0
	if curve > 0.0:
		wanted = minf(wanted, sqrt(BEND_GRIP_SHARE * grip / curve))
	# It stops at the end of the route, or at a line it's told to stop at, its
	# front on the line.
	var left: float = minf(length(), stop_at) - along - vehicle.half.z
	wanted = minf(wanted, sqrt(2.0 * STOP_GRIP_SHARE * grip * maxf(left, 0.0)))
	if left <= 0.5:
		wanted = 0.0
	# The point it steers for, a little way along the line; behind it, it
	# turns about.
	var reach: float = clampf(aim_seconds * absf(v), aim_nearest, aim_farthest)
	var aim: Vector2 = point_at(along + reach)
	if line != 0.0:
		var h: float = heading_at(along + reach)
		aim += Vector2(cos(h), sin(h)) * line
	var to_aim: Vector2 = aim - here
	var off: float = wrapf(atan2(to_aim.x, -to_aim.y) - vehicle.heading, -PI, PI)
	var about: bool = absf(off) > PI * 0.5
	if about:
		wanted = minf(wanted, TURN_ABOUT_SPEED)
	# The throttle and brakes.
	var error: float = wanted - v
	if error < -BRAKE_OVER or wanted == 0.0:
		drive.throttle = 0.0
		drive.brake = clampf(-BRAKE_GAIN * error, 0.0, 1.0) if wanted > 0.0 else 1.0
		_trim = maxf(_trim - TRIM_RATE * SimConstants.DT, 0.0)
	else:
		_trim = clampf(_trim + TRIM_RATE * error * SimConstants.DT, 0.0, 1.0)
		drive.throttle = clampf(_trim + THROTTLE_GAIN * error, 0.0, 1.0)
		drive.brake = 0.0
	# The steering: toward that point, or hard over toward it turning about.
	if about:
		drive.steer = 1.0 if off >= 0.0 else -1.0
	else:
		var curvature: float = 2.0 * sin(off) / maxf(to_aim.length(), 1.0)
		drive.steer = _steer_for(vehicle, curvature, maxf(absf(v), 2.0), grip)
	return drive


## Whether control can run natively: the module has a follower, and this
## script works each part of control as road_driver.gd does.
func _follows_natively() -> bool:
	if _parts_changed < 0:
		_parts_changed = 0
		for part in NATIVE_CONTROL_PARTS:
			if Native.changes(get_script(), part):
				_parts_changed = 1
	if _parts_changed == 1:
		return false
	if not _follower_sought:
		_follower_sought = true
		_follower = Native.route_follower()
		if _follower != null:
			_follower.setup(PackedFloat64Array([BEND_GRIP_SHARE, BEND_LOOK_M, THROTTLE_GAIN, TRIM_RATE, BRAKE_GAIN,
					BRAKE_OVER, CLOSING_GAIN, STOP_GRIP_SHARE, CATCH_UP_SHARE, TURN_ABOUT_SPEED, SimConstants.DT]))
	return _follower != null


## control, natively: the same reading of its vehicle and the one in front.
func _control_natively(vehicle: RefCounted) -> RefCounted:
	if _turns.size() != route.size():
		_turns = _turns_of(route)
	var line: float = lane + swerve
	var grip: float = float(vehicle.cover("road" if line == 0.0 else "ground")["grip"]) * SimConstants.GRAVITY
	var following: bool = leader != null and leader_driver != null
	var out: PackedFloat64Array = _follower.control(route, _along, _turns, along, _segment, _trim, speed,
			aim_seconds, aim_nearest, aim_farthest, gap, stop_at, line, vehicle.ground_x, vehicle.ground_z,
			vehicle.speed, vehicle.heading, vehicle.half.z, grip, vehicle.tracked, vehicle.pivot_rate,
			vehicle.wheelbase, vehicle.steer_max, following, leader_driver.along if following else 0.0,
			leader.half.z if following else 0.0, leader.speed if following else 0.0)
	along = out[0]
	_segment = int(out[1])
	_trim = out[2]
	drive.throttle = out[3]
	drive.brake = out[4]
	drive.steer = out[5]
	return drive


## How far its vehicle is to the right of the route's line, m (left if less
## than zero), where it last was along it.
func off_line(vehicle: RefCounted) -> float:
	var h: float = heading_at(along)
	return (Vector2(vehicle.ground_x, vehicle.ground_z) - point_at(along)).dot(Vector2(cos(h), sin(h)))


## Whether it has closed up to its gap behind the vehicle it follows.
func closed_up(vehicle: RefCounted) -> bool:
	if leader == null or leader_driver == null:
		return false
	return leader_driver.along - along - (leader.half.z + vehicle.half.z) - gap <= 1.0


## Pulls off the road to one side (1 right, -1 left) and stops there, `off`
## m from the line: its route becomes a short path off the road, ahead and to
## the side, which it drives slowly to its end.
func pull_off(vehicle: RefCounted, side: float, off: float) -> void:
	var here := Vector2(vehicle.ground_x, vehicle.ground_z)
	var h: float = heading_at(along)
	var forward := Vector2(sin(h), -cos(h))
	var right := Vector2(cos(h), sin(h))
	var points: Array = []
	for step in [[0.0, 0.0], [15.0, 0.4], [35.0, 1.0], [50.0, 1.0]]:
		var p: Vector2 = here + forward * step[0] + right * side * off * step[1]
		points.append([p.x, p.y])
	follow(points, vehicle)
	lane = 0.0
	swerve = 0.0
	_swerve_until = -INF
	speed = minf(speed, 5.0)
	leader = null
	leader_driver = null
	stop_at = INF
	pulled_off = true


## Every WRECK_CHECK_TICKS, it looks along its way ahead for a wreck in the
## path of its line (its lane, swerved if it already is) and swerves to pass
## it, out to the line beside it, left or right, that leaves it the least far
## from its lane, on dry ground and clear of other wrecks; with neither side
## open it keeps its line, and the wreck stops it. Once past the last wreck it
## swerved for, it goes back to its lane.
func _mind_wrecks(vehicle: RefCounted) -> void:
	if world == null or route.size() < 2 or _along.size() != route.size():
		return
	_wreck_check -= 1
	if _wreck_check > 0:
		return
	_wreck_check = WRECK_CHECK_TICKS
	if swerve != 0.0 and along > _swerve_until:
		swerve = 0.0
	var wrecks: RefCounted = world.structures.wrecks
	if wrecks.count() == 0:
		return
	var v: float = vehicle.speed
	var look: float = maxf(WRECK_LOOK_M, v * v / (2.0 * STOP_GRIP_SHARE * SimConstants.GRAVITY) + WRECK_MARGIN_M)
	var width: float = vehicle.half.x + WRECK_ROOM_M
	for w in wrecks.near(vehicle.ground_x, vehicle.ground_z, look):
		var f: PackedFloat64Array = wrecks.foot(w)
		var place: Vector3 = _against_route(Vector2(f[0], f[1]), along - vehicle.half.z, along + look)
		if place.x < along - vehicle.half.z or place.x > along + look:
			continue
		# How wide and long it lies across the route's way there.
		var h: float = heading_at(place.x)
		var rx: float = cos(h)
		var rz: float = sin(h)
		var across: float = f[4] * absf(f[3] * rx + f[2] * rz) + f[5] * absf(f[2] * rx - f[3] * rz)
		var lengthwise: float = f[4] * absf(f[3] * rz - f[2] * rx) + f[5] * absf(f[2] * rz + f[3] * rx)
		var line: float = lane + swerve
		if absf(place.y - line) >= across + width:
			continue
		var best: float = NAN
		for side in [place.y - across - width, place.y + across + width]:
			if not _open_beside(vehicle, place.x, side) or (not is_nan(best) and absf(side - lane) >= absf(best - lane)):
				continue
			best = side
		if is_nan(best):
			continue
		swerve = best - lane
		_swerve_until = maxf(_swerve_until if swerve != 0.0 else -INF, place.x + lengthwise + vehicle.half.z + WRECK_ROOM_M)


## Whether a line this far right of the route (left if less than zero) is
## open beside a distance along it: dry ground there, some way back and a
## little way on, and its vehicle there clear of every wreck.
func _open_beside(vehicle: RefCounted, distance: float, off: float) -> bool:
	for back in [-20.0, -10.0, 0.0, 10.0]:
		var d: float = clampf(distance + back, 0.0, length())
		var h: float = heading_at(d)
		var p: Vector2 = point_at(d) + Vector2(cos(h), sin(h)) * off
		if world.structures.surface_at(p.x, p.y, world.terrain)[1] == "sea":
			return false
		var wrecks: RefCounted = world.structures.wrecks
		for w in wrecks.near(p.x, p.y, vehicle.half.length()):
			if wrecks.overlaps(w, p.x, p.y, sin(h), cos(h), vehicle.half.x, vehicle.half.z):
				return false
	return true


## Where a point lies against the route between two distances along it:
## (the distance along to its nearest point there, how far right of the line
## it is, left if less than zero, its distance from the line), leaving the
## driver's place on the route as it was.
func _against_route(p: Vector2, from: float, to: float) -> Vector3:
	var first: int = _find(clampf(from, 0.0, length()))
	var last: int = _find(clampf(to, 0.0, length()))
	var best: float = INF
	var out := Vector3(from, 0.0, INF)
	for i in range(first, last + 1):
		var a: Vector2 = route[i]
		var ab: Vector2 = route[i + 1] - a
		var span: float = ab.length()
		var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d: float = (a + ab * t).distance_squared_to(p)
		if d < best:
			best = d
			var u: Vector2 = ab / maxf(span, 1e-9)
			out = Vector3(_along[i] + span * t, (p - (a + ab * t)).dot(Vector2(-u.y, u.x)), sqrt(d))
	return out


## The steering that turns a vehicle on a curvature at a speed.
static func _steer_for(vehicle: RefCounted, curvature: float, at_speed: float, grip: float) -> float:
	if vehicle.tracked:
		var rate: float = at_speed * curvature
		return clampf(rate / minf(vehicle.pivot_rate, grip / at_speed), -1.0, 1.0)
	return clampf(atan(curvature * vehicle.wheelbase) / vehicle.steer_max, -1.0, 1.0)


## The distance along the route of the point on it nearest `p`, searching the
## segments from `first` to `last`.
func _project(p: Vector2, first: int, last: int) -> float:
	var best: float = INF
	var best_along: float = along
	for i in range(first, mini(last, route.size() - 1)):
		var a: Vector2 = route[i]
		var ab: Vector2 = route[i + 1] - a
		var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d: float = (a + ab * t).distance_squared_to(p)
		if d < best:
			best = d
			best_along = _along[i] + ab.length() * t
			_segment = i
	return best_along


## Where along the route a point lies, projected on its nearest segment:
## the same answer as projecting it on every segment (the first of any that
## tie), found through a grid of the segments, ring by ring of cells outward
## until nothing farther can be nearer; natively, where the module is loaded
## and its script works this as this one does, by projecting it on every
## segment, to the same answer.
func nearest_along(p: Vector2) -> float:
	if route.size() < 2:
		return along
	if _along.size() == route.size() and _follows_natively():
		var out: PackedFloat64Array = _follower.nearest(route, _along, p.x, p.y, along, _segment)
		_segment = int(out[1])
		return out[0]
	if _grid.is_empty():
		_build_grid()
	var home := Vector2i(floori(p.x / GRID_CELL_M), floori(p.y / GRID_CELL_M))
	var best: float = INF
	var best_i: int = -1
	var best_t: float = 0.0
	for ring in GRID_RINGS + 1:
		for cx in range(home.x - ring, home.x + ring + 1):
			for cz in range(home.y - ring, home.y + ring + 1):
				if maxi(absi(cx - home.x), absi(cz - home.y)) != ring:
					continue
				var cell: Variant = _grid.get(Vector2i(cx, cz))
				if cell == null:
					continue
				for i in cell:
					var a: Vector2 = route[i]
					var ab: Vector2 = route[i + 1] - a
					var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
					var d: float = (a + ab * t).distance_squared_to(p)
					if d < best or (d == best and i < best_i):
						best = d
						best_i = i
						best_t = t
		# Every segment not yet seen is at least this many rings of cells away.
		var reach: float = ring * GRID_CELL_M
		if best_i >= 0 and best < reach * reach:
			break
	if best_i < 0 or best > float(GRID_RINGS * GRID_CELL_M) * float(GRID_RINGS * GRID_CELL_M):
		return _project(p, 0, route.size() - 1)
	_segment = best_i
	return _along[best_i] + (route[best_i + 1] - route[best_i]).length() * best_t


func _build_grid() -> void:
	_grid = {}
	for i in route.size() - 1:
		var a: Vector2 = route[i]
		var b: Vector2 = route[i + 1]
		for cx in range(floori(minf(a.x, b.x) / GRID_CELL_M), floori(maxf(a.x, b.x) / GRID_CELL_M) + 1):
			for cz in range(floori(minf(a.y, b.y) / GRID_CELL_M), floori(maxf(a.y, b.y) / GRID_CELL_M) + 1):
				var key := Vector2i(cx, cz)
				if not _grid.has(key):
					_grid[key] = PackedInt32Array()
				var list: PackedInt32Array = _grid[key]
				list.append(i)
				_grid[key] = list


## The segment a distance along the route lies on.
func _find(distance: float) -> int:
	var lo: int = 0
	var hi: int = _along.size() - 2
	while lo < hi:
		var mid: int = (lo + hi + 1) >> 1
		if _along[mid] <= distance:
			lo = mid
		else:
			hi = mid - 1
	return lo
