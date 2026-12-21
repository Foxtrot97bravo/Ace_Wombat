## Wrecks in the way: every wrecked vehicle, ship or site stands where it died,
## and nothing driving can go through one. Each is its box seen from above, a
## footprint about the ground point it last stood on, turned to its heading.
## A vehicle whose tick's move or turn would take it into a wreck it wasn't
## already touching doesn't make it: it stays as it was, and stops dead
## (vehicle.gd's drive). Drivers who see one on their way ahead steer round
## it (road_driver.gd).
##
## The world gathers them whenever one is wrecked (gather), and structures.gd
## hands the native surfaces each footprint, as it does the craters, for the
## native drive (ground_surfaces.cpp's in_the_way and overlaps are this
## file's, line for line); version changes with every gathering.
extends RefCounted

## Each footprint's numbers in _feet, in this order: its ground point (x, z),
## the sine and cosine of its heading, and its half width and half length, m.
const FIELDS: int = 6
## The buckets' width for near, m.
const BUCKET: float = 50.0

## Changes whenever the wrecks are gathered anew.
var version: int = 0
var _feet := PackedFloat64Array()
## Vector2i bucket -> PackedInt32Array of the footprints reaching into it.
var _buckets: Dictionary = {}
## near's marks: the last query each wreck was found in, so it's found once.
var _marks := PackedInt32Array()
var _query: int = 0


## How many wrecks there are.
func count() -> int:
	return int(_feet.size() / float(FIELDS))


## Wreck `index`'s numbers, FIELDS of them.
func foot(index: int) -> PackedFloat64Array:
	return _feet.slice(index * FIELDS, (index + 1) * FIELDS)


## Gathers every wrecked body among these, in their order.
func gather(bodies: Array) -> void:
	_feet = PackedFloat64Array()
	_buckets = {}
	version += 1
	for body in bodies:
		if body.wrecked:
			add(body.ground_x, body.ground_z, body.heading, body.half.x, body.half.z)


## A wreck at a ground point, turned to a heading, this wide and long by half.
func add(x: float, z: float, heading: float, half_x: float, half_z: float) -> void:
	var index: int = count()
	for value in [x, z, sin(heading), cos(heading), half_x, half_z]:
		_feet.append(value)
	var reach: float = sqrt(half_x * half_x + half_z * half_z)
	var lo := Vector2i(floori((x - reach) / BUCKET), floori((z - reach) / BUCKET))
	var hi := Vector2i(floori((x + reach) / BUCKET), floori((z + reach) / BUCKET))
	for bx in range(lo.x, hi.x + 1):
		for bz in range(lo.y, hi.y + 1):
			var key := Vector2i(bx, bz)
			if not _buckets.has(key):
				_buckets[key] = PackedInt32Array()
			var list: PackedInt32Array = _buckets[key]
			list.append(index)
			_buckets[key] = list


## Whether a footprint moving from one place and heading to another, this
## wide and long by half, goes into a wreck it wasn't touching before.
func in_the_way(x0: float, z0: float, heading0: float, x1: float, z1: float, heading1: float, half_x: float,
		half_z: float) -> bool:
	if _feet.is_empty():
		return false
	var s0: float = sin(heading0)
	var c0: float = cos(heading0)
	var s1: float = sin(heading1)
	var c1: float = cos(heading1)
	for w in count():
		if overlaps(w, x1, z1, s1, c1, half_x, half_z) and not overlaps(w, x0, z0, s0, c0, half_x, half_z):
			return true
	return false


## Whether wreck `w` overlaps a footprint about a point, its heading's sine
## and cosine given, this wide and long by half: no axis of either box keeps
## them apart.
func overlaps(w: int, x: float, z: float, s: float, c: float, half_x: float, half_z: float) -> bool:
	var o: int = w * FIELDS
	var dx: float = _feet[o] - x
	var dz: float = _feet[o + 1] - z
	var ws: float = _feet[o + 2]
	var wc: float = _feet[o + 3]
	var wx: float = _feet[o + 4]
	var wz: float = _feet[o + 5]
	# Quick check: too far apart for the boxes' corners to meet.
	var reach: float = sqrt(half_x * half_x + half_z * half_z) + sqrt(wx * wx + wz * wz)
	if dx * dx + dz * dz > reach * reach:
		return false
	# Each box's right (cos, sin) and ahead (sin, -cos).
	for axis in [[c, s], [s, -c], [wc, ws], [ws, -wc]]:
		var nx: float = axis[0]
		var nz: float = axis[1]
		var own: float = half_x * absf(c * nx + s * nz) + half_z * absf(s * nx - c * nz)
		var theirs: float = wx * absf(wc * nx + ws * nz) + wz * absf(ws * nx - wc * nz)
		if absf(dx * nx + dz * nz) > own + theirs:
			return false
	return true


## The wrecks whose footprints may reach within `reach` m of a point (by the
## buckets they're filed in), each once, in their order.
func near(x: float, z: float, reach: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	if _feet.is_empty():
		return found
	var lo := Vector2i(floori((x - reach) / BUCKET), floori((z - reach) / BUCKET))
	var hi := Vector2i(floori((x + reach) / BUCKET), floori((z + reach) / BUCKET))
	_query += 1
	if _marks.size() != count():
		_marks.resize(count())
		_marks.fill(0)
	for bx in range(lo.x, hi.x + 1):
		for bz in range(lo.y, hi.y + 1):
			var key := Vector2i(bx, bz)
			if _buckets.has(key):
				for w in _buckets[key]:
					if _marks[w] != _query:
						_marks[w] = _query
						found.append(w)
	found.sort()
	return found
