## A land wave on the march: its vehicles in marching order along
## one route, scouts out front, the tanks with their anti-air vehicles in the
## main body and the convoy behind (res://data/ground/columns.json). Each
## vehicle has its own road driver (road_driver.gd); the column only tells
## the drivers what a commander would: the speed, the vehicle to follow and
## the gap to keep, how far off the road to drive, and where to stop.
##
## Told the enemy is ahead (contact), the scouts pull off the road, and once
## the tanks are that close the wave sets up for its fight as a real unit
## does, not a line on a road: its main body leaves the road and spreads out
## into a line across it (line_places), its tanks spread_m apart, each pair
## side by side, the front pairs nearest the road and the rear ones farther
## out, and each anti-air vehicle anti_air_back_m behind the row of the tank
## it marched behind, among them. The line forms deploy_ahead_m ahead of the lead tank, as wide as the
## ground there lets it (_room): dry ground no steeper than steepest, kept
## sea_room_m from the sea, for room_look_m ahead, and no farther out than
## half the radius of the road's tightest bend there. Ground too narrow for
## every pair abreast takes as many as fit, the rest in rows row_back_m
## behind. Formed up, or after deploy_most_s, its tanks bound in pairs: in
## each pair one tank moves up a bound while its partner holds and covers it,
## then the partner moves up level with it while it holds, so half the tanks
## are always still and watching. Once every pair is up (or each one that
## isn't has been at its move for stall_s), the line has moved up a bound:
## the ground ahead is read again for the places, and the next bound begins.
## A tank whose partner is lost bounds alone. The anti-air vehicles move up
## behind each line as it forms, and the convoy keeps back on the road behind
## the rearmost of the main body. Spread out like that, one wreck or its
## smoke hides only what lies right behind it. Once every scout is lost, the
## main body slows to feel its way and sets up as it goes.
##
## Everything the column knows of the enemy comes through its crews' sights
## (sight.gd): look() lets every crew look out, and a contact any of them has
## spotted is reported where it lies along the route. Its drivers see the
## wrecks and the ground on their way, and steer round a wreck in it
## (road_driver.gd); the column reads the ground beside the road to set up
## on, as a commander reads it off the map. Nothing else in the column, or
## its drivers, reaches the world.
##
## Set up, its tanks and anti-air vehicles take hull-down cover (vehicle.gd)
## wherever they stop, as the scouts do where they pull off. Once, for a
## while, every live enemy its crews have had in sight within the contact
## distance has been running from it, or there was none (the enemy broke, or
## is gone), the fight in front is over; but a wave that sees the other side
## break pursues it first (_start_pursuit), and its fight is over only once
## the runners are gone or it has chased far enough. Then a wave that is
## spent, having lost a share of its strength or with its hope fallen that
## far, digs in where it
## is: every vehicle still on the road pulls off, alternately left and right,
## a short way up the road, and all of them hold their places and dig in,
## ready for the counterattack, while its convoy brings up ammunition: each
## supply truck with stock drives by a way of its own to the nearest vehicle
## that is short and that no other truck is bringing to, stops beside it,
## beside_m from it toward the road, until it is full or the truck is out (the
## world hands it over, resupply.gd), and waits there for the next. A fresher
## one drives on into the gap, back on the road, its scouts back out in front.
##
## Given hope (hope.gd, from its crews' sights), the column breaks when its
## hope is gone or it has lost 30 to 40 percent, and the break is when the
## dying starts: its crews leave their places and run, every living vehicle
## turning about and making for its own ground back along the route, as fast
## as the run goes, across the field as far off the road as it stood (no
## farther out than half the radius of the road's tightest bend ahead), each
## behind the one ahead of it on its own lane.
## Its wrecks stay where they are, and it stops fighting: fighting() is false,
## and whoever lays its guns leaves them be.
##
## Before that, it decides for itself to pull back once the fight in front of
## it is lost (the True Star; _pull_back): its hope down to pull_back_hope and
## no way to win as its crews see it, counting every enemy they have seen
## within known_s, not only those in sight: outnumbered more than
## pull_back_odds to one; losing members to fire it can't answer, its crews seeing none of
## the enemy fighting it and having seen none of them go up; or outnumbered
## more than pull_back_trade_odds to one and, at the rate the fight has gone,
## still outnumbered by the time it has lost all it can before breaking
## (_cant_win). Until then
## it attacks, and a unit that's winning never pulls back; one told to hold
## (holds) never does, holding until it breaks. Pulling back, its crews
## throw their smoke (a screen where each turret points), and it turns back
## down its road as a broken unit runs, each vehicle keeping the way it stood
## off the road, but in order: at pull_back_kmh, its guns still firing at
## what follows, and its squads on foot getting on the nearest free seats,
## each vehicle a squad makes for waiting for it up to pickup_most_s; a squad
## with none runs back on foot; still on its way as its screen thins
## (smoke_again_s after its last salvo, the one it threw setting up
## included), it throws its next salvo. It makes for the nearest spot out of sight of
## every enemy its crews have seen (_fall_back_spot), drives fall_back_past_m
## beyond it, then turns back to face the enemy, sets its line up at the spot
## and digs in there, holding it (holding_spot) until its side's next wave
## comes up and takes it along (base_command.gd); beaten there too, it falls
## back to the next spot. With no such spot, it goes home. Its hope still
## counts, and if it goes it breaks and runs home, though the enemy's numbers
## and the enemy coming on no longer drop it while it pulls back (hope.gd).
## Whatever of it gets home its base hands to the next wave down its road
## (hand_over), and that wave, at its road's start, waits for the squads on
## foot among them to get on before it sets off. A wave on the march that
## comes under fire (fire landing near it within smoke_fire_s, _under_fire)
## sets up where it stands, as it would for a contact, whether or not its
## crews see who's firing; and setting up under fire, it throws its smoke
## once a fight, to get hull-down where it stands.
##
## Its infantry (take_platoon; Front Line piece 12): squads riding its tanks
## and trucks, each with a leader (squad_leader.gd), its men's own sight and,
## with an anti-tank weapon, a gunner. On the march they ride. Once the wave
## sets up, a truck carrying a squad closes up to drop_back_m behind the
## vehicle ahead of it instead of keeping the convoy's distance, and each
## squad gets off once its vehicle has stopped within drop_m of the squad's
## place in the line. Each takes a place in the line midway between the two
## tanks of a pair, running there; then they bound as the tanks do, in pairs
## of squads, one running up to the next line while the other holds, and the
## line moves up only once they're up too (or stuck, no nearer for stall_s).
## Wherever they stop they go to ground, spread out. Pursuing, the tanks
## chase at once, and those on foot get on the convoy's trucks, each truck
## with a seat free waiting for the squad nearest it, which then follow the
## chase (with no truck to get on, a squad runs after the line). Its fight
## over, a fresh wave waits up to
## remount_most_s for its squads on foot to catch up and get back on (each
## its own vehicle's seat, or the nearest free one) before it drives on; any
## still on foot then follow it on foot, walking along its route, and join
## its line again when it next sets up. Digging in, they get off and dig in
## at their places in the line. Broken, those riding run home with their
## vehicles and those on foot run home on foot, back along the route. A
## crew that bails out of one of its vehicles (take_crew) is one of its squads
## from then on, with no place in the line.
##
## A column is an input source like a pilot: its drivers' and its squad
## leaders' controls are recorded in the tick history.
extends RefCounted

