## A land wave on the march: its vehicles in marching order along
## one route, scouts out front, the tanks with their anti-air vehicle in the
## main body and the convoy behind (res://data/ground/columns.json). Each
## vehicle has its own road driver (road_driver.gd); the column only tells
## the drivers what a commander would: the speed, the vehicle to follow and
## the gap to keep, and where to stop.
##
## Told the enemy is ahead (contact), the scouts pull off the road and the
## tanks, once that close, deploy: the main body marches on out onto the
## verges (see below), and once it is out there, or after DEPLOY_MOST_S, the
## tanks bound in pairs: the front tank of each pair moves
## up one bound while its partner covers (less, if it closes up behind the
## vehicle ahead of it first), then the partner closes up behind it while it
## covers, so neither ever passes the other. The anti-air vehicle
## keeps its place among the tanks, and the convoy keeps back. Once every
## scout is lost, the main body slows to feel its way and bounds as it goes.
##
## Everything the column knows of the enemy comes through its crews' sights
## (sight.gd): look() lets every crew look out, and a contact any of them has
## spotted is reported where it lies along the route. Its drivers see the
## wrecks and the ground on their way, and steer round a wreck in it
## (road_driver.gd). Nothing else in the column, or its drivers, reaches the
## world.
##
## Tanks bounding near contact are a wave set up for its fight: its tanks
## and anti-air vehicles move out onto the verges (each pair's two tanks on
## opposite sides), and there, wherever they stop, they take hull-down cover
## (vehicle.gd), as the scouts do where they pull off. Once, for a
## while, every live enemy its crews have had in sight within the contact
## distance has been running from it, or there was none (the enemy broke, or
## is gone), the fight in front is over: a
## wave that is spent, having lost a share of its strength or with its hope
## fallen that far, digs in where it is: every vehicle not out on a verge yet
## pulls off, alternately left and right, a short way up the road, and all of
## them hold their places there and dig in, ready for the counterattack, while
## its convoy brings up ammunition: each supply truck with stock drives up
## the road to the nearest vehicle ahead of it that is short and that no
## other truck is bringing to, stops abreast of it until it is full or the
## truck is out (the world hands it over, resupply.gd), and then pulls onto
## the verge across the road from it. A fresher one drives on into the gap, back on the
## road, its scouts back out in front.
##
## Given hope (hope.gd, from its crews' sights), the column breaks when its
## hope is gone or it has lost 30 to 40 percent, and the break is when the
## dying starts: its crews leave their places and run, every living vehicle
## turning about and making for its own ground back along the route, as fast
## as the run goes, each behind the one nearest ahead of it on the way home.
## Its wrecks stay where they are, and it stops fighting: fighting() is false,
## and whoever lays its guns leaves them be.
##
## A column is an input source like a pilot: its drivers' controls are
## recorded in the tick history.
extends RefCounted

const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Hope = preload("res://sim/pilots/hope.gd")
const Gunner = preload("res://sim/pilots/gunner.gd")
const DriveInput = preload("res://sim/drive_input.gd")

## Digging in, a vehicle within this of its verge is out on it, and one
## pulling off keeps at least this far behind the next one ahead on its side.
const ON_VERGE_M: float = 1.5
const VERGE_ROOM_M: float = 10.0
## Deploying, the main body marches on out onto the verges for at most this
## long before the bounding starts.
const DEPLOY_MOST_S: float = 12.0

enum Role { SCOUT, TANK, ANTI_AIR, TRUCK }
## A pair's phase: its front tank moving up a bound, or its rear tank
## closing up.
enum Phase { FRONT_MOVES, REAR_CLOSES }

const ROLES: Dictionary = {"scout_car": Role.SCOUT, "tank": Role.TANK, "anti_air_vehicle": Role.ANTI_AIR,
	"supply_truck": Role.TRUCK}

