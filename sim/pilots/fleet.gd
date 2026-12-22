## The carrier side's ships at sea and their helmsmen (Prototype missions:
## Front Line, res://data/naval/fleet.json). The carrier group: the carrier
## holds its spot where the map puts it, and its escorts keep station on it
## by their helmsmen, in an inner and an outer ring with a picket out ahead
## toward the enemy. Each tick it works out the controls for every one of its
## ships, as a base command does for its columns' vehicles. Its supply runs
## bring the supply ship in along the supply lane (supply_run.gd).
##
## Its armed ships' crews look out (sight.gd) and their gunners lay and fire
## their guns (gunner.gd, as a ground vehicle's do): the destroyers' main
## guns on enemy ships and ground targets, the patrol boats' and the
## carrier's on jets. The troops show them targets by firing on them (the
## base command's show_targets): those they know of and engage as if they
## saw them, for a while, so their guns reach behind the beach and along the
## coast road, where they can't see from the sea.
##
## Its landing craft carry the carrier side's waves ashore. The landing
## beach is cut into lanes, and the craft wait at berths in a line across
## from it, beyond the carrier's inner ring. A wave its base sends
## (base_command.gd) takes a block of free lanes side by side, the block
## nearest where the roads leave the beach, or waits aboard until one is
## free, so no two craft ever share a lane. It goes in as many craft as it
## needs, each with its load of the wave's vehicles in marching order, the
## lead's in the lane at the block's end nearest the roads: the craft waiting
## nearest its lanes, or new ones at the free berths nearest them, each in
## the lane across from it, so their tracks never cross. They run in until
## they run aground. Once every craft of a wave has beached or sunk, the wave
## comes ashore: the vehicles of the craft that beached, for the base to put
## in a line along the sand in front of them, up the beach from where it's
## dry; those of a sunk craft are lost with it. The craft back off, which
## frees their lanes, and sail back to their berths between the lanes, clear
## of craft running in, to wait for the next wave.
##
## Not yet in the world's state, as the base's waves aren't: a replay or
## rewind of a match needs the world to land the same waves (Bases and the
## win).
extends RefCounted

