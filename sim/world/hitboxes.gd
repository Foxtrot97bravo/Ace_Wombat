## A jet's hitboxes, in its body axes (m), as the airframe data gives them.
## The fuselage is a chain of capsules, with boxes where it's square (the
## intakes, say): ahead of the engine bay it's the centre (cockpit, fuel and
## core), behind it the engine. Each wing is a prism over its planform: a
## straight leading and trailing edge from root to tip, swept or not, and
## thinner toward the tip. A plain box is a wing too, with square edges.
extends RefCounted

enum Part { CENTRE, ENGINE, LEFT_WING, RIGHT_WING }
const PART_NAMES: Array[String] = ["centre", "engine", "left wing", "right wing"]
const NO_HIT := Vector2(-1.0, -1.0)

## The fuselage's capsules: {"from", "to", "radius"}.
var capsules: Array = []
## The fuselage's boxes: {"centre", "half"}.
var blocks: Array = []
## Aft of this body z (toward +Z), the fuselage is the engine.
var engine_from_z: float = 2.0
## Each wing, left then right, as planes: a point is inside when, for every
## plane, normal · point <= offset. {"normals", "offsets", "corners", "root",
## "tip", "trailing" (z at root and tip), "middle" (y at root and tip)}.
var wings: Array = []
## The radius of a sphere round the body origin that holds every hitbox.
var bound: float = 0.0
## The centre's and the engine's pieces, for distances to each part: the
## fuselage's capsules {"from", "to", "radius"} and boxes {"centre", "half"},
## each cut in two where it crosses engine_from_z (a capsule where its axis
## crosses it), as part_at counts what's aft of it as the engine.
var _part_capsules: Array = [[], []]
var _part_blocks: Array = [[], []]

## A wing prism's twelve edges, as pairs of its corners (corner index:
## end * 4 + edge * 2 + side, end 0 the root and 1 the tip, edge 0 the leading
## and 1 the trailing, side 0 the top and 1 the bottom).
## Parts with this few pieces or fewer are measured whole, without skipping
## by bounding spheres: there's nothing to gain.
const SMALL_PART: int = 2
const WING_EDGES: Array = [[0, 4], [1, 5], [2, 6], [3, 7], [0, 1], [2, 3], [0, 2], [1, 3], [4, 5], [6, 7], [4, 6], [5, 7]]


func configure(data: Dictionary) -> RefCounted:
	capsules = []
	if data.has("fuselage_capsules"):
		for c in data["fuselage_capsules"]:
			capsules.append({"from": _vec(c["from_m"]), "to": _vec(c["to_m"]), "radius": float(c["radius_m"])})
	else:
		capsules.append({"from": _vec(data["fuselage_from_m"]), "to": _vec(data["fuselage_to_m"]),
			"radius": float(data["fuselage_radius_m"])})
	blocks = []
	for b in data.get("fuselage_boxes", []):
		blocks.append({"centre": _vec(b["centre_m"]), "half": _vec(b["size_m"]) * 0.5})
	engine_from_z = float(data["engine_from_z_m"])
	wings = []
	for wing in data["wings"]:
		wings.append(_box_wing(wing) if wing.has("centre_m") else _planform_wing(wing))
	_part_capsules = [[], []]
	_part_blocks = [[], []]
	for c in capsules:
		var dz: float = c.to.z - c.from.z
		var u: float = (engine_from_z - c.from.z) / dz if absf(dz) > 1e-9 else -1.0
		if u > 0.0 and u < 1.0:
			var split: Vector3 = c.from.lerp(c.to, u)
			var ahead: Dictionary = {"from": c.from, "to": split, "radius": c.radius}
			var aft: Dictionary = {"from": split, "to": c.to, "radius": c.radius}
			if c.from.z > engine_from_z:
				var swap: Dictionary = ahead
				ahead = aft
				aft = swap
			_part_capsules[Part.CENTRE].append(ahead)
			_part_capsules[Part.ENGINE].append(aft)
		else:
			_part_capsules[_fuselage_part(c.from.lerp(c.to, 0.5))].append(c)
	for blk in blocks:
		var front: float = blk.centre.z - blk.half.z
		var back: float = blk.centre.z + blk.half.z
		if front < engine_from_z and back > engine_from_z:
			var x: float = blk.centre.x
			var y: float = blk.centre.y
			_part_blocks[Part.CENTRE].append({"centre": Vector3(x, y, 0.5 * (front + engine_from_z)),
				"half": Vector3(blk.half.x, blk.half.y, 0.5 * (engine_from_z - front))})
			_part_blocks[Part.ENGINE].append({"centre": Vector3(x, y, 0.5 * (engine_from_z + back)),
				"half": Vector3(blk.half.x, blk.half.y, 0.5 * (back - engine_from_z))})
		else:
			_part_blocks[_fuselage_part(blk.centre)].append(blk)
	for part in 2:
		for c in _part_capsules[part]:
			_bound_capsule(c)
		for blk in _part_blocks[part]:
			_bound_box(blk)
	for c in capsules:
		_bound_capsule(c)
	for blk in blocks:
		_bound_box(blk)
	for w in wings:
		_bound_wing(w)
	bound = 0.0
	for c in capsules:
		bound = maxf(bound, maxf(c.from.length(), c.to.length()) + c.radius)
	for b in blocks:
		bound = maxf(bound, (b.centre.abs() + b.half).length())
	for w in wings:
		for corner in w.corners:
			bound = maxf(bound, corner.length())
	return self


