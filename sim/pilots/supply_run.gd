## The carrier side's supply runs (Prototype missions: Front Line,
## res://data/naval/fleet.json "supply_run"): its supply ship sails the map's
## supply lane in from the sea, escorted by the sea wave, a destroyer and
## patrol boats keeping station around it by their helmsmen. If it gets
## through, coming to a stop at the lane's end, it brings the carrier side
## its reinforcements, tickets. It unloads there, then sails back out with
## its escorts, first turning about to the side clear of land, past the
## lane's start and out to sea, where it turns about again to wait offshore_m
## beyond the lane's start, facing in along it, so its next run, reload_s
## later, leaves formed up and sails straight in.
## A supply ship that's sunk brings nothing: its escorts stay by the wreck
## until the next run, reload_s later, brings a new one, and new escorts for
## any that were sunk. Each run leaves only once its escorts have formed up
## around it, so no supply ship sails the lane unescorted. One convoy runs at
## a time, so none ever meets another on the lane.
##
## Not yet in the world's state, as the base's waves aren't: a replay or
## rewind of a match needs the world to make the same runs (Bases and the
## win).
extends RefCounted

const Helmsman = preload("res://sim/pilots/helmsman.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")

const SHIPS_FILE: String = "res://data/naval/ships.json"

const KNOT: float = 1852.0 / 3600.0
## An escort has formed up once it's within this share of its station's
## distance from the supply ship of its station.
const FORMED_SHARE: float = 0.25
## What its convoy is doing: waiting offshore, sailing in, unloading at the
## lane's end or sailing back out.
enum Run { WAITING, SAILING_IN, UNLOADING, SAILING_OUT }

var numbers: Dictionary = {}
## The supply lane, [x, z] points from the sea in, and where the roads leave
## the beach, which it turns away from.
var lane: Array = []
var beach_at := Vector2.ZERO
## Where its convoy waits between runs, facing in, and the turn about that
## brings it there from the lane's start, [x, z] points.
var waiting_at := Vector2.ZERO
var _turn_points: Array = []
var side: int = 0
## Its supply ship's place in the world's vehicles and its helmsman, and its
## escorts' (-1 for one not yet made), one for each of the sea wave's
## stations.
var ship: int = -1
var ship_helm: RefCounted = null
var escorts := PackedInt32Array()
var escort_helms: Array = []
var doing: int = Run.WAITING
## When its next run is due (world ticks), the ticks left unloading, and
## the runs it has sent and that got through.
var next_tick: int = 0
var unload_left: int = 0
var runs: int = 0
var delivered: int = 0


## Puts its convoy to sea offshore of the supply lane's start, facing in:
## the supply ship and its escorts at their stations around it.
func configure(world: RefCounted, run_numbers: Dictionary, map: Dictionary, run_side: int) -> RefCounted:
	numbers = run_numbers
	lane = map.front_line.supply_lane
	var exit: Array = map.front_line.beach.exit
	beach_at = Vector2(float(exit[0]), float(exit[1]))
	side = run_side
	next_tick = roundi(float(numbers.first_s) * SimConstants.TICK_RATE)
	for i in numbers.sea_wave.size():
		escorts.append(-1)
		escort_helms.append(null)
	_lay_out_waiting(world)
	_new_ship(world, waiting_at, _leg_heading(0))
	_fill_escorts(world)
	return self


## The offshore point, offshore_m out to sea beyond the supply lane's start,
## on its first leg carried on.
func offshore_point() -> Vector2:
	var a := Vector2(float(lane[0][0]), float(lane[0][1]))
	var b := Vector2(float(lane[1][0]), float(lane[1][1]))
	return a - (b - a).normalized() * float(numbers.offshore_m)


