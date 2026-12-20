## A bomb's or rocket's blast: what it hands each truck and each part of
## every jet near where it burst, by distance, in its type's game numbers
## (res://data/stores/blasts.json). The truck or jet part it struck takes the
## direct hit.
## Everything within full_within m takes the full blast; past that the damage
## falls off in a straight line to nothing at the edge. The blast has a shape.
## A bomb's spreads up and out from where it burst: anything above the burst
## counts its height as 1 / up_share times as far, so up into the air the
## blast reaches up_share as far as it does along the ground. A rocket's is
## thrown forward along its path: anything behind the burst counts its
## distance back as 1 / back_share times as far, so behind the way the rocket
## was flying the blast reaches back_share as far as ahead. Damage goes
## through take_hit, like a round's. The jet that dropped the bomb or fired
## the rocket is never hurt by it.
extends RefCounted


## The damage at a blast distance, for a bomb type.
static func at_distance(type: RefCounted, distance: float) -> float:
	if distance <= type.full_within:
		return type.full
	if distance >= type.edge:
		return 0.0
	return type.full * (type.edge - distance) / (type.edge - type.full_within)


## How far a truck's box is from a burst, by the blast's measure.
static func truck_distance(truck: RefCounted, burst: Vector3, up_share: float) -> float:
	# The burst in the truck's own axes (its up is the world's up).
	var p: Vector3 = truck.local(burst)
	var across: float = maxf(absf(p.x) - truck.half.x, 0.0)
	var along: float = maxf(absf(p.z) - truck.half.z, 0.0)
	var below: float = -truck.half.y - p.y
	var above: float = p.y - truck.half.y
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
## index: damage}, "jets": {jet index: PackedFloat64Array of damage per part
## (Hitboxes.Part order)}}.
static func burst(world: RefCounted, bomb: RefCounted, end: Dictionary, from_positions: PackedVector3Array,
		from_orientations: Array) -> Dictionary:
	var type: RefCounted = bomb.type
	var at: Vector3 = end.at
	var trucks: Dictionary = {}
	for k in world.trucks.size():
		var truck: RefCounted = world.trucks[k]
		var amount: float = type.direct_hit
		if k != end.truck:
			var gap: float = truck_distance(truck, at, type.up_share)
			if type.back_share < 1.0:
				gap *= back_stretch(truck.nearest_point(at) - at, end.way, type.back_share)
			amount = at_distance(type, gap)
		if amount > 0.0:
			truck.take_hit(amount)
			trucks[k] = amount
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
	return {"trucks": trucks, "jets": jets}