## The part a body point is inside, or -1. `grow` widens every hitbox (m).
func part_at(p: Vector3, grow: float = 0.0) -> int:
	for c in capsules:
		var axis: Vector3 = c.to - c.from
		var s: float = clampf((p - c.from).dot(axis) / axis.length_squared(), 0.0, 1.0) if axis.length_squared() > 0.0 else 0.0
		if p.distance_to(c.from + axis * s) <= c.radius + grow:
			return _fuselage_part_at(p, grow)
	for b in blocks:
		var d: Vector3 = (p - b.centre).abs()
		var h: Vector3 = b.half + Vector3(grow, grow, grow)
		if d.x <= h.x and d.y <= h.y and d.z <= h.z:
			return _fuselage_part_at(p, grow)
	for i in wings.size():
		if _in_wing(p, wings[i], grow):
			return Part.LEFT_WING + i
	return -1


## Where the straight body-axes path from a to b first enters a hitbox:
## Vector2(fraction of the way from a to b, part), or (-1, -1) if it never
## does. A path that starts inside one is in it at 0. `grow` widens them (m).
func first_hit(a: Vector3, b: Vector3, grow: float) -> Vector2:
	var best: float = INF
	var part: int = -1
	for c in capsules:
		var t: float = _capsule_entry(a, b, c.from, c.to, c.radius + grow)
		if t >= 0.0 and t < best:
			best = t
			part = Part.CENTRE
	for blk in blocks:
		var t: float = _box_entry(a, b, blk.centre, blk.half + Vector3(grow, grow, grow))
		if t >= 0.0 and t < best:
			best = t
			part = Part.CENTRE
	if part >= 0:
		part = _fuselage_part_at(a.lerp(b, best), grow)
	for i in wings.size():
		var w: float = _wing_entry(a, b, wings[i], grow)
		if w >= 0.0 and w < best:
			best = w
			part = Part.LEFT_WING + i
	return Vector2(best, part) if part >= 0 else NO_HIT


## A point on a part's skin a damage trail can stream from (body m): a wing's
## trailing edge, outboard; the engine's tail; the top of the centre, ahead of
## the engine bay.
func source(part: int) -> Vector3:
	if part == Part.LEFT_WING or part == Part.RIGHT_WING:
		var i: int = part - Part.LEFT_WING
		if i >= wings.size():
			return Vector3.ZERO
		var w: Dictionary = wings[i]
		var x: float = lerpf(w.root, w.tip, 0.6)
		var span: float = 0.6
		return Vector3(x, lerpf(w.middle.x, w.middle.y, span), lerpf(w.trailing.x, w.trailing.y, span))
	var tail := Vector3(0.0, 0.0, -INF)
	var front: float = INF
	for c in capsules:
		for end in [c.from, c.to]:
			if end.z + c.radius > tail.z:
				tail = Vector3(end.x, end.y, end.z + 0.5 * c.radius)
			front = minf(front, end.z - c.radius)
	if part == Part.ENGINE:
		return tail
	var z: float = 0.5 * (front + engine_from_z)
	var top: float = -INF
	for c in capsules:
		if (z - c.from.z) * (z - c.to.z) <= 0.0 and c.to.z != c.from.z:
			top = maxf(top, lerpf(c.from.y, c.to.y, (z - c.from.z) / (c.to.z - c.from.z)) + c.radius)
	return Vector3(0.0, top if top > -INF else 0.0, z)