## Where its convoy waits, facing in: at the offshore point, on the lane's
## first leg carried out to sea. And the turn about that brings it there from
## the lane's start: out a tactical diameter to one side of that line (the
## side clear of land for the turn, away from the beach if both are), on out
## a tactical diameter past the offshore point, across, and back in along the
## line.
func _lay_out_waiting(world: RefCounted) -> void:
	var radius: float = float(DataFiles.load_json(SHIPS_FILE)[numbers.ship].tactical_diameter_m) * 0.5
	var off: Vector2 = offshore_point()
	var a := Vector2(float(lane[0][0]), float(lane[0][1]))
	var out_way: Vector2 = (off - a).normalized()
	var across := Vector2(-out_way.y, out_way.x)
	var beyond: Vector2 = off + out_way * 2.0 * radius
	var reach: float = _reach()
	var one_clear: bool = clear_turn(world, beyond + across * radius, radius, reach)
	var other_clear: bool = clear_turn(world, beyond - across * radius, radius, reach)
	if (other_clear and not one_clear) or (one_clear == other_clear
			and (off - across * 2.0 * radius).distance_to(beach_at) > (off + across * 2.0 * radius).distance_to(beach_at)):
		across = -across
	waiting_at = off
	_turn_points = [off + across * 2.0 * radius, beyond + across * 2.0 * radius, beyond]


## How far out its farthest escort's station is from the supply ship.
func _reach() -> float:
	var reach: float = 0.0
	for station in numbers.sea_wave:
		reach = maxf(reach, Vector2(float(station[1]), float(station[2])).length())
	return reach


func _lane_end() -> Vector2:
	return Vector2(float(lane[lane.size() - 1][0]), float(lane[lane.size() - 1][1]))


## Which way the lane's leg from point i runs.
func _leg_heading(i: int) -> float:
	return atan2(float(lane[i + 1][0]) - float(lane[i][0]), -(float(lane[i + 1][1]) - float(lane[i][1])))


## A new supply ship at a point, facing a way, with its helmsman, and its
## escorts afloat taking station on it.
func _new_ship(world: RefCounted, at: Vector2, heading: float) -> void:
	ship = world.add_ship(numbers.ship, at.x, at.y, heading, side)
	ship_helm = Helmsman.new()
	ship_helm.speed = float(numbers.cruise_kn) * KNOT
	for i in escorts.size():
		if escorts[i] >= 0 and not world.vehicles[escorts[i]].wrecked:
			var station: Array = numbers.sea_wave[i]
			escort_helms[i].keep_station(world.vehicles[ship], float(station[1]), float(station[2]))


## New escorts, at their stations around the supply ship, for any of the sea
## wave's stations with none afloat.
func _fill_escorts(world: RefCounted) -> void:
	var supply: RefCounted = world.vehicles[ship]
	for i in escorts.size():
		if escorts[i] >= 0 and not world.vehicles[escorts[i]].wrecked:
			continue
		var station: Array = numbers.sea_wave[i]
		var spot: Vector2 = _station_of(supply, float(station[1]), float(station[2]))
		escorts[i] = world.add_ship(station[0], spot.x, spot.y, supply.heading, side)
		var helm: RefCounted = Helmsman.new()
		helm.speed = float(numbers.escort_kn) * KNOT
		helm.keep_station(supply, float(station[1]), float(station[2]))
		escort_helms[i] = helm


static func _station_of(on: RefCounted, right: float, ahead: float) -> Vector2:
	var h: float = on.heading
	return Vector2(on.ground_x, on.ground_z) + Vector2(cos(h), sin(h)) * right + Vector2(sin(h), -cos(h)) * ahead


## Whether every escort afloat is within FORMED_SHARE of its station's
## distance from the supply ship of its station.
func formed(world: RefCounted) -> bool:
	for i in escorts.size():
		var escort: RefCounted = world.vehicles[escorts[i]]
		if escort.wrecked:
			continue
		var station: Array = numbers.sea_wave[i]
		var reach: float = Vector2(float(station[1]), float(station[2])).length()
		if Vector2(escort.ground_x, escort.ground_z).distance_to(escort_helms[i].station()) > FORMED_SHARE * reach:
			return false
	return true


## Whether a ship has come to a stop at a point, within a helmsman's hold.
static func _stopped_at(ship_body: RefCounted, at: Vector2) -> bool:
	return absf(ship_body.speed) < 1e-6 and Vector2(ship_body.ground_x, ship_body.ground_z).distance_to(at) <= Helmsman.HOLD_M