var vehicles: Array = []
var drivers: Array = []
var roles: Array = []
var numbers: Dictionary = {}
## Where along the route the enemy has been seen, m, or INF.
var contact: float = INF
## Whether the tanks are bounding.
var bounding: bool = false
## Set up: whether the main body is out on the verges and bounding yet, and
## for how many ticks it has been deploying.
var deployed: bool = false
var _deploying: int = 0
## Whether it has dug in, spent, where its fight ended.
var dug_in: bool = false
## Dug in: the line along the route each vehicle holds at, m, and for each
## supply truck the vehicle it is bringing ammunition to, or -1.
var hold_at: Array = []
var bringing: Array = []
## Whether its own crews have seen the enemy since it last moved off, and
## when last they had a live one close (or it set up, if later).
var _sighted: bool = false
var _last_engaged: int = 0
## The tank pairs, in order: {"front": index, "rear": index, "phase", "from":
## where along the route the front began its bound}.
var pairs: Array = []
## The route, as [x, z] points.
var route: Array = []
## Its side, and each vehicle's crew's sight.
var side: int = 0
var sights: Array = []
## Its hope (hope.gd), or null for a column that never breaks; whether it has
## broken; and the ticks it has looked out for, its own count.
var hope: RefCounted = null
var broken: bool = false
var ticks: int = 0
## Its crews look out spread over each fifth of a second, from this tick of
## it (set before forming it), so its looks and another wave's needn't fall
## together.
var look_offset: int = 0
## Each vehicle's gunner (gunner.gd), or null for one with no gun or a
## column whose guns aren't manned.
var gunners: Array = []
var _line: RefCounted = RoadDriver.new()


## Forms a column of vehicles already in the world (in marching order) on a
## route, with the march numbers, on a side. Each gets a driver, and a sight
## from the sight numbers.
func form(members: Array, points: Array, data: Dictionary, sight_numbers: Dictionary = {}, column_side: int = 0) -> void:
	numbers = data
	route = points
	vehicles = members
	side = column_side
	drivers = []
	roles = []
	sights = []
	var line: Array = RoadDriver.line_of(points)
	for vehicle in vehicles:
		var driver: RefCounted = RoadDriver.new()
		driver.follow_line(line, vehicle)
		drivers.append(driver)
		roles.append(ROLES[vehicle.id])
		var sight: RefCounted = Sight.new()
		if not sight_numbers.is_empty():
			sight.configure(vehicle.id, sight_numbers)
		sight.unit = vehicles
		sight.phase = (look_offset + (sights.size() * Sight.LOOK_TICKS) / members.size()) % Sight.LOOK_TICKS
		sights.append(sight)
	if not vehicles.is_empty():
		_line.follow_line(line, vehicles[0])
	pairs = []
	var waiting: int = -1
	for i in vehicles.size():
		if roles[i] != Role.TANK:
			continue
		if waiting < 0:
			waiting = i
		else:
			pairs.append({"front": waiting, "rear": i, "phase": Phase.FRONT_MOVES, "from": 0.0})
			waiting = -1


## Gives the column its hope, from the hope numbers (res://data/ground/hope.json)
## and its own seed: its crews start listening, and it can break. A test may
## hand it another hope script.
func give_hope(hope_numbers: Dictionary, unit_seed: int, script: GDScript = Hope) -> void:
	hope = script.new()
	hope.configure(hope_numbers, unit_seed, vehicles)
	for sight in sights:
		sight.unit = vehicles
		sight.hear_m = float(hope_numbers.near_m)
		sight.strike_m = float(hope_numbers.strike_m)


## Puts a gunner on every gun in the column (gunner.gd), laying through that
## vehicle's crew's sight: a shell gun with its shell type, a round gun with
## its gun type, from the lists of types the vehicles name.
func man_guns(shell_types: Array, round_types: Array, salt: int) -> void:
	gunners = []
	for i in vehicles.size():
		var vehicle: RefCounted = vehicles[i]
		if not vehicle.has_gun:
			gunners.append(null)
			continue
		var gunner: RefCounted = Gunner.new()
		gunner.take_post(vehicle, sights[i], shell_types[vehicle.shell_type] if vehicle.fires_shells else null,
				null if vehicle.fires_shells else round_types[vehicle.gun_type], salt + i)
		gunners.append(gunner)