## How close the straight body-axes path from a to b comes to each part, in
## Part order: Vector2(distance to the part's surface in m, 0 where it touches
## or is inside it; fraction of the way from a to b where it is first that
## close). A part made of several pieces takes its nearest piece: a capsule by
## how close the path comes to its axis, a box or a box wing exactly, a swept
## wing exactly. Its distance along the path can dip more than once; this is
## its lowest.
func part_path_closest(a: Vector3, b: Vector3) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for part in 2:
		var pieces: Array = _part_capsules[part]
		var boxes: Array = _part_blocks[part]
		# Pieces whose bounding sphere the path stays more than a millimetre
		# farther from than the nearest piece's surface can't be the nearest,
		# so they're skipped; the rest go in order, as before.
		var limit: float = INF if pieces.size() + boxes.size() <= SMALL_PART else _path_limit(a, b, pieces, boxes) + 0.001
		var best := Vector2(INF, 0.0)
		for c in pieces:
			if _point_segment(c.mid, a, b) - c.reach > limit:
				continue
			var near: Vector2 = segment_segment(a, b, c.from, c.to)
			best = _closer(best, Vector2(maxf(near.x - c.radius, 0.0), near.y))
		for blk in boxes:
			if _point_segment(blk.mid, a, b) - blk.reach > limit:
				continue
			best = _closer(best, segment_box(a, b, blk.centre, blk.half))
		out.append(best)
	for w in wings:
		out.append(_wing_path_closest(a, b, w))
	return out


## How far a body point is from each part's surface, in Part order; 0 inside.
func part_distances(p: Vector3) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for part in 2:
		var pieces: Array = _part_capsules[part]
		var boxes: Array = _part_blocks[part]
		# Start from the piece whose bounding sphere is nearest, then skip any
		# piece whose sphere is no nearer than the least so far.
		var least: float = INF if pieces.size() + boxes.size() <= SMALL_PART else _point_limit(p, pieces, boxes)
		for c in pieces:
			if p.distance_to(c.mid) - c.reach >= least:
				continue
			least = minf(least, maxf(_capsule_gap(p, c), 0.0))
		for blk in boxes:
			if p.distance_to(blk.mid) - blk.reach >= least:
				continue
			least = minf(least, sqrt(_box_d2(p - blk.centre, blk.half)))
		out.append(least)
	for w in wings:
		out.append(_wing_distance(p, w))
	return out


## The exact distance from a path to the piece of a part whose bounding
## sphere it comes nearest (INF if the part has no pieces).
static func _path_limit(a: Vector3, b: Vector3, pieces: Array, boxes: Array) -> float:
	var low: float = INF
	var pick: Dictionary = {}
	var is_box: bool = false
	for c in pieces:
		var gap: float = _point_segment(c.mid, a, b) - c.reach
		if gap < low:
			low = gap
			pick = c
			is_box = false
	for blk in boxes:
		var gap: float = _point_segment(blk.mid, a, b) - blk.reach
		if gap < low:
			low = gap
			pick = blk
			is_box = true
	if pick.is_empty():
		return INF
	if is_box:
		return segment_box(a, b, pick.centre, pick.half).x
	return maxf(segment_segment(a, b, pick.from, pick.to).x - pick.radius, 0.0)


