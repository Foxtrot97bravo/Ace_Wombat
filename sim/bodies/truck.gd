## A truck drone: a ground target. It has no driver yet, so for now it stands
## where it's parked. Its hitbox is one box, and it has the structure a blast
## takes away: a truck with none left is wrecked. A wreck still stands, so a
## bomb can still strike it.
extends RefCounted

const STATE_SIZE: int = 6

## Its kind's name in the data.
var id: String = ""
var name: String = ""
## The middle of its base, on the ground, and the way it faces: radians from
## north (-z), clockwise seen from above.
var position := Vector3.ZERO
var heading: float = 0.0:
	set(value):
		heading = value
		_turn_count += 1
## How many times its heading has been set (and a vehicle's up,
## vehicle.gd): what a vehicle works out from them stands until it changes.
var _turn_count: int = 0
## Half its width, height and length (m).
var half := Vector3(1.25, 1.5, 3.5)
var strength: float = 100.0
var structure: float = 100.0
var wrecked: bool = false


func configure(truck_id: String, data: Dictionary) -> RefCounted:
	id = truck_id
	name = String(data.get("name", truck_id))
	var size: Array = data["size_m"]
	half = Vector3(float(size[0]), float(size[1]), float(size[2])) * 0.5
	strength = float(data["structure"])
	structure = strength
	wrecked = false
	return self


## Parks it whole, with its base at a point, facing a heading.
func park(at: Vector3, facing: float) -> void:
	position = at
	heading = facing
	structure = strength
	wrecked = false


func orientation() -> Quaternion:
	return Quaternion(Vector3.UP, -heading)


## The middle of its box.
func centre() -> Vector3:
	return position + Vector3(0.0, half.y, 0.0)


## A world point in the box's own axes, from its middle.
func local(point: Vector3) -> Vector3:
	return orientation().inverse() * (point - centre())


## Metres from a world point to its box; 0 inside.
func distance_to(point: Vector3) -> float:
	var q: Vector3 = local(point).abs() - half
	return Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length()


## The point of its box nearest a world point.
func nearest_point(point: Vector3) -> Vector3:
	var p: Vector3 = local(point)
	var inside := Vector3(clampf(p.x, -half.x, half.x), clampf(p.y, -half.y, half.y), clampf(p.z, -half.z, half.z))
	return centre() + orientation() * inside


## Where a straight path from a to b first enters its box: the fraction of
## the way from a to b, or -1 if it never does. A path that starts inside is
## in it at 0.
func first_hit(a: Vector3, b: Vector3) -> float:
	return enters(local(a), local(b))


## A world point in the box's own axes, from its middle, as the box stood
## `share` of the way through this tick. A parked truck stands still.
func local_at(point: Vector3, share: float) -> Vector3:
	return local(point)


## The point of its box nearest a world point, as the box stood `share` of
## the way through this tick.
func nearest_point_at(point: Vector3, share: float) -> Vector3:
	return nearest_point(point)


## The part of its box out in the open, all of it for a truck drone, which
## takes no cover: its half extents, and a world point in that part's own
## axes, from its middle, as it stood `share` of the way through this tick.
func exposed_half() -> Vector3:
	return half


func exposed_local_at(point: Vector3, share: float) -> Vector3:
	return local_at(point, share)


## Where a straight path between two points in the box's own axes first
## enters the box: the fraction of the way, or -1.
func enters(start: Vector3, end: Vector3) -> float:
	var step: Vector3 = end - start
	var lo: float = 0.0
	var hi: float = 1.0
	for axis in 3:
		if absf(step[axis]) < 1e-12:
			if absf(start[axis]) > half[axis]:
				return -1.0
			continue
		var s0: float = (-half[axis] - start[axis]) / step[axis]
		var s1: float = (half[axis] - start[axis]) / step[axis]
		lo = maxf(lo, minf(s0, s1))
		hi = minf(hi, maxf(s0, s1))
		if hi < lo:
			return -1.0
	return lo


## Takes damage. With no structure left, it's wrecked.
func take_hit(amount: float) -> void:
	if wrecked:
		return
	structure = maxf(structure - amount, 0.0)
	wrecked = structure <= 0.0


func write_state(out: PackedFloat64Array) -> void:
	for value in [position.x, position.y, position.z, heading, structure, 1.0 if wrecked else 0.0]:
		out.append(value)


func read_state(src: PackedFloat64Array, offset: int) -> int:
	position = Vector3(src[offset], src[offset + 1], src[offset + 2])
	heading = src[offset + 3]
	structure = src[offset + 4]
	wrecked = src[offset + 5] != 0.0
	return offset + STATE_SIZE
