## A base's command (Prototype missions: Front Line): it sends its troops out
## in waves, wave after wave, one down each of its routes every so often
## while it has fewer than a few there (res://data/ground/waves.json). Each
## wave is formed at the start of its road in marching order and becomes a
## column (column.gd) with its crews' sights, its hope and its gunners, and
## its platoon of infantry (the march's platoon, columns.json), each squad
## riding the vehicle of the wave it's given, with its leader, its men's
## sight and its gunner; every few waves one squad also carries a
## shoulder-fired anti-air missile. Waves due together leave one a tick, in
## route order.
##
## Its side's tickets are one pile (waves.json): a wave costs one per vehicle
## and one per squad as it leaves, and a pilot's respawn costs respawn_tickets
## (spend). Without enough for a wave, none leaves; without enough for a
## respawn, its pilots can't come back. Repairing and rearming cost nothing. Its
## side's troops get better as the war goes: every so often the waves it
## sends come a level up, their crews spotting sooner and seeing farther.
##
## Whatever of a beaten wave (pulled back or broken) gets home, within
## home_m of its road's start (columns.json), rides out with the next wave
## down that road, making it bigger, for no tickets (the True Star's
## regrouping): its vehicles join that wave's marching order among its own
## by kind, its squads join its platoon, and that wave waits at the road's
## start for those on foot to get on. A wave once all of it alive has been
## handed on is no longer the command's to lead. A wave that fell back to a
## spot short of home and holds it (column.gd) joins the next wave down its
## road where they meet instead (_join_where_they_meet).
##
## The command puts its waves into the world and gathers their crews' looks
## and their controls each tick, their squads' too; it never moves a vehicle
## or a squad any other way. A
## wave it sent stays its own, broken, dug in or gone, until all of it alive
## has ridden out again with a later wave.
##
## A base with a fleet (the carrier's) sends its waves by sea: each embarks
## in the fleet's landing craft as it leaves and comes ashore on the landing
## beach (fleet.gd), and the base puts the vehicles that got there in
## marching order along the line on the sand where they come ashore, formed
## into a column bound along it and up the beach to the road it was sent
## down. A wave at sea counts as on its road. A supply ship of its fleet that
## gets through adds its tickets to its side's pile (supply_run.gd). Its
## troops show its fleet's ships the targets they fire on (show_targets).
##
## A base with defenses (defenses.gd) has its sites' crews look out and lay
## their guns along with its waves. It has fallen once its core is gone: the
## airbase's core buildings all wrecked, or the carrier sunk. A base with a
## flight line (airfield.gd) can't launch or rearm jets while its runway is
## cratered or its deck hit.
##
## Not yet in the world's state: a replay or rewind of a match needs the
## world to make the same waves at the same ticks (Bases and the win).
extends RefCounted