## The exact distance from a point to the piece of a part whose bounding
## sphere is nearest it (INF if the part has no pieces).
static func _point_limit(p: Vector3, pieces: Array, boxes: Array) -> float:
	var low: float = INF
	var pick: Dictionary = {}
	var is_box: bool = false
	for c in pieces:
		var gap: float = p.distance_to(c.mid) - c.reach
		if gap < low:
			low = gap
			pick = c
			is_box = false
	for blk in boxes:
		var gap: float = p.distance_to(blk.mid) - blk.reach
		if gap < low:
			low = gap
			pick = blk
			is_box = true
	if pick.is_empty():
		return INF
	if is_box:
		return sqrt(_box_d2(p - pick.centre, pick.half))
	return maxf(_capsule_gap(p, pick), 0.0)


## How far a point is outside a capsule (negative inside): the same sums as
## segment_segment(p, p, from, to) less the radius.
static func _capsule_gap(p: Vector3, c: Dictionary) -> float:
	var t: float = clampf(c.axis.dot(p - c.from) / c.l2, 0.0, 1.0) if c.l2 > 1e-12 else 0.0
	return p.distance_to(c.from + c.axis * t) - c.radius


## How far a point is from the segment a→b.
static func _point_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var e: Vector3 = b - a
	var l2: float = e.length_squared()
	var u: float = clampf((p - a).dot(e) / l2, 0.0, 1.0) if l2 > 0.0 else 0.0
	return p.distance_to(a + e * u)


## A capsule's, box's or wing's bounding sphere ("mid", "reach" in m), for
## skipping what's too far away to matter; a capsule's axis too.
static func _bound_capsule(c: Dictionary) -> void:
	c["axis"] = c.to - c.from
	c["l2"] = (c.to - c.from).length_squared()
	c["mid"] = (c.from + c.to) * 0.5
	c["reach"] = 0.5 * c.from.distance_to(c.to) + c.radius


static func _bound_box(blk: Dictionary) -> void:
	blk["mid"] = blk.centre
	blk["reach"] = blk.half.length()


static func _bound_wing(w: Dictionary) -> void:
	var corners: PackedVector3Array = w.corners
	var mid := Vector3.ZERO
	for corner in corners:
		mid += corner
	mid /= float(corners.size())
	var reach: float = 0.0
	for corner in corners:
		reach = maxf(reach, mid.distance_to(corner))
	w["mid"] = mid
	w["reach"] = reach
	var edge_mid := PackedVector3Array()
	var edge_half := PackedFloat64Array()
	for edge in WING_EDGES:
		edge_mid.append((corners[edge[0]] + corners[edge[1]]) * 0.5)
		edge_half.append(0.5 * corners[edge[0]].distance_to(corners[edge[1]]))
	w["edge_mid"] = edge_mid
	w["edge_half"] = edge_half


## The point of the hitboxes nearest a body-axes point (the point itself if
## it's inside one): the nearest of every capsule's, box's and wing's.
func nearest_point(p: Vector3) -> Vector3:
	# Pieces whose bounding sphere lies past the nearest piece's surface (with
	# a tenth of a millimetre to spare) can't be the nearest.
	var limit: float = INF
	if capsules.size() + blocks.size() > SMALL_PART:
		limit = _nearest_limit(p)
		if limit <= 0.0:
			return p
		limit += 0.0001
	var best: Vector3 = p
	var least: float = INF
	for c in capsules:
		if p.distance_to(c.mid) - c.reach > limit:
			continue
		var axis: Vector3 = c.to - c.from
		var u: float = clampf((p - c.from).dot(axis) / axis.length_squared(), 0.0, 1.0) if axis.length_squared() > 0.0 else 0.0
		var on_axis: Vector3 = c.from + axis * u
		var off: Vector3 = p - on_axis
		var gap: float = off.length() - c.radius
		if gap <= 0.0:
			return p
		if gap < least:
			least = gap
			best = on_axis + off * (c.radius / off.length())
	for blk in blocks:
		if p.distance_to(blk.mid) - blk.reach > limit:
			continue
		var low: Vector3 = blk.centre - blk.half
		var high: Vector3 = blk.centre + blk.half
		var q := Vector3(clampf(p.x, low.x, high.x), clampf(p.y, low.y, high.y), clampf(p.z, low.z, high.z))
		var d: float = p.distance_to(q)
		if d <= 0.0:
			return p
		if d < least:
			least = d
			best = q
	for w in wings:
		if p.distance_to(w.mid) - w.reach > limit:
			continue
		var q: Vector3 = _wing_nearest(p, w)
		var d: float = p.distance_to(q)
		if d <= 0.0:
			return p
		if d < least:
			least = d
			best = q
	return best