## Whether its crews are still fighting: not once it has broken.
func fighting() -> bool:
	return not broken


## Tells the column the enemy has been seen, `along` m along its route.
func report_contact(along: float) -> void:
	contact = minf(contact, along)


## Every crew looks out through its sight, each on its own phase, and the
## column hears of every enemy vehicle any of them has spotted, where it lies
## along the route.
## Given hope, it takes in what they saw and heard, and runs once it breaks.
## It keeps the world's time by its crews'. This is the column's only way to
## the world; call it every tick.
func look(world: RefCounted) -> void:
	var engaged: bool = false
	for i in vehicles.size():
		drivers[i].world = world
		if vehicles[i].wrecked:
			continue
		if sights[i].look(world, vehicles[i], side):
			for seen in sights[i].spotted():
				if seen.kind == "vehicle":
					report_contact(_line.nearest_along(Vector2(seen.at.x, seen.at.z)))
					_sighted = true
					if seen.in_sight and _fights_on(vehicles[i], seen):
						engaged = true
		ticks = sights[i].now
	if engaged:
		_last_engaged = ticks
	# Its hope takes stock five times a second, of what its crews last saw, on
	# the column's own tick of every five, so the columns don't all take stock
	# at once.
	var stock: bool = (ticks + look_offset) % Sight.LOOK_TICKS == 0
	if hope != null and not broken and hope.update(ticks, vehicles, sights, stock):
		_run_home()


func scouts_lost() -> bool:
	for i in vehicles.size():
		if roles[i] == Role.SCOUT and not vehicles[i].wrecked:
			return false
	return true


## Works out every driver's controls for this tick, and its gunners' while it
## fights. Returns one DriveInput per vehicle, in order.
func control() -> Array:
	var drives: Array = _run() if broken else _march()
	_lay_guns(drives)
	_take_cover(drives)
	return drives


## Its crews' cover controls: set up, its tanks and anti-air vehicles hold
## cover, and so do scouts pulled off the road; dug in, every vehicle holds
## cover and digs. On the march or running, none do.
func _take_cover(drives: Array) -> void:
	for i in vehicles.size():
		var held: int = 0
		if not broken and not vehicles[i].wrecked:
			if dug_in:
				held = DriveInput.COVER | DriveInput.DIG
			elif (bounding and (roles[i] == Role.TANK or roles[i] == Role.ANTI_AIR)) \
					or (roles[i] == Role.SCOUT and drivers[i].pulled_off):
				held = DriveInput.COVER
		drives[i].buttons = (drives[i].buttons & ~(DriveInput.COVER | DriveInput.DIG)) | held


## Its gunners lay and fire while it fights; once it doesn't, its guns are
## left still.
func _lay_guns(drives: Array) -> void:
	if gunners.is_empty():
		return
	var fight: bool = fighting()
	for i in vehicles.size():
		if gunners[i] == null:
			continue
		if fight and not vehicles[i].wrecked:
			gunners[i].control(ticks, drives[i])
		else:
			drives[i].traverse = 0.0
			drives[i].elevate = 0.0
			drives[i].buttons &= ~DriveInput.FIRE


