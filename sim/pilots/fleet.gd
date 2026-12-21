## The carrier side's ships at sea and their helmsmen (Prototype missions:
## Front Line, res://data/naval/fleet.json). The carrier group: the carrier
## holds its spot where the map puts it, and its escorts keep station on it
## by their helmsmen, in an inner and an outer ring with a picket out ahead
## toward the enemy. Each tick it works out the controls for every one of its
## ships, as a base command does for its columns' vehicles.
##
## Its landing craft carry the carrier side's waves ashore. A wave its base
## sends (base_command.gd) embarks in as many craft as it needs, each with
## its load of the wave's vehicles in marching order; each craft waits at its
## own berth, in a line beside the carrier. The landing beach is cut into
## lanes; a wave's craft take a block of free lanes side by side, the block
## nearest where the roads leave the beach, and run in along them until they
## run aground, or wait at their berths, loaded, until such a block is free,
## so no two craft ever share a lane. Once every craft of a wave has beached
## or sunk, the wave comes ashore: the vehicles of the craft that beached,
## for the base to put in a line along the sand in front of them, up the
## beach from where it's dry; those of a sunk craft are lost with it. The
## craft back off, which frees their lanes, sail back to their berths and
## wait there for the next wave; a wave with no craft waiting gets new ones.
##
## Not yet in the world's state, as the base's waves aren't: a replay or
## rewind of a match needs the world to land the same waves (Bases and the
## win).
extends RefCounted

const Helmsman = preload("res://sim/pilots/helmsman.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")

const SHIPS_FILE: String = "res://data/naval/ships.json"

const KNOT: float = 1852.0 / 3600.0
## How far apart, along the beach, it finds where the sand is dry.
const DRY_STEP_M: float = 10.0
## What a landing craft is doing: empty at its berth, loaded there waiting
## for lanes, running in, beached, backing off or sailing back.
enum Craft { WAITING, LOADED, RUNNING_IN, BEACHED, BACKING_OFF, SAILING_BACK }

var side: int = 0
## Its ships' places in the world's vehicles, and each one's helmsman (none
## for the carrier, which holds its spot).
var ships := PackedInt32Array()
var helms: Array = []
## The carrier's place in the world's vehicles.
var carrier: int = -1
## Its landing numbers and the landing beach (the map's).
var landing_numbers: Dictionary = {}
var beach: Dictionary = {}
## The beach's lanes: each one's middle along the beach (z), where its
## waterline is (x) and the craft holding it (-1 if none). And where the sand
## is dry (x), every DRY_STEP_M along the beach from its start.
var lanes_z := PackedFloat64Array()
var lanes_shore := PackedFloat64Array()
var lane_holder := PackedInt32Array()
var dry_line := PackedFloat64Array()
## Its landing craft: each one's place in the world's vehicles, its ship,
## helmsman, what it's doing (Craft), the landing it's in (-1 if none), its
## berth, the lane it holds (-1 if none) and its controls while it backs
## off, with the ticks it has left at it.
var craft := PackedInt32Array()
var craft_ships: Array = []
var craft_helms: Array = []
var craft_doing: Array = []
var craft_landing := PackedInt32Array()
var craft_berth := PackedInt32Array()
var craft_lane := PackedInt32Array()
var craft_backing: Array = []
var craft_backing_left := PackedInt32Array()
## Its landings: each a wave at sea, {"road", "level", "craft": the craft
## carrying it, "loads": each one's vehicles' kinds, "beached", "sunk": each
## one's, "sent": whether they've taken their lanes, "done"}.
var landings: Array = []


## Puts the carrier group to sea in a world: the carrier where the map's
## carrier is, facing as its deck does, and each escort at its station,
## facing the same way, with a helmsman keeping it there.
func configure_group(world: RefCounted, fleet: Dictionary, map: Dictionary, fleet_side: int) -> RefCounted:
	side = fleet_side
	var group: Dictionary = fleet.carrier_group
	landing_numbers = fleet.get("landing", {})
	beach = map.get("front_line", {}).get("beach", {})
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
	if not landing_numbers.is_empty() and not beach.is_empty():
		_cut_lanes(world)
	return self


