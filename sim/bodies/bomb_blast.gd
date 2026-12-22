## A bomb's, rocket's or shell's blast: what it hands each truck, each
## vehicle and each part of every jet near where it burst, by distance, in
## its type's game numbers (res://data/stores/blasts.json, and
## res://data/ground/shells.json for shells). The truck, vehicle or jet
## part it struck takes the direct hit. A vehicle's box counts like a
## truck's, in its own axes, tilted with the ground under it.
## Everything within full_within m takes the full blast; past that the damage
## falls off in a straight line to nothing at the edge. The blast has a shape.
## A bomb's spreads up and out from where it burst: anything above the burst
## counts its height as 1 / up_share times as far, so up into the air the
## blast reaches up_share as far as it does along the ground. A rocket's is
## thrown forward along its path: anything behind the burst counts its
## distance back as 1 / back_share times as far, so behind the way the rocket
## was flying the blast reaches back_share as far as ahead. Damage goes
## through take_hit, like a round's. The jet that dropped the bomb or fired
## the rocket, and the vehicle that fired the shell, are never hurt by it.
## Some rounds (an infantry anti-tank weapon's) a tank's front armour turns:
## struck on its front, it takes only that round's front share of the direct
## hit (direct_share).
extends RefCounted


## The damage at a blast distance, for a bomb type.
static func at_distance(type: RefCounted, distance: float) -> float:
	if distance <= type.full_within:
		return type.full
	if distance >= type.edge:
		return 0.0
	return type.full * (type.edge - distance) / (type.edge - type.full_within)


## How far a truck's or vehicle's box is from a burst, by the blast's
## measure, with the box where it stood `share` of the way through the tick.
## Only the part above the earth counts: a vehicle in cover has the earth
## between the burst and the rest.
static func truck_distance(truck: RefCounted, burst: Vector3, up_share: float, share: float = 1.0) -> float:
	# The burst in the exposed part's own axes (its up: the world's for a
	# truck, the ground's for a vehicle).
	var p: Vector3 = truck.exposed_local_at(burst, share)
	var half: Vector3 = truck.exposed_half()
	var across: float = maxf(absf(p.x) - half.x, 0.0)
	var along: float = maxf(absf(p.z) - half.z, 0.0)
	var below: float = -half.y - p.y
	var above: float = p.y - half.y
	var up: float = 0.0
	if below > 0.0:
		# The whole box is above the burst.
		up = below / up_share
	elif above > 0.0:
		up = above
	return Vector3(across, up, along).length()


## How much farther a target counts, by the blast's measure, for lying
## behind the way the rocket was flying (`way`, a unit vector): `toward` is
## the way from the burst to the target (a truck's nearest point, a jet's
## centre).
static func back_stretch(toward: Vector3, way: Vector3, back_share: float) -> float:
	var length: float = toward.length()
	if back_share >= 1.0 or length <= 0.0:
		return 1.0
	var back: float = toward.dot(way) / length
	if back >= 0.0:
		return 1.0
	return sqrt(1.0 - back * back + (back / back_share) * (back / back_share))


## How a jet part's distance from a burst counts, by the blast's measure: a
## jet above the burst counts as farther, by how steeply it's above it.
static func jet_stretch(rise: Vector3, up_share: float) -> float:
	var length: float = rise.length()
	if rise.y <= 0.0 or length <= 0.0:
		return 1.0
	var up: float = rise.y / length
	return sqrt(1.0 - up * up + (up / up_share) * (up / up_share))