const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Hope = preload("res://sim/pilots/hope.gd")
const Gunner = preload("res://sim/pilots/gunner.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SquadLeader = preload("res://sim/pilots/squad_leader.gd")

## A vehicle within this of its lane is on it. Digging in, one pulling off
## keeps at least this far behind the next one ahead on its lane, and lanes
## nearer than SAME_LANE_M are one.
const ON_LANE_M: float = 1.5
const VERGE_ROOM_M: float = 10.0
const SAME_LANE_M: float = 4.0
## How far above where its crews saw an enemy they take its eyes to be, m.
const ENEMY_EYES_M: float = 2.0
## Set up, a tank or anti-air vehicle stopped within this short of where its
## line is has reached it, m.
const PLACE_AGREE_M: float = 2.0
## The ground beside the road is read every ROOM_STEP_M out from it and every
## ROOM_ALONG_M along it, m.
const ROOM_STEP_M: float = 25.0
const ROOM_ALONG_M: float = 100.0
## Two tanks abreast need at least this much room, m: with less, the line is
## one tank a row.
const MIN_PAIR_ROOM_M: float = 12.0
## The enemy in front has broken once its crews have seen runners within
## this long and none of its enemies still fighting for this long, s.
const ROUTED_S: float = 1.0
const LONG_AGO: int = -(1 << 40)
## A squad pursuing or running home makes for a point this far along the
## route from where it is, on its own line beside it, m.
const SQUAD_LOOK_M: float = 60.0

enum Role { SCOUT, TANK, ANTI_AIR, TRUCK }
## A pair's phase: its first tank moving up to the next line while the other
## covers it, the other moving up level with it, or both up and holding.
enum Phase { FRONT_MOVES, REAR_CLOSES, UP }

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
## Set up: whether the main body has formed its line and is bounding yet, and
## for how many ticks it has been forming it.
var deployed: bool = false
var _deploying: int = 0
## Set up: each vehicle's place in the line, [how far right of the road it
## keeps (left if less than zero), how far back of the line, m], or null for
## a scout or a truck; and where along the route the line stands, m.
var places: Array = []
var line_at: float = 0.0
## The world whose ground it reads to set up on, from its last look.
var _world: RefCounted = null
## Whether it has dug in, spent, where its fight ended.
var dug_in: bool = false
## Dug in: the line along the route each vehicle holds at, m; for each supply
## truck the vehicle it is bringing ammunition to, or -1; and whether each
## has left the road on a way of its own to bring it.
var hold_at: Array = []
var bringing: Array = []
var errand: Array = []
## Whether its own crews have seen the enemy since it last moved off, and
## when last they had a live one close (or it set up, if later).
var _sighted: bool = false
var _last_engaged: int = 0
## Whether its crews have had an enemy in front that fought since it last
## moved off, and when last they saw one running from it.
var _fought: bool = false
var _last_runner: int = LONG_AGO
## Pulling back from a lost fight: whether it is, and since when; and
## whether it's told to hold, never pulling back, holding until it breaks.
var pulling_back: bool = false
var _pull_back_from: int = 0
var holds: bool = false
## Falling back (the True Star): the spot along its route it falls back to,
## out of the enemy's sight (-INF: it goes home); whether it holds a spot it
## fell back to, waiting for its side's next wave (base_command.gd); the tick
## its crews are to throw their smoke; and whether it has thrown smoke to get
## hull-down where it stands this fight.
var fall_back_to: float = -INF
var holding_spot: bool = false
var _smoke_at: int = -1
var _smoked_setting_up: bool = false
## Whether it has set off: at its road's start it waits for its squads on
## foot (troops home from an earlier wave riding out with it) to get on first.
var _set_off: bool = false
## Members handed over to a later wave (base_command.gd's regrouping): no
## longer its own.
var handed: Dictionary = {}
## Pursuing a broken enemy: whether it is, where along the route its line's
## foremost vehicle was when it began, and where it last read the ground.
var pursuing: bool = false
var _pursue_from: float = 0.0
var _room_at: float = 0.0
## The tank pairs, in marching order: {"front": index, "rear": index, "phase",
## "since": the tick its phase began}.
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
## Broken: the order its living vehicles run home in, fixed at the break.
var _run_order: Array = []
## Its infantry (take_platoon): its squads (squad.gd), each one's leader, its
## men's sight and its gunner (null with no anti-tank weapon); the vehicle of
## the column each rode out on (its place in vehicles), or -1; each one's
## place in the line, [how far right of the road it keeps (left if less than
## zero), how far back of the line, m], or null.
var squads: Array = []
var leaders: Array = []
var squad_sights: Array = []
var squad_gunners: Array = []
var carriers: Array = []
var squad_places: Array = []
## This tick, which of its vehicles carry a squad (their places in vehicles).
var _carrying: Dictionary = {}
## The squads two by two, bounding as the tank pairs do: {"front", "rear"
## (-1 for one alone), "phase", "since", "closing": closing up at their places
## before the bound, "near": how far its squads on the move had left to go at
## their nearest, m, and "gained": when that last shrank by a metre}.
var squad_pairs: Array = []
## Each squad's controls this tick, worked out with its vehicles' (control).
var squad_drives: Array = []
## The sight numbers its crews' sights came from, for crews that bail out.
var _sight_numbers: Dictionary = {}
## Waiting for its squads to get back on after its fight: the tick it began,
## or -1; and the seat each squad on foot makes for, {squad: [vehicle, seat]}.
var _remount_since: int = -1
var _claims: Dictionary = {}


## Forms a column of vehicles already in the world (in marching order) on a
## route, with the march numbers, on a side. Each gets a driver, and a sight
## from the sight numbers.
func form(members: Array, points: Array, data: Dictionary, sight_numbers: Dictionary = {}, column_side: int = 0) -> void:
	numbers = data
	_sight_numbers = sight_numbers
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
			pairs.append({"front": waiting, "rear": i, "phase": Phase.FRONT_MOVES, "since": 0})
			waiting = -1
	# A tank left over bounds alone, a pair with no rear tank.
	if waiting >= 0:
		pairs.append({"front": waiting, "rear": -1, "phase": Phase.FRONT_MOVES, "since": 0})
	places = []
	places.resize(vehicles.size())


## Gives the column its infantry: squads already in the world (squad.gd), in
## order, and for each the vehicle of the column it rides (its place in
## vehicles), or -1 for one on foot. Each gets a leader, and its men a sight
## from the sight numbers, their looks spread among its crews'.
func take_platoon(members: Array, rides: Array, sight_numbers: Dictionary = {}) -> void:
	squads = members
	carriers = rides.duplicate()
	leaders = []
	squad_sights = []
	squad_gunners = []
	squad_places = []
	squad_drives = []
	var crews: int = vehicles.size() + squads.size()
	for k in squads.size():
		var leader: RefCounted = SquadLeader.new().lead(squads[k])
		leaders.append(leader)
		var sight: RefCounted = Sight.new()
		if not sight_numbers.is_empty():
			sight.configure(squads[k].id, sight_numbers)
		sight.phase = (look_offset + ((vehicles.size() + k) * Sight.LOOK_TICKS) / crews) % Sight.LOOK_TICKS
		squad_sights.append(sight)
		squad_gunners.append(null)
		squad_places.append(null)
		squad_drives.append(leader.control())
	var unit: Array = _unit()
	for sight in sights + squad_sights:
		sight.unit = unit
	squad_pairs = []
	for k in range(0, squads.size(), 2):
		squad_pairs.append({"front": k, "rear": k + 1 if k + 1 < squads.size() else -1, "phase": Phase.FRONT_MOVES,
			"since": 0, "closing": true, "near": INF, "gained": 0})


## Takes in the crew of one of its vehicles that bailed out (a squad of the
## crew kind the world put beside it, sim_world.gd): one of its squads from
## now on, with a leader and no place in the line, holding where it is while
## the wave fights, getting on a free seat when it moves on, and running home
## if it breaks. Its men see as they did from their vehicle: their reaction,
## and their level's share of the vehicle's optics, on foot.
func take_crew(crew: RefCounted) -> void:
	var i: int = vehicles.find(crew.crew_of)
	var leader: RefCounted = SquadLeader.new().lead(crew)
	var sight: RefCounted = Sight.new()
	if not _sight_numbers.is_empty():
		sight.configure(crew.id, _sight_numbers)
	if i >= 0:
		var was: RefCounted = sights[i]
		sight.reaction = was.reaction
		var base: float = float(_sight_numbers.optics.get(vehicles[i].id, 1.0)) if _sight_numbers.has("optics") else 1.0
		sight.optics *= was.optics / maxf(base, 1e-6)
		sight.hear_m = was.hear_m
		sight.strike_m = was.strike_m
	var crews: int = vehicles.size() + squads.size() + 1
	sight.phase = (look_offset + ((crews - 1) * Sight.LOOK_TICKS) / crews) % Sight.LOOK_TICKS
	squads.append(crew)
	leaders.append(leader)
	squad_sights.append(sight)
	squad_gunners.append(null)
	carriers.append(-1)
	squad_places.append(null)
	squad_drives.append(leader.control())
	var unit: Array = _unit()
	for each in sights + squad_sights:
		each.unit = unit


## Hands one of its vehicles or squads over to a later wave it regroups with
## (base_command.gd): its crew no longer look out for this wave.
func hand_over(body: RefCounted) -> void:
	handed[body] = true


## Whether everyone of it still alive has been handed over to a later wave.
func all_handed() -> bool:
	for body in vehicles + squads:
		if not body.wrecked and not handed.has(body):
			return false
	return true


## Everyone in the wave, its vehicles and its squads: its crews know of
## them without looking.
func _unit() -> Array:
	return vehicles + squads


## Gives the column its hope, from the hope numbers (res://data/ground/hope.json)
## and its own seed: its crews start listening, and it can break. A test may
## hand it another hope script.
func give_hope(hope_numbers: Dictionary, unit_seed: int, script: GDScript = Hope) -> void:
	hope = script.new()
	var unit: Array = _unit()
	hope.configure(hope_numbers, unit_seed, unit)
	for sight in sights + squad_sights:
		sight.unit = unit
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
	# Its squads' anti-tank weapons, laid as a tank's gun is.
	for k in squads.size():
		var squad: RefCounted = squads[k]
		squad_gunners[k] = null
		if squad.has_gun:
			var gunner: RefCounted = Gunner.new()
			gunner.take_post(squad, squad_sights[k], shell_types[squad.shell_type], null, salt + vehicles.size() + k)
			squad_gunners[k] = gunner


## Whether its crews are still fighting: not once it has broken.
func fighting() -> bool:
	return not broken


## Tells the column the enemy has been seen, `along` m along its route.
func report_contact(along: float) -> void:
	contact = minf(contact, along)


## Every crew looks out through its sight, each on its own phase, its squads'
## men too, and the column hears of every enemy vehicle and squad any of them
## has spotted, where it lies along the route.
## Given hope, it takes in what they saw and heard, and runs once it breaks.
## It keeps the world's time by its crews'. This is the column's only way to
## the world; call it every tick.
func look(world: RefCounted) -> void:
	_world = world
	var engaged: bool = false
	var running: bool = false
	for i in vehicles.size():
		drivers[i].world = world
		if vehicles[i].wrecked or handed.has(vehicles[i]):
			continue
		if sights[i].look(world, vehicles[i], side):
			var took: int = _take_in(vehicles[i], sights[i])
			engaged = engaged or took & 1 != 0
			running = running or took & 2 != 0
		ticks = sights[i].now
	for k in squads.size():
		if squads[k].wrecked or handed.has(squads[k]):
			continue
		if squad_sights[k].look(world, squads[k], side):
			var took: int = _take_in(squads[k], squad_sights[k])
			engaged = engaged or took & 1 != 0
			running = running or took & 2 != 0
		ticks = squad_sights[k].now
	if engaged:
		_last_engaged = ticks
		_fought = true
	if running:
		_last_runner = ticks
	# Its hope takes stock five times a second, of what its crews last saw, on
	# the column's own tick of every five, so the columns don't all take stock
	# at once.
	var stock: bool = (ticks + look_offset) % Sight.LOOK_TICKS == 0
	if hope != null and not broken and hope.update(ticks, _unit(), sights + squad_sights, stock):
		_run_home()
	elif hope != null and not broken and not pulling_back and _beaten():
		_pull_back()
	if not broken and pulling_back and fall_back_to > -INF and _at_spot():
		_hold_spot()
	# Still pulling back smoke_again_s after its last salvo, out of that
	# screen's shadow by then, it throws its next.
	if not broken and pulling_back \
			and ticks - _smoke_at >= roundi(float(numbers.get("smoke_again_s", INF)) * SimConstants.TICK_RATE):
		_smoke_at = ticks
	# Coming under fire setting up, it throws its smoke to get hull-down
	# where it stands.
	if bounding and not deployed and not _smoked_setting_up and _under_fire():
		_smoked_setting_up = true
		_smoke_at = ticks


## Whether fire has landed near it within smoke_fire_s (hope.gd), not broken.
func _under_fire() -> bool:
	return hope != null and not broken \
			and ticks - hope.last_fire_at < roundi(float(numbers.get("smoke_fire_s", -1.0)) * SimConstants.TICK_RATE)


## What one crew or squad (`body`) spotted, taken in: every enemy vehicle or
## squad is reported where it lies along the route. Returns 1 if one in
## sight still fights it, plus 2 if one in sight runs from it. One still in
## the fight (hope.gd: seen firing on it lately, or beside one that was)
## still fights it, moving away or not: it pulls back, it doesn't run.
func _take_in(body: RefCounted, sight: RefCounted) -> int:
	var took: int = 0
	var contacts: Dictionary = sight.contacts
	for key in contacts:
		var seen: Dictionary = contacts[key]
		if (seen.kind != "vehicle" and seen.kind != "squad") or not seen.get("spotted", false):
			continue
		report_contact(_line.nearest_along(Vector2(seen.at.x, seen.at.z)))
		_sighted = true
		if not seen.in_sight:
			continue
		var firing: bool = hope != null and hope.still_fighting(key, seen.at)
		if _fights_on(body, seen, firing):
			took |= 1
		elif _runs_from(body, seen, firing):
			took |= 2
	return took


func scouts_lost() -> bool:
	for i in vehicles.size():
		if roles[i] == Role.SCOUT and not vehicles[i].wrecked:
			return false
	return true


## Works out every driver's controls for this tick, and its gunners' while it
## fights. Returns one DriveInput per vehicle, in order.
func control() -> Array:
	_carrying = {}
	for squad in squads:
		if squad.carrier != null and not squad.wrecked:
			var v: int = vehicles.find(squad.carrier)
			if v >= 0:
				_carrying[v] = true
	var drives: Array = _run() if broken or pulling_back else _march()
	_lay_guns(drives)
	_take_cover(drives)
	_throw_smoke(drives)
	_lead_squads()
	return drives


## Its crews throw their smoke the tick it's called for: every living vehicle
## of it with a salvo left presses its smoke button, the screen going up
## where its turret points; on every other tick none do.
func _throw_smoke(drives: Array) -> void:
	for i in vehicles.size():
		drives[i].buttons &= ~DriveInput.SMOKE
		if _smoke_at == ticks and not vehicles[i].wrecked and not handed.has(vehicles[i]) and vehicles[i].smoke_left > 0:
			drives[i].buttons |= DriveInput.SMOKE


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
		if fight and not vehicles[i].wrecked and not handed.has(vehicles[i]):
			gunners[i].control(ticks, drives[i])
		else:
			drives[i].traverse = 0.0
			drives[i].elevate = 0.0
			drives[i].buttons &= ~DriveInput.FIRE


## The drivers' controls on the march, set up, and once dug in.
func _march() -> Array:
	var remounting: bool = false
	if not _set_off:
		# At its road's start, its squads on foot get on before it sets off.
		if _waiting_for_squads():
			remounting = true
		else:
			_set_off = true
	elif _fight_over() and not dug_in and not holding_spot:
		if _spent():
			_dig_in()
		elif _waiting_for_squads():
			remounting = true
		else:
			_drive_on()
	if not remounting:
		_remount_since = -1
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
		if lost or contact - drivers[front_tank].along < float(numbers.contact_m) or _under_fire():
			_start_bounding()
	var routed: int = roundi(ROUTED_S * SimConstants.TICK_RATE)
	if bounding and not pursuing and not remounting and not holding_spot and _fought and ticks - _last_engaged >= routed \
			and ticks - _last_runner < routed:
		_start_pursuit()
	elif pursuing and ticks - _last_engaged < routed:
		_set_up_again()
	# Who follows whom: on the march, each vehicle on the road the one alive
	# ahead of it; set up, the main body keeps its places in the line (and
	# pursuing, its scouts go with it), and the convoy keeps back behind the
	# rearmost of it.
	var ahead: int = _rearmost_in_line() if bounding else -1
	for i in vehicles.size():
		var driver: RefCounted = drivers[i]
		if vehicles[i].wrecked or driver.pulled_off:
			continue
		driver.speed = march
		driver.stop_at = INF
		driver.leader = null
		driver.leader_driver = null
		if bounding and (places[i] != null or roles[i] == Role.SCOUT):
			continue
		if ahead >= 0:
			_follow(i, ahead)
			# Set up, a vehicle carrying a squad brings it up close.
			if bounding and _carrying.has(i):
				drivers[i].gap = float(numbers.get("drop_back_m", drivers[i].gap))
		ahead = i
	if remounting:
		# Every vehicle holds where it is while its squads get back on.
		for i in vehicles.size():
			if not vehicles[i].wrecked and not drivers[i].pulled_off:
				_hold_here(i)
	elif pursuing:
		_pursue()
		# Its squads on foot get on the convoy's trucks, which wait for them.
		_claim_seats(true)
		for claim in _claims.values():
			_hold_here(claim.x)
	elif bounding and not deployed:
		_form_line()
	elif bounding and holding_spot:
		_dig_in()
	elif bounding:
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


## The living vehicle with a place in the line that is farthest back along
## the route, or -1.
func _rearmost_in_line() -> int:
	var rearmost: int = -1
	for i in vehicles.size():
		if places[i] != null and not vehicles[i].wrecked \
				and (rearmost < 0 or drivers[i].along < drivers[rearmost].along):
			rearmost = i
	return rearmost


## Setting up: the line forms deploy_ahead_m ahead of the lead tank (or the
## main body's lead, with no tank left), on the ground read there.
func _start_bounding() -> void:
	bounding = true
	deployed = false
	_deploying = 0
	_last_engaged = maxi(_last_engaged, ticks)
	var lead: float = -INF
	for i in vehicles.size():
		var role: int = roles[i]
		if (role == Role.TANK or role == Role.ANTI_AIR) and not vehicles[i].wrecked:
			lead = maxf(lead, drivers[i].along)
	if lead == -INF:
		lead = _line.along
	line_at = minf(lead + float(numbers.deploy_ahead_m), _line_end())
	_take_places(line_at)
	_new_bound()


## Sets the wave up where it stands, ready for its fight, as a scenario or a
## test stands it there: its tanks and anti-air vehicles keep the lanes they
## stand on and their places behind its line, which runs through its foremost
## tank, and its scouts hold where they are, off the road. Its tanks bound on
## from there.
func set_up_in_place() -> void:
	bounding = true
	deployed = true
	pursuing = false
	_deploying = 0
	_last_engaged = maxi(_last_engaged, ticks)
	line_at = -INF
	for i in vehicles.size():
		if roles[i] == Role.TANK and not vehicles[i].wrecked:
			line_at = maxf(line_at, drivers[i].along)
	for i in vehicles.size():
		var vehicle: RefCounted = vehicles[i]
		var role: int = roles[i]
		places[i] = null
		if role == Role.TANK or role == Role.ANTI_AIR:
			drivers[i].lane = drivers[i].off_line(vehicle)
			places[i] = [drivers[i].lane, maxf(line_at - drivers[i].along, 0.0)]
		elif role == Role.SCOUT and not vehicle.wrecked:
			drivers[i].follow(_where_it_stands(vehicle), vehicle)
			drivers[i].lane = 0.0
			drivers[i].pulled_off = true
	# Its squads: riding, they take their places from the pairs' once off;
	# on foot, they keep where they stand.
	_squad_places()
	for k in squads.size():
		if squads[k].riding < 0 and not squads[k].wrecked:
			squad_places[k] = [_squad_off_road(k), maxf(line_at - _squad_along(k), 0.0)]
	_new_bound()


## Reads the ground beside the road from `at` on and gives every tank and
## anti-air vehicle its place in the line there (line_places), its driver
## keeping to its lane.
func _take_places(at: float) -> void:
	var tanks: int = 0
	var kinds: Array = []
	for i in vehicles.size():
		kinds.append(vehicles[i].id)
		if roles[i] == Role.TANK:
			tanks += 1
	var want: float = maxf(float(tanks - 1), 0.0) * float(numbers.spread_m)
	places = line_places(kinds, numbers, _room(at, -1.0, want), _room(at, 1.0, want))
	for i in vehicles.size():
		if places[i] != null:
			drivers[i].lane = places[i][0]
	_squad_places()


## Each squad's place in the line, from the tanks' places: squad k midway
## between the two tanks of pair k (the tanks' pairs taken in turn again for
## more squads than pairs, each turn a quarter of spread_m farther right), as
## far back as the farther of the two; beside a tank alone, spread_m / 2 out
## from it, away from the road.
func _squad_places() -> void:
	var spread: float = float(numbers.spread_m)
	for k in squads.size():
		squad_places[k] = null
		if pairs.is_empty():
			continue
		var pair: Dictionary = pairs[k % pairs.size()]
		var a: Variant = places[pair.front]
		var b: Variant = places[pair.rear] if pair.rear >= 0 else null
		if a == null:
			continue
		var lane: float = float(a[0])
		var back: float = float(a[1])
		if b != null:
			lane = 0.5 * (float(a[0]) + float(b[0]))
			back = maxf(back, float(b[1]))
		else:
			lane += (1.0 if lane >= 0.0 else -1.0) * 0.5 * spread
		squad_places[k] = [lane + 0.25 * spread * float(k / pairs.size()), back]


## How far out from the road's centre line to one side (1 right, -1 left) the
## ground from `at` to room_look_m beyond lets the line reach, out to `want`
## m: dry ground no steeper than steepest, at least sea_room_m from the sea,
## and no farther out than half the radius of the road's tightest bend
## there. Read every ROOM_STEP_M out and every ROOM_ALONG_M along. With no
## world looked at yet, all of `want`.
func _room(at: float, side: float, want: float) -> float:
	var end: float = minf(at + float(numbers.room_look_m), _line.length())
	var curve: float = _line.bend(at, end)
	if curve > 0.0:
		want = minf(want, 0.5 / curve)
	if _world == null or want <= 0.0:
		return maxf(want, 0.0)
	var steepest: float = float(numbers.steepest)
	var sea_room: float = float(numbers.sea_room_m)
	# Where to read along the road, and which way is out there.
	var feet: Array = []
	var outs: Array = []
	var a: float = clampf(at, 0.0, _line.length())
	while true:
		var h: float = _line.heading_at(a)
		feet.append(_line.point_at(a))
		outs.append(Vector2(cos(h), sin(h)) * side)
		if a >= end:
			break
		a = minf(a + ROOM_ALONG_M, end)
	var room: float = 0.0
	var off: float = ROOM_STEP_M
	while off <= want + sea_room + 1e-6:
		var inside: bool = off <= want + 1e-6
		for k in feet.size():
			var p: Vector2 = feet[k] + outs[k] * off
			if _world.structures.surface_at(p.x, p.y, _world.terrain)[1] == "sea":
				return clampf(minf(room, off - sea_room), 0.0, want)
			if inside:
				var up: Vector3 = _world.terrain.normal_at(p.x, p.y)
				if up.y <= 0.0 or sqrt(maxf(1.0 - up.y * up.y, 0.0)) > steepest * up.y:
					return clampf(room, 0.0, want)
		if inside:
			room = off
		off += ROOM_STEP_M
	return clampf(room, 0.0, want)


## The places in the line a wave's main body takes when it sets up (see
## above), for vehicles of these kinds in marching order, on ground with this
## much room either side of the road's centre line, m: each vehicle's [how far
## right of the road it keeps (left if less than zero), how far back of the
## line, m], or null for a scout or a truck. Every tank has a place, wrecked
## or not, so a loss leaves a gap rather than moving the rest. The pairs are
## the tanks two by two in marching order, as form() makes them, a tank left
## over alone.
static func line_places(kinds: Array, data: Dictionary, left: float, right: float) -> Array:
	var out: Array = []
	out.resize(kinds.size())
	var spread: float = float(data.spread_m)
	left = maxf(left, 0.0)
	right = maxf(right, 0.0)
	var units: Array = []
	var anti_air: Array = []
	var tanks: int = 0
	for i in kinds.size():
		var role: int = ROLES[kinds[i]]
		if role == Role.TANK:
			tanks += 1
			if units.is_empty() or units[units.size() - 1].size() == 2:
				units.append([i])
			else:
				units[units.size() - 1].append(i)
		elif role == Role.ANTI_AIR:
			anti_air.append(i)
	# As many tanks abreast as the room holds spread_m apart, pairs kept
	# together; the rest in rows behind.
	var abreast: int = floori((left + right) / spread + 1e-6) + 1
	if abreast < 2 and left + right >= MIN_PAIR_ROOM_M:
		abreast = 2
	if abreast >= 2:
		abreast -= abreast % 2
	abreast = clampi(abreast, 1, maxi(tanks, 1))
	# Too narrow for two abreast: one tank a row, in file.
	if abreast == 1:
		var file: Array = []
		for unit in units:
			for t in unit:
				file.append([t])
		units = file
	var rows: int = 0
	var front_lanes: Array = []
	var tank_row: Dictionary = {}
	var u: int = 0
	while u < units.size():
		# This row's pairs, from u on, and its tanks.
		var row: Array = []
		var count: int = 0
		while u < units.size() and (row.is_empty() or count + units[u].size() <= abreast):
			row.append(units[u])
			count += units[u].size()
			u += 1
		var lanes: Array = _row_lanes(count, spread, left, right)
		if rows == 0:
			front_lanes = lanes
		# The row's pairs from the middle out, the first just right of it and
		# the next left of it in turn; in each, the front tank nearer the road.
		var order: Array = []
		for k in row.size():
			if k % 2 == 1:
				order.push_front(row[k])
			else:
				order.push_back(row[k])
		var at: int = 0
		for unit in order:
			var mine: Array = []
			for n in unit.size():
				mine.append(lanes[at + n])
			mine.sort_custom(func(x: float, y: float) -> bool: return absf(x) < absf(y))
			for n in unit.size():
				out[unit[n]] = [mine[n], float(data.row_back_m) * rows]
				tank_row[unit[n]] = rows
			at += unit.size()
		rows += 1
	# Each anti-air vehicle anti_air_back_m behind the row of the tank it
	# marched behind, spread across the front row's width from the middle out.
	var first: float = front_lanes[0] if not front_lanes.is_empty() else 0.0
	var width: float = front_lanes[front_lanes.size() - 1] - first if not front_lanes.is_empty() else 0.0
	var spots: Array = []
	for k in anti_air.size():
		spots.append(first + width * (float(k) + 1.0) / (float(anti_air.size()) + 1.0))
	var order_air: Array = []
	for k in anti_air.size():
		if k % 2 == 1:
			order_air.push_front(anti_air[k])
		else:
			order_air.push_back(anti_air[k])
	for k in order_air.size():
		var row: int = 0
		for t in range(order_air[k] - 1, -1, -1):
			if tank_row.has(t):
				row = tank_row[t]
				break
		out[order_air[k]] = [spots[k], float(data.row_back_m) * row + float(data.anti_air_back_m)]
	return out


## A row of `count` places spread_m apart, left to right: as near the middle
## of the road as the room either side lets it lie, closer together only if
## the room is too narrow.
static func _row_lanes(count: int, spread: float, left: float, right: float) -> Array:
	var gap: float = spread
	if count > 1 and float(count - 1) * gap > left + right:
		gap = (left + right) / float(count - 1)
	var width: float = float(count - 1) * gap
	var middle: float = clampf(0.0, -left + width * 0.5, right - width * 0.5)
	var lanes: Array = []
	for k in count:
		lanes.append(middle - width * 0.5 + gap * k)
	return lanes


## Forming the line: each tank and anti-air vehicle drives out to its lane
## and up to its place behind the line; once all are there, or after
## deploy_most_s, the tanks start bounding.
func _form_line() -> void:
	_deploying += 1
	for i in vehicles.size():
		if places[i] != null and not vehicles[i].wrecked:
			_go_to(i, line_at - places[i][1])
	if _in_places() or _deploying >= roundi(float(numbers.deploy_most_s) * SimConstants.TICK_RATE):
		deployed = true
		_new_bound()


## Whether every living tank and anti-air vehicle has stopped up at its place
## behind the line (on its lane, or as near it as it could get).
func _in_places() -> bool:
	for i in vehicles.size():
		if places[i] == null or vehicles[i].wrecked:
			continue
		if vehicles[i].speed != 0.0 or drivers[i].along < _end_for(i, line_at - places[i][1]) - PLACE_AGREE_M:
			return false
	return true


## Where along the route vehicle i's middle can get to, going for `at`: no
## farther than the route's end lets it.
func _end_for(i: int, at: float) -> float:
	return minf(at, _line.length() - vehicles[i].half.z)


## The farthest along the route the line can stand: where the longest of its
## tanks' middles stops, its front on the route's end.
func _line_end() -> float:
	var longest: float = 0.0
	for i in vehicles.size():
		if roles[i] == Role.TANK:
			longest = maxf(longest, vehicles[i].half.z)
	return _line.length() - longest


## Sends vehicle i up to `at` along the route, its middle stopping there.
func _go_to(i: int, at: float) -> void:
	drivers[i].stop_at = _end_for(i, at) + vehicles[i].half.z


## Holds vehicle i where it is.
func _hold_here(i: int) -> void:
	drivers[i].stop_at = drivers[i].along + vehicles[i].half.z


## Whether vehicle i has stopped, up to `at`.
func _reached(i: int, at: float) -> bool:
	return vehicles[i].speed == 0.0 and drivers[i].along >= _end_for(i, at) - PLACE_AGREE_M


## Bounding in pairs, the line moving up a bound at a time: in each pair, its
## front tank moves up to the next line while its rear tank holds and covers
## it, then the rear tank moves up level with it while it holds; a tank whose
## partner is lost moves up alone. Once every pair is up, or each one that
## isn't has been at its move for stall_s, the line has moved up: the ground
## ahead is read again for the places, and the next bound begins. The
## anti-air vehicles move up behind each line as it forms.
func _bound() -> void:
	var next: float = minf(line_at + float(numbers.bound_m), _line_end())
	var stall: int = roundi(float(numbers.stall_s) * SimConstants.TICK_RATE)
	var all_up: bool = true
	for pair in pairs:
		var front_on: bool = not vehicles[pair.front].wrecked
		var rear_on: bool = pair.rear >= 0 and not vehicles[pair.rear].wrecked
		if not front_on and not rear_on:
			continue
		var mover: int = pair.front if front_on else pair.rear
		var partner: int = pair.rear if front_on and rear_on else -1
		if pair.phase == Phase.FRONT_MOVES:
			_go_to(mover, next - places[mover][1])
			if partner >= 0:
				_hold_here(partner)
			if _reached(mover, next - places[mover][1]):
				pair.phase = Phase.REAR_CLOSES if partner >= 0 else Phase.UP
				pair.since = ticks
		elif pair.phase == Phase.REAR_CLOSES and partner >= 0:
			_hold_here(mover)
			var level: float = drivers[mover].along + places[mover][1] - places[partner][1]
			_go_to(partner, level)
			if _reached(partner, level):
				pair.phase = Phase.UP
				pair.since = ticks
		else:
			pair.phase = Phase.UP
			_hold_here(mover)
			if partner >= 0:
				_hold_here(partner)
		if pair.phase != Phase.UP and ticks - pair.since < stall:
			all_up = false
	for i in vehicles.size():
		if roles[i] == Role.ANTI_AIR and places[i] != null and not vehicles[i].wrecked:
			_go_to(i, line_at - places[i][1])
	var squads_up: bool = _bound_squads(next, stall)
	if all_up and squads_up and next > line_at + PLACE_AGREE_M:
		line_at = next
		_take_places(line_at)
		_new_bound()


## A new bound: every pair, tanks and squads, starts again with its first
## move, each pair of squads closing up at its places in the line first.
func _new_bound() -> void:
	for pair in pairs + squad_pairs:
		pair.phase = Phase.FRONT_MOVES
		pair.since = ticks
	for pair in squad_pairs:
		pair.closing = true
		_progress_from(pair)


## Its squads bounding to the next line, as the tank pairs do. Each pair of
## squads on foot first closes up, each squad at its place in the line (one
## still catching up runs there); then one runs up to its place at the next
## line while the other holds where it is, then the other runs up while the
## first holds. A squad is up once it stands still at its place. Returns
## whether every pair is up, or stuck: none of its squads on the move has got
## a metre nearer its place for `stall` ticks.
func _bound_squads(next: float, stall: int) -> bool:
	var all_up: bool = true
	for pair in squad_pairs:
		var front_on: bool = _in_the_line(pair.front)
		var rear_on: bool = pair.rear >= 0 and _in_the_line(pair.rear)
		if not front_on and not rear_on:
			continue
		var mover: int = pair.front if front_on else pair.rear
		var partner: int = pair.rear if front_on and rear_on else -1
		if pair.get("closing", false):
			_squad_to(mover, line_at)
			if partner >= 0:
				_squad_to(partner, line_at)
			if _squad_up(mover) and (partner < 0 or _squad_up(partner)):
				pair.closing = false
				_progress_from(pair)
		elif pair.phase == Phase.FRONT_MOVES:
			_squad_to(mover, next)
			if partner >= 0:
				leaders[partner].stay()
			if _squad_up(mover):
				pair.phase = Phase.REAR_CLOSES if partner >= 0 else Phase.UP
				pair.since = ticks
				_progress_from(pair)
		elif pair.phase == Phase.REAR_CLOSES and partner >= 0:
			leaders[mover].stay()
			_squad_to(partner, next)
			if _squad_up(partner):
				pair.phase = Phase.UP
				pair.since = ticks
		else:
			pair.phase = Phase.UP
			leaders[mover].stay()
			if partner >= 0:
				leaders[partner].stay()
		if pair.closing or pair.phase != Phase.UP:
			var left: float = leaders[mover].distance_left() + (leaders[partner].distance_left() if partner >= 0 else 0.0)
			if left < float(pair.near) - 1.0:
				pair.near = left
				pair.gained = ticks
			if ticks - int(pair.gained) < stall:
				all_up = false
	return all_up


## A pair of squads starts measuring its progress afresh.
func _progress_from(pair: Dictionary) -> void:
	pair.near = INF
	pair.gained = ticks


## Whether squad k stands still at its place.
func _squad_up(k: int) -> bool:
	return leaders[k].there() and absf(squads[k].speed) <= squads[k].STILL_M_S


## Whether squad k fights in the line: alive, on foot, with a place in it.
func _in_the_line(k: int) -> bool:
	return not squads[k].wrecked and squads[k].riding < 0 and squad_places[k] != null


## Sends squad k running to its place behind the line standing `at` along
## the route.
func _squad_to(k: int, at: float) -> void:
	var place: Array = squad_places[k]
	var p: Vector2 = _route_point(at - float(place[1]), float(place[0]))
	leaders[k].go_to(p.x, p.y, true)


## The point `off` m right of the route (left if less than zero) where it
## stands `along` m along it.
func _route_point(along: float, off: float) -> Vector2:
	var a: float = clampf(along, 0.0, _line.length())
	var h: float = _line.heading_at(a)
	return _line.point_at(a) + Vector2(cos(h), sin(h)) * off


## How far along the route squad k stands, and how far right of it (left if
## less than zero), m.
func _squad_along(k: int) -> float:
	return _line.nearest_along(Vector2(squads[k].position.x, squads[k].position.z))


func _squad_off_road(k: int) -> float:
	var at := Vector2(squads[k].position.x, squads[k].position.z)
	var a: float = _line.nearest_along(at)
	var h: float = _line.heading_at(a)
	return (at - _line.point_at(a)).dot(Vector2(cos(h), sin(h)))


## Seeing the other side break (Kish, December 2026): once its crews have
## fought an enemy in front, and see runners with none of its enemies still
## fighting, the wave pursues. Its bounding is over: its whole line drives
## after the runners at pursue_kmh, keeping its lanes, its scouts going with
## it from where they stand and its guns still firing, and the ground ahead
## is read again every bound_m. Once an enemy fights again, it sets up where
## it is; once no runner has been in sight for clear_s, or it has chased
## pursue_most_m, its fight is over (_fight_over).
func _start_pursuit() -> void:
	pursuing = true
	deployed = true
	_pursue_from = _foremost_in_line()
	_room_at = _pursue_from
	for i in vehicles.size():
		if roles[i] == Role.SCOUT and not vehicles[i].wrecked and drivers[i].pulled_off:
			var off: float = _off_road(i)
			drivers[i].follow(route, vehicles[i])
			drivers[i].pulled_off = false
			drivers[i].lane = off


## Pursuing: every living vehicle of the line and its scouts at the chase's
## speed, as far as the route goes.
func _pursue() -> void:
	var front: float = _foremost_in_line()
	if front >= _room_at + float(numbers.bound_m):
		_room_at = front
		_take_places(front)
	var speed: float = float(numbers.pursue_kmh) / 3.6
	for i in vehicles.size():
		if vehicles[i].wrecked or drivers[i].pulled_off or (places[i] == null and roles[i] != Role.SCOUT):
			continue
		drivers[i].speed = speed
		_go_to(i, INF)


## An enemy fights again: the chase is over, and the wave sets up where it
## is, its line forming on its foremost tank.
func _set_up_again() -> void:
	pursuing = false
	deployed = false
	_deploying = 0
	line_at = minf(_foremost_in_line(), _line_end())
	_take_places(line_at)
	_new_bound()


## How far along the route the foremost living vehicle of its line is, m.
func _foremost_in_line() -> float:
	var front: float = -INF
	for i in vehicles.size():
		if places[i] != null and not vehicles[i].wrecked:
			front = maxf(front, drivers[i].along)
	return front if front != -INF else _line.along


## The break: every living vehicle's driver turns for home, back along the
## route, scouts back off the verge, the bounding over. Each keeps the way it
## stands off the road, so a line runs back across the field as it stood,
## and the order they run in is fixed now: the nearest home first, of two
## level the one earlier in marching order.
func _run_home() -> void:
	broken = true
	_turn_for_home()


## Whether it pulls back, the fight in front of it lost: not told to hold,
## set up against an enemy its own crews saw or under fire within fired_s
## (hope.gd), its hope down to pull_back_hope, and no way to win
## (_cant_win). One that's winning isn't beaten, however low its hope.
func _beaten() -> bool:
	return not holds and (bounding or dug_in) \
			and (_sighted or ticks - hope.last_fire_at < roundi(float(hope.numbers.fired_s) * SimConstants.TICK_RATE)) \
			and hope.hope <= float(numbers.get("pull_back_hope", -1.0)) and _cant_win()


## Whether it can't win the fight in front of it, as its crews see it: the
## enemies they know of (_known_enemies) are more than pull_back_odds times
## its friends (its own living members and the friends they see); it has lost
## fighting members (its supply trucks left out: a truck shot behind the line
## says nothing of whether the line can win), and they see none of the enemy
## fighting it and have seen none of them go up, so it can't hurt whatever is
## hurting it; or more than
## pull_back_trade_odds times, and at the rate the fight has gone, the
## enemies they have seen go up for each fighting member it has lost, those
## enemies would still outnumber its friends by the time it has lost all it
## can lose before it breaks (its break share of its strength, hope.gd; a man
## counts man_share of a vehicle). With no fighting member lost yet, the last
## two give it no reason to think so.
func _cant_win() -> bool:
	var enemies: float = _known_enemies()
	if enemies > float(numbers.get("pull_back_odds", INF)) * hope.seen_friends:
		return true
	var lost: float = _fighting_lost()
	if lost > 0.0 and enemies <= 0.0 and hope.killed == 0:
		return true
	if enemies <= float(numbers.get("pull_back_trade_odds", 1.0)) * hope.seen_friends:
		return false
	if lost <= 0.0:
		return false
	var can_lose: float = maxf(hope.break_share * hope.weight() - hope.weight_lost(), 0.0)
	var trade: float = float(hope.killed) / lost
	return enemies - can_lose * trade > hope.seen_friends - can_lose


## What it has lost of its fighting strength, in vehicles as hope.gd weighs
## them (a man counting man_share of one): all its losses but its supply
## trucks.
func _fighting_lost() -> float:
	var trucks: int = 0
	for i in vehicles.size():
		if roles[i] == Role.TRUCK and vehicles[i].wrecked:
			trucks += 1
	return maxf(hope.weight_lost() - float(trucks), 0.0)


## How many enemies its crews know of: every enemy vehicle or squad the crews
## of its living members have spotted and seen within known_s (a smoke screen
## or a crest doesn't make an enemy go away), not seen running from it; or
## the enemies they see now, jets counted (hope.gd), if more.
func _known_enemies() -> float:
	var window: int = roundi(float(numbers.get("known_s", 0.0)) * SimConstants.TICK_RATE)
	var known: Dictionary = {}
	var all: Array = vehicles + squads
	var looking: Array = sights + squad_sights
	for m in all.size():
		if all[m].wrecked or handed.has(all[m]):
			continue
		for key in looking[m].contacts:
			var seen: Dictionary = looking[m].contacts[key]
			if (seen.kind != "vehicle" and seen.kind != "squad") or not seen.get("spotted", false) \
					or ticks - int(seen.tick) > window or hope.ran(key):
				continue
			known[key] = true
	return maxf(hope.seen_enemies, float(known.size()))


## Pulls back from a lost fight: throws its smoke (unless the screen it threw
## last, within smoke_again_s, is still up: its next salvo goes as that one
## thins) and turns back down its road, in order (see above), for the
## nearest spot out of the enemy's sight, or home if there's none.
func _pull_back() -> void:
	pulling_back = true
	hope.pulling_back = true
	pursuing = false
	dug_in = false
	holding_spot = false
	_pull_back_from = ticks
	_remount_since = -1
	if _smoke_at < 0 or ticks - _smoke_at >= roundi(float(numbers.get("smoke_again_s", 0.0)) * SimConstants.TICK_RATE):
		_smoke_at = ticks
	fall_back_to = _fall_back_spot()
	_turn_for_home()


## The nearest spot back down its route out of sight of every enemy its crews
## have seen, where they last saw it (ENEMY_EYES_M above each): the ground
## between hides a vehicle's top there, fall_back_top_m above the road's
## middle. Having seen none (fire it can't answer), it looks for a spot out
## of sight of its route ahead instead, every fall_back_eyes_m from its
## foremost living vehicle out to the contact distance or the route's end
## (ENEMY_EYES_M above the ground). It looks every fall_back_step_m back from
## fall_back_least_m behind the rearmost living vehicle of its main body (its
## tanks and anti-air vehicles; its convoy keeps back behind wherever its
## line stands) to fall_back_most_m behind it, or the road's start; -INF if
## there's none, and it goes home.
func _fall_back_spot() -> float:
	if _world == null or not numbers.has("fall_back_most_m"):
		return -INF
	var eyes: Array = []
	var known: Dictionary = {}
	for sight in sights + squad_sights:
		for key in sight.contacts:
			var seen: Dictionary = sight.contacts[key]
			if known.has(key) or (seen.kind != "vehicle" and seen.kind != "squad") or not seen.get("spotted", false):
				continue
			known[key] = true
			eyes.append(Vector3(seen.at) + Vector3(0.0, ENEMY_EYES_M, 0.0))
	var rear: float = INF
	var rear_any: float = INF
	var front: float = -INF
	for i in vehicles.size():
		if not vehicles[i].wrecked and not handed.has(vehicles[i]):
			var along: float = _line.nearest_along(Vector2(vehicles[i].ground_x, vehicles[i].ground_z))
			rear_any = minf(rear_any, along)
			front = maxf(front, along)
			if roles[i] == Role.TANK or roles[i] == Role.ANTI_AIR:
				rear = minf(rear, along)
	if rear == INF:
		rear = rear_any
	if rear == INF:
		return -INF
	if eyes.is_empty() and numbers.has("fall_back_eyes_m"):
		var every: float = float(numbers.fall_back_eyes_m)
		var a: float = front + every
		while a <= minf(front + float(numbers.contact_m), _line.length()):
			var p: Vector2 = _route_point(a, 0.0)
			eyes.append(Vector3(p.x, _world.terrain.height_at(p.x, p.y) + ENEMY_EYES_M, p.y))
			a += every
	if eyes.is_empty():
		return -INF
	var top_m: float = float(numbers.fall_back_top_m)
	var last: float = maxf(rear - float(numbers.fall_back_most_m), 0.0)
	var a: float = rear - float(numbers.fall_back_least_m)
	while a >= last:
		var p: Vector2 = _route_point(a, 0.0)
		var top := Vector3(p.x, _world.terrain.height_at(p.x, p.y) + top_m, p.y)
		var hidden: bool = true
		for e in eyes:
			if _world.terrain.first_hit(e, top) < 0.0:
				hidden = false
				break
		if hidden:
			return a
		a -= float(numbers.fall_back_step_m)
	return -INF


## Whether, falling back, it has got to its spot: every living vehicle of it
## is no farther forward than the spot, or it has taken fall_back_most_s.
func _at_spot() -> bool:
	if ticks - _pull_back_from >= roundi(float(numbers.fall_back_most_s) * SimConstants.TICK_RATE):
		return true
	for i in vehicles.size():
		if vehicles[i].wrecked or handed.has(vehicles[i]):
			continue
		if drivers[i].length() - drivers[i].along > fall_back_to:
			return false
	return true


## At the spot it fell back to: it turns back to face the enemy, its scouts
## holding where they are off the road, sets its line up there and digs in
## once in its places, holding the spot until its side's next wave comes up.
func _hold_spot() -> void:
	pulling_back = false
	hope.pulling_back = false
	holding_spot = true
	for i in vehicles.size():
		if vehicles[i].wrecked or handed.has(vehicles[i]):
			continue
		# The way home ran the other way: what was left of it is right now.
		var off: float = -drivers[i].lane
		if roles[i] == Role.SCOUT:
			drivers[i].follow(_where_it_stands(vehicles[i]), vehicles[i])
			drivers[i].lane = 0.0
			drivers[i].pulled_off = true
		else:
			drivers[i].follow(route, vehicles[i])
			drivers[i].pulled_off = false
			drivers[i].lane = off
		drivers[i].stop_at = INF
	bounding = true
	deployed = false
	_deploying = 0
	pursuing = false
	line_at = fall_back_to
	_take_places(line_at)
	_new_bound()


## Every living vehicle's driver turns for home, back along the route, scouts
## back off the verge, the bounding over; see _run_home.
func _turn_for_home() -> void:
	bounding = false
	var home: Array = route.duplicate()
	home.reverse()
	_run_order = []
	for i in vehicles.size():
		if vehicles[i].wrecked:
			continue
		var off: float = _off_road(i)
		drivers[i].follow(home, vehicles[i])
		drivers[i].pulled_off = false
		drivers[i].stop_at = INF
		# The way home runs the other way: what was right of the road is left.
		drivers[i].lane = -off
		_run_order.append(i)
	_run_order.sort_custom(func(a: int, b: int) -> bool:
		return drivers[a].along > drivers[b].along or (drivers[a].along == drivers[b].along and a < b))


## How far vehicle i stands to the right of the column's route (left if less
## than zero), m.
func _off_road(i: int) -> float:
	var at := Vector2(vehicles[i].ground_x, vehicles[i].ground_z)
	var a: float = _line.nearest_along(at)
	var h: float = _line.heading_at(a)
	return (at - _line.point_at(a)).dot(Vector2(cos(h), sin(h)))


## Running home: each living vehicle at the run's speed on its own lane,
## drawn in to half the radius of the road's tightest bend ahead (room_look_m)
## if that's nearer, behind the runner nearest ahead of it in the run's order
## on the same lane.
func _run() -> Array:
	var ordered: bool = pulling_back and not broken
	var speed: float = float(numbers.pull_back_kmh if ordered else hope.numbers.run_kmh) / 3.6
	var gap: float = float(hope.numbers.run_gap_m)
	var look: float = float(numbers.room_look_m)
	# Pulling back, its squads on foot make for the nearest free seats, and
	# each vehicle one makes for waits for it, for a while.
	_claims = {}
	if ordered and ticks - _pull_back_from < roundi(float(numbers.get("pickup_most_s", 0.0)) * SimConstants.TICK_RATE):
		_claim_seats(false, true)
	var waiting: Dictionary = {}
	for claim in _claims.values():
		waiting[claim.x] = true
	for n in _run_order.size():
		var i: int = _run_order[n]
		if vehicles[i].wrecked or handed.has(vehicles[i]):
			continue
		var driver: RefCounted = drivers[i]
		driver.speed = speed
		driver.stop_at = driver.along + vehicles[i].half.z if waiting.has(i) else _run_stop(driver)
		driver.leader = null
		driver.leader_driver = null
		var curve: float = driver.bend(driver.along, driver.along + look)
		if curve > 0.0 and absf(driver.lane) > 0.5 / curve:
			driver.lane = signf(driver.lane) * 0.5 / curve
		for m in range(n - 1, -1, -1):
			var j: int = _run_order[m]
			if not vehicles[j].wrecked and not handed.has(vehicles[j]) and absf(drivers[j].lane - driver.lane) < SAME_LANE_M:
				driver.leader = vehicles[j]
				driver.leader_driver = drivers[j]
				driver.gap = gap
				break
	var drives: Array = []
	for i in vehicles.size():
		var gone: bool = vehicles[i].wrecked or handed.has(vehicles[i])
		drives.append(drivers[i].drive if gone else drivers[i].control(vehicles[i]))
	return drives


## Where a vehicle pulling back stops on its way: fall_back_past_m beyond the
## spot it falls back to, along its way home; or home, running or with no spot.
func _run_stop(driver: RefCounted) -> float:
	if broken or fall_back_to == -INF:
		return INF
	return driver.length() - maxf(fall_back_to - float(numbers.fall_back_past_m), 0.0)


## Whether an enemy a crew sees is one it still has a fight with: within the
## contact distance of it, and firing on it lately (`firing`) or not running
## from it (moving away faster than fleeing_m_s).
func _fights_on(vehicle: RefCounted, seen: Dictionary, firing: bool = false) -> bool:
	var away: Vector3 = seen.at - vehicle.position
	if away.length() > float(numbers.contact_m):
		return false
	away.y = 0.0
	if firing or away.length() < 1.0:
		return true
	return Vector3(seen.heading).dot(away.normalized()) <= float(numbers.get("fleeing_m_s", INF))


## Whether an enemy a crew sees is running from it: within the contact
## distance of it, moving away faster than fleeing_m_s and not firing on it
## lately (`firing`).
func _runs_from(vehicle: RefCounted, seen: Dictionary, firing: bool = false) -> bool:
	var away: Vector3 = seen.at - vehicle.position
	if firing or away.length() > float(numbers.contact_m):
		return false
	away.y = 0.0
	if away.length() < 1.0:
		return false
	return Vector3(seen.heading).dot(away.normalized()) > float(numbers.get("fleeing_m_s", INF))


## Whether the fight it set up for is over: it is set up against an enemy
## its own crews saw, and for clear_s since it set up none of them has had a
## live one close that wasn't running; and pursuing, none has seen a runner
## for clear_s either, or it has chased pursue_most_m.
func _fight_over() -> bool:
	if dug_in or not bounding or not _sighted or not numbers.has("clear_s"):
		return false
	var clear: int = roundi(float(numbers.clear_s) * SimConstants.TICK_RATE)
	if ticks - _last_engaged < clear:
		return false
	return not pursuing or ticks - _last_runner >= clear \
			or _foremost_in_line() - _pursue_from >= float(numbers.pursue_most_m)


## Spent: it has lost spent_share of its strength (its men counted as its
## hope counts them), or its hope has fallen to spent_hope.
func _spent() -> bool:
	if hope != null:
		return hope.share_lost() >= float(numbers.spent_share) - 1e-9 or hope.hope <= float(numbers.spent_hope)
	var gone: int = 0
	for vehicle in vehicles:
		if vehicle.wrecked:
			gone += 1
	return float(gone) >= float(numbers.spent_share) * vehicles.size()


## Into the gap: the contact cleared and the bounding over, the scouts back on
## the road to lead it again.
func _drive_on() -> void:
	contact = INF
	bounding = false
	_smoked_setting_up = false
	_sighted = false
	_fought = false
	pursuing = false
	for i in vehicles.size():
		drivers[i].lane = 0.0
		if roles[i] == Role.SCOUT and not vehicles[i].wrecked and drivers[i].pulled_off:
			drivers[i].follow(route, vehicles[i])
			drivers[i].pulled_off = false
	_remount_since = -1


## Digging in: every vehicle still on the road pulls off onto a verge,
## alternately left and right, and holds there; the rest hold where they
## are, the main body in its places in the line.
func _dig_in() -> void:
	dug_in = true
	pursuing = false
	hold_at = []
	bringing = []
	errand = []
	var verge: float = float(numbers.verge_m)
	var turn: float = 1.0
	for i in vehicles.size():
		var driver: RefCounted = drivers[i]
		hold_at.append(driver.along)
		bringing.append(-1)
		errand.append(false)
		if vehicles[i].wrecked or driver.pulled_off:
			continue
		if driver.lane == 0.0:
			driver.lane = verge * turn
			turn = -turn
	for i in vehicles.size():
		_move_to_verge(i)


## Sends vehicle i out to its lane if it isn't on it yet: moving up to
## verge_in_m along the road to get there, never closer than VERGE_ROOM_M
## behind the next vehicle ahead on that lane.
func _move_to_verge(i: int) -> void:
	var driver: RefCounted = drivers[i]
	if vehicles[i].wrecked or driver.pulled_off or absf(driver.off_line(vehicles[i]) - driver.lane) <= ON_LANE_M:
		return
	var to: float = driver.along + float(numbers.verge_in_m)
	for j in vehicles.size():
		var other: RefCounted = drivers[j]
		if j == i or vehicles[j].wrecked or other.pulled_off or absf(other.lane - driver.lane) >= SAME_LANE_M \
				or other.along <= driver.along:
			continue
		to = minf(to, hold_at[j] - vehicles[j].half.z - vehicles[i].half.z - VERGE_ROOM_M)
	hold_at[i] = maxf(to, driver.along)


## The convoy bringing up ammunition, dug in: each supply truck keeps on to
## the vehicle it is bringing to while that one is short and it has stock
## for it, or takes the nearest one that is short and no other truck has,
## and drives to it by a way of its own (_send); with none left, it waits
## where it is.
func _bring_up_ammunition() -> void:
	for i in vehicles.size():
		if roles[i] != Role.TRUCK or vehicles[i].wrecked:
			continue
		var was: int = bringing[i]
		var client: int = was
		if client >= 0 and not _wants_from(i, client):
			client = -1
		if client < 0:
			var here := Vector2(vehicles[i].ground_x, vehicles[i].ground_z)
			var nearest: float = INF
			for j in vehicles.size():
				if j == i or bringing.has(j) or not _wants_from(i, j):
					continue
				var d: float = here.distance_to(Vector2(vehicles[j].ground_x, vehicles[j].ground_z))
				if d < nearest:
					nearest = d
					client = j
		bringing[i] = client
		if client >= 0 and client != was:
			_send(i, client)


## Sends supply truck i to vehicle j by a way of its own, straight from where
## it is to beside_m from j toward the road (or to its right, on the road),
## its middle stopping abreast of j there. It leaves the road's line for
## good: dug in, it holds wherever that way ends.
func _send(i: int, j: int) -> void:
	var truck: RefCounted = vehicles[i]
	var here := Vector2(truck.ground_x, truck.ground_z)
	var at := Vector2(vehicles[j].ground_x, vehicles[j].ground_z)
	var a: float = _line.nearest_along(at)
	var h: float = _line.heading_at(a)
	var right := Vector2(cos(h), sin(h))
	var off: float = (at - _line.point_at(a)).dot(right)
	var toward: float = -signf(off) if absf(off) > 1.0 else 1.0
	var beside: Vector2 = at + right * toward * float(numbers.beside_m)
	var way: Vector2 = beside - here
	var points: Array = _where_it_stands(truck)
	if way.length() >= 1.0:
		var end: Vector2 = beside + way.normalized() * truck.half.z
		points = [[here.x, here.y], [end.x, end.y]]
	drivers[i].follow(points, truck)
	drivers[i].lane = 0.0
	errand[i] = true


## A short way for a vehicle to hold on where it stands: from a little behind
## it to its front, so its driver stops there with the end of its way just
## ahead of it (a way ending at its middle would have it aim at where it
## stands, and turn about).
static func _where_it_stands(vehicle: RefCounted) -> Array:
	var here := Vector2(vehicle.ground_x, vehicle.ground_z)
	var ahead := Vector2(sin(vehicle.heading), -cos(vehicle.heading))
	var back: Vector2 = here - ahead * 10.0
	var front: Vector2 = here + ahead * vehicle.half.z
	return [[back.x, back.y], [front.x, front.y]]


## Whether vehicle j of the wave is short of its load and truck i has stock
## for its gun.
func _wants_from(i: int, j: int) -> bool:
	var vehicle: RefCounted = vehicles[j]
	if vehicle.wrecked or vehicle.load_full <= 0 or vehicle.ammo >= vehicle.load_full:
		return false
	return vehicles[i].stock_shells > 0 if vehicle.fires_shells else vehicles[i].stock_rounds > 0


## Dug in: every living vehicle holds its place, but the convoy bringing up
## ammunition: a truck on its way to a vehicle drives to its way's end, and
## one done with its way holds where it is.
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
		if errand[i]:
			driver.stop_at = INF if bringing[i] >= 0 else driver.along + vehicles[i].half.z
		else:
			driver.stop_at = hold_at[i] + vehicles[i].half.z
		drives.append(driver.control(vehicles[i]))
	return drives


## Whether it waits for its squads to get back on before it drives on: it
## has waited less than remount_most_s, and some squad on foot has a seat to
## make for (_claim_seats). It starts waiting the first time.
func _waiting_for_squads() -> bool:
	if squads.is_empty():
		return false
	if _remount_since < 0:
		_remount_since = ticks
	if ticks - _remount_since >= roundi(float(numbers.get("remount_most_s", 600.0)) * SimConstants.TICK_RATE):
		_claims = {}
		return false
	_claim_seats()
	return not _claims.is_empty()


## The seat each squad on foot makes for, in squad order: its own vehicle's,
## if that's alive and the seat free, or else the nearest free seat on a
## living vehicle of the column (only its trucks', `trucks_only`; only the
## nearest, `nearest`, as pulling back, when there's no time to go further).
## A seat a squad rides, or one an earlier squad makes for, is taken.
func _claim_seats(trucks_only: bool = false, nearest: bool = false) -> void:
	_claims = {}
	var taken: Dictionary = {}
	for k in squads.size():
		var squad: RefCounted = squads[k]
		if squad.wrecked or squad.carrier == null:
			continue
		var v: int = vehicles.find(squad.carrier)
		if v >= 0:
			taken[Vector2i(v, vehicles[v].seats.find(squad.seat))] = true
	for k in squads.size():
		var squad: RefCounted = squads[k]
		if squad.wrecked or squad.riding >= 0 or handed.has(squad):
			continue
		var best := Vector2i(-1, -1)
		var closest: float = INF
		var own: int = -1 if nearest else carriers[k]
		if own >= 0 and not vehicles[own].wrecked and not handed.has(vehicles[own]) \
				and (not trucks_only or roles[own] == Role.TRUCK):
			for n in vehicles[own].seats.size():
				if not taken.has(Vector2i(own, n)):
					best = Vector2i(own, n)
					break
		if best.x < 0:
			for v in vehicles.size():
				if vehicles[v].wrecked or handed.has(vehicles[v]) or (trucks_only and roles[v] != Role.TRUCK):
					continue
				for n in vehicles[v].seats.size():
					var d: float = squad.position.distance_squared_to(vehicles[v].position)
					if not taken.has(Vector2i(v, n)) and d < closest:
						closest = d
						best = Vector2i(v, n)
		if best.x >= 0:
			taken[best] = true
			_claims[k] = best


## Its squads' orders this tick, by what the wave is doing, and their
## controls into squad_drives: their leaders take them there, and their
## gunners lay their anti-tank weapons while it fights, once an enemy
## vehicle is in reach.
func _lead_squads() -> void:
	var fight: bool = fighting()
	for k in squads.size():
		var squad: RefCounted = squads[k]
		var leader: RefCounted = leaders[k]
		leader.held = 0
		if squad.wrecked or handed.has(squad):
			leader.stay()
		elif broken:
			_squad_runs_home(k)
		elif pulling_back:
			_squad_pulls_back(k)
		elif dug_in:
			_squad_digs_in(k)
		elif _remount_since >= 0:
			_squad_remounts(k)
		elif pursuing:
			_squad_pursues(k)
		elif bounding:
			_squad_sets_up(k)
		elif squad.riding < 0:
			_squad_follows(k)
		else:
			leader.stay()
		var drive: RefCounted = leader.control()
		if squad_gunners[k] != null and fight and not squad.wrecked and not handed.has(squad) and _target_in_reach(k):
			squad_gunners[k].control(ticks, drive)
		squad_drives[k] = drive


## Whether squad k's men have an enemy vehicle in sight within their
## weapon's reach (and a fifth more, for one closing): only then does its
## gunner take aim.
func _target_in_reach(k: int) -> bool:
	var squad: RefCounted = squads[k]
	var reach: float = float(squad.gun.reach_m) * 1.2
	for seen in squad_sights[k].contacts.values():
		if seen.kind == "vehicle" and seen.in_sight and seen.get("spotted", false) and not seen.get("wrecked", false) \
				and squad.position.distance_squared_to(seen.at) <= reach * reach:
			return true
	return false


## Whether squad k rides a vehicle that has stopped.
func _carrier_stopped(k: int) -> bool:
	var squad: RefCounted = squads[k]
	return squad.carrier != null and absf(squad.carrier.speed) < SquadLeader.STOPPED_M_S


## Set up: riding, it gets off once its vehicle has stopped within drop_m of
## its place in the line; on foot, it goes to ground spread out wherever it
## stops, forming up at its place in the line while the line forms.
## Bounding, its pair's orders this tick stand (_bound_squads).
func _squad_sets_up(k: int) -> void:
	var squad: RefCounted = squads[k]
	if squad.riding >= 0:
		leaders[k].stay()
		var near: bool = squad_places[k] == null
		if not near:
			var place: Vector2 = _route_point(line_at - float(squad_places[k][1]), float(squad_places[k][0]))
			near = place.distance_to(Vector2(squad.position.x, squad.position.z)) <= float(numbers.get("drop_m", INF))
		leaders[k].held = DriveInput.GET_OFF if near and _carrier_stopped(k) else 0
		return
	leaders[k].held = DriveInput.COVER | DriveInput.SPREAD
	if squad_places[k] == null:
		leaders[k].stay()
	elif not deployed:
		_squad_to(k, line_at)


## Pursuing: riding, it rides on; on foot, it runs to the truck waiting for
## it and gets on, or with none, runs after the line, spread out, keeping the
## way it stands off the road.
func _squad_pursues(k: int) -> void:
	if squads[k].riding >= 0:
		leaders[k].stay()
		return
	if _claims.has(k):
		_squad_remounts(k)
		return
	leaders[k].held = DriveInput.SPREAD
	var p: Vector2 = _route_point(_squad_along(k) + SQUAD_LOOK_M, _squad_off_road(k))
	leaders[k].go_to(p.x, p.y, true)


## Its fight over and waiting for its squads: on foot, each runs to the seat
## it makes for and gets on; one with none to make for holds.
func _squad_remounts(k: int) -> void:
	if squads[k].riding >= 0:
		leaders[k].stay()
		return
	var claim: Variant = _claims.get(k)
	if claim == null:
		leaders[k].stay()
		leaders[k].held = DriveInput.COVER | DriveInput.SPREAD
		return
	var vehicle: RefCounted = vehicles[claim.x]
	var seat: Vector3 = vehicle.position + vehicle.orientation() * vehicle.seats[claim.y]
	leaders[k].held = DriveInput.GET_ON
	leaders[k].go_to(seat.x, seat.z, true)


## Dug in: riding, it gets off once its vehicle has stopped; on foot, it
## goes to its place in the line, if it has one, and digs in there, spread
## out (it digs in wherever it stands still).
func _squad_digs_in(k: int) -> void:
	leaders[k].held = DriveInput.COVER | DriveInput.DIG | DriveInput.SPREAD
	if squads[k].riding >= 0:
		leaders[k].stay()
		leaders[k].held = DriveInput.GET_OFF if _carrier_stopped(k) else 0
	elif squad_places[k] != null:
		_squad_to(k, line_at)
	else:
		leaders[k].stay()


## On the march on foot (its fight over before it could get back on, or its
## vehicle lost under it): it follows the wave on foot, walking along the
## route.
func _squad_follows(k: int) -> void:
	var p: Vector2 = _route_point(_squad_along(k) + SQUAD_LOOK_M, 0.0)
	leaders[k].go_to(p.x, p.y, false)


## Pulling back: riding, it goes with its vehicle; on foot, it runs to the
## seat it makes for and gets on, or with none, runs home on foot.
func _squad_pulls_back(k: int) -> void:
	if squads[k].riding < 0 and _claims.has(k):
		_squad_remounts(k)
	else:
		_squad_runs_home(k)


## Broken: riding, it runs home with its vehicle; on foot, it runs home back
## along the route, keeping the way it stands off the road. Pulling back to
## a spot, it runs there instead.
func _squad_runs_home(k: int) -> void:
	var along: float = _squad_along(k)
	var to: float = 0.0 if broken or fall_back_to == -INF else maxf(fall_back_to - float(numbers.fall_back_past_m), 0.0)
	if squads[k].riding >= 0 or along <= to + SquadLeader.THERE_M:
		leaders[k].stay()
		return
	var p: Vector2 = _route_point(maxf(along - SQUAD_LOOK_M, to), _squad_off_road(k))
	leaders[k].go_to(p.x, p.y, true)