## Where a station `right` metres to a ship's right and `ahead` metres ahead
## of it is on the map: [x, z].
static func station_of(ship: RefCounted, right: float, ahead: float) -> Vector2:
	var h: float = ship.heading
	return Vector2(ship.ground_x, ship.ground_z) + Vector2(cos(h), sin(h)) * right + Vector2(sin(h), -cos(h)) * ahead


## Works out this tick's controls for its ships and landing craft, into
## `drives` at their places in the world's vehicles (none for a ship holding
## its spot).
func control(world: RefCounted, drives: Array) -> void:
	for i in ships.size():
		var k: int = ships[i]
		if helms[i] != null and k < drives.size():
			drives[k] = helms[i].control(world.vehicles[k])
	for c in craft.size():
		var k: int = craft[c]
		if k >= drives.size():
			continue
		if craft_doing[c] == Craft.BACKING_OFF:
			drives[k] = craft_backing[c]
		else:
			drives[k] = craft_helms[c].control(craft_ships[c])


## A landing craft's berth: in a line beside the carrier, the first at the
## landing numbers' launch point (metres right of the carrier and ahead),
## the rest berth_m apart along it, one ahead, one astern, and so on.
func berth_point(world: RefCounted, berth: int) -> Vector2:
	var launch: Array = landing_numbers.launch
	var place: int = (berth + 1) / 2 * (1 if berth % 2 == 1 else -1)
	return station_of(world.vehicles[carrier], float(launch[0]), float(launch[1]) + place * float(landing_numbers.berth_m))


## Where, going east along the line z from from_x (out at sea), the ground
## first rises out of the sea, to a centimetre: where a ship runs aground
## (above sea level), or where it's dry if `dry` (where a vehicle drives and
## doesn't flood, vehicle.gd).
static func shore_x(world: RefCounted, z: float, from_x: float, dry: bool = false) -> float:
	var x: float = from_x
	while not _ashore(world, x, z, dry):
		x += 10.0
	var lo: float = x - 10.0
	var hi: float = x
	while hi - lo > 0.01:
		var mid: float = 0.5 * (lo + hi)
		if _ashore(world, mid, z, dry):
			hi = mid
		else:
			lo = mid
	return hi


static func _ashore(world: RefCounted, x: float, z: float, dry: bool) -> bool:
	if dry:
		return world.structures.surface_at(x, z, world.terrain)[1] != "sea"
	return world.terrain.height_at(x, z) > 0.0


## Cuts the beach into lanes lane_m apart either side of its middle, as many
## as fit, each with its waterline, and finds where the sand is dry along it.
func _cut_lanes(world: RefCounted) -> void:
	var from_z: float = float(beach.from_z)
	var to_z: float = float(beach.to_z)
	var lane_m: float = float(landing_numbers.lane_m)
	var count: int = int(floor((to_z - from_z) / lane_m))
	var out_x: float = berth_point(world, 0).x
	lanes_z.resize(count)
	lanes_shore.resize(count)
	lane_holder.resize(count)
	for i in count:
		lanes_z[i] = 0.5 * (from_z + to_z) + (i - (count - 1) * 0.5) * lane_m
		lanes_shore[i] = shore_x(world, lanes_z[i], out_x)
		lane_holder[i] = -1
	# The dry line, each point looked for from just off the last one's.
	dry_line.resize(int(floor((to_z - from_z) / DRY_STEP_M)) + 1)
	var x: float = out_x
	for i in dry_line.size():
		var z: float = from_z + i * DRY_STEP_M
		var from_x: float = x - 200.0
		while _ashore(world, from_x, z, true):
			from_x -= 200.0
		x = shore_x(world, z, from_x, true)
		dry_line[i] = x