## The gap from a point to the capsule, box or wing whose bounding sphere is
## nearest it (0 or less if the point is inside that one).
func _nearest_limit(p: Vector3) -> float:
	var low: float = INF
	var kind: int = -1
	var index: int = -1
	for i in capsules.size():
		var gap: float = p.distance_to(capsules[i].mid) - capsules[i].reach
		if gap < low:
			low = gap
			kind = 0
			index = i
	for i in blocks.size():
		var gap: float = p.distance_to(blocks[i].mid) - blocks[i].reach
		if gap < low:
			low = gap
			kind = 1
			index = i
	for i in wings.size():
		var gap: float = p.distance_to(wings[i].mid) - wings[i].reach
		if gap < low:
			low = gap
			kind = 2
			index = i
	match kind:
		0:
			return _capsule_gap(p, capsules[index])
		1:
			return sqrt(_box_d2(p - blocks[index].centre, blocks[index].half))
		2:
			return _wing_distance(p, wings[index])
	return INF


## The nearer of two (distance, fraction) pairs; on a tie (within a
## micrometre), the one first along the path.
static func _closer(p: Vector2, q: Vector2) -> Vector2:
	if q.x < p.x - 1e-6 or (absf(q.x - p.x) <= 1e-6 and q.y < p.y):
		return q
	return p


## How far a body point is from a wing's surface; 0 inside.
static func _wing_distance(p: Vector3, wing: Dictionary) -> float:
	if wing.has("box"):
		return sqrt(_box_d2(p - wing.box.centre, wing.box.half))
	return p.distance_to(_wing_nearest(p, wing))


## The point of a wing nearest a body point (the point itself if it's
## inside). Outside, it's on a face (the point's foot on that face's plane,
## where the foot is inside every other plane) or on an edge.
static func _wing_nearest(p: Vector3, wing: Dictionary) -> Vector3:
	if wing.has("box"):
		var low: Vector3 = wing.box.centre - wing.box.half
		var high: Vector3 = wing.box.centre + wing.box.half
		return Vector3(clampf(p.x, low.x, high.x), clampf(p.y, low.y, high.y), clampf(p.z, low.z, high.z))
	if _in_wing(p, wing, 0.0):
		return p
	var normals: PackedVector3Array = wing.normals
	var offsets: PackedFloat64Array = wing.offsets
	var corners: PackedVector3Array = wing.corners
	var best: Vector3 = p
	var least: float = INF
	for k in normals.size():
		var over: float = normals[k].dot(p) - offsets[k]
		if over <= 0.0:
			continue
		var foot: Vector3 = p - normals[k] * over
		var on_face: bool = true
		for m in normals.size():
			if m != k and normals[m].dot(foot) > offsets[m] + 1e-9:
				on_face = false
				break
		if on_face and over < least:
			least = over
			best = foot
	var edge_mid: PackedVector3Array = wing.edge_mid
	var edge_half: PackedFloat64Array = wing.edge_half
	for k in WING_EDGES.size():
		# An edge can't be nearer than its midpoint less half its length.
		if p.distance_to(edge_mid[k]) - edge_half[k] > least + 0.00001:
			continue
		var a: Vector3 = corners[WING_EDGES[k][0]]
		var e: Vector3 = corners[WING_EDGES[k][1]] - a
		var u: float = clampf((p - a).dot(e) / e.length_squared(), 0.0, 1.0) if e.length_squared() > 0.0 else 0.0
		var q: Vector3 = a + e * u
		var d: float = p.distance_to(q)
		if d < least:
			least = d
			best = q
	return best


