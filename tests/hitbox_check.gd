## For tests: how far a point is from a jet's hitboxes, worked out the plain
## way, one point at a time, independently of the sim's own path maths in
## hitboxes.gd. The jet stood at (position, orientation).
extends RefCounted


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
static func part_distances_from(jet: RefCounted, offset: Vector3, orientation: Quaternion) -> PackedFloat64Array:
	var hb: RefCounted = jet.hitboxes
	var p: Vector3 = orientation.inverse() * offset + jet.center_of_mass
	var axis: Vector3 = hb.fuselage_to - hb.fuselage_from
	# The capsule splits where its axis reaches the engine bay.
	var split_u: float = clampf((hb.engine_from_z - hb.fuselage_from.z) / axis.z, 0.0, 1.0) if absf(axis.z) > 1e-9 else 0.5
	var out := PackedFloat64Array()
	for half in [[0.0, split_u], [split_u, 1.0]]:
		var u: float = clampf((p - hb.fuselage_from).dot(axis) / axis.length_squared(), half[0], half[1])
		out.append(maxf(p.distance_to(hb.fuselage_from + axis * u) - hb.radius, 0.0))
	for i in hb.wing_centres.size():
		var q: Vector3 = (p - hb.wing_centres[i]).abs() - hb.wing_halves[i]
		out.append(Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length())
	return out


## The point of the jet's hitboxes nearest a point, given where that point is
## from the jet's centre in world axes: returned the same way, from the jet's
## centre in world axes. A point inside a hitbox is its own nearest point.
static func nearest_from(jet: RefCounted, offset: Vector3, orientation: Quaternion) -> Vector3:
	var hb: RefCounted = jet.hitboxes
	var p: Vector3 = orientation.inverse() * offset + jet.center_of_mass
	var best: Vector3 = p
	var least: float = INF
	var axis: Vector3 = hb.fuselage_to - hb.fuselage_from
	var u: float = clampf((p - hb.fuselage_from).dot(axis) / axis.length_squared(), 0.0, 1.0)
	var on_axis: Vector3 = hb.fuselage_from + axis * u
	var gap: float = p.distance_to(on_axis) - hb.radius
	if gap <= 0.0:
		return offset
	least = gap
	best = on_axis + (p - on_axis).normalized() * hb.radius
	for i in hb.wing_centres.size():
		var c: Vector3 = hb.wing_centres[i]
		var h: Vector3 = hb.wing_halves[i]
		var q := Vector3(clampf(p.x, c.x - h.x, c.x + h.x), clampf(p.y, c.y - h.y, c.y + h.y), clampf(p.z, c.z - h.z, c.z + h.z))
		var d: float = p.distance_to(q)
		if d <= 0.0:
			return offset
		if d < least:
			least = d
			best = q
	return orientation * (best - jet.center_of_mass)