## A wave of these kinds, sent down road `road` at a level, embarks: its
## vehicles in marching order, a craft's load at a time, in craft waiting at
## their berths or new ones, which run in at once if a block of lanes is
## free for them. Returns the landing's number.
func embark(world: RefCounted, kinds: Array, road: int, level: int) -> int:
	var kind: String = landing_numbers.craft
	var carries: int = maxi(int(DataFiles.load_json(SHIPS_FILE)[kind].get("carries", 1)), 1)
	var loads: Array = []
	for i in range(0, kinds.size(), carries):
		loads.append(kinds.slice(i, mini(i + carries, kinds.size())))
	if loads.size() > lanes_z.size():
		push_error("Fleet: a wave needs %d landing craft, more than the %d lanes the beach has" % [loads.size(), lanes_z.size()])
	var number: int = landings.size()
	var landing: Dictionary = {"road": road, "level": level, "craft": [], "loads": loads, "beached": [], "sunk": [],
		"sent": false, "done": false}
	for j in loads.size():
		var c: int = _waiting_craft()
		if c < 0:
			c = _new_craft(world, kind)
		craft_doing[c] = Craft.LOADED
		craft_landing[c] = number
		landing.craft.append(c)
		landing.beached.append(false)
		landing.sunk.append(false)
	landings.append(landing)
	_send(number)
	return number


## A new landing craft of this kind at the first berth no craft afloat has,
## with its helmsman. Returns its number.
func _new_craft(world: RefCounted, kind: String) -> int:
	var berth: int = 0
	while _berth_taken(berth):
		berth += 1
	var spot: Vector2 = berth_point(world, berth)
	var k: int = world.add_ship(kind, spot.x, spot.y, world.vehicles[carrier].heading, side)
	var helm: RefCounted = Helmsman.new()
	helm.speed = float(landing_numbers.cruise_kn) * KNOT
	craft.append(k)
	craft_ships.append(world.vehicles[k])
	craft_helms.append(helm)
	craft_doing.append(Craft.WAITING)
	craft_landing.append(-1)
	craft_berth.append(berth)
	craft_lane.append(-1)
	craft_backing.append(DriveInput.new())
	craft_backing_left.append(0)
	return craft.size() - 1


func _berth_taken(berth: int) -> bool:
	for c in craft.size():
		if craft_berth[c] == berth and not craft_ships[c].wrecked:
			return true
	return false


## A craft waiting at its berth for its next wave, or -1.
func _waiting_craft() -> int:
	for c in craft.size():
		if craft_doing[c] == Craft.WAITING and not craft_ships[c].wrecked:
			return c
	return -1


## Sends a landing's craft still afloat in, if a block of lanes side by side
## is free for them: the block nearest where the roads leave the beach, the
## lead's load in the lane at its end nearest there. Each runs in from its
## berth to off_beach_m off the waterline, then up its lane for a point
## inland_m past it, so it runs aground. Returns whether they went.
func _send(number: int) -> bool:
	var landing: Dictionary = landings[number]
	var going: Array = []
	for j in landing.craft.size():
		if not landing.sunk[j]:
			going.append(j)
	var block: int = _free_block(going.size())
	if block < 0:
		return false
	var exit_z: float = float(beach.exit[1])
	var last: int = block + going.size() - 1
	var flip: bool = absf(lanes_z[last] - exit_z) < absf(lanes_z[block] - exit_z)
	for g in going.size():
		var c: int = landing.craft[going[g]]
		var lane: int = last - g if flip else block + g
		var ship: RefCounted = craft_ships[c]
		var z: float = lanes_z[lane]
		var shore: float = lanes_shore[lane]
		lane_holder[lane] = c
		craft_lane[c] = lane
		craft_helms[c].sail_route([[ship.ground_x, ship.ground_z], [shore - float(landing_numbers.off_beach_m), z],
				[shore + float(landing_numbers.inland_m), z]], ship)
		craft_doing[c] = Craft.RUNNING_IN
	landing.sent = true
	return true


## The first of the free blocks of `count` lanes side by side whose middle
## is nearest where the roads leave the beach, or -1 if none is free.
func _free_block(count: int) -> int:
	if count <= 0:
		return 0
	var exit_z: float = float(beach.exit[1])
	var best: int = -1
	var best_off: float = INF
	for b in lanes_z.size() - count + 1:
		var free: bool = true
		for i in count:
			if lane_holder[b + i] >= 0:
				free = false
				break
		if not free:
			continue
		var off: float = absf(0.5 * (lanes_z[b] + lanes_z[b + count - 1]) - exit_z)
		if off < best_off:
			best = b
			best_off = off
	return best