const Helmsman = preload("res://sim/pilots/helmsman.gd")
const SupplyRun = preload("res://sim/pilots/supply_run.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Gunner = preload("res://sim/pilots/gunner.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")

const SHIPS_FILE: String = "res://data/naval/ships.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"

const KNOT: float = 1852.0 / 3600.0
## How far apart, along the beach, it finds where the sand is dry.
const DRY_STEP_M: float = 10.0
## How far behind the line of berths the next row is, if it fills.
const BERTH_ROW_M: float = 60.0
## What a landing craft is doing: waiting at its berth, running in, beached,
## backing off or sailing back.
enum Craft { WAITING, RUNNING_IN, BEACHED, BACKING_OFF, SAILING_BACK }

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
## Its berths: a line across from the beach, as far out as berth_x, each
## one's place along it (z); more rows behind it if it fills.
var berth_x: float = 0.0
var berths_z := PackedFloat64Array()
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
## Its armed ships' crews, by the ship's place in the world's vehicles: each
## {"sight", "gunner", "drive": the crew's own controls for a ship no
## helmsman steers}. The carrier group's and its supply run's, each manned
## as it puts to sea.
var crews: Dictionary = {}
## Targets its side's troops have shown it by firing on them, by contact key
## ("vehicle k"): {"seen": the troops' contact, "until": the tick it's shown
## till}.
var shown: Dictionary = {}
## Its supply runs along the supply lane (supply_run.gd), or null, and a
## script for them, for tests.
var supply: RefCounted = null
var supply_script: GDScript = SupplyRun
## Its landings: each a wave at sea, {"road", "level", "loads": its
## vehicles' kinds a craft's load at a time, in marching order, "craft": the
## craft carrying each load, "beached", "sunk": each one's, "sent": whether
## it has taken its lanes and gone, "done"}.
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
	if fleet.has("supply_run") and map.get("front_line", {}).has("supply_lane"):
		supply = supply_script.new().configure(world, fleet.supply_run, map, side)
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
	if supply != null:
		supply.control(world, drives)
	# Its gunners lay and fire, in the controls its helmsmen set, or, for a
	# ship none steers, in their own.
	for k in crews:
		if k >= drives.size() or world.vehicles[k].wrecked:
			continue
		var crew: Dictionary = crews[k]
		if drives[k] == null or drives[k] == crew.drive:
			crew.drive.clear()
			drives[k] = crew.drive
		crew.gunner.control(crew.sight.now, drives[k])


## Its armed ships' crews look out, each through a native view of the world
## if it's handed one (sight.gd's view_of), and come to know what its side's
## troops have shown it: an enemy they don't have in sight themselves they
## take to be where the troops see it, in sight, while it's shown. Call once
## a tick, before its controls.
func look(world: RefCounted, view: Object = null) -> void:
	_man_guns(world)
	for key in shown.keys():
		if shown[key].until < world.tick:
			shown.erase(key)
	for k in crews:
		var ship: RefCounted = world.vehicles[k]
		if ship.wrecked:
			continue
		var crew: Dictionary = crews[k]
		crew.sight.view = view
		crew.sight.look(world, ship, side)
		crew.sight.view = null
		for key in shown:
			var own: Variant = crew.sight.contacts.get(key)
			if own == null or not own.in_sight:
				var seen: Dictionary = shown[key].seen.duplicate()
				seen.in_sight = true
				seen.spotted = true
				seen.shown = true
				crew.sight.contacts[key] = seen


## Shows its ships' crews a target (a contact keyed "vehicle k", as the
## troops who fire on it see it) until a tick.
func show(key: String, seen: Dictionary, until: int) -> void:
	shown[key] = {"seen": seen, "until": until}


## Shows them a target no more: they keep it in sight only if they see it
## themselves.
func unshow(key: String) -> void:
	shown.erase(key)
	for k in crews:
		var own: Variant = crews[k].sight.contacts.get(key)
		if own != null and own.get("shown", false):
			own.in_sight = false


## A crew for every armed ship of its afloat that has none yet: eyes on its
## bridge, through the sight numbers, and a gunner on its gun.
func _man_guns(world: RefCounted) -> void:
	var afloat: Array = Array(ships)
	if supply != null:
		afloat.append(supply.ship)
		afloat.append_array(Array(supply.escorts))
	var numbers: Dictionary = {}
	for k in afloat:
		if k < 0 or crews.has(k):
			continue
		var ship: RefCounted = world.vehicles[k]
		if not ship.has_gun or ship.wrecked:
			continue
		if numbers.is_empty():
			numbers = DataFiles.load_json(SIGHTS_FILE)
		var sight: RefCounted = Sight.new().configure(ship.id, numbers)
		var own: Array = []
		for j in afloat:
			if j >= 0:
				own.append(world.vehicles[j])
		sight.unit = own
		sight.phase = k % Sight.LOOK_TICKS
		var gunner: RefCounted = Gunner.new()
		gunner.take_post(ship, sight, world.bomb_types[ship.shell_type] if ship.fires_shells else null,
				null if ship.fires_shells else world.gun_types[ship.gun_type], 104729 + k)
		crews[k] = {"sight": sight, "gunner": gunner, "drive": DriveInput.new()}


## Moves its supply run on a tick. Returns the tickets its supply ship
## brought in this tick, if it got through then. Call once a tick, before
## its controls.
func resupply(world: RefCounted) -> int:
	return supply.update(world) if supply != null else 0


## Where berth k is: [x, z].
func berth_point(k: int) -> Vector2:
	var count: int = berths_z.size()
	return Vector2(berth_x - (k / count) * BERTH_ROW_M, berths_z[k % count])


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
## as fit, each with its waterline; finds where the sand is dry along it; and
## lays out the berths across from it, berth_m apart, berths_right_m to the
## carrier's right.
func _cut_lanes(world: RefCounted) -> void:
	var from_z: float = float(beach.from_z)
	var to_z: float = float(beach.to_z)
	var lane_m: float = float(landing_numbers.lane_m)
	var count: int = int(floor((to_z - from_z) / lane_m))
	berth_x = station_of(world.vehicles[carrier], float(landing_numbers.berths_right_m), 0.0).x
	lanes_z.resize(count)
	lanes_shore.resize(count)
	lane_holder.resize(count)
	for i in count:
		lanes_z[i] = 0.5 * (from_z + to_z) + (i - (count - 1) * 0.5) * lane_m
		lanes_shore[i] = shore_x(world, lanes_z[i], berth_x)
		lane_holder[i] = -1
	# The dry line, each point looked for from just off the last one's.
	dry_line.resize(int(floor((to_z - from_z) / DRY_STEP_M)) + 1)
	var x: float = berth_x
	for i in dry_line.size():
		var z: float = from_z + i * DRY_STEP_M
		var from_x: float = x - 200.0
		while _ashore(world, from_x, z, true):
			from_x -= 200.0
		x = shore_x(world, z, from_x, true)
		dry_line[i] = x
	var berth_m: float = float(landing_numbers.berth_m)
	berths_z.resize(maxi(int(floor((to_z - from_z) / berth_m)), 1))
	for k in berths_z.size():
		berths_z[k] = from_z + (k + 0.5) * berth_m


## A wave of these kinds, sent down road `road` at a level, embarks: a
## craft's load of its vehicles at a time, in marching order, which go at
## once if a block of lanes is free for them. Returns the landing's number.
func embark(world: RefCounted, kinds: Array, road: int, level: int) -> int:
	var kind: String = landing_numbers.craft
	var carries: int = maxi(int(DataFiles.load_json(SHIPS_FILE)[kind].get("carries", 1)), 1)
	var loads: Array = []
	for i in range(0, kinds.size(), carries):
		loads.append(kinds.slice(i, mini(i + carries, kinds.size())))
	if loads.size() > lanes_z.size():
		push_error("Fleet: a wave needs %d landing craft, more than the %d lanes the beach has" % [loads.size(), lanes_z.size()])
	var number: int = landings.size()
	landings.append({"road": road, "level": level, "loads": loads, "craft": [], "beached": [], "sunk": [],
		"sent": false, "done": false})
	_send(world, number)
	return number


## Sends a landing in, if a block of lanes side by side is free for it: the
## block nearest where the roads leave the beach. For each lane, the craft
## waiting nearest across from it, or a new one at the free berth nearest
## it; then each craft takes the lane across from it in order, so their
## tracks never cross, and the lead's load goes in the lane at the block's
## end nearest the roads. Each runs in to off_beach_m off the waterline,
## then up its lane for a point inland_m past it, so it runs aground.
## Returns whether it went.
func _send(world: RefCounted, number: int) -> bool:
	var landing: Dictionary = landings[number]
	var count: int = landing.loads.size()
	var block: int = _free_block(count)
	if block < 0:
		return false
	var chosen: Array = []
	for i in count:
		var lane_z: float = lanes_z[block + i]
		var c: int = _waiting_craft_near(lane_z, chosen)
		if c < 0:
			c = _new_craft(world, _free_berth_near(lane_z))
		chosen.append(c)
	chosen.sort_custom(func(a: int, b: int) -> bool: return craft_ships[a].ground_z < craft_ships[b].ground_z)
	var exit_z: float = float(beach.exit[1])
	var flip: bool = absf(lanes_z[block + count - 1] - exit_z) < absf(lanes_z[block] - exit_z)
	for j in count:
		var i: int = count - 1 - j if flip else j
		var lane: int = block + i
		var c: int = chosen[i]
		var ship: RefCounted = craft_ships[c]
		var z: float = lanes_z[lane]
		var shore: float = lanes_shore[lane]
		lane_holder[lane] = c
		craft_lane[c] = lane
		craft_landing[c] = number
		craft_doing[c] = Craft.RUNNING_IN
		craft_helms[c].sail_route([[ship.ground_x, ship.ground_z], [shore - float(landing_numbers.off_beach_m), z],
				[shore + float(landing_numbers.inland_m), z]], ship)
		landing.craft.append(c)
		landing.beached.append(false)
		landing.sunk.append(false)
	landing.sent = true
	return true


## The first of the free blocks of `count` lanes side by side whose middle
## is nearest where the roads leave the beach, or -1 if none is free.
func _free_block(count: int) -> int:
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


## The craft waiting at its berth nearest across from z, not among `taken`,
## or -1 if none is waiting.
func _waiting_craft_near(z: float, taken: Array) -> int:
	var best: int = -1
	var best_off: float = INF
	for c in craft.size():
		if craft_doing[c] != Craft.WAITING or craft_ships[c].wrecked or taken.has(c):
			continue
		var off: float = absf(craft_ships[c].ground_z - z)
		if off < best_off:
			best = c
			best_off = off
	return best


## The free berth nearest across from z, in the first row with one free.
func _free_berth_near(z: float) -> int:
	var count: int = berths_z.size()
	var row: int = 0
	while true:
		var best: int = -1
		var best_off: float = INF
		for i in count:
			var k: int = row * count + i
			if _berth_taken(k):
				continue
			var off: float = absf(berths_z[i] - z)
			if off < best_off:
				best = k
				best_off = off
		if best >= 0:
			return best
		row += 1
	return -1


func _berth_taken(k: int) -> bool:
	for c in craft.size():
		if craft_berth[c] == k and not craft_ships[c].wrecked:
			return true
	return false


## A new landing craft at berth k, facing the beach, with its helmsman.
## Returns its number.
func _new_craft(world: RefCounted, k: int) -> int:
	var spot: Vector2 = berth_point(k)
	var v: int = world.add_ship(landing_numbers.craft, spot.x, spot.y, atan2(1.0, 0.0), side)
	var helm: RefCounted = Helmsman.new()
	helm.speed = float(landing_numbers.cruise_kn) * KNOT
	craft.append(v)
	craft_ships.append(world.vehicles[v])
	craft_helms.append(helm)
	craft_doing.append(Craft.WAITING)
	craft_landing.append(-1)
	craft_berth.append(k)
	craft_lane.append(-1)
	craft_backing.append(DriveInput.new())
	craft_backing_left.append(0)
	return craft.size() - 1


## How many of its waves bound for road `road` are still at sea or waiting
## to go.
func at_sea(road: int) -> int:
	var count: int = 0
	for landing in landings:
		if not landing.done and landing.road == road:
			count += 1
	return count


## Moves its landings on a tick, and hands back the waves that have come
## ashore since: each {"road", "level", "kinds": the vehicles that got
## ashore, in marching order, "wave_at": where in the wave each of them
## marched, "ashore": the line along the sand where they come ashore, [x, z]
## points from the last to the lead}. Call once a tick, before its controls.
func come_ashore(world: RefCounted) -> Array:
	var ashore: Array = []
	for number in landings.size():
		var landing: Dictionary = landings[number]
		if landing.done:
			continue
		if not landing.sent and not _send(world, number):
			continue
		var all_in: bool = true
		for j in landing.craft.size():
			var c: int = landing.craft[j]
			var ship: RefCounted = craft_ships[c]
			if ship.wrecked and not landing.beached[j]:
				landing.sunk[j] = true
			elif ship.aground and not landing.beached[j] and not landing.sunk[j]:
				landing.beached[j] = true
				craft_doing[c] = Craft.BEACHED
			all_in = all_in and (landing.beached[j] or landing.sunk[j])
		if not all_in:
			continue
		landing.done = true
		var kinds: Array = _loads_ashore(landing)
		var lanes: Array = []
		for j in landing.craft.size():
			var c: int = landing.craft[j]
			if landing.beached[j]:
				lanes.append(craft_lane[c])
			if craft_ships[c].wrecked:
				_free_lane(c)
			else:
				craft_doing[c] = Craft.BACKING_OFF
				craft_backing_left[c] = roundi(float(landing_numbers.back_off_s) * SimConstants.TICK_RATE)
				craft_backing[c].clear()
				craft_backing[c].throttle = -1.0
			craft_landing[c] = -1
		if not kinds.is_empty() and not lanes.is_empty():
			ashore.append({"road": landing.road, "level": landing.level, "kinds": kinds,
				"wave_at": _wave_at_ashore(landing), "ashore": ashore_line(lanes[lanes.size() - 1], lanes[0])})
	for c in craft.size():
		var ship: RefCounted = craft_ships[c]
		if ship.wrecked:
			continue
		var berth: Vector2 = berth_point(craft_berth[c])
		if craft_doing[c] == Craft.BACKING_OFF:
			craft_backing_left[c] -= 1
			if craft_backing_left[c] <= 0:
				# Out between its lane and the next, clear of craft running
				# in, then across to its berth.
				var between: float = lanes_z[craft_lane[c]] + 0.5 * float(landing_numbers.lane_m)
				var off: float = float(landing_numbers.off_beach_m)
				_free_lane(c)
				craft_doing[c] = Craft.SAILING_BACK
				craft_helms[c].sail_route([[ship.ground_x, ship.ground_z], [ship.ground_x - off, between],
						[berth.x + off, between], [berth.x, berth.y]], ship)
		elif craft_doing[c] == Craft.SAILING_BACK and absf(ship.speed) < 1e-6 \
				and Vector2(ship.ground_x, ship.ground_z).distance_to(berth) <= Helmsman.HOLD_M:
			craft_doing[c] = Craft.WAITING
	return ashore


## Where in its wave each vehicle of a landing that got ashore marched, in
## the order _loads_ashore gives them.
func _wave_at_ashore(landing: Dictionary) -> Array:
	var at: Array = []
	var start: int = 0
	for j in landing.craft.size():
		var count: int = landing.loads[j].size()
		if landing.beached[j]:
			for n in count:
				at.append(start + n)
		start += count
	return at


## The vehicles of a landing that got ashore: the loads of its craft that
## beached, in marching order.
func _loads_ashore(landing: Dictionary) -> Array:
	var kinds: Array = []
	for j in landing.craft.size():
		if landing.beached[j]:
			kinds += landing.loads[j]
	return kinds


func _free_lane(c: int) -> void:
	if craft_lane[c] >= 0:
		lane_holder[craft_lane[c]] = -1
		craft_lane[c] = -1


## The line along the beach where a landing's vehicles come ashore, lane by
## lane from that of its last craft that beached to its lead's: a point in
## front of each lane, ashore_m up the beach from where the sand is dry
## anywhere within a lane of it, so the line is dry all along. [x, z] points.
func ashore_line(last_lane: int, lead_lane: int) -> Array:
	var line: Array = []
	var step: int = 1 if lead_lane >= last_lane else -1
	var lane_m: float = float(landing_numbers.lane_m)
	var from_z: float = float(beach.from_z)
	for lane in range(last_lane, lead_lane + step, step):
		var z: float = lanes_z[lane]
		var lo: int = clampi(int(floor((z - lane_m - from_z) / DRY_STEP_M)), 0, dry_line.size() - 1)
		var hi: int = clampi(int(ceil((z + lane_m - from_z) / DRY_STEP_M)), 0, dry_line.size() - 1)
		var dry: float = -INF
		for i in range(lo, hi + 1):
			dry = maxf(dry, dry_line[i])
		line.append([dry + float(landing_numbers.ashore_m), z])
	if line.size() == 1:
		# One craft: the line runs along the beach from in front of it.
		line.push_front([line[0][0], line[0][1] - step * lane_m])
	return line
