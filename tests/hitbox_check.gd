## For tests: how far a point is from a jet's hitboxes, worked out the plain
## way, one point at a time, independently of the sim's own path maths in
## hitboxes.gd. The jet stood at (position, orientation).
extends RefCounted

## A wing prism's twelve edges, as pairs of corners (as in hitboxes.gd).
const EDGES: Array = [[0, 4], [1, 5], [2, 6], [3, 7], [0, 1], [2, 3], [0, 2], [1, 3], [4, 5], [6, 7], [4, 6], [5, 7]]


## Metres from a world point to the nearest of the jet's hitboxes; 0 inside.
static func distance(jet: RefCounted, point: Vector3, position: Vector3, orientation: Quaternion) -> float:
	return distance_from(jet, point - position, orientation)


## The same, given where the point is from the jet's centre in world axes.
static func distance_from(jet: RefCounted, offset: Vector3, orientation: Quaternion) -> float:
	var least: float = INF
	for d in part_distances_from(jet, offset, orientation):
		least = minf(least, d)
	return least


## Metres from a world point to each of the jet's parts (Hitboxes.Part order:
## centre, engine, left wing, right wing); 0 inside.
static func part_distances(jet: RefCounted, point: Vector3, position: Vector3, orientation: Quaternion) -> PackedFloat64Array:
	return part_distances_from(jet, point - position, orientation)


## The same, given where the point is from the jet's centre in world axes.
## Each capsule splits where its axis reaches the engine bay, and each box
## where it crosses into it; the parts ahead are the centre, aft the engine.
static func part_distances_from(jet: RefCounted, offset: Vector3, orientation: Quaternion) -> PackedFloat64Array:
	var hb: RefCounted = jet.hitboxes
	var p: Vector3 = orientation.inverse() * offset + jet.center_of_mass
	var out := PackedFloat64Array([INF, INF])
	for c in hb.capsules:
		var axis: Vector3 = c.to - c.from
		var split_u: float = (hb.engine_from_z - c.from.z) / axis.z if absf(axis.z) > 1e-9 else -1.0
		if split_u > 0.0 and split_u < 1.0:
			out = _capsule_half(out, p, c, axis, 0.0, split_u, hb.engine_from_z)
			out = _capsule_half(out, p, c, axis, split_u, 1.0, hb.engine_from_z)
		else:
			out = _capsule_half(out, p, c, axis, 0.0, 1.0, hb.engine_from_z)
	for blk in hb.blocks:
		var front: float = blk.centre.z - blk.half.z
		var back: float = blk.centre.z + blk.half.z
		if front < hb.engine_from_z and back > hb.engine_from_z:
			out = _box_span(out, p, blk, front, hb.engine_from_z, hb.engine_from_z)
			out = _box_span(out, p, blk, hb.engine_from_z, back, hb.engine_from_z)
		else:
			out = _box_span(out, p, blk, front, back, hb.engine_from_z)
	for w in hb.wings:
		out.append(_wing(p, w))
	return out


## A capsule's stretch from axis share lo to hi, against the part it's in.
static func _capsule_half(out: PackedFloat64Array, p: Vector3, c: Dictionary, axis: Vector3, lo: float, hi: float,
		engine_from_z: float) -> PackedFloat64Array:
	var mid: Vector3 = c.from + axis * (0.5 * (lo + hi))
	var part: int = 1 if mid.z > engine_from_z else 0
	var u: float = 0.0
	if axis.length_squared() > 1e-12:
		u = clampf((p - c.from).dot(axis) / axis.length_squared(), lo, hi)
	out[part] = minf(out[part], maxf(p.distance_to(c.from + axis * u) - c.radius, 0.0))
	return out


