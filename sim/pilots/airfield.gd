## A base's flight line (Prototype missions: Front Line): the airbase's runway
## or the carrier's deck. The True Star: a cratered runway or a hit deck can't
## launch or rearm. A bomb, rocket or shell that bursts on the runway, on the
## ground (not in the air above it), leaves a crater there; one that strikes
## the carrier or bursts on its deck hits the deck. Its crews repair the
## damage one crater or hit at a time, repair_s each, and until all of it is
## repaired it can launch and rearm no jet. A sunk carrier's deck never can
## again.
##
## Not yet in the world's state, as the base's waves aren't: a replay or
## rewind of a match needs the world to keep the same damage (Bases and the
## win).
extends RefCounted

const SimConstants = preload("res://sim/sim_constants.gd")

## A burst within this of the ground under it is on the runway, not above it.
const ON_GROUND_M: float = 3.0

enum Kind { RUNWAY, DECK }

var kind: int = Kind.RUNWAY
## The carrier's place in the world's vehicles, for a deck.
var carrier: int = -1
var repair_ticks: int = 0
## Its damage not yet repaired, oldest first: each [x, z] where it burst; and
## the ticks left on the one being repaired.
var damage: Array = []
var repair_left: int = 0


## A runway, its damage repaired in repair_s a crater.
func configure_runway(repair_s: float) -> RefCounted:
	kind = Kind.RUNWAY
	repair_ticks = roundi(repair_s * SimConstants.TICK_RATE)
	return self


## A carrier's deck (the carrier at its place in the world's vehicles), its
## damage repaired in repair_s a hit.
func configure_deck(carrier_place: int, repair_s: float) -> RefCounted:
	kind = Kind.DECK
	carrier = carrier_place
	repair_ticks = roundi(repair_s * SimConstants.TICK_RATE)
	return self


## Takes in the bursts of the world's last tick, and repairs on. Call once a
## tick, before the world steps.
func update(world: RefCounted) -> void:
	for ends in [world.bomb_ends, world.rocket_ends]:
		for end in ends:
			var at: Vector3 = end.get("at", Vector3.INF)
			if at == Vector3.INF or not _on_it(world, end, at):
				continue
			damage.append([at.x, at.z])
			if damage.size() == 1:
				repair_left = repair_ticks
	if not damage.is_empty():
		repair_left -= 1
		if repair_left <= 0:
			damage.pop_front()
			repair_left = repair_ticks if not damage.is_empty() else 0


## Whether a burst at a point was on it: on the runway's surface, or striking
## the carrier or on its deck.
func _on_it(world: RefCounted, end: Dictionary, at: Vector3) -> bool:
	if kind == Kind.RUNWAY:
		return world.structures.on_runway(at.x, at.z) and at.y - world.terrain.height_at(at.x, at.z) <= ON_GROUND_M
	if int(end.get("vehicle", -1)) == carrier:
		return true
	return world.structures.over_deck(at.x, at.z) and at.y >= world.structures.deck_centre.y - ON_GROUND_M


## Whether it can launch jets now: none of its damage left to repair, and, a
## deck, its carrier afloat.
func can_launch(world: RefCounted) -> bool:
	if not damage.is_empty():
		return false
	return kind == Kind.RUNWAY or not world.vehicles[carrier].wrecked


## Whether it can rearm jets now: as for launching.
func can_rearm(world: RefCounted) -> bool:
	return can_launch(world)
