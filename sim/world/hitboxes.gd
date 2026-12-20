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
