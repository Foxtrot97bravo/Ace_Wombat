## The carrier side's ships at sea and their helmsmen (Prototype missions:
## Front Line, res://data/naval/fleet.json). The carrier group: the carrier
## holds its spot where the map puts it, and its escorts keep station on it
## by their helmsmen, in an inner and an outer ring with a picket out ahead
## toward the enemy. Each tick it works out the controls for every one of its
## ships, as a base command does for its columns' vehicles.
extends RefCounted

const Helmsman = preload("res://sim/pilots/helmsman.gd")

const KNOT: float = 1852.0 / 3600.0

var side: int = 0
## Its ships' places in the world's vehicles, and each one's helmsman (none
## for the carrier, which holds its spot).
var ships := PackedInt32Array()
var helms: Array = []
## The carrier's place in the world's vehicles.
var carrier: int = -1


## Puts the carrier group to sea in a world: the carrier where the map's
## carrier is, facing as its deck does, and each escort at its station,
## facing the same way, with a helmsman keeping it there.
func configure_group(world: RefCounted, fleet: Dictionary, map: Dictionary, fleet_side: int) -> RefCounted:
	side = fleet_side
	var group: Dictionary = fleet.carrier_group
	var deck: Array = map.carrier.deck_centre
	var facing: Array = map.carrier.heading
	var heading: float = atan2(float(facing[0]), -float(facing[2]))
	carrier = world.add_ship(group.carrier, float(deck[0]), float(deck[2]), heading, side)
	ships.append(carrier)
	helms.append(null)
	var escorts: Array = group.inner_ring + group.outer_ring + [group.picket]
	for escort in escorts:
		var spot: Vector2 = station_of(world.vehicles[carrier], float(escort[1]), float(escort[2]))
		var k: int = world.add_ship(escort[0], spot.x, spot.y, heading, side)
		var helm: RefCounted = Helmsman.new()
		helm.speed = float(group.cruise_kn) * KNOT
		helm.keep_station(world.vehicles[carrier], float(escort[1]), float(escort[2]))
		ships.append(k)
		helms.append(helm)
	return self


## Where a station `right` metres to a ship's right and `ahead` metres ahead
## of it is on the map: [x, z].
static func station_of(ship: RefCounted, right: float, ahead: float) -> Vector2:
	var h: float = ship.heading
	return Vector2(ship.ground_x, ship.ground_z) + Vector2(cos(h), sin(h)) * right + Vector2(sin(h), -cos(h)) * ahead


## Works out this tick's controls for its ships, into `drives` at their
## places in the world's vehicles (none for a ship holding its spot).
func control(world: RefCounted, drives: Array) -> void:
	for i in ships.size():
		var k: int = ships[i]
		if helms[i] != null and k < drives.size():
			drives[k] = helms[i].control(world.vehicles[k])