## The drivers' controls on the march, and once dug in.
func _march() -> Array:
	if _fight_over() and not dug_in:
		if _spent():
			_dig_in()
		else:
			_drive_on()
	if dug_in:
		return _hold()
	var lost: bool = scouts_lost()
	var march: float = float(numbers.feeling_kmh if lost else numbers.march_kmh) / 3.6
	# The scouts pull off once they know where the enemy is.
	if contact < INF:
		for i in vehicles.size():
			if roles[i] == Role.SCOUT and not vehicles[i].wrecked and not drivers[i].pulled_off:
				drivers[i].pull_off(vehicles[i], 1.0 if i % 2 == 0 else -1.0, float(numbers.pull_off_m))
	var front_tank: int = _first_alive(Role.TANK)
	if front_tank >= 0 and not bounding:
		if lost or contact - drivers[front_tank].along < float(numbers.contact_m):
			_start_bounding()
	# Who follows whom: each vehicle on the road the one alive ahead of it.
	var ahead: int = -1
	for i in vehicles.size():
		var driver: RefCounted = drivers[i]
		if vehicles[i].wrecked or driver.pulled_off:
			continue
		driver.speed = march
		driver.stop_at = INF
		driver.leader = null
		driver.leader_driver = null
		if ahead >= 0:
			_follow(i, ahead)
		ahead = i
	if bounding and not deployed:
		_deploying += 1
		if _out_on_verges() or _deploying >= roundi(DEPLOY_MOST_S * SimConstants.TICK_RATE):
			deployed = true
			for pair in pairs:
				pair.phase = Phase.FRONT_MOVES
				pair.from = drivers[pair.front].along
	if bounding and deployed:
		_bound()
	var drives: Array = []
	for i in vehicles.size():
		if vehicles[i].wrecked:
			drives.append(drivers[i].drive)
			continue
		drives.append(drivers[i].control(vehicles[i]))
	return drives


## Sets vehicle i to follow the vehicle ahead of it, at the gap their roles
## keep.
func _follow(i: int, ahead: int) -> void:
	drivers[i].leader = vehicles[ahead]
	drivers[i].leader_driver = drivers[ahead]
	drivers[i].gap = _gap(roles[ahead], roles[i])


## The gap a vehicle keeps behind the one ahead of it, by their roles.
func _gap(front: int, behind: int) -> float:
	if behind == Role.SCOUT:
		return float(numbers.scout_gap_m)
	if front == Role.SCOUT:
		return float(numbers.scout_lead_m)
	if behind == Role.TRUCK:
		return float(numbers.convoy_back_m if front != Role.TRUCK else numbers.convoy_gap_m)
	return float(numbers.body_gap_m)


func _first_alive(role: int) -> int:
	for i in vehicles.size():
		if roles[i] == role and not vehicles[i].wrecked:
			return i
	return -1


func _start_bounding() -> void:
	bounding = true
	deployed = false
	_deploying = 0
	_last_engaged = maxi(_last_engaged, ticks)
	# Out onto the verges: each pair's front tank to the right and its partner
	# to the left, a tank on its own to the right, the anti-air vehicles to the
	# left and right in turn.
	var verge: float = float(numbers.verge_m)
	for i in vehicles.size():
		if roles[i] == Role.TANK:
			drivers[i].lane = verge
	for pair in pairs:
		drivers[pair.rear].lane = -verge
	var turn: float = -1.0
	for i in vehicles.size():
		if roles[i] == Role.ANTI_AIR:
			drivers[i].lane = verge * turn
			turn = -turn


## Whether every living tank and anti-air vehicle is out on its verge.
func _out_on_verges() -> bool:
	for i in vehicles.size():
		if (roles[i] == Role.TANK or roles[i] == Role.ANTI_AIR) and not vehicles[i].wrecked \
				and absf(drivers[i].off_line(vehicles[i]) - drivers[i].lane) > ON_VERGE_M:
			return false
	return true


