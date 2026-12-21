## Craters: every bomb, rocket and shell that bursts on open ground, a road or
## sand leaves one, and it stays for the match. A vehicle driving through one
## drives on broken ground (its ground table's "crater" numbers), and a crew
## can take cover in one as on open ground. Each crater is a disc about where
## the burst struck, as wide as its type digs (bomb_type.gd's crater), filed
## by bucket as the roads are, so a point checks only the craters near it.
## Nothing else finds a crater: a jet on the ground, a burst or a sight line
## meets the ground as it was.
##
## structures.gd hands the native surfaces every crater as it's left
## (ground_surfaces.cpp's add_crater and on_crater are this file's add and
## on, line for line); version changes whenever the craters are set anew
## rather than added to, so it hands them all over again.
extends RefCounted

## The buckets' width, m.
const BUCKET: float = 25.0
## How far above the ground under it a burst may be and still dig, m: a burst
## higher is on something standing there.
const ON_GROUND_M: float = 2.0
## Where a crater may be dug.
const DUG_IN: Array = ["ground", "road", "sand"]

## Changes whenever the craters are set anew (read_state).
var version: int = 0
## Each crater's x, z and radius, in the order they were left.
var _discs := PackedFloat64Array()
## Vector2i bucket -> PackedInt32Array of the craters reaching into it.
var _buckets: Dictionary = {}


## How many craters there are.
func count() -> int:
	return int(_discs.size() / 3.0)


## Crater `index`'s [x, z, radius].
func disc(index: int) -> Array:
	var b: int = index * 3
	return [_discs[b], _discs[b + 1], _discs[b + 2]]


## Leaves a crater of this radius about (x, z), after the others.
func add(x: float, z: float, radius: float) -> void:
	var index: int = count()
	_discs.append(x)
	_discs.append(z)
	_discs.append(radius)
	var lo := Vector2i(floori((x - radius) / BUCKET), floori((z - radius) / BUCKET))
	var hi := Vector2i(floori((x + radius) / BUCKET), floori((z + radius) / BUCKET))
	for bx in range(lo.x, hi.x + 1):
		for bz in range(lo.y, hi.y + 1):
			var key := Vector2i(bx, bz)
			if not _buckets.has(key):
				_buckets[key] = PackedInt32Array()
			var list: PackedInt32Array = _buckets[key]
			list.append(index)
			_buckets[key] = list


## Whether a point is in a crater: within the radius of one about it.
func on(x: float, z: float) -> bool:
	if _discs.is_empty():
		return false
	var key := Vector2i(floori(x / BUCKET), floori(z / BUCKET))
	if not _buckets.has(key):
		return false
	for index in _buckets[key]:
		var b: int = index * 3
		var dx: float = x - _discs[b]
		var dz: float = z - _discs[b + 1]
		var r: float = _discs[b + 2]
		if dx * dx + dz * dz <= r * r:
			return true
	return false


## Leaves a crater for each burst in `ends` (the world's bomb_ends or
## rocket_ends this tick) that struck the ground: no truck, vehicle or jet,
## on open ground, a road or sand, no higher than ON_GROUND_M above it, of a
## type that digs one.
func leave(world: RefCounted, ends: Array) -> void:
	for end in ends:
		if int(end["truck"]) >= 0 or int(end["vehicle"]) >= 0 or int(end["jet"]) >= 0:
			continue
		var size: float = end["bomb"].type.crater
		if size <= 0.0:
			continue
		var at: Vector3 = end["at"]
		var under: Array = world.structures.surface_at(at.x, at.z, world.terrain)
		if not DUG_IN.has(under[1]) or at.y > float(under[0]) + ON_GROUND_M:
			continue
		add(at.x, at.z, 0.5 * size)


func write_state(out: PackedFloat64Array) -> void:
	out.append(float(count()))
	out.append_array(_discs)


## Reads what write_state wrote, from `offset`; returns the offset after it.
func read_state(src: PackedFloat64Array, offset: int) -> int:
	var n: int = int(src[offset])
	offset += 1
	_discs = PackedFloat64Array()
	_buckets = {}
	version += 1
	for i in n:
		var b: int = offset + i * 3
		add(src[b], src[b + 1], src[b + 2])
	return offset + n * 3