## How many of its waves bound for road `road` are still at sea.
func at_sea(road: int) -> int:
	var count: int = 0
	for landing in landings:
		if not landing.done and landing.road == road:
			count += 1
	return count


## Moves its landings on a tick, and hands back the waves that have come
## ashore since: each {"road", "level", "kinds": the vehicles that got
## ashore, in marching order, "ashore": the line along the sand where they
## come ashore, [x, z] from the last to the lead}. Call once a tick, before
## its controls.
func come_ashore(world: RefCounted) -> Array:
	var ashore: Array = []
	for number in landings.size():
		var landing: Dictionary = landings[number]
		if landing.done:
			continue
		var all_in: bool = true
		for j in landing.craft.size():
			var c: int = landing.craft[j]
			var ship: RefCounted = craft_ships[c]
			if ship.wrecked and not landing.beached[j]:
				landing.sunk[j] = true
			elif landing.sent and ship.aground and not landing.beached[j]:
				landing.beached[j] = true
				craft_doing[c] = Craft.BEACHED
			all_in = all_in and (landing.beached[j] or landing.sunk[j])
		if not landing.sent and not all_in:
			_send(number)
			continue
		if not all_in:
			continue
		landing.done = true
		var kinds: Array = []
		var lanes: Array = []
		for j in landing.craft.size():
			var c: int = landing.craft[j]
			if landing.beached[j]:
				kinds += landing.loads[j]
				lanes.append(craft_lane[c])
			if craft_ships[c].wrecked:
				_free_lane(c)
			else:
				craft_doing[c] = Craft.BACKING_OFF
				craft_backing_left[c] = roundi(float(landing_numbers.back_off_s) * SimConstants.TICK_RATE)
				craft_backing[c].clear()
				craft_backing[c].throttle = -1.0
			craft_landing[c] = -1
		if not kinds.is_empty():
			ashore.append({"road": landing.road, "level": landing.level, "kinds": kinds,
				"ashore": ashore_line(lanes_z[lanes[lanes.size() - 1]], lanes_z[lanes[0]])})
	for c in craft.size():
		var ship: RefCounted = craft_ships[c]
		if ship.wrecked:
			continue
		var berth: Vector2 = berth_point(world, craft_berth[c])
		if craft_doing[c] == Craft.BACKING_OFF:
			craft_backing_left[c] -= 1
			if craft_backing_left[c] <= 0:
				_free_lane(c)
				craft_doing[c] = Craft.SAILING_BACK
				var off := Vector2(ship.ground_x - float(landing_numbers.off_beach_m), ship.ground_z)
				craft_helms[c].sail_route([[ship.ground_x, ship.ground_z], [off.x, off.y], [berth.x, berth.y]], ship)
		elif craft_doing[c] == Craft.SAILING_BACK and absf(ship.speed) < 1e-6 \
				and Vector2(ship.ground_x, ship.ground_z).distance_to(berth) <= Helmsman.HOLD_M:
			craft_doing[c] = Craft.WAITING
	return ashore


func _free_lane(c: int) -> void:
	if craft_lane[c] >= 0:
		lane_holder[craft_lane[c]] = -1
		craft_lane[c] = -1


## The line along the beach where a landing's vehicles come ashore, from the
## lane of its last craft that beached (z) to its lead's: ashore_m up the
## beach from where the sand is dry anywhere along it, [x, z] at each end.
func ashore_line(last_z: float, lead_z: float) -> Array:
	var dry: float = -INF
	var from_i: int = clampi(int(floor((minf(last_z, lead_z) - float(beach.from_z)) / DRY_STEP_M)), 0, dry_line.size() - 1)
	var to_i: int = clampi(int(ceil((maxf(last_z, lead_z) - float(beach.from_z)) / DRY_STEP_M)), 0, dry_line.size() - 1)
	for i in range(from_i, to_i + 1):
		dry = maxf(dry, dry_line[i])
	var x: float = dry + float(landing_numbers.ashore_m)
	return [[x, last_z], [x, lead_z]]
