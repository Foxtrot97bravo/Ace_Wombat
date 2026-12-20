## A ground unit's crew looking out: what they can see from their vehicle,
## and what they remember of it. Everything a unit's commander, driver and
## gunners know of the enemy comes from here; the tests audit that nothing
## else reaches it.
##
## The crew see an enemy only when the line from their eyes (the top of
## their vehicle, a head out of the hatch) to it is clear: no terrain or
## structure in the way, and enough light getting through the cloud (the
## weather's sight lines, Stage 12) and smoke on it. They see only as far as
## their eyes reach for something that size, the True Star's 5 km for a
## fighter in clear air, scaled by a vehicle's length against a fighter's,
## and by their optics (a scout's are better), and never past the weather's
## visibility. They look again five times a second, and a new contact counts
## as spotted only once they've had it in sight for a reaction time. What
## they lose sight of they remember: where they last saw it and which way it
## was going. They can be wrong.
##
## They see their friends the same way: each look, which of their own side's
## vehicles and jets outside their own unit are in sight (their own unit they
## know of without looking).
extends RefCounted

## Looks five times a second (the True Star's decisions re-checked).
const LOOK_TICKS: int = 24
## The True Star: a fighter spotted by eye in clear air at about 5 km. A
## vehicle is spotted that far for every FIGHTER_SIZE_M of its length.
const FIGHTER_SPOT_M: float = 5000.0
const FIGHTER_SIZE_M: float = 10.0
## A line of sight must keep this share of its light through cloud and smoke.
const SEE_THROUGH: float = 0.5
## A crew's eyes are this far above the top of their vehicle.
const EYE_ABOVE_M: float = 0.5

## How much farther than the bare eye the crew see, by their optics.
var optics: float = 1.0
## Seconds a new contact must stay in sight before it counts as spotted.
var reaction: float = 0.35
## What they've seen: key -> {"kind": "vehicle" or "jet", "at": where it was
## last seen, "heading": its velocity then, "tick": when, "since": the tick
## it came into sight, "in_sight", "spotted"}.
var contacts: Dictionary = {}
## Their own unit's vehicles, never counted among the friends they see.
var unit: Array = []
## Friends in sight at the last look, outside their own unit: key ->
## {"kind": "vehicle" or "jet", "at"}.
var friends: Dictionary = {}


## The crew's eyes, on top of their vehicle.
static func eyes_of(vehicle: RefCounted) -> Vector3:
	return vehicle.position + vehicle.orientation() * Vector3(0.0, 2.0 * vehicle.half.y + EYE_ABOVE_M, 0.0)


## How far these eyes see something of a length, m, in clear air.
func reach(length: float) -> float:
	return FIGHTER_SPOT_M * length / FIGHTER_SIZE_M * optics


## Whether a line from the eyes to a point is clear, by the world's terrain,
## structures, cloud and smoke.
static func clear_line(world: RefCounted, from: Vector3, to: Vector3, tick: int) -> bool:
	if world.terrain.first_hit(from, to) >= 0.0 or world.structures.first_hit(from, to, 0.0) >= 0.0:
		return false
	return world.sight_through(from, to, tick) >= SEE_THROUGH


## Sets the crew's optics and reaction time for a kind of vehicle, from the
## sight numbers (res://data/ground/sights.json).
func configure(kind: String, numbers: Dictionary) -> RefCounted:
	optics = float(numbers.optics.get(kind, 1.0))
	reaction = float(numbers.reaction_s)
	return self


## Looks out from a vehicle of a side, if it's time to (every LOOK_TICKS).
## Returns whether it looked.
func look(world: RefCounted, vehicle: RefCounted, side: int) -> bool:
	if world.tick % LOOK_TICKS != 0 or vehicle.wrecked:
		return false
	var eyes: Vector3 = eyes_of(vehicle)
	var visibility: float = world.wind.visibility_at(eyes, world.tick)
	for k in world.vehicles.size():
		var other: RefCounted = world.vehicles[k]
		if world.vehicle_sides[k] == side or world.vehicle_sides[k] < 0:
			continue
		var at: Vector3 = other.centre()
		_update("vehicle %d" % k, "vehicle", sees(world, eyes, at, 2.0 * other.half.z, visibility), at, other.velocity(), world.tick)
	for j in world.jets.size():
		if world.jet_sides.size() <= j or world.jet_sides[j] == side or world.jet_sides[j] < 0:
			continue
		var jet: RefCounted = world.jets[j]
		if jet.crashed:
			continue
		_update("jet %d" % j, "jet", sees(world, eyes, jet.position, FIGHTER_SIZE_M, visibility), jet.position, jet.velocity,
				world.tick)
	_look_for_friends(world, vehicle, side, eyes, visibility)
	return true


## Which of their own side's vehicles and jets outside their unit are in sight.
func _look_for_friends(world: RefCounted, vehicle: RefCounted, side: int, eyes: Vector3, visibility: float) -> void:
	friends = {}
	for k in world.vehicles.size():
		if world.vehicle_sides[k] != side:
			continue
		var other: RefCounted = world.vehicles[k]
		if other == vehicle or other.wrecked or unit.has(other):
			continue
		var at: Vector3 = other.centre()
		if sees(world, eyes, at, 2.0 * other.half.z, visibility):
			friends["vehicle %d" % k] = {"kind": "vehicle", "at": at}
	for j in mini(world.jets.size(), world.jet_sides.size()):
		if world.jet_sides[j] != side or world.jets[j].crashed:
			continue
		var jet: RefCounted = world.jets[j]
		if sees(world, eyes, jet.position, FIGHTER_SIZE_M, visibility):
			friends["jet %d" % j] = {"kind": "jet", "at": jet.position}


## Whether eyes see something of a length at a point: within their reach for
## it and the visibility, along a clear line.
func sees(world: RefCounted, eyes: Vector3, at: Vector3, length: float, visibility: float) -> bool:
	return eyes.distance_to(at) <= minf(reach(length), visibility) and clear_line(world, eyes, at, world.tick)


func _update(key: String, kind: String, seen: bool, at: Vector3, velocity: Vector3, tick: int) -> void:
	var known: Dictionary = contacts.get(key, {})
	if not seen:
		if not known.is_empty():
			known.in_sight = false
		return
	if known.is_empty() or not known.in_sight:
		known = {"kind": kind, "since": tick, "spotted": known.get("spotted", false)}
		contacts[key] = known
	known["at"] = at
	known["heading"] = velocity
	known["tick"] = tick
	known["in_sight"] = true
	if not known.spotted and (tick - int(known.since)) * (1.0 / 120.0) >= reaction:
		known.spotted = true


## The contacts spotted and in sight now, and those remembered.
func spotted() -> Array:
	var out: Array = []
	for key in contacts:
		if contacts[key].get("spotted", false):
			out.append(contacts[key])
	return out
