## Prototype missions, Front Line's breaking on hope (sim/pilots/hope.gd, the
## True Star's Breaking): troops break on hope, not on losses. In 100
## scripted fights, units facing overwhelming fire break at under half the
## losses of units holding an even fight, every unit breaks by 40 percent
## losses, and most of a broken unit's losses come after it breaks.
##
## The fights are scripted, as the gate says; everything else in them is the
## sim. A wave (columns.json) holds the end of its road on open ground,
## facing north, set up as a real unit holds ground (column.gd): its tanks in
## their line across the road in pairs side by side, its anti-air vehicles
## behind them, its scouts out on its flanks and its convoy on the road
## behind, set up there a while, so all but its trucks on the road are
## already hull-down where they stand. In an even fight
## another wave holds the end of its own road 1.0 to 1.4 km away, facing it,
## set up the same: as near as two lines in cover must be to see each other
## (a tank crew sees a tank hull-down at about 1.6 km). In an overwhelming
## fight two waves come on at it along two roads either side of its own from
## 3 km out, marching as columns do and setting up in their lines near
## contact, and a battery of six guns off the map (its shells carry no
## shooter) shells it wherever their crews see it.
## Crews that bail out of a wave's vehicles join it on foot, as the bases'
## do (base_command.gd), and go where it leads them.
## Every wave is a column with its hope, told to hold: none pulls back from
## a lost fight (Pulling back pays measures that), so each holds until it
## breaks. Each tank whose column is still
## fighting fires at the nearest live enemy vehicle its own crew has spotted
## and has in sight within its gun's reach, a shell every reload: the script
## lands the shell where the target is, scattered by the fire's spread (one
## standard deviation of 1 mrad of the range each way, the battery's 30 m),
## and from there the world takes over: the shell strikes or bursts, and its
## blast does what it does. A broken column stops firing and runs home, and
## one that sees it break gets a lift and pursues it (column.gd). A
## fight goes on until RUN_SECONDS after its first break, until no gun has
## fired for QUIET_SECONDS, or for FIGHT_SECONDS.
##
## Measured: each unit's losses when it broke and at the fight's end, and
## whether it ever fought on once it had lost 40 percent. Most of a broken
## unit's losses come after it breaks: over all the broken units that lost
## any, more after their breaks than before, and in most of them, more after
## its own break than before it. Controls: a unit that breaks on its losses
## alone, deaf and blind (overwhelming fire then breaks it no sooner than an
## even fight, and breaking that late it loses most of its losses before it
## breaks), and a wave whose hope never runs out, without the 30 to 40
## percent break (it fights on past 40 percent), are both caught.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://sim/pilots/column.gd")
const Hope = preload("res://sim/pilots/hope.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const LossesOnlyHope = preload("res://tests/controls/losses_only_hope.gd")
const EndlessHope = preload("res://tests/controls/endless_hope.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_units_break_on_hope",
]

const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const HOPE_FILE: String = "res://data/ground/hope.json"
const GUNNERY_FILE: String = "res://data/ground/gunnery.json"

## Even and overwhelming fights, turn about; each control fights fewer.
const FIGHTS: int = 100
const CONTROL_FIGHTS: int = 20
## Two waves holding the ends of their roads stand this far apart, line to
## line, m.
const APART_LEAST_M: float = 1000.0
const APART_MOST_M: float = 1400.0
## Overwhelming: the two waves coming on march along roads this far to each
## side of the holder's (far enough apart that their lines don't overlap),
## their leads starting this far out, their roads ending this far short of
## it.
const COMING_OFF_M: float = 450.0
const COMING_FROM_M: float = 3000.0
const COMING_SHORT_M: float = 300.0
## The battery: its guns, their reload, s, and their spread, m, one standard
## deviation each way.
const BATTERY_GUNS: int = 6
const BATTERY_RELOAD_S: float = 8.0
const BATTERY_SPREAD_M: float = 30.0
## A tank's spread, one standard deviation each way, as a share of the range.
const SPREAD_SHARE: float = 0.001
## A holding wave's places: its main body in its line (Column.line_places)
## on open ground with HOLD_ROOM_M either side, its scouts on its flanks a
## tank's spread beyond its outermost tanks, and its convoy on the road from
## HOLD_CONVOY_M behind the line, its trucks HOLD_TRUCK_GAP_M apart. A
## marching wave keeps its march gaps (_march_back).
const HOLD_ROOM_M: float = 10000.0
const VEHICLES_FILE: String = "res://data/ground/vehicles.json"
const HOLD_CONVOY_M: float = 150.0
const HOLD_TRUCK_GAP_M: float = 30.0
## Each stands this much farther back again, half a tank's length, so its
## front row's fronts are on its road's end, as a wave that drove up to it
## stands (a driver whose vehicle stood with its middle on the end would aim
## at where it stands, and turn about).
const FRONT_SHORT_M: float = 4.0
## Every road runs back this far behind where its wave starts, m.
const ROAD_BACK_M: float = 6000.0
## A fight ends this long after its first break, once no gun has fired for
## this long, or at the last, s.
const RUN_SECONDS: int = 60
const QUIET_SECONDS: int = 15
const FIGHT_SECONDS: int = 300
## A shell is let go this far above the ground where it is to land, m,
## falling this fast, m/s.
const DROP_ABOVE_M: float = 6.0
const DROP_SPEED: float = 300.0
## Gun searches for a target this often, ticks (five times a second).
const SEARCH_TICKS: int = 24
## The gate: overwhelming fire breaks units at under this share of the losses
## an even fight does; no unit fights on once it has lost this share; and in
## more than this share of broken units most of the losses come after the
## break. And in at least this share of each kind of fight, the unit
## measured breaks.
const UNDER_SHARE: float = 0.5
const CAP: float = 0.4
const AFTER_UNITS: float = 0.5
const BREAK_FIGHTS: float = 0.9

enum Role { HOLDS, HOLDS_EVEN, COMES_ON }


## One wave in a fight: its column, its vehicles' places in the world,
## its role, and whether it ever fought on at 40 percent lost.
class _Unit:
	var column: RefCounted
	var indices: Array = []
	var role: int = 0
	var fought_on: bool = false


## A gun the script fires: a tank's (its crew finds the target) or the
## battery's (the coming waves' crews call the fire).
class _Gun:
	var unit: int = -1
	var member: int = -1
	var left: int = 0


func test_units_break_on_hope() -> Dictionary:
	var r: Dictionary = _fights(FIGHTS, Hope, Column)
	var deaf: Dictionary = _fights(CONTROL_FIGHTS, LossesOnlyHope, Column)
	var endless: Dictionary = _fights(CONTROL_FIGHTS, EndlessHope, Column)
	var passed: bool = _holds(r) and not _breaks_sooner(deaf) and not _dies_after(deaf) and endless.fought_on > 0
	return {
		"name": "Breaking on hope",
		"passed": passed,
		"detail": ("%d scripted fights (%.0f s of fighting): facing overwhelming fire, %d of %d units broke, at %.1f percent losses on average (as few as %.0f); holding an even fight, %d units broke in %d of %d fights, at %.1f percent (%.0f to %.0f): %.2f of it, under %.2f; "
				+ "%d units fought on past 40 percent lost (most lost at a break %.0f percent); of the %d broken units that lost any, %d lost more after their break than before, and %d of their %d losses came after; "
				+ "controls: breaking on losses alone, %d of %d units facing overwhelming fire broke, at %.2f of an even fight's losses, and of its %d broken units that lost any, %d lost more after than before and %d of %d losses came after; a wave whose hope never runs out, without the 30 to 40 percent break, %d units fought on past 40 percent; %s") % [
			r.fights, r.seconds, r.over_broke, r.over_units, 100.0 * r.over_share, 100.0 * r.over_least,
			r.even_broke, r.even_broke_fights, r.even_fights, 100.0 * r.even_share, 100.0 * r.even_least, 100.0 * r.even_most,
			r.ratio, UNDER_SHARE, r.fought_on, 100.0 * r.most_at_break, r.after_units, r.after_more, r.after_losses, r.losses,
			deaf.over_broke, deaf.over_units, deaf.ratio, deaf.after_units, deaf.after_more, deaf.after_losses, deaf.losses,
			endless.fought_on, "both caught" if not _breaks_sooner(deaf) and not _dies_after(deaf) and endless.fought_on > 0 else "NOT both caught"],
	}


## Whether the real hope passes the gate's every part.
static func _holds(r: Dictionary) -> bool:
	return r.over_broke >= BREAK_FIGHTS * r.over_units and r.even_broke_fights >= BREAK_FIGHTS * r.even_fights \
			and _breaks_sooner(r) and r.fought_on == 0 and _dies_after(r)


static func _breaks_sooner(r: Dictionary) -> bool:
	return r.over_broke > 0 and r.even_share > 0.0 and r.ratio < UNDER_SHARE


static func _dies_after(r: Dictionary) -> bool:
	return r.after_units > 0 and r.after_losses * 2 > r.losses and r.after_more > AFTER_UNITS * r.after_units


## Fights `count` fights, even ones on even numbers, and sums them up:
## {"fights", "seconds", "over_units": units facing overwhelming fire,
## "over_broke", "over_share": their mean share lost at the break,
## "over_least", "even_fights", "even_broke_fights": even fights with a break,
## "even_broke": units broken in them, "even_share", "even_least",
## "even_most", "ratio": over_share / even_share, "fought_on": units that
## fought on at 40 percent lost, "most_at_break": the most any unit had lost
## when it broke, "after_units": broken units that lost any, "after_more":
## those that lost more after their break than before, "losses" and
## "after_losses": their losses in all and after their breaks}.
static func _fights(count: int, hope_script: GDScript, column_script: GDScript) -> Dictionary:
	var s: Dictionary = {"fights": count, "seconds": 0.0, "over_units": 0, "over_broke": 0, "over_share": 0.0,
		"over_least": INF, "even_fights": 0, "even_broke_fights": 0, "even_broke": 0, "even_share": 0.0,
		"even_least": INF, "even_most": 0.0, "ratio": 0.0, "fought_on": 0, "most_at_break": 0.0, "after_units": 0,
		"after_more": 0, "losses": 0, "after_losses": 0}
	for n in count:
		var fight: Dictionary = _fight(n, hope_script, column_script)
		s.seconds += fight.seconds
		var even: bool = n % 2 == 0
		if even:
			s.even_fights += 1
		var any_broke: bool = false
		for unit in fight.units:
			if unit.fought_on:
				s.fought_on += 1
			if not unit.broke:
				if unit.role == Role.HOLDS and not even:
					s.over_units += 1
				continue
			var share: float = float(unit.at_break) / float(unit.strength)
			s.most_at_break = maxf(s.most_at_break, share)
			if unit.end > 0:
				s.after_units += 1
				s.losses += unit.end
				s.after_losses += unit.end - unit.at_break
				if unit.end - unit.at_break > unit.at_break:
					s.after_more += 1
			if even:
				any_broke = true
				s.even_broke += 1
				s.even_share += share
				s.even_least = minf(s.even_least, share)
				s.even_most = maxf(s.even_most, share)
			elif unit.role == Role.HOLDS:
				s.over_units += 1
				s.over_broke += 1
				s.over_share += share
				s.over_least = minf(s.over_least, share)
		if any_broke:
			s.even_broke_fights += 1
	if s.over_broke > 0:
		s.over_share /= s.over_broke
	if s.even_broke > 0:
		s.even_share /= s.even_broke
	if s.even_share > 0.0:
		s.ratio = s.over_share / s.even_share
	for key in ["over_least", "even_least"]:
		if s[key] == INF:
			s[key] = 0.0
	return s


## One scripted fight, numbered `n` (even numbers even fights). Returns
## {"seconds", "units": [{"role", "strength", "broke", "at_break": losses when
## it broke, "end": losses at the end, "fought_on"}]}.
static func _fight(n: int, hope_script: GDScript, column_script: GDScript) -> Dictionary:
	var even: bool = n % 2 == 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001 + 7919 * n
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	# Level ground 10 m above the sea (at sea level it would be sea).
	world.terrain.make_flat(10.0)
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var sight_numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var hope_numbers: Dictionary = DataFiles.load_json(HOPE_FILE)
	var units: Array = []
	var held: Array = _held_places(march)
	units.append(_unit(world, march, sight_numbers, [[0.0, ROAD_BACK_M], [0.0, 0.0]], ROAD_BACK_M, held[1], 0,
			Role.HOLDS, column_script, held[0]))
	if even:
		var apart: float = rng.randf_range(APART_LEAST_M, APART_MOST_M)
		units.append(_unit(world, march, sight_numbers, [[0.0, -apart - ROAD_BACK_M], [0.0, -apart]], ROAD_BACK_M,
				held[1], 1, Role.HOLDS_EVEN, column_script, held[0]))
	else:
		for x in [-COMING_OFF_M, COMING_OFF_M]:
			units.append(_unit(world, march, sight_numbers, [[x, -COMING_FROM_M - ROAD_BACK_M], [x, -COMING_SHORT_M]],
					ROAD_BACK_M, _march_back(march), 1, Role.COMES_ON, column_script))
	for u in units.size():
		units[u].column.give_hope(hope_numbers, 4 * n + u + 1, hope_script)
		units[u].column.holds = true
	var shell: int = world.shell_type_index("tank_shell")
	var reload: int = roundi(float(DataFiles.load_json(GUNNERY_FILE).tank.reload_s) * 120.0)
	var battery_reload: int = roundi(BATTERY_RELOAD_S * 120.0)
	var guns: Array = []
	for u in units.size():
		var column: RefCounted = units[u].column
		for i in column.vehicles.size():
			if column.vehicles[i].fires_shells:
				var gun := _Gun.new()
				gun.unit = u
				gun.member = i
				gun.left = rng.randi_range(0, reload - 1)
				guns.append(gun)
	var battery: Array = []
	if not even:
		for g in BATTERY_GUNS:
			var gun := _Gun.new()
			gun.member = g
			gun.left = rng.randi_range(0, battery_reload - 1)
			battery.append(gun)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var first_break: int = -1
	var last_shot: int = 0
	var tick: int = 0
	# Crews that bail out join their waves as the bases' do, and go where
	# their waves lead them.
	var columns: Array = []
	var squad_at: Array = []
	for unit in units:
		columns.append(unit.column)
		squad_at.append([])
	var squads_seen: int = 0
	var squad_drives: Array = []
	while tick < FIGHT_SECONDS * 120:
		squads_seen = BaseCommand.take_crews(world, columns, squad_at, squads_seen)
		for unit in units:
			unit.column.look(world)
		for unit in units:
			if unit.column.broken:
				if first_break < 0:
					first_break = tick
			elif unit.column.hope.share_lost() >= CAP - 1e-9:
				unit.fought_on = true
		if _fire(world, units, guns, battery, shell, reload, battery_reload, rng, tick):
			last_shot = tick
		for unit in units:
			var out: Array = unit.column.control()
			for i in out.size():
				drives[unit.indices[i]] = out[i]
		squad_drives.resize(world.squads.size())
		for u in units.size():
			for k in squad_at[u].size():
				squad_drives[squad_at[u][k]] = columns[u].squad_drives[k]
		world.step([], drives, squad_drives)
		tick += 1
		if first_break >= 0 and tick - first_break >= RUN_SECONDS * 120:
			break
		if tick - last_shot >= QUIET_SECONDS * 120:
			break
	var out_units: Array = []
	for unit in units:
		var hope: RefCounted = unit.column.hope
		var end: int = 0
		for vehicle in unit.column.vehicles:
			if vehicle.wrecked:
				end += 1
		out_units.append({"role": unit.role, "strength": hope.strength, "broke": hope.broken,
			"at_break": hope.lost_at_break, "end": end, "fought_on": unit.fought_on})
	return {"seconds": tick / 120.0, "units": out_units}


## A holding wave's places, in marching order: [how far right of its road
## each vehicle stands (left if less than zero), how far back of the end of
## its road], its main body in its line, its scouts on its flanks and its
## convoy on the road behind.
static func _held_places(march: Dictionary) -> Array:
	var places: Array = Column.line_places(march.wave, march, HOLD_ROOM_M, HOLD_ROOM_M)
	var widest: float = 0.0
	for place in places:
		if place != null:
			widest = maxf(widest, absf(place[0]))
	var lanes: Array = []
	var backs: Array = []
	var trucks: int = 0
	var scouts: int = 0
	for i in march.wave.size():
		if places[i] != null:
			lanes.append(places[i][0])
			backs.append(places[i][1] + FRONT_SHORT_M)
		elif Column.ROLES[march.wave[i]] == Column.Role.SCOUT:
			lanes.append((widest + float(march.spread_m)) * (1.0 if scouts % 2 == 0 else -1.0))
			backs.append(FRONT_SHORT_M)
			scouts += 1
		else:
			lanes.append(0.0)
			backs.append(HOLD_CONVOY_M + HOLD_TRUCK_GAP_M * trucks + FRONT_SHORT_M)
			trucks += 1
	return [lanes, backs]


## A marching wave's places, m back from its lead, in marching order: the
## gaps its column keeps on the march (column.gd, columns.json) between its
## vehicles' ends.
static func _march_back(march: Dictionary) -> Array:
	var sizes: Dictionary = DataFiles.load_json(VEHICLES_FILE)
	var column: RefCounted = Column.new()
	column.numbers = march
	var out: Array = [0.0]
	for i in range(1, march.wave.size()):
		var front: String = march.wave[i - 1]
		var behind: String = march.wave[i]
		out.append(float(out[i - 1]) + 0.5 * float(sizes[front].size_m[2])
				+ column._gap(Column.ROLES[front], Column.ROLES[behind]) + 0.5 * float(sizes[behind].size_m[2]))
	return out


## A wave on a straight road from points[0] to points[1], on a side, its
## lead `lead_at` m along it and the rest `back` m behind it in marching
## order, formed into a column (from a script) with its crews' sights. Given
## each one's place to the right of the road (`lanes`, left if less than
## zero), it stands there set up for its fight (Column.set_up_in_place), as
## a wave that has stood there a while: its cover settled.
static func _unit(world: RefCounted, march: Dictionary, sight_numbers: Dictionary, points: Array, lead_at: float,
		back: Array, side: int, role: int, column_script: GDScript, lanes: Array = []) -> _Unit:
	var start := Vector2(float(points[0][0]), float(points[0][1]))
	var end := Vector2(float(points[1][0]), float(points[1][1]))
	var way: Vector2 = (end - start).normalized()
	var heading: float = atan2(way.x, -way.y)
	var right := Vector2(cos(heading), sin(heading))
	var lead: Vector2 = start + way * minf(lead_at, start.distance_to(end))
	var unit := _Unit.new()
	unit.role = role
	var members: Array = []
	for i in march.wave.size():
		var at: Vector2 = lead - way * float(back[i])
		if not lanes.is_empty():
			at += right * float(lanes[i])
		var k: int = world.add_vehicle(march.wave[i], at.x, at.y, heading, side)
		unit.indices.append(k)
		members.append(world.vehicles[k])
	unit.column = column_script.new()
	unit.column.form(members, points, march, sight_numbers, side)
	if not lanes.is_empty():
		unit.column.set_up_in_place()
		# Set up there a while: its tanks, anti-air vehicles and scouts have
		# settled hull-down (vehicle.gd), and leave their cover as they move.
		for i in members.size():
			var kind: int = unit.column.roles[i]
			if kind == Column.Role.TANK or kind == Column.Role.ANTI_AIR or kind == Column.Role.SCOUT:
				members[i].covered = float(members[i].cover_numbers.hull_down_share)
	return unit


## Fires every gun that is loaded and has a target. Returns whether any fired.
static func _fire(world: RefCounted, units: Array, guns: Array, battery: Array, shell: int, reload: int,
		battery_reload: int, rng: RandomNumberGenerator, tick: int) -> bool:
	var fired: bool = false
	for gun in guns:
		var unit: _Unit = units[gun.unit]
		var tank: RefCounted = unit.column.vehicles[gun.member]
		if tank.wrecked or not unit.column.fighting():
			continue
		if gun.left > 0:
			gun.left -= 1
			continue
		if (tick + gun.member) % SEARCH_TICKS != 0:
			continue
		var target: int = _nearest(world, unit.column.sights[gun.member], tank)
		if target >= 0:
			var range_m: float = tank.position.distance_to(world.vehicles[target].position)
			_land(world, rng, world.vehicles[target], SPREAD_SHARE * range_m, shell,
					SimWorld.vehicle_launcher(unit.indices[gun.member]))
			gun.left = reload
			fired = true
	var called: Array = []
	var looked: bool = false
	for gun in battery:
		if gun.left > 0:
			gun.left -= 1
			continue
		if (tick + gun.member) % SEARCH_TICKS != 0:
			continue
		if not looked:
			called = _called(world, units)
			looked = true
		if called.is_empty():
			continue
		_land(world, rng, world.vehicles[called[rng.randi_range(0, called.size() - 1)]], BATTERY_SPREAD_M, shell, -1)
		gun.left = battery_reload
		fired = true
	return fired


## The nearest live enemy vehicle a tank's crew has spotted and has in
## sight, within its gun's reach: its index in the world, or -1.
static func _nearest(world: RefCounted, sight: RefCounted, tank: RefCounted) -> int:
	var best: int = -1
	var best_d: float = float(tank.gun.reach_m)
	for key in sight.contacts:
		var contact: Dictionary = sight.contacts[key]
		if contact.kind != "vehicle" or not contact.in_sight or not contact.get("spotted", false) \
				or contact.get("wrecked", false):
			continue
		var k: int = String(key).substr(8).to_int()
		var target: RefCounted = world.vehicles[k]
		if target.wrecked:
			continue
		var d: float = tank.position.distance_to(target.position)
		if d <= best_d:
			best = k
			best_d = d
	return best


## The live enemy vehicles the coming waves' living crews, still
## fighting, have spotted and have in sight: for the battery.
static func _called(world: RefCounted, units: Array) -> Array:
	var called: Dictionary = {}
	for unit in units:
		if unit.role != Role.COMES_ON or not unit.column.fighting():
			continue
		for i in unit.column.vehicles.size():
			if unit.column.vehicles[i].wrecked:
				continue
			var contacts: Dictionary = unit.column.sights[i].contacts
			for key in contacts:
				var contact: Dictionary = contacts[key]
				if contact.kind == "vehicle" and contact.in_sight and contact.get("spotted", false):
					var k: int = String(key).substr(8).to_int()
					if not world.vehicles[k].wrecked:
						called[k] = true
	var out: Array = called.keys()
	out.sort()
	return out


## Lands a shell where a target is, scattered by a spread, m, one standard
## deviation each way, from a launcher: it is let go just above the ground
## there, falling.
static func _land(world: RefCounted, rng: RandomNumberGenerator, target: RefCounted, spread: float, shell: int,
		launcher: int) -> void:
	var at: Vector3 = target.centre()
	var x: float = at.x + rng.randfn(0.0, spread)
	var z: float = at.z + rng.randfn(0.0, spread)
	world.drop_bomb(shell, launcher, Vector3(x, world.terrain.height_at(x, z) + DROP_ABOVE_M, z),
			Vector3(0.0, -DROP_SPEED, 0.0))