## The closest the segment a→b comes to a wing: Vector2(distance, 0 inside;
## fraction along a→b where it's first that close). If the segment never
## enters it, the nearest pair is an end of the segment and the wing, or the
## segment and one of the wing's edges.
static func _wing_path_closest(a: Vector3, b: Vector3, wing: Dictionary) -> Vector2:
	if wing.has("box"):
		return segment_box(a, b, wing.box.centre, wing.box.half)
	var enter: float = _wing_entry(a, b, wing, 0.0)
	if enter >= 0.0:
		return Vector2(0.0, enter)
	var corners: PackedVector3Array = wing.corners
	var edge_mid: PackedVector3Array = wing.edge_mid
	var edge_half: PackedFloat64Array = wing.edge_half
	var best := Vector2(_wing_distance(a, wing), 0.0)
	best = _closer(best, Vector2(_wing_distance(b, wing), 1.0))
	for k in WING_EDGES.size():
		# An edge whose midpoint, less half its length, is already farther from
		# the path than the best so far can't be nearer.
		if _point_segment(edge_mid[k], a, b) - edge_half[k] > best.x + 0.00001:
			continue
		best = _closer(best, segment_segment(a, b, corners[WING_EDGES[k][0]], corners[WING_EDGES[k][1]]))
	return best


