## How a missile's path this tick passes a jet, for its proximity fuse. The
## fuse goes off at the closest point of the pass, if that's inside the outer
## edge: where the missile stops closing on the jet's hitboxes and its course
## would bring it no closer. A point where it stops closing on one part while
## its course still runs closer to another (a wingtip on the way to the
## fuselage, say) isn't the closest point, and the fuse waits. The fuse looks
## forward: it's blind to a jet behind the missile, outside its forward cone,
## so a missile that has flown past its target never goes off on it. A missile
## that touches a hitbox goes off where it touches.
##
## The jet moved and turned during the same tick, so in the jet's own frame the
## missile's path is a gentle curve: it's cut into straight pieces that stray
## from it by no more than BEND, the same way a round's path is (rounds.gd).
## Along a straight piece each part's distance falls to one lowest point and
## rises after it, so the distance to the nearest part stops falling only at a
## part's own lowest point, where that part is the nearest, or where one piece
## ends falling and the next starts rising.
extends RefCounted

const BEND: float = 0.001
## Its course must run this much closer (m) to count as "closer ahead".
const CLOSER: float = 0.01


## The missile went from p0 to p1 this tick while the jet went from
## (from_position, from_orientation) to where it is now. `closing_in`: the
## missile was still closing on the jet, inside `reach`, at the end of the last
## tick. `nose`: the way the missile points, in world axes; `cone_cos`: the
## cosine of its fuse's forward cone (-1 sees all round). Returns {} if
## nothing happens inside `reach` (m); otherwise
## {"contact": fraction of the tick where it first touches a hitbox, or -1;
## "contact_part"; "burst": fraction of the tick where it first stops closing
## inside reach (before any contact), or -1; "miss": its distance from the
## hitboxes there (m); "part": the nearest part there; "watch": still closing
## inside reach at the end of the tick}.
static func pass_on(jet: RefCounted, p0: Vector3, p1: Vector3, from_position: Vector3,
		from_orientation: Quaternion, reach: float, closing_in: bool, nose: Vector3 = Vector3.ZERO,
		cone_cos: float = -1.0) -> Dictionary:
	var com: Vector3 = jet.center_of_mass
	var limit: float = jet.hitboxes.bound + com.length() + reach + BEND
	# Quick check: does the path ever come within reach of the jet's centre?
	var r0: Vector3 = p0 - from_position
	var closing: Vector3 = (p1 - jet.position) - r0
	var span: float = closing.length_squared()
	var s: float = 0.0 if span == 0.0 else clampf(-r0.dot(closing) / span, 0.0, 1.0)
	if (r0 + closing * s).length() > limit:
		return {}
	var hb: RefCounted = jet.hitboxes
	var rel: Quaternion = from_orientation.inverse() * jet.orientation
	var turn: float = 2.0 * asin(clampf(Vector3(rel.x, rel.y, rel.z).length(), 0.0, 1.0))
	var far: float = maxf(r0.length(), (p1 - jet.position).length())
	var pieces: int = clampi(ceili(sqrt((turn * turn * far + 2.0 * turn * closing.length()) / (8.0 * BEND))), 1, 64)
	# Where the missile is from the jet's centre, lerped as a small offset so
	# the rounding of big world coordinates doesn't wobble it.
	var r1: Vector3 = p1 - jet.position
	var before: Vector3 = from_orientation.inverse() * r0 + com
	var start_d: PackedFloat64Array = hb.part_distances(before)
	var falling: bool = closing_in
	var burst := Vector3(-1.0, 0.0, -1.0)  # fraction of the tick, miss, part
	var least: float = _least(start_d)
	for k in range(1, pieces + 1):
		var f: float = float(k) / pieces
		var turned: Quaternion = from_orientation.slerp(jet.orientation, f)
		var after: Vector3 = turned.inverse() * r0.lerp(r1, f) + com
		var hit: Vector2 = hb.first_hit(before, after, BEND)
		var parts: Array[Vector2] = hb.part_path_closest(before, after)
		var end_d: PackedFloat64Array = hb.part_distances(after)
		if burst.x < 0.0:
			# The way the missile points, in the jet's axes over this piece.
			var sight: Vector3 = turned.inverse() * nose
			var low: Vector3 = _first_low(hb, parts, start_d, before, after, falling, reach, limit, sight, cone_cos)
			if low.x >= 0.0 and (hit.x < 0.0 or low.x <= hit.x):
				burst = Vector3((k - 1 + low.x) / pieces, low.y, low.z)
		if hit.x >= 0.0:
			return {"contact": (k - 1 + hit.x) / pieces, "contact_part": int(hit.y), "burst": burst.x,
				"miss": burst.y, "part": int(burst.z), "watch": false}
		for p in parts.size():
			least = minf(least, parts[p].x)
		falling = parts[_nearest(end_d)].y >= 1.0
		start_d = end_d
		before = after
	var watch: bool = burst.x < 0.0 and falling and _least(start_d) <= reach
	if burst.x < 0.0 and not watch and least > reach:
		return {}
	return {"contact": -1.0, "contact_part": -1, "burst": burst.x, "miss": burst.y, "part": int(burst.z), "watch": watch}