## A bomb burst this tick (end: sim_world.gd's bomb end), end.share of the
## way through it. Each jet stood, at that moment, part way from where it
## began the tick (from_positions, from_orientations) to where it is now.
## Hands out the damage and returns what it handed out: {"trucks": {truck
## index: damage}, "vehicles": {vehicle index: damage}, "jets": {jet index:
## PackedFloat64Array of damage per part (Hitboxes.Part order)}}.
static func burst(world: RefCounted, bomb: RefCounted, end: Dictionary, from_positions: PackedVector3Array,
		from_orientations: Array) -> Dictionary:
	var type: RefCounted = bomb.type
	var at: Vector3 = end.at
	var trucks: Dictionary = _boxes(world.trucks, int(end.truck), type, at, end.way, end.share, -1)
	var vehicles: Dictionary = _boxes(world.vehicles, int(end.get("vehicle", -1)), type, at, end.way, end.share,
			-2 - bomb.launcher)
	var jets: Dictionary = {}
	var reach: float = type.edge * maxf(type.up_share, 1.0)
	for j in world.jets.size():
		var jet: RefCounted = world.jets[j]
		if j == bomb.launcher or jet.crashed:
			continue
		var place: Vector3 = from_positions[j].lerp(jet.position, end.share)
		# Quick check: is the burst anywhere near this jet?
		if (place - at).length() > jet.hitboxes.bound + jet.center_of_mass.length() + reach:
			continue
		var turn: Quaternion = (from_orientations[j] as Quaternion).slerp(jet.orientation, end.share)
		var d: PackedFloat64Array = jet.hitboxes.part_distances(turn.inverse() * (at - place) + jet.center_of_mass)
		var stretch: float = jet_stretch(place - at, type.up_share) * back_stretch(place - at, end.way, type.back_share)
		var struck: int = int(end.part) if j == int(end.get("jet", -1)) else -1
		var given := PackedFloat64Array()
		var any: bool = false
		for part in d.size():
			var amount: float = type.direct_hit if part == struck else at_distance(type, d[part] * stretch)
			given.append(amount)
			if amount > 0.0:
				jet.take_hit(part, amount)
				any = true
		if any:
			jets[j] = given
	return {"trucks": trucks, "vehicles": vehicles, "jets": jets}


## The share of a round's direct hit a box takes: the round's front share for
## its kind, struck on its front (coming at it, along the ground, from within
## the round's front arc of its nose), and all of it otherwise.
static func direct_share(type: RefCounted, box: RefCounted, way: Vector3) -> float:
	var front: Variant = type.front_shares.get(box.id)
	if front == null:
		return 1.0
	var nose: Vector3 = box.orientation() * Vector3.FORWARD
	var from := Vector2(-way.x, -way.z)
	var facing := Vector2(nose.x, nose.z)
	if from.length_squared() <= 0.0 or facing.length_squared() <= 0.0:
		return 1.0
	return float(front) if from.normalized().dot(facing.normalized()) >= cos(type.front_arc) else 1.0


## Hands each box (a truck's or a vehicle's) its damage from a burst at `at`,
## `share` of the way through the tick, with each box where it stood then:
## the direct hit for the one struck, its distance's share for the rest. The
## box that fired it (`own`, or -1) is never hurt by it. Returns {index:
## damage} for those it hurt.
static func _boxes(boxes: Array, struck: int, type: RefCounted, at: Vector3, way: Vector3, share: float, own: int) -> Dictionary:
	var given: Dictionary = {}
	for k in boxes.size():
		if k == own:
			continue
		var box: RefCounted = boxes[k]
		var amount: float = type.direct_hit
		if k == struck:
			amount *= direct_share(type, box, way)
		else:
			# Quick check: the blast's measure is never shorter than the plain
			# distance (over up_share, upward, where that is above 1), so a box
			# standing farther than the blast's edge, its size and how far it
			# moved this tick takes nothing.
			var moved: float = box.was_position.distance_to(box.position) if "was_position" in box else 0.0
			var near: float = type.edge * maxf(type.up_share, 1.0) + box.half.length() + box.half.y + moved
			if at.distance_squared_to(box.position) > near * near:
				continue
			var gap: float = truck_distance(box, at, type.up_share, share)
			if type.back_share < 1.0:
				gap *= back_stretch(box.nearest_point_at(at, share) - at, way, type.back_share)
			amount = at_distance(type, gap)
		if amount > 0.0:
			box.take_hit(amount)
			given[k] = amount
	return given