## The closest two segments come, p1→q1 and p2→q2: Vector2(distance, fraction
## along p1→q1 where it happens; on parallel stretches, the first point).
static func segment_segment(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Vector2:
	var d1: Vector3 = q1 - p1
	var d2: Vector3 = q2 - p2
	var r: Vector3 = p1 - p2
	var a: float = d1.dot(d1)
	var e: float = d2.dot(d2)
	var f: float = d2.dot(r)
	var s: float = 0.0
	var t: float = 0.0
	if a <= 1e-12 and e <= 1e-12:
		return Vector2(p1.distance_to(p2), 0.0)
	if a <= 1e-12:
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c: float = d1.dot(r)
		if e <= 1e-12:
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b: float = d1.dot(d2)
			var denom: float = a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom > 1e-9 * a * e else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return Vector2((p1 + d1 * s).distance_to(p2 + d2 * t), s)


## The closest a segment a→b comes to a box: Vector2(distance, 0 inside;
## fraction along a→b where it's first that close). Between the points where
## the segment crosses the box's face planes, its distance squared is a
## quadratic, so each stretch's least is found exactly.
static func segment_box(a: Vector3, b: Vector3, centre: Vector3, half: Vector3) -> Vector2:
	var p: Vector3 = a - centre
	var e: Vector3 = b - a
	var cuts: Array[float] = [0.0, 1.0]
	for axis in 3:
		if absf(e[axis]) > 1e-12:
			for side in [-1.0, 1.0]:
				var c: float = (side * half[axis] - p[axis]) / e[axis]
				if c > 0.0 and c < 1.0:
					cuts.append(c)
	cuts.sort()
	var best_d2: float = INF
	var best_s: float = 0.0
	for k in cuts.size() - 1:
		var s0: float = cuts[k]
		var s1: float = cuts[k + 1]
		var mid: float = 0.5 * (s0 + s1)
		var num: float = 0.0
		var den: float = 0.0
		for axis in 3:
			var q: float = p[axis] + e[axis] * mid
			if q > half[axis]:
				num += e[axis] * (half[axis] - p[axis])
				den += e[axis] * e[axis]
			elif q < -half[axis]:
				num += e[axis] * (-half[axis] - p[axis])
				den += e[axis] * e[axis]
		var inner: float = s0 if den <= 0.0 else clampf(num / den, s0, s1)
		for s in [s0, inner, s1]:
			var d2: float = _box_d2(p + e * s, half)
			if d2 < best_d2 - 1e-12:
				best_d2 = d2
				best_s = s
	return Vector2(sqrt(best_d2), best_s)


## The squared distance from a point to a box centred on the origin.
static func _box_d2(q: Vector3, half: Vector3) -> float:
	var d2: float = 0.0
	for axis in 3:
		var over: float = absf(q[axis]) - half[axis]
		if over > 0.0:
			d2 += over * over
	return d2


func _fuselage_part(p: Vector3) -> int:
	return Part.ENGINE if p.z > engine_from_z else Part.CENTRE


## The fuselage part a point on or in the fuselage counts as: the centre
## ahead of engine_from_z and the engine behind it, unless none of that part's
## pieces reaches the point (within grow), as where one part's round end pokes
## across the line; then it's the other part, whose pieces do. So a hit's part
## is always one the hit point is on. A millimetre's give covers the rounding
## of an entry point onto the skin.
func _fuselage_part_at(p: Vector3, grow: float) -> int:
	var by_z: int = _fuselage_part(p)
	var tolerance: float = grow + 0.001
	for c in _part_capsules[by_z]:
		if _capsule_gap(p, c) <= tolerance:
			return by_z
	for blk in _part_blocks[by_z]:
		if _box_d2(p - blk.centre, blk.half) <= tolerance * tolerance:
			return by_z
	return Part.CENTRE if by_z == Part.ENGINE else Part.ENGINE


## A wing from its planform: root and tip x (signed, so a left wing's are
## negative), the leading and trailing edge z at each, and the top and bottom
## y at each.
func _planform_wing(wing: Dictionary) -> Dictionary:
	var xr: float = float(wing["root_x_m"])
	var xt: float = float(wing["tip_x_m"])
	var leading := Vector2(float(wing["root_leading_z_m"]), float(wing["tip_leading_z_m"]))
	var trailing := Vector2(float(wing["root_trailing_z_m"]), float(wing["tip_trailing_z_m"]))
	var top := Vector2(float(wing["root_top_y_m"]), float(wing["tip_top_y_m"]))
	var bottom := Vector2(float(wing["root_bottom_y_m"]), float(wing["tip_bottom_y_m"]))
	var s: float = signf(xt - xr)
	var span: float = xt - xr
	var kl: float = (leading.y - leading.x) / span
	var kt: float = (trailing.y - trailing.x) / span
	var ku: float = (top.y - top.x) / span
	var kb: float = (bottom.y - bottom.x) / span
	var normals := PackedVector3Array()
	var offsets := PackedFloat64Array()
	# Inboard and outboard of the span; behind the leading edge and ahead of
	# the trailing edge; under the top and over the bottom.
	_plane(normals, offsets, Vector3(-s, 0.0, 0.0), -s * xr)
	_plane(normals, offsets, Vector3(s, 0.0, 0.0), s * xt)
	_plane(normals, offsets, Vector3(kl, 0.0, -1.0), -(leading.x - kl * xr))
	_plane(normals, offsets, Vector3(-kt, 0.0, 1.0), trailing.x - kt * xr)
	_plane(normals, offsets, Vector3(-ku, 1.0, 0.0), top.x - ku * xr)
	_plane(normals, offsets, Vector3(kb, -1.0, 0.0), -(bottom.x - kb * xr))
	var corners := PackedVector3Array()
	for end in 2:
		var x: float = xr if end == 0 else xt
		var z_pair: Array = [leading.x if end == 0 else leading.y, trailing.x if end == 0 else trailing.y]
		var y_pair: Array = [top.x if end == 0 else top.y, bottom.x if end == 0 else bottom.y]
		for z in z_pair:
			for y in y_pair:
				corners.append(Vector3(x, y, z))
	return {"normals": normals, "offsets": offsets, "corners": corners, "root": xr, "tip": xt,
		"trailing": trailing, "middle": Vector2(0.5 * (top.x + bottom.x), 0.5 * (top.y + bottom.y))}


## A wing from a plain box: its centre and size.
func _box_wing(wing: Dictionary) -> Dictionary:
	var c: Vector3 = _vec(wing["centre_m"])
	var h: Vector3 = _vec(wing["size_m"]) * 0.5
	var s: float = signf(c.x) if c.x != 0.0 else 1.0
	var wing_box: Dictionary = _planform_wing({
		"root_x_m": c.x - s * h.x, "tip_x_m": c.x + s * h.x,
		"root_leading_z_m": c.z - h.z, "tip_leading_z_m": c.z - h.z,
		"root_trailing_z_m": c.z + h.z, "tip_trailing_z_m": c.z + h.z,
		"root_top_y_m": c.y + h.y, "tip_top_y_m": c.y + h.y,
		"root_bottom_y_m": c.y - h.y, "tip_bottom_y_m": c.y - h.y,
	})
	# Distances to a box wing are worked out as a box's.
	wing_box["box"] = {"centre": c, "half": h}
	return wing_box


static func _plane(normals: PackedVector3Array, offsets: PackedFloat64Array, n: Vector3, d: float) -> void:
	var length: float = n.length()
	normals.append(n / length)
	offsets.append(d / length)


static func _in_wing(p: Vector3, wing: Dictionary, grow: float) -> bool:
	var normals: PackedVector3Array = wing.normals
	var offsets: PackedFloat64Array = wing.offsets
	for k in normals.size():
		if normals[k].dot(p) > offsets[k] + grow:
			return false
	return true


## Segment against a wing's planes: the fraction along a→b where it first
## enters, or -1.
static func _wing_entry(a: Vector3, b: Vector3, wing: Dictionary, grow: float) -> float:
	var normals: PackedVector3Array = wing.normals
	var offsets: PackedFloat64Array = wing.offsets
	var e: Vector3 = b - a
	var lo: float = 0.0
	var hi: float = 1.0
	for k in normals.size():
		var n: Vector3 = normals[k]
		var room: float = offsets[k] + grow - n.dot(a)
		var step: float = n.dot(e)
		if absf(step) < 1e-12:
			if room < 0.0:
				return -1.0
			continue
		var t: float = room / step
		if step > 0.0:
			hi = minf(hi, t)
		else:
			lo = maxf(lo, t)
		if hi < lo:
			return -1.0
	return lo


## Segment against a capsule: the fraction along a→b where it first enters,
## or -1.
static func _capsule_entry(a: Vector3, b: Vector3, from: Vector3, to: Vector3, r: float) -> float:
	var axis: Vector3 = to - from
	var length: float = a.distance_to(b)
	var baba: float = axis.dot(axis)
	var s0: float = clampf((a - from).dot(axis) / baba, 0.0, 1.0) if baba > 0.0 else 0.0
	if a.distance_to(from + axis * s0) <= r:
		return 0.0
	if length <= 0.0:
		return -1.0
	var rd: Vector3 = (b - a) / length
	var oa: Vector3 = a - from
	var bard: float = axis.dot(rd)
	var baoa: float = axis.dot(oa)
	var rdoa: float = rd.dot(oa)
	var oaoa: float = oa.dot(oa)
	var best: float = INF
	# The cylinder's side.
	var qa: float = baba - bard * bard
	if qa > 1e-9:
		var qb: float = baba * rdoa - baoa * bard
		var qc: float = baba * oaoa - baoa * baoa - r * r * baba
		var h: float = qb * qb - qa * qc
		if h >= 0.0:
			var t: float = (-qb - sqrt(h)) / qa
			var y: float = baoa + t * bard
			if y > 0.0 and y < baba and t >= 0.0:
				best = t
	# The two round ends.
	for end in [from, to]:
		var oc: Vector3 = a - end
		var hb: float = rd.dot(oc)
		var hc: float = oc.dot(oc) - r * r
		var hh: float = hb * hb - hc
		if hh >= 0.0:
			var t: float = -hb - sqrt(hh)
			if t >= 0.0 and t < best:
				best = t
	return best / length if best <= length else -1.0


## Segment against a box: the fraction along a→b where it first enters, or -1.
static func _box_entry(a: Vector3, b: Vector3, centre: Vector3, half: Vector3) -> float:
	var lo: float = 0.0
	var hi: float = 1.0
	var e: Vector3 = b - a
	for axis in 3:
		var start: float = a[axis] - centre[axis]
		var step: float = e[axis]
		var h: float = half[axis]
		if absf(step) < 1e-12:
			if absf(start) > h:
				return -1.0
			continue
		var s0: float = (-h - start) / step
		var s1: float = (h - start) / step
		lo = maxf(lo, minf(s0, s1))
		hi = minf(hi, maxf(s0, s1))
		if hi < lo:
			return -1.0
	return lo


static func _vec(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[1]), float(v[2]))
