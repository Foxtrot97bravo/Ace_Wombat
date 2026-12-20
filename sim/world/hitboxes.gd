## A jet's hitboxes, in its body axes (m): a capsule round the fuselage and a
## box for each wing, as the airframe data gives them. The capsule is two
## parts: the centre (cockpit, fuel and core) ahead of the engine bay, and the
## engine behind it.
extends RefCounted

enum Part { CENTRE, ENGINE, LEFT_WING, RIGHT_WING }
const PART_NAMES: Array[String] = ["centre", "engine", "left wing", "right wing"]
const NO_HIT := Vector2(-1.0, -1.0)

var fuselage_from := Vector3(0.0, 0.0, -6.0)
var fuselage_to := Vector3(0.0, 0.0, 6.0)
var radius: float = 1.0
## Aft of this body z (toward +Z), the capsule is the engine.
var engine_from_z: float = 2.0
var wing_centres: Array[Vector3] = []  # left, right
var wing_halves: Array[Vector3] = []
## The radius of a sphere round the body origin that holds every hitbox.
var bound: float = 0.0


func configure(data: Dictionary) -> RefCounted:
	fuselage_from = _vec(data["fuselage_from_m"])
	fuselage_to = _vec(data["fuselage_to_m"])
	radius = float(data["fuselage_radius_m"])
	engine_from_z = float(data["engine_from_z_m"])
	wing_centres = []
	wing_halves = []
	for wing in data["wings"]:
		wing_centres.append(_vec(wing["centre_m"]))
		wing_halves.append(_vec(wing["size_m"]) * 0.5)
	bound = maxf(fuselage_from.length(), fuselage_to.length()) + radius
	for i in wing_centres.size():
		bound = maxf(bound, (wing_centres[i].abs() + wing_halves[i]).length())
	return self


## The part a body point is inside, or -1. `grow` widens every hitbox (m).
func part_at(p: Vector3, grow: float = 0.0) -> int:
	var axis: Vector3 = fuselage_to - fuselage_from
	var s: float = clampf((p - fuselage_from).dot(axis) / axis.length_squared(), 0.0, 1.0)
	if p.distance_to(fuselage_from + axis * s) <= radius + grow:
		return Part.ENGINE if p.z > engine_from_z else Part.CENTRE
	for i in wing_centres.size():
		var d: Vector3 = (p - wing_centres[i]).abs()
		var h: Vector3 = wing_halves[i] + Vector3(grow, grow, grow)
		if d.x <= h.x and d.y <= h.y and d.z <= h.z:
			return Part.LEFT_WING + i
	return -1


## Where the straight body-axes path from a to b first enters a hitbox:
## Vector2(fraction of the way from a to b, part), or (-1, -1) if it never
## does. A path that starts inside one is in it at 0. `grow` widens them (m).
func first_hit(a: Vector3, b: Vector3, grow: float) -> Vector2:
	var best: float = INF
	var part: int = -1
	var t: float = _capsule_entry(a, b, radius + grow)
	if t >= 0.0:
		best = t
		part = Part.ENGINE if a.lerp(b, t).z > engine_from_z else Part.CENTRE
	for i in wing_centres.size():
		var w: float = _box_entry(a, b, wing_centres[i], wing_halves[i] + Vector3(grow, grow, grow))
		if w >= 0.0 and w < best:
			best = w
			part = Part.LEFT_WING + i
	return Vector2(best, part) if part >= 0 else NO_HIT


## How close the straight body-axes path from a to b comes to each part, in
## Part order: Vector2(distance to the part's surface in m, 0 where it touches
## or is inside it; fraction of the way from a to b where it is first that
## close). Each part is convex, so along a straight path its distance falls to
## that point and rises after it.
func part_path_closest(a: Vector3, b: Vector3) -> Array[Vector2]:
	var split: Vector3 = engine_split()
	var centre: Vector2 = segment_segment(a, b, fuselage_from, split)
	var engine: Vector2 = segment_segment(a, b, split, fuselage_to)
	var out: Array[Vector2] = [Vector2(maxf(centre.x - radius, 0.0), centre.y),
		Vector2(maxf(engine.x - radius, 0.0), engine.y)]
	for i in wing_centres.size():
		out.append(segment_box(a, b, wing_centres[i], wing_halves[i]))
	return out


## How far a body point is from each part's surface, in Part order; 0 inside.
func part_distances(p: Vector3) -> PackedFloat64Array:
	var split: Vector3 = engine_split()
	var out := PackedFloat64Array([
		maxf(segment_segment(p, p, fuselage_from, split).x - radius, 0.0),
		maxf(segment_segment(p, p, split, fuselage_to).x - radius, 0.0)])
	for i in wing_centres.size():
		out.append(segment_box(p, p, wing_centres[i], wing_halves[i]).x)
	return out


## The point of the hitboxes nearest a body-axes point (the point itself if
## it's inside one).
func nearest_point(p: Vector3) -> Vector3:
	var axis: Vector3 = fuselage_to - fuselage_from
	var u: float = clampf((p - fuselage_from).dot(axis) / axis.length_squared(), 0.0, 1.0) if axis.length_squared() > 0.0 else 0.0
	var on_axis: Vector3 = fuselage_from + axis * u
	var off: Vector3 = p - on_axis
	var gap: float = off.length() - radius
	if gap <= 0.0:
		return p
	var best: Vector3 = on_axis + off * (radius / off.length())
	var least: float = gap
	for i in wing_centres.size():
		var low: Vector3 = wing_centres[i] - wing_halves[i]
		var high: Vector3 = wing_centres[i] + wing_halves[i]
		var q := Vector3(clampf(p.x, low.x, high.x), clampf(p.y, low.y, high.y), clampf(p.z, low.z, high.z))
		var d: float = p.distance_to(q)
		if d <= 0.0:
			return p
		if d < least:
			least = d
			best = q
	return best


## Where the capsule's axis passes from the centre to the engine.
func engine_split() -> Vector3:
	var axis: Vector3 = fuselage_to - fuselage_from
	var u: float = 0.5 if absf(axis.z) < 1e-9 else clampf((engine_from_z - fuselage_from.z) / axis.z, 0.0, 1.0)
	return fuselage_from + axis * u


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


## Segment against the fuselage capsule: the fraction along a→b where it
## first enters, or -1.
func _capsule_entry(a: Vector3, b: Vector3, r: float) -> float:
	var axis: Vector3 = fuselage_to - fuselage_from
	var length: float = a.distance_to(b)
	var s0: float = clampf((a - fuselage_from).dot(axis) / axis.length_squared(), 0.0, 1.0)
	if a.distance_to(fuselage_from + axis * s0) <= r:
		return 0.0
	if length <= 0.0:
		return -1.0
	var rd: Vector3 = (b - a) / length
	var oa: Vector3 = a - fuselage_from
	var baba: float = axis.dot(axis)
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
	for end in [fuselage_from, fuselage_to]:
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