## Bounding in pairs. Moving up, the front tank drives one bound from where it
## began and stops, or stops sooner closed up behind the vehicle ahead of it,
## its partner holding; then the partner closes up behind it at the body gap
## and stops while it holds; and again. A pair that has lost a tank moves as
## one.
func _bound() -> void:
	var bound: float = float(numbers.bound_m)
	for pair in pairs:
		var front: RefCounted = drivers[pair.front]
		var rear: RefCounted = drivers[pair.rear]
		var front_vehicle: RefCounted = vehicles[pair.front]
		var rear_vehicle: RefCounted = vehicles[pair.rear]
		if front_vehicle.wrecked or rear_vehicle.wrecked:
			continue
		if pair.phase == Phase.FRONT_MOVES:
			front.stop_at = pair.from + bound + front_vehicle.half.z
			rear.stop_at = rear.along + rear_vehicle.half.z
			rear.leader = null
			rear.leader_driver = null
			var arrived: bool = front.along >= front.stop_at - front_vehicle.half.z - 1.0 or front.closed_up(front_vehicle)
			if front_vehicle.speed == 0.0 and arrived and front.along > pair.from + 1.0:
				pair.phase = Phase.REAR_CLOSES
		else:
			front.stop_at = front.along + front_vehicle.half.z
			rear.leader = front_vehicle
			rear.leader_driver = front
			rear.gap = float(numbers.body_gap_m)
			if rear_vehicle.speed == 0.0 and front.along - rear.along - front_vehicle.half.z - rear_vehicle.half.z \
					<= float(numbers.body_gap_m) + 2.0:
				pair.phase = Phase.FRONT_MOVES
				pair.from = front.along


## The break: every living vehicle's driver turns for home, back along the
## route, scouts back off the verge, the bounding over.
func _run_home() -> void:
	broken = true
	bounding = false
	var home: Array = route.duplicate()
	home.reverse()
	for i in vehicles.size():
		if vehicles[i].wrecked:
			continue
		drivers[i].follow(home, vehicles[i])
		drivers[i].pulled_off = false
		drivers[i].stop_at = INF
		drivers[i].lane = 0.0


## Running home: each living vehicle at the run's speed, behind the one
## nearest ahead of it on the way home.
func _run() -> Array:
	var speed: float = float(hope.numbers.run_kmh) / 3.6
	var gap: float = float(hope.numbers.run_gap_m)
	var order: Array = []
	for i in vehicles.size():
		if not vehicles[i].wrecked:
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return drivers[a].along > drivers[b].along)
	for n in order.size():
		var driver: RefCounted = drivers[order[n]]
		driver.speed = speed
		driver.leader = null
		driver.leader_driver = null
		if n > 0:
			driver.leader = vehicles[order[n - 1]]
			driver.leader_driver = drivers[order[n - 1]]
			driver.gap = gap
	var drives: Array = []
	for i in vehicles.size():
		drives.append(drivers[i].drive if vehicles[i].wrecked else drivers[i].control(vehicles[i]))
	return drives


## Whether an enemy a crew sees is one it still has a fight with: within the
## contact distance of it, and not running from it (moving away faster than
## fleeing_m_s).
func _fights_on(vehicle: RefCounted, seen: Dictionary) -> bool:
	var away: Vector3 = seen.at - vehicle.position
	if away.length() > float(numbers.contact_m):
		return false
	away.y = 0.0
	if away.length() < 1.0:
		return true
	return Vector3(seen.heading).dot(away.normalized()) <= float(numbers.get("fleeing_m_s", INF))


## Whether the fight it set up for is over: it is set up against an enemy
## its own crews saw, and for clear_s since it set up none of them has had a
## live one close that wasn't running.
func _fight_over() -> bool:
	if dug_in or not bounding or not _sighted or not numbers.has("clear_s"):
		return false
	return ticks - _last_engaged >= roundi(float(numbers.clear_s) * SimConstants.TICK_RATE)


## Spent: it has lost spent_share of its strength, or its hope has fallen to
## spent_hope.
func _spent() -> bool:
	var gone: int = 0
	for vehicle in vehicles:
		if vehicle.wrecked:
			gone += 1
	if float(gone) >= float(numbers.spent_share) * vehicles.size():
		return true
	return hope != null and hope.hope <= float(numbers.spent_hope)


## Into the gap: the contact cleared and the bounding over, the scouts back on
## the road to lead it again.
func _drive_on() -> void:
	contact = INF
	bounding = false
	_sighted = false
	for i in vehicles.size():
		drivers[i].lane = 0.0
		if roles[i] == Role.SCOUT and not vehicles[i].wrecked and drivers[i].pulled_off:
			drivers[i].follow(route, vehicles[i])
			drivers[i].pulled_off = false