## The first point on one straight piece where the distance to the nearest
## part stops falling, inside reach, with nothing closer ahead on its course,
## and with the jet inside the fuse's forward cone: Vector3(fraction of the
## piece, distance, part), or x = -1. `falling_in`: the distance was falling
## into the piece's start. `limit`: the radius round the jet's body origin
## beyond which nothing is near. `sight`: the way the missile points (body
## axes).
static func _first_low(hb: RefCounted, parts: Array[Vector2], start_d: PackedFloat64Array, a: Vector3, b: Vector3,
		falling_in: bool, reach: float, limit: float, sight: Vector3, cone_cos: float) -> Vector3:
	var course: Vector3 = b - a
	var nearest: int = _nearest(start_d)
	var found := Vector3(-1.0, 0.0, -1.0)
	if falling_in and parts[nearest].y <= 0.0 and start_d[nearest] <= reach \
			and not _closer_ahead(hb, a, course, start_d[nearest], limit) and _in_sight(hb, a, sight, cone_cos):
		return Vector3(0.0, start_d[nearest], nearest)
	var stops: Array = []
	for p in parts.size():
		var s: float = parts[p].y
		if s <= 0.0 or s >= 1.0 or parts[p].x > reach:
			continue
		var there: PackedFloat64Array = hb.part_distances(a.lerp(b, s))
		if there[p] <= _least(there) + 1e-6:
			stops.append(Vector3(s, parts[p].x, p))
	stops.sort_custom(func(x: Vector3, y: Vector3) -> bool: return x.x < y.x)
	for stop in stops:
		var at: Vector3 = a.lerp(b, stop.x)
		if not _closer_ahead(hb, at, course, stop.y, limit) and _in_sight(hb, at, sight, cone_cos):
			return stop
	return found


## Whether the fuse sees the jet from a body-axes point: the jet's nearest
## point is inside its forward cone round `sight`, the way the missile points.
static func _in_sight(hb: RefCounted, from: Vector3, sight: Vector3, cone_cos: float) -> bool:
	if cone_cos <= -1.0 or sight == Vector3.ZERO:
		return true
	var to: Vector3 = hb.nearest_point(from) - from
	var gap: float = to.length()
	if gap <= 0.0:
		return true
	return to.dot(sight) >= gap * sight.length() * cone_cos


## Whether the missile's course, run on straight from a body-axes point until
## it leaves the jet's neighbourhood, comes more than CLOSER nearer the jet's
## hitboxes than `distance`, or touches one.
static func _closer_ahead(hb: RefCounted, from: Vector3, course: Vector3, distance: float, limit: float) -> bool:
	var length: float = course.length()
	if length < 1e-9:
		return false
	var way: Vector3 = course / length
	# How far along the course until it leaves the sphere of radius `limit`
	# round the body origin.
	var along: float = -from.dot(way)
	var c: float = from.length_squared() - limit * limit
	var root: float = along * along - c
	if root <= 0.0:
		return false
	var leave: float = along + sqrt(root)
	if leave <= 0.0:
		return false
	for part in hb.part_path_closest(from, from + way * leave):
		if part.x < distance - CLOSER or (part.x <= 0.0 and distance > 0.0):
			return true
	return false


static func _nearest(d: PackedFloat64Array) -> int:
	var best: int = 0
	for i in range(1, d.size()):
		if d[i] < d[best]:
			best = i
	return best


static func _least(d: PackedFloat64Array) -> float:
	return d[_nearest(d)]