## Moves its run on a tick. Returns the tickets its supply ship brought in
## this tick, if it got through then, otherwise 0. Call once a tick, before
## its controls.
func update(world: RefCounted) -> int:
	var supply: RefCounted = world.vehicles[ship]
	if supply.wrecked and doing != Run.WAITING:
		doing = Run.WAITING
		next_tick = world.tick + roundi(float(numbers.reload_s) * SimConstants.TICK_RATE)
		return 0
	match doing:
		Run.WAITING:
			if world.tick < next_tick:
				return 0
			if supply.wrecked:
				_new_ship(world, waiting_at, _leg_heading(0))
				supply = world.vehicles[ship]
			_fill_escorts(world)
			if not formed(world):
				return 0
			var route: Array = [[supply.ground_x, supply.ground_z]]
			route.append_array(lane)
			ship_helm.sail_route(route, supply)
			doing = Run.SAILING_IN
			runs += 1
		Run.SAILING_IN:
			if _stopped_at(supply, _lane_end()):
				doing = Run.UNLOADING
				unload_left = roundi(float(numbers.unload_s) * SimConstants.TICK_RATE)
				delivered += 1
				return int(numbers.tickets)
		Run.UNLOADING:
			unload_left -= 1
			if unload_left <= 0:
				ship_helm.sail_route(_route_out(world, supply), supply)
				doing = Run.SAILING_OUT
		Run.SAILING_OUT:
			if _stopped_at(supply, waiting_at):
				doing = Run.WAITING
				next_tick = world.tick + roundi(float(numbers.reload_s) * SimConstants.TICK_RATE)
	return 0


## Its way back out: first a tactical diameter out to one side, to turn
## about, then back along the lane, past the offshore point and about again
## to where it waits, facing in. At the lane's end it turns to the side
## where the water is clear of land all around its turn, out to its farthest
## escort's station either side; if both are, the side away from the beach.
func _route_out(world: RefCounted, supply: RefCounted) -> Array:
	var here := Vector2(supply.ground_x, supply.ground_z)
	var radius: float = float(supply.turn_radius)
	var right := Vector2(cos(supply.heading), sin(supply.heading))
	var reach: float = _reach()
	var right_clear: bool = clear_turn(world, here + right * radius, radius, reach)
	var left_clear: bool = clear_turn(world, here - right * radius, radius, reach)
	var side_way: Vector2 = right
	if left_clear and not right_clear:
		side_way = -right
	elif left_clear == right_clear and (here - right * 2.0 * radius).distance_to(beach_at) > (here + right * 2.0 * radius).distance_to(beach_at):
		side_way = -right
	var turn: Vector2 = here + side_way * 2.0 * radius
	var route: Array = [[here.x, here.y], [turn.x, turn.y]]
	for i in range(lane.size() - 2, -1, -1):
		route.append(lane[i])
	for p in _turn_points:
		route.append([p.x, p.y])
	route.append([waiting_at.x, waiting_at.y])
	return route


## Whether there's no land around a turning circle about `centre`, from
## `reach` inside its radius to `reach` outside it (looked at every 15°).
static func clear_turn(world: RefCounted, centre: Vector2, radius: float, reach: float) -> bool:
	for k in 24:
		var way: Vector2 = Vector2.from_angle(k * TAU / 24.0)
		for r in [maxf(radius - reach, 0.0), radius, radius + reach]:
			var p: Vector2 = centre + way * r
			if world.terrain.height_at(p.x, p.y) > 0.0:
				return false
	return true


## Works out this tick's controls for its supply ship and escorts, into
## `drives` at their places in the world's vehicles.
func control(world: RefCounted, drives: Array) -> void:
	if ship >= 0 and ship < drives.size():
		drives[ship] = ship_helm.control(world.vehicles[ship])
	for i in escorts.size():
		var k: int = escorts[i]
		if k >= 0 and k < drives.size():
			drives[k] = escort_helms[i].control(world.vehicles[k])