## Digging in: every vehicle not out on its verge yet pulls off, alternately
## left and right if it has no verge of its own, and holds there; the rest
## hold where they are.
func _dig_in() -> void:
	dug_in = true
	hold_at = []
	bringing = []
	var verge: float = float(numbers.verge_m)
	var turn: float = 1.0
	for i in vehicles.size():
		var driver: RefCounted = drivers[i]
		hold_at.append(driver.along)
		bringing.append(-1)
		if vehicles[i].wrecked or driver.pulled_off:
			continue
		if driver.lane == 0.0:
			driver.lane = verge * turn
			turn = -turn
	for i in vehicles.size():
		_move_to_verge(i)


## Sends vehicle i out to its verge if it isn't there yet: moving up to
## verge_in_m along the road to get there, never closer than VERGE_ROOM_M
## behind the next vehicle ahead on that side.
func _move_to_verge(i: int) -> void:
	var driver: RefCounted = drivers[i]
	if vehicles[i].wrecked or driver.pulled_off or absf(driver.off_line(vehicles[i]) - driver.lane) <= ON_VERGE_M:
		return
	var to: float = driver.along + float(numbers.verge_in_m)
	for j in vehicles.size():
		var other: RefCounted = drivers[j]
		if j == i or vehicles[j].wrecked or other.pulled_off or signf(other.lane) != signf(driver.lane) \
				or other.along <= driver.along:
			continue
		to = minf(to, hold_at[j] - vehicles[j].half.z - vehicles[i].half.z - VERGE_ROOM_M)
	hold_at[i] = maxf(to, driver.along)


## The convoy bringing up ammunition, dug in: each supply truck keeps on to
## the vehicle it is bringing to while that one is short and it has stock
## for it, or takes the nearest one ahead of it that is short and no other
## truck has, and drives up the road to stop abreast of it; with none left,
## a truck that was bringing pulls onto the verge where it is.
func _bring_up_ammunition() -> void:
	for i in vehicles.size():
		if roles[i] != Role.TRUCK or vehicles[i].wrecked:
			continue
		var was: int = bringing[i]
		var client: int = was
		if client >= 0 and not _wants_from(i, client):
			client = -1
		if client < 0:
			var nearest: float = INF
			for j in vehicles.size():
				if j == i or bringing.has(j) or not _wants_from(i, j):
					continue
				var ahead: float = drivers[j].along - drivers[i].along
				if ahead >= -ON_VERGE_M and ahead < nearest:
					nearest = ahead
					client = j
		bringing[i] = client
		if client >= 0:
			drivers[i].lane = 0.0
			hold_at[i] = maxf(drivers[client].along, drivers[i].along)
		elif was >= 0:
			# Onto the verge across the road from the last one it filled.
			var across: float = -signf(drivers[was].lane) if drivers[was].lane != 0.0 else (1.0 if i % 2 == 0 else -1.0)
			drivers[i].lane = float(numbers.verge_m) * across
			_move_to_verge(i)


## Whether vehicle j of the wave is short of its load and truck i has stock
## for its gun.
func _wants_from(i: int, j: int) -> bool:
	var vehicle: RefCounted = vehicles[j]
	if vehicle.wrecked or vehicle.load_full <= 0 or vehicle.ammo >= vehicle.load_full:
		return false
	return vehicles[i].stock_shells > 0 if vehicle.fires_shells else vehicles[i].stock_rounds > 0


## Dug in: every living vehicle holds its place, but the convoy bringing up
## ammunition.
func _hold() -> Array:
	_bring_up_ammunition()
	var drives: Array = []
	for i in vehicles.size():
		var driver: RefCounted = drivers[i]
		if vehicles[i].wrecked:
			drives.append(driver.drive)
			continue
		driver.leader = null
		driver.leader_driver = null
		driver.stop_at = hold_at[i] + vehicles[i].half.z
		drives.append(driver.control(vehicles[i]))
	return drives