## A box's stretch from z front to back, against the part it's in.
static func _box_span(out: PackedFloat64Array, p: Vector3, blk: Dictionary, front: float, back: float,
		engine_from_z: float) -> PackedFloat64Array:
	var part: int = 1 if 0.5 * (front + back) > engine_from_z else 0
	var q := Vector3(absf(p.x - blk.centre.x) - blk.half.x, absf(p.y - blk.centre.y) - blk.half.y, maxf(front - p.z, p.z - back))
	out[part] = minf(out[part], Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length())
	return out


## Metres from a body point to a wing; 0 inside.
static func _wing(p: Vector3, w: Dictionary) -> float:
	return p.distance_to(_wing_point(p, w))


## The point of a wing nearest a body point; the point itself inside it. A box
## wing as a box; a swept wing as the nearest of its faces (where the point's
## foot on a face's plane is inside every other plane), its edges and its
## corners.
static func _wing_point(p: Vector3, w: Dictionary) -> Vector3:
	if w.has("box"):
		var c0: Vector3 = w.box.centre
		var h: Vector3 = w.box.half
		return Vector3(clampf(p.x, c0.x - h.x, c0.x + h.x), clampf(p.y, c0.y - h.y, c0.y + h.y), clampf(p.z, c0.z - h.z, c0.z + h.z))
	var n: PackedVector3Array = w.normals
	var d: PackedFloat64Array = w.offsets
	var inside: bool = true
	for k in n.size():
		if n[k].dot(p) > d[k]:
			inside = false
	if inside:
		return p
	var best: Vector3 = p
	var least: float = INF
	for k in n.size():
		var over: float = n[k].dot(p) - d[k]
		if over <= 0.0:
			continue
		var foot: Vector3 = p - n[k] * over
		var on_face: bool = true
		for m in n.size():
			if m != k and n[m].dot(foot) > d[m] + 1e-9:
				on_face = false
		if on_face and over < least:
			least = over
			best = foot
	var c: PackedVector3Array = w.corners
	for pair in EDGES:
		var a: Vector3 = c[pair[0]]
		var e: Vector3 = c[pair[1]] - a
		var u: float = clampf((p - a).dot(e) / e.length_squared(), 0.0, 1.0) if e.length_squared() > 0.0 else 0.0
		var q: Vector3 = a + e * u
		if p.distance_to(q) < least:
			least = p.distance_to(q)
			best = q
	return best


## The point of the jet's hitboxes nearest a point, given where that point is
## from the jet's centre in world axes: returned the same way, from the jet's
## centre in world axes. A point inside a hitbox is its own nearest point.
static func nearest_from(jet: RefCounted, offset: Vector3, orientation: Quaternion) -> Vector3:
	var hb: RefCounted = jet.hitboxes
	var p: Vector3 = orientation.inverse() * offset + jet.center_of_mass
	var best: Vector3 = p
	var least: float = INF
	for c in hb.capsules:
		var axis: Vector3 = c.to - c.from
		var u: float = 0.0
		if axis.length_squared() > 1e-12:
			u = clampf((p - c.from).dot(axis) / axis.length_squared(), 0.0, 1.0)
		var on_axis: Vector3 = c.from + axis * u
		var gap: float = p.distance_to(on_axis) - c.radius
		if gap <= 0.0:
			return offset
		if gap < least:
			least = gap
			best = on_axis + (p - on_axis).normalized() * c.radius
	for blk in hb.blocks:
		var q := Vector3(clampf(p.x, blk.centre.x - blk.half.x, blk.centre.x + blk.half.x),
			clampf(p.y, blk.centre.y - blk.half.y, blk.centre.y + blk.half.y),
			clampf(p.z, blk.centre.z - blk.half.z, blk.centre.z + blk.half.z))
		var dq: float = p.distance_to(q)
		if dq <= 0.0:
			return offset
		if dq < least:
			least = dq
			best = q
	for w in hb.wings:
		var q: Vector3 = _wing_point(p, w)
		var dw: float = p.distance_to(q)
		if dw <= 0.0:
			return offset
		if dw < least:
			least = dw
			best = q
	return orientation * (best - jet.center_of_mass)