const Column = preload("res://sim/pilots/column.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

## Its side, and its routes: each a road's points as [x, z], run from the
## end it drives from.
var side: int = 0
var routes: Array = []
var numbers: Dictionary = {}
var march: Dictionary = {}
var sight_numbers: Dictionary = {}
var hope_numbers: Dictionary = {}
## Every wave it has sent, in order, with each one's vehicles' places in
## the world, the route it took and its level.
var columns: Array = []
var indices: Array = []
## Each wave's squads' places in the world's squads, and how many of the
## world's squads it has looked through for crews that bailed out.
var squad_indices: Array = []
var _squads_seen: int = 0
var route_of: Array = []
var level_of: Array = []
## How many waves it has sent.
var waves_sent: int = 0
## How many times its waves have been due, and when they next are (a world
## tick).
var times_due: int = 0
var next_tick: int = 0
## Waves due but not yet sent: [route, level], in order.
var _due: Array = []
## Its side's tickets left, or -1 for a base with no pile (it pays nothing).
var tickets: int = -1
## A script for its columns, for tests.
var column_script: GDScript = Column
## Its fleet, if its waves go by sea (fleet.gd), or null.
var fleet: RefCounted = null
## Its defenses, the sites it holds and its core buildings (defenses.gd), or
## null.
var defenses: RefCounted = null
## Its flight line, its runway or its carrier's deck (airfield.gd), or null.
var airfield: RefCounted = null


## Takes command of a base in the wave numbers, on a map (its roads), with
## the march, sight and hope numbers its waves use.
func configure(base: String, wave_numbers: Dictionary, map: Dictionary, march_numbers: Dictionary,
		sights: Dictionary, hope: Dictionary) -> RefCounted:
	numbers = wave_numbers
	march = march_numbers
	sight_numbers = sights
	hope_numbers = hope
	var orders: Dictionary = numbers.bases[base]
	side = int(orders.side)
	tickets = int(orders.get("tickets", -1))
	routes = []
	for route in orders.routes:
		var points: Array = map.roads[route.road].points.duplicate()
		if route.from == "end":
			points.reverse()
		routes.append(points)
	next_tick = roundi(float(numbers.first_s) * SimConstants.TICK_RATE)
	return self


## The level its waves come at, a tick into the war.
func level_at(tick: int) -> int:
	var every: int = roundi(float(numbers.level_s) * SimConstants.TICK_RATE)
	return mini(tick / maxi(every, 1), numbers.levels.size() - 1)


## Sends its waves when they're due: one down each route, unless it already
## has most_on_road waves there with anyone alive. Crews that bailed out of
## its waves' vehicles join those waves on foot.
func update(world: RefCounted) -> void:
	if airfield != null:
		airfield.update(world)
	_take_crews(world)
	_join_where_they_meet(world)
	if world.tick >= next_tick:
		var level: int = level_at(world.tick)
		for r in routes.size():
			if on_road(r) < int(numbers.get("most_on_road", 1 << 30)):
				_due.append([r, level])
		times_due += 1
		next_tick += roundi(float(numbers.every_s) * SimConstants.TICK_RATE)
	# One wave a tick leaves, so sending never stalls a tick, if its side can
	# pay for it: by sea in the fleet's landing craft, or from its road's start.
	if not _due.is_empty():
		var send: Array = _due.pop_front()
		if spend(wave_cost()):
			if fleet != null:
				fleet.embark(world, march.wave, send[0], send[1])
			else:
				_send(world, send[0], send[1])
	# Its fleet's supply ship brings tickets when it gets through.
	if fleet != null:
		var brought: int = fleet.resupply(world)
		if brought > 0 and tickets >= 0:
			tickets += brought
	# Waves come ashore once every craft carrying them has beached or sunk.
	if fleet != null:
		for landed in fleet.come_ashore(world):
			var points: Array = landed.ashore.duplicate()
			points.append_array(routes[landed.road])
			_send_wave(world, landed.road, landed.level, landed.kinds, points, landed.get("wave_at", []))


## Crews that bailed out since it last looked (sim_world.gd), out of its
## waves' vehicles: each joins the wave it bailed out of as one of its squads
## (column.gd's take_crew), its controls going out with the rest.
func _take_crews(world: RefCounted) -> void:
	_squads_seen = take_crews(world, columns, squad_indices, _squads_seen)


## Crews that bailed out (sim_world.gd) among the world's squads from `seen`
## on, out of these columns' vehicles: each joins the column whose vehicle
## it bailed out of (one it hasn't handed on), as one of its squads
## (column.gd's take_crew), its place in the world's squads added to that
## column's in `squad_indices`. Returns how many of the world's squads have
## now been looked through. For anything leading columns, tests too.
static func take_crews(world: RefCounted, columns: Array, squad_indices: Array, seen: int) -> int:
	for k in range(seen, world.squads.size()):
		var crew: RefCounted = world.squads[k]
		if crew.crew_of == null:
			continue
		for c in columns.size():
			if columns[c].vehicles.has(crew.crew_of) and not columns[c].handed.has(crew.crew_of):
				columns[c].take_crew(crew)
				squad_indices[c].append(k)
				break
	return world.squads.size()


## What a wave costs: one ticket per vehicle and one per squad of its
## platoon (the True Star: a wave costs its vehicles and its infantry).
func wave_cost() -> int:
	return march.wave.size() + march.get("platoon", []).size()


## Pays from its side's tickets, if there are enough. Returns whether it paid.
func spend(amount: int) -> bool:
	if tickets < 0:
		return true
	if tickets < amount:
		return false
	tickets -= amount
	return true


## Whether its side's pilots can respawn: it has the tickets for one.
func can_respawn() -> bool:
	return tickets < 0 or tickets >= int(numbers.get("respawn_tickets", 0))


## How many of its waves on route r still have anyone alive out on it, in a
## vehicle or on foot, those at sea bound for it included: a beaten wave's
## troops home again aren't on the road.
func on_road(r: int) -> int:
	var count: int = fleet.at_sea(r) if fleet != null else 0
	for c in columns.size():
		if route_of[c] != r:
			continue
		var column: RefCounted = columns[c]
		var beaten: bool = column.broken or column.pulling_back
		for body in column.vehicles + column.squads:
			if not body.wrecked and not column.handed.has(body) and not (beaten and _home(column, body)):
				count += 1
				break
	return count


## Whether one of a wave's vehicles or squads is home: within home_m of its
## road's start.
func _home(column: RefCounted, body: RefCounted) -> bool:
	var start := Vector2(float(column.route[0][0]), float(column.route[0][1]))
	return Vector2(body.position.x, body.position.z).distance_to(start) <= float(march.get("home_m", -1.0))


## A wave down route r at a level: its vehicles bunched at the road's
## start in marching order, the lead ahead, formed into a column whose crews
## are of that level, with its hope and its guns manned.
func _send(world: RefCounted, r: int, level: int) -> void:
	_send_wave(world, r, level, march.wave, routes[r])


## A wave of these kinds, in marching order, at a level, sent along a route
## of [x, z] points (route r's road, or from where it comes ashore up to it):
## bunched at the route's start, the lead ahead, and formed into a column,
## its platoon riding. `wave_at` says where in the whole wave each of these
## marched, for a wave only part of which got there (by sea); empty for all.
func _send_wave(world: RefCounted, r: int, level: int, kinds: Array, points: Array, wave_at: Array = []) -> void:
	var bunched: float = float(numbers.bunched_m)
	var fresh: Array = []
	var fresh_places: Array = []
	for i in kinds.size():
		var along: float = bunched * (kinds.size() - 1 - i)
		var at: Array = _point_along(points, along)
		var k: int = world.add_vehicle(kinds[i], at[0], at[1], at[2], side)
		fresh_places.append(k)
		fresh.append(world.vehicles[k])
	# Whatever of its beaten waves down this road got home rides out with
	# this one: their vehicles in its marching order among its own, by kind
	# (scouts, then the main body, then the convoy).
	var home: Array = _gather_home(r)
	var members: Array = []
	var places: Array = []
	var at_fresh: Array = []
	at_fresh.resize(fresh.size())
	for group in [["scout_car"], ["tank", "anti_air_vehicle"], ["supply_truck"], []]:
		for i in fresh.size():
			if fresh[i].id in group or (group.is_empty() and at_fresh[i] == null):
				at_fresh[i] = members.size()
				members.append(fresh[i])
				places.append(fresh_places[i])
		for h in home[0]:
			if (h[0].id in group) or (group.is_empty() and not members.has(h[0])):
				members.append(h[0])
				places.append(h[1])
	var column: RefCounted = column_script.new()
	column.look_offset = (7 * waves_sent + 3 * side) % 24
	column.form(members, points, march, sight_numbers, side)
	# Its platoon, each squad on the vehicle it rides; one whose vehicle never
	# got there never came.
	var squad_places: Array = []
	var bodies: Array = []
	var rides: Array = []
	for entry in march.get("platoon", []):
		var i: int = int(entry.rides) if wave_at.is_empty() else wave_at.find(int(entry.rides))
		if i < 0 or i >= members.size() or members[i].seats.is_empty():
			continue
		var carrier: RefCounted = fresh[i]
		var k: int = world.add_squad(String(entry.kind), carrier.position.x, carrier.position.z, carrier.heading, side)
		world.squad_ride(k, fresh_places[i], carrier.seats[0])
		squad_places.append(k)
		bodies.append(world.squads[k])
		rides.append(at_fresh[i])
	# Every few waves one squad also carries a shoulder-fired anti-air missile.
	var missile: Dictionary = march.get("anti_air_missile", {})
	if not missile.is_empty() and (waves_sent + 1) % maxi(int(missile.every), 1) == 0 \
			and int(missile.squad) < bodies.size():
		bodies[int(missile.squad)].anti_air_missile = String(missile.missile)
	# The squads home with it, riding the vehicles home with it or on foot.
	for h in home[1]:
		bodies.append(h[0])
		squad_places.append(h[1])
		rides.append(members.find(h[0].carrier) if h[0].carrier != null else -1)
	column.take_platoon(bodies, rides, sight_numbers)
	var crews: Dictionary = numbers.levels[level]
	for sight in column.sights + column.squad_sights:
		sight.reaction = float(crews.reaction_s)
		sight.optics *= float(crews.optics)
	var number: int = waves_sent
	waves_sent += 1
	column.give_hope(hope_numbers, 100003 * (side + 1) + 101 * number)
	column.man_guns(world.bomb_types, world.gun_types, 7919 * (side + 1) + 97 * number)
	columns.append(column)
	indices.append(places)
	squad_indices.append(squad_places)
	route_of.append(r)
	level_of.append(level)
	_let_go_of_handed()


## Everything of its beaten waves (pulled back or broken) down route r that
## is alive and home, not yet handed on, each handed over now: [vehicles as
## [body, its place in the world's vehicles], squads as [body, its place in
## the world's squads]]. A squad home riding a vehicle that isn't comes
## with neither.
func _gather_home(r: int) -> Array:
	var vehicles_home: Array = []
	var squads_home: Array = []
	var gathered: Dictionary = {}
	for c in columns.size():
		var column: RefCounted = columns[c]
		if route_of[c] != r or not (column.broken or column.pulling_back):
			continue
		for i in column.vehicles.size():
			var vehicle: RefCounted = column.vehicles[i]
			if not vehicle.wrecked and not column.handed.has(vehicle) and _home(column, vehicle):
				vehicles_home.append([vehicle, indices[c][i]])
				gathered[vehicle] = true
				column.hand_over(vehicle)
	for c in columns.size():
		var column: RefCounted = columns[c]
		if route_of[c] != r or not (column.broken or column.pulling_back):
			continue
		for k in column.squads.size():
			var squad: RefCounted = column.squads[k]
			if squad.wrecked or column.handed.has(squad) or not _home(column, squad):
				continue
			if squad.carrier != null and not gathered.has(squad.carrier):
				continue
			squads_home.append([squad, squad_indices[c][k]])
			column.hand_over(squad)
	return [vehicles_home, squads_home]


## A wave holding a spot it fell back to (column.gd's holding_spot), or still
## pulling back to it or home in order, joins its side's next wave down the
## same road once that wave, on the march or set up and fighting its way on
## (not broken, pulling back, holding a spot or dug in), comes within join_m
## (columns.json) of its line (pulling back, of its rearmost living vehicle),
## from behind or ahead, some of it no more than join_m past that either: a
## beaten wave that falls back through a wave already in the fight joins it
## there. From there the
## two are one wave, for no tickets, the arriving wave's vehicles first in
## each part of the marching order (scouts, the main body, the convoy) and
## then the other's, with every squad of both. The new wave goes on at the
## arriving wave's level, once its squads on foot are aboard.
func _join_where_they_meet(world: RefCounted) -> void:
	var join: float = float(march.get("join_m", -1.0))
	if join < 0.0:
		return
	for h in columns.size():
		var held: RefCounted = columns[h]
		if held.broken or not (held.holding_spot or held.pulling_back):
			continue
		var meet: float = held.line_at if held.holding_spot else _rearmost(held)
		if meet == INF:
			continue
		for c in range(h + 1, columns.size()):
			var next: RefCounted = columns[c]
			if route_of[c] != route_of[h] or next.broken or next.pulling_back or next.holding_spot or next.dug_in:
				continue
			if _foremost(next) >= meet - join and _rearmost(next) <= meet + join:
				_merge(world, h, c)
				return


## How far along its route the rearmost living vehicle of a wave is, wherever
## it's heading, m; INF with none.
static func _rearmost(column: RefCounted) -> float:
	var rear: float = INF
	for i in column.vehicles.size():
		var vehicle: RefCounted = column.vehicles[i]
		if not vehicle.wrecked and not column.handed.has(vehicle):
			rear = minf(rear, column._line.nearest_along(Vector2(vehicle.ground_x, vehicle.ground_z)))
	return rear


## How far along its route the foremost living vehicle of a wave on its route
## is (its scouts off the road left out), m.
static func _foremost(column: RefCounted) -> float:
	var front: float = -INF
	for i in column.vehicles.size():
		if not column.vehicles[i].wrecked and not column.drivers[i].pulled_off:
			front = maxf(front, column.drivers[i].along)
	return front


## Wave h, holding its spot, and wave c, come up to it, become one wave in
## c's place (_join_where_they_meet).
func _merge(world: RefCounted, h: int, c: int) -> void:
	var held: RefCounted = columns[h]
	var next: RefCounted = columns[c]
	var parts: Array = [[next, indices[c], squad_indices[c]], [held, indices[h], squad_indices[h]]]
	var members: Array = []
	var places: Array = []
	for group in [["scout_car"], ["tank", "anti_air_vehicle"], ["supply_truck"], []]:
		for part in parts:
			var column: RefCounted = part[0]
			for i in column.vehicles.size():
				var vehicle: RefCounted = column.vehicles[i]
				if vehicle.wrecked or column.handed.has(vehicle) or members.has(vehicle):
					continue
				if group.is_empty() or vehicle.id in group:
					members.append(vehicle)
					places.append(part[1][i])
	var bodies: Array = []
	var squad_places: Array = []
	var rides: Array = []
	for part in parts:
		var column: RefCounted = part[0]
		for k in column.squads.size():
			var squad: RefCounted = column.squads[k]
			if squad.wrecked or column.handed.has(squad):
				continue
			bodies.append(squad)
			squad_places.append(part[2][k])
			rides.append(members.find(squad.carrier) if squad.carrier != null else -1)
	var joined: RefCounted = column_script.new()
	joined.look_offset = next.look_offset
	joined.form(members, next.route, march, sight_numbers, side)
	joined.take_platoon(bodies, rides, sight_numbers)
	var crews: Dictionary = numbers.levels[level_of[c]]
	for sight in joined.sights + joined.squad_sights:
		sight.reaction = float(crews.reaction_s)
		sight.optics *= float(crews.optics)
	joined.give_hope(hope_numbers, 100003 * (side + 1) + 101 * waves_sent + 53 * h + c)
	joined.man_guns(world.bomb_types, world.gun_types, 7919 * (side + 1) + 97 * waves_sent + 31 * h + c)
	columns[c] = joined
	indices[c] = places
	squad_indices[c] = squad_places
	columns.remove_at(h)
	indices.remove_at(h)
	squad_indices.remove_at(h)
	route_of.remove_at(h)
	level_of.remove_at(h)


## Lets go of every wave all of whose living members have been handed on to
## later waves: it's no longer the command's to lead.
func _let_go_of_handed() -> void:
	var c: int = 0
	while c < columns.size():
		if not columns[c].handed.is_empty() and columns[c].all_handed():
			columns.remove_at(c)
			indices.remove_at(c)
			squad_indices.remove_at(c)
			route_of.remove_at(c)
			level_of.remove_at(c)
		else:
			c += 1


## The point `along` m along a route of [x, z] points, and the way the route
## runs there (a heading, radians from north, clockwise): [x, z, heading].
static func _point_along(points: Array, along: float) -> Array:
	var left: float = along
	for i in points.size() - 1:
		var a := Vector2(float(points[i][0]), float(points[i][1]))
		var b := Vector2(float(points[i + 1][0]), float(points[i + 1][1]))
		var span: float = a.distance_to(b)
		if left <= span or i == points.size() - 2:
			var p: Vector2 = a.lerp(b, clampf(left / maxf(span, 1e-6), 0.0, 1.0))
			var d: Vector2 = b - a
			return [p.x, p.y, atan2(d.x, -d.y)]
		left -= span
	return [float(points[0][0]), float(points[0][1]), 0.0]


## Every wave's crews look out (call every tick).
func look(world: RefCounted) -> void:
	look_all(world, [self])


## Every base's columns look, every crew through one native view of the world
## worked out for them all (sight.gd's view_of), handed to each crew just
## before its column looks and taken back after. Nothing moves while they
## look, so one view does for every base's crews.
static func look_all(world: RefCounted, bases: Array) -> void:
	var view: Object = Sight.view_of(world)
	for base in bases:
		for column in base.columns:
			for sight in column.sights + column.squad_sights:
				sight.view = view
			column.look(world)
			for sight in column.sights + column.squad_sights:
				sight.view = null
		if base.fleet != null:
			base.show_targets(world)
			base.fleet.look(world, view)
		if base.defenses != null:
			base.defenses.look(world, view)


## Its troops show its fleet's ships a target by firing on it: an enemy
## vehicle that fire from one of its columns' guns lands within show_m of,
## and that the crew who fired has spotted and in sight, is shown to the
## ships (fleet.gd) as that crew sees it, for show_s. A target shown stays
## shown only while one of its crews still has it in sight, as they now see
## it: once none does, or they see it go up, it's shown no more.
func show_targets(world: RefCounted) -> void:
	if fleet == null or not sight_numbers.has("show_m"):
		return
	for key in fleet.shown.keys():
		var seen: Dictionary = _troops_see(key)
		if seen.is_empty():
			fleet.unshow(key)
		else:
			fleet.shown[key].seen = seen
	var landings: Array = Sight.landings_of(world)
	if landings.is_empty():
		return
	var crews: Dictionary = {}
	for landing in landings:
		if landing[5] != side or landing[4] != "vehicle":
			continue
		if crews.is_empty():
			for column in columns:
				for i in column.vehicles.size():
					if not column.handed.has(column.vehicles[i]):
						crews[column.vehicles[i]] = column.sights[i]
		var k: int = int(String(landing[3]).get_slice(" ", 1))
		var crew: Variant = crews.get(world.vehicles[k]) if k >= 0 and k < world.vehicles.size() else null
		if crew == null:
			continue
		var at: Vector3 = landing[2]
		for key in crew.contacts:
			var seen: Dictionary = crew.contacts[key]
			if _sees(seen) and Vector3(seen.at).distance_to(at) <= float(sight_numbers.show_m):
				fleet.show(key, seen, world.tick + roundi(float(sight_numbers.show_s) * SimConstants.TICK_RATE))


## The freshest sighting of an enemy vehicle (by contact key) that any crew
## of its columns has spotted and in sight, and hasn't seen go up; or {}.
func _troops_see(key: String) -> Dictionary:
	var best: Dictionary = {}
	for column in columns:
		for i in column.sights.size():
			if column.handed.has(column.vehicles[i]):
				continue
			var seen: Variant = column.sights[i].contacts.get(key)
			if seen != null and _sees(seen) and (best.is_empty() or int(seen.tick) > int(best.tick)):
				best = seen
	return best


static func _sees(seen: Dictionary) -> bool:
	return seen.kind == "vehicle" and seen.in_sight and seen.get("spotted", false) and not seen.get("wrecked", false)


## Every wave's controls for this tick, into `drives` at their
## vehicles' places in the world (it must be as long as the world's list),
## and their squads' into `squad_drives` at theirs (as long as the world's
## squads; left empty, the squads get no controls).
func control(drives: Array, squad_drives: Array = []) -> void:
	for c in columns.size():
		var column: RefCounted = columns[c]
		var out: Array = column.control()
		var places: Array = indices[c]
		for i in out.size():
			if not column.handed.has(column.vehicles[i]):
				drives[places[i]] = out[i]
		if not squad_drives.is_empty():
			var mine: Array = squad_indices[c]
			for k in mine.size():
				if not column.handed.has(column.squads[k]):
					squad_drives[mine[k]] = column.squad_drives[k]
	if defenses != null:
		defenses.control(drives)


## Whether its base can launch jets now, and rearm them: not with its runway
## cratered or its deck hit (airfield.gd). A base with no flight line can't.
func can_launch(world: RefCounted) -> bool:
	return airfield != null and airfield.can_launch(world)


func can_rearm(world: RefCounted) -> bool:
	return airfield != null and airfield.can_rearm(world)


## Whether its base has fallen: the airbase once every core building is
## wrecked (defenses.gd), the carrier once it's sunk.
func fallen(world: RefCounted) -> bool:
	if defenses != null and defenses.fallen(world):
		return true
	return fleet != null and fleet.carrier >= 0 and world.vehicles[fleet.carrier].wrecked
