## Prototype missions, Front Line's waves (sim/pilots/base_command.gd and the
## column's fight in sim/pilots/column.gd; the True Star's Front Line): each
## base sends its troops out in waves, wave after wave, and each
## side's troops get better as the war goes. Waves that meet set up and fight
## it out with their gunners, and things finish: a wave that sees the other
## side break gets a lift and pursues it, and then drives into the gap if
## it's fresh, or digs in on the ground it took if it's spent.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const LevellessCommand = preload("res://tests/controls/levelless_command.gd")
const EndlessFightColumn = preload("res://tests/controls/endless_fight_column.gd")
const AlwaysSpentColumn = preload("res://tests/controls/always_spent_column.gd")
const Hope = preload("res://sim/pilots/hope.gd")
const HopeTest = preload("res://tests/front_line_hope_test.gd")
const RunnerBlindHope = preload("res://tests/controls/runner_blind_hope.gd")
const UnpursuingColumn = preload("res://tests/controls/unpursuing_column.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_bases_send_waves",
	"test_waves_fight_it_out",
	"test_winners_pursue",
]

const WAVES_FILE: String = "res://data/ground/waves.json"
const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const HOPE_FILE: String = "res://data/ground/hope.json"

## The schedule is watched this long into the war, minutes.
const WAR_MINUTES: int = 31
## A wave's vehicles must stand within this of their road's centre line
## (its half width), m, facing along it within this, degrees, and its lead
## where it should be within this, m.
const ON_ROAD_M: float = 5.0
const FACING_DEG: float = 5.0
const LEAD_M: float = 1.0

## The meetings: two waves marching at each other on a level road,
## their leads 4.5 to 6 km apart, the second's road up to 200 m to one side.
## Even ones on even numbers; in the rest the second is a remnant of a
## scout car, a tank and a supply truck. Each runs until its winner has dug
## in or driven on and been watched a while, or the limit.
const MEETINGS: int = 8
const CONTROL_MEETINGS: int = 4
const GAP_LEAST_M: float = 4500.0
const GAP_MOST_M: float = 6000.0
const OFF_MOST_M: float = 200.0
const ROAD_M: float = 15000.0
const REMNANT: Array[String] = ["scout_car", "tank", "supply_truck"]
const LIMIT_S: int = 720
const WATCH_S: int = 30
## Driving on, the winner's lead must have gone at least this far along its
## road in the watch, m.
const DRIVE_ON_M: float = 50.0
## The pursuit: two waves set up this far apart, line to line, m; the first's
## hope set this low; the other broken this long in, s, and the first watched
## this long after. Pursuing, its foremost vehicle must have gone at least
## PURSUE_LEAST_M on in the watch, and every living tank of it moved faster
## than CHASING_M_S at once.
const PURSUE_APART_M: float = 1200.0
const PURSUE_HOPE: float = 0.1
const BREAK_S: int = 20
const PURSUE_WATCH_S: int = 60
const PURSUE_LEAST_M: float = 450.0
const CHASING_M_S: float = 8.0


## Bases send waves: both bases' commands on the Front Line map, the war
## watched 31 minutes, the clock alone moving. With nothing lost, each sent a
## wave down each of its roads at 0 and 10 minutes and held back the
## next two, having its two on each road. With each road's first wave
## knocked out at 15 minutes and its second at 25, it sent at 0, 10, 20 and
## 30 minutes. Every wave came from its base's own end of its road, in
## marching order, bunched at the road's start and facing along it, on its
## side; the first two waves came as rookies, the third as veterans and the
## fourth as aces, each crew spotting and seeing as its level says, every gun
## manned and every wave with its hope. Every wave brought its platoon, each
## squad of the kind the march gives it riding the vehicle it gives it, its
## men spotting and seeing as their level says, every anti-tank weapon manned
## (a wave knocked out loses its squads too). Control: a base whose troops
## never get better is caught.
func test_bases_send_waves() -> Dictionary:
	var held: Dictionary = _send(BaseCommand, false)
	var r: Dictionary = _send(BaseCommand, true)
	var flat: Dictionary = _send(LevellessCommand, true)
	var most: int = int(DataFiles.load_json(WAVES_FILE).most_on_road)
	return {
		"name": "Bases send waves",
		"passed": held.ok and held.per_road == [most, most, most, most] and r.ok and r.per_road == [4, 4, 4, 4]
				and not flat.ok and flat.wrong_levels > 0,
		"detail": "with nothing lost, each base sent %s waves down each road (at most %d on a road), %d out of place; with roads cleared by knockouts, %s, %d waves in %d minutes, %d out of place (worst lead %.2f m from its spot, a vehicle %.2f m off its road's centre and %.2f° off its way), %d in the wrong order or side, %d unmanned or without hope, %d squads not riding as the march gives them, levels by wave %s, %d with the wrong level, %d crews or squads spotting or seeing other than their level says; control: a base whose troops never get better sent %d with the wrong level, caught" % [
			held.per_road, most, held.misplaced, r.per_road, r.waves, WAR_MINUTES, r.misplaced, r.worst_lead,
			r.worst_off, r.worst_facing, r.misordered, r.unmanned, r.unplatooned, r.levels, r.wrong_levels,
			r.wrong_crews, flat.wrong_levels],
	}


## Runs both bases' commands (from a script) through the war's first minutes,
## the clock alone moving, knocking out each road's first wave at 15
## minutes and its second at 25 if `knockouts`, and checks what they sent:
## per_road, the waves down each road, base by base.
static func _send(script: GDScript, knockouts: bool) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	var waves: Dictionary = DataFiles.load_json(WAVES_FILE)
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var sights: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var hope: Dictionary = DataFiles.load_json(HOPE_FILE)
	var bases: Array = []
	for name in ["airbase", "carrier"]:
		bases.append(script.new().configure(name, waves, map, march, sights, hope))
	for tick in WAR_MINUTES * 60 * 120:
		world.tick = tick
		if knockouts and (tick == 15 * 60 * 120 or tick == 25 * 60 * 120):
			var nth: int = 0 if tick == 15 * 60 * 120 else 1
			for base in bases:
				for road in base.routes.size():
					var seen: int = 0
					for c in base.columns.size():
						if base.route_of[c] != road:
							continue
						if seen == nth:
							for vehicle in base.columns[c].vehicles:
								vehicle.take_hit(1.0e9)
							for squad in base.columns[c].squads:
								squad.lose(float(squad.men))
						seen += 1
		for base in bases:
			base.update(world)
	var every: int = roundi(float(waves.every_s) * 120.0)
	var due: Array = []
	var t: int = roundi(float(waves.first_s) * 120.0)
	while t < WAR_MINUTES * 60 * 120:
		due.append(t)
		t += every
	var r: Dictionary = {"waves": 0, "per_road": [], "misplaced": 0, "worst_lead": 0.0, "worst_off": 0.0,
		"worst_facing": 0.0, "misordered": 0, "unmanned": 0, "levels": [], "wrong_levels": 0, "wrong_crews": 0,
		"unplatooned": 0}
	var b: int = 0
	for name in ["airbase", "carrier"]:
		var base: RefCounted = bases[b]
		var orders: Dictionary = waves.bases[name]
		var routes: int = orders.routes.size()
		var nth_on_road: Array = []
		nth_on_road.resize(routes)
		nth_on_road.fill(0)
		var levels: Array = []
		for c in base.columns.size():
			r.waves += 1
			var column: RefCounted = base.columns[c]
			var road: int = base.route_of[c]
			var wave: int = nth_on_road[road]
			nth_on_road[road] += 1
			var route: Dictionary = orders.routes[road]
			var want_level: int = mini(due[mini(wave, due.size() - 1)] / roundi(float(waves.level_s) * 120.0), waves.levels.size() - 1)
			if road == 0:
				levels.append(base.level_of[c])
			if base.level_of[c] != want_level:
				r.wrong_levels += 1
			var points: Array = map.roads[route.road].points.duplicate()
			if route.from == "end":
				points.reverse()
			var line := RoadDriver.new()
			line.follow(points, column.vehicles[0])
			var lead_at: Vector2 = line.point_at(float(waves.bunched_m) * (column.vehicles.size() - 1))
			var lead: RefCounted = column.vehicles[0]
			var lead_off: float = Vector2(lead.ground_x, lead.ground_z).distance_to(lead_at)
			r.worst_lead = maxf(r.worst_lead, lead_off)
			var misplaced: bool = lead_off > LEAD_M
			var ordered: bool = true
			for i in column.vehicles.size():
				var vehicle: RefCounted = column.vehicles[i]
				var here := Vector2(vehicle.ground_x, vehicle.ground_z)
				var along: float = line._project(here, 0, line.route.size() - 1)
				var off: float = here.distance_to(line.point_at(along))
				var facing: float = rad_to_deg(absf(wrapf(vehicle.heading - line.heading_at(along), -PI, PI)))
				r.worst_off = maxf(r.worst_off, off)
				r.worst_facing = maxf(r.worst_facing, facing)
				if off > ON_ROAD_M or facing > FACING_DEG:
					misplaced = true
				if vehicle.id != march.wave[i] or world.vehicle_sides[base.indices[c][i]] != int(orders.side):
					ordered = false
				var crew: Dictionary = waves.levels[base.level_of[c]]
				var sight: RefCounted = column.sights[i]
				if not is_equal_approx(sight.reaction, float(crew.reaction_s)) \
						or not is_equal_approx(sight.optics, float(sights.optics.get(vehicle.id, 1.0)) * float(crew.optics)):
					r.wrong_crews += 1
				if (column.gunners[i] != null) != vehicle.has_gun:
					r.unmanned += 1
			if column.hope == null:
				r.unmanned += 1
			# Its platoon, riding as the march gives it.
			var platoon: Array = march.get("platoon", [])
			if column.squads.size() != platoon.size():
				r.unplatooned += 1
			for k in mini(column.squads.size(), platoon.size()):
				var squad: RefCounted = column.squads[k]
				var rides: RefCounted = column.vehicles[int(platoon[k].rides)]
				if squad.id != String(platoon[k].kind) or squad.riding < 0 or world.vehicles[squad.riding] != rides \
						or world.squad_sides[base.squad_indices[c][k]] != int(orders.side):
					r.unplatooned += 1
				var crew: Dictionary = waves.levels[base.level_of[c]]
				var eyes: RefCounted = column.squad_sights[k]
				if not is_equal_approx(eyes.reaction, float(crew.reaction_s)) \
						or not is_equal_approx(eyes.optics, float(sights.optics.get(squad.id, 1.0)) * float(crew.optics)):
					r.wrong_crews += 1
				if (column.squad_gunners[k] != null) != squad.has_gun:
					r.unmanned += 1
			if misplaced:
				r.misplaced += 1
			if not ordered:
				r.misordered += 1
		r.levels.append(levels)
		r.per_road.append_array(nth_on_road)
		b += 1
	r["ok"] = r.misplaced == 0 and r.misordered == 0 and r.unmanned == 0 and r.wrong_levels == 0 and r.wrong_crews == 0 \
			and r.unplatooned == 0
	return r


## Waves fight it out: in 8 meetings of two waves marching at each other
## on a level road, both with their gunners, their crews that bail out
## joining them as the bases' do, every meeting finished: one side
## pulled back, broke or was wiped out, inside 12 minutes. Then the winner, once none of
## its crews had had the enemy close for its 30 s, dug in where it stood if
## it was spent (lost a fifth or more, or its hope down to half) and drove on
## into the gap along its road if not, both happening. Controls: a wave whose
## fight is never over (it neither digs in nor drives on) and one that always
## counts itself spent (a fresh winner digs in) are caught.
func test_waves_fight_it_out() -> Dictionary:
	var r: Dictionary = _meetings(MEETINGS, Column)
	var endless: Dictionary = _meetings(CONTROL_MEETINGS, EndlessFightColumn)
	var spent: Dictionary = _meetings(CONTROL_MEETINGS, AlwaysSpentColumn)
	var ok: bool = r.finished == r.count and r.wrong == 0 and r.dug_in > 0 and r.drove_on > 0
	return {
		"name": "Waves fight it out",
		"passed": ok and endless.wrong > 0 and spent.wrong > 0,
		"detail": "%d meetings: %d finished, the loser broken or gone %.0f to %.0f s in; %d winners spent dug in, %d fresh ones drove on into the gap (at least %.0f m in %d s), %d did the wrong thing or nothing; the side whose scouts saw the other first was set up first in %d of %d where one did, and won %d of them; controls: a wave whose fight is never over did the wrong thing %d times, one always spent %d times, both caught" % [
			r.count, r.finished, r.first_finish, r.last_finish, r.dug_in, r.drove_on, r.least_drive, WATCH_S, r.wrong,
			r.first_set, r.first_seen, r.first_won, endless.wrong, spent.wrong],
	}


static func _meetings(count: int, script: GDScript) -> Dictionary:
	var r: Dictionary = {"count": count, "finished": 0, "first_finish": INF, "last_finish": 0.0, "dug_in": 0,
		"drove_on": 0, "least_drive": INF, "wrong": 0, "first_seen": 0, "first_set": 0, "first_won": 0}
	for n in count:
		var m: Dictionary = _meeting(n, script)
		if m.finish_s >= 0.0:
			r.finished += 1
			r.first_finish = minf(r.first_finish, m.finish_s)
			r.last_finish = maxf(r.last_finish, m.finish_s)
		if m.winner >= 0:
			if m.spent and m.outcome == "dug in":
				r.dug_in += 1
			elif not m.spent and m.outcome == "drove on" and m.moved >= DRIVE_ON_M:
				r.drove_on += 1
				r.least_drive = minf(r.least_drive, m.moved)
			else:
				r.wrong += 1
		if m.first_seer >= 0:
			r.first_seen += 1
			if m.first_setter == m.first_seer:
				r.first_set += 1
			if m.winner == m.first_seer:
				r.first_won += 1
	for key in ["first_finish", "least_drive"]:
		if r[key] == INF:
			r[key] = 0.0
	return r


## One meeting, numbered n: returns {"finish_s": when one side broke or was
## gone, or -1, "winner": its side, or -1, "spent": whether the winner was
## spent by the rule when it decided, "outcome": "dug in", "drove on" or
## "none", "moved": how far its lead went along its road in the watch after
## driving on, "first_seer" and "first_setter": the side whose crews first
## had contact and first set up, or -1 if both on the same tick}.
static func _meeting(n: int, script: GDScript) -> Dictionary:
	var lopsided: bool = n % 2 == 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 4241 + 7919 * n
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	# Level ground 10 m above the sea (at sea level it would be sea).
	world.terrain.make_flat(10.0)
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var sight_numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var hope_numbers: Dictionary = DataFiles.load_json(HOPE_FILE)
	var gap: float = rng.randf_range(GAP_LEAST_M, GAP_MOST_M)
	var off: float = rng.randf_range(-OFF_MOST_M, OFF_MOST_M)
	var columns: Array = []
	var indices: Array = []
	for side in 2:
		var x: float = 0.0 if side == 0 else off
		var way: float = -1.0 if side == 0 else 1.0
		var points: Array = [[x, -way * ROAD_M], [x, way * ROAD_M]]
		var kinds: Array = march.wave if side == 0 or not lopsided else REMNANT
		var members: Array = []
		var places: Array = []
		for i in kinds.size():
			var z: float = -way * (gap * 0.5 + 25.0 * i)
			var k: int = world.add_vehicle(kinds[i], x, z, 0.0 if side == 0 else PI, side)
			places.append(k)
			members.append(world.vehicles[k])
		var column: RefCounted = script.new()
		column.form(members, points, march, sight_numbers, side)
		column.give_hope(hope_numbers, 31 * n + side + 1)
		column.man_guns(world.bomb_types, world.gun_types, 1009 * n + 101 * side)
		columns.append(column)
		indices.append(places)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var m: Dictionary = {"finish_s": -1.0, "winner": -1, "spent": false, "outcome": "none", "moved": 0.0,
		"first_seer": -1, "first_setter": -1}
	var seen_at: Array = [-1, -1]
	var set_at: Array = [-1, -1]
	var decided: int = -1
	var from_along: float = 0.0
	var tick: int = 0
	# Crews that bail out join their waves as the bases' do, and go where
	# their waves lead them.
	var squad_at: Array = [[], []]
	var squads_seen: int = 0
	var squad_drives: Array = []
	while tick < LIMIT_S * 120:
		squads_seen = BaseCommand.take_crews(world, columns, squad_at, squads_seen)
		for column in columns:
			column.look(world)
		var was_contact: Array = [columns[0].contact, columns[1].contact]
		var was_dug: Array = [columns[0].dug_in, columns[1].dug_in]
		for c in 2:
			var out: Array = columns[c].control()
			for i in out.size():
				drives[indices[c][i]] = out[i]
		for c in 2:
			if seen_at[c] < 0 and columns[c].contact < INF:
				seen_at[c] = tick
			if set_at[c] < 0 and columns[c].bounding:
				set_at[c] = tick
		if m.finish_s < 0.0:
			for c in 2:
				if columns[c].broken or columns[c].pulling_back or _alive(columns[c]) == 0:
					m.finish_s = tick / 120.0
					var other: int = 1 - c
					if not columns[other].broken and not columns[other].pulling_back and _alive(columns[other]) > 0:
						m.winner = other
					break
		elif m.winner >= 0 and decided < 0:
			var w: RefCounted = columns[m.winner]
			var dug: bool = w.dug_in and not was_dug[m.winner]
			var drove: bool = was_contact[m.winner] < INF and w.contact == INF and not w.dug_in and not w.broken \
					and not w.pulling_back
			if dug or drove:
				m.spent = _spent(w)
				m.outcome = "dug in" if dug else "drove on"
				decided = tick
				from_along = _lead_along(w)
			elif w.broken or w.pulling_back:
				m.outcome = "none"
				decided = tick
		squad_drives.resize(world.squads.size())
		for c in 2:
			for k in squad_at[c].size():
				squad_drives[squad_at[c][k]] = columns[c].squad_drives[k]
		world.step([], drives, squad_drives)
		tick += 1
		if decided >= 0 and tick - decided >= WATCH_S * 120:
			break
	if m.outcome == "drove on":
		m.moved = _lead_along(columns[m.winner]) - from_along
	if seen_at[0] >= 0 and seen_at[1] >= 0 and seen_at[0] != seen_at[1]:
		m.first_seer = 0 if seen_at[0] < seen_at[1] else 1
	elif seen_at[0] >= 0 and seen_at[1] < 0:
		m.first_seer = 0
	elif seen_at[1] >= 0 and seen_at[0] < 0:
		m.first_seer = 1
	if set_at[0] >= 0 and (set_at[1] < 0 or set_at[0] < set_at[1]):
		m.first_setter = 0
	elif set_at[1] >= 0 and (set_at[0] < 0 or set_at[1] < set_at[0]):
		m.first_setter = 1
	return m


static func _alive(column: RefCounted) -> int:
	var alive: int = 0
	for vehicle in column.vehicles:
		if not vehicle.wrecked:
			alive += 1
	return alive


## Spent by the rule, worked out here from what it has lost and its hope.
static func _spent(column: RefCounted) -> bool:
	var lost: int = column.vehicles.size() - _alive(column)
	return float(lost) >= float(column.numbers.spent_share) * column.vehicles.size() \
			or (column.hope != null and column.hope.hope <= float(column.numbers.spent_hope))


## How far along its road its foremost living vehicle on the road is, m.
static func _lead_along(column: RefCounted) -> float:
	var best: float = -INF
	for i in column.vehicles.size():
		if not column.vehicles[i].wrecked and not column.drivers[i].pulled_off:
			best = maxf(best, column.drivers[i].along)
	return best


## Winners pursue (Kish, December 2026): two waves set up in their lines on
## level ground 1.2 km apart, the first's hope down to 0.1 and its road
## running on past the other's. 20 s in, the other breaks and runs. The
## first's hope rises by rout_rise for each enemy vehicle its crews saw
## running from it, and it pursues: within a minute of the break its whole
## line chases at once, every living tank of it faster than 8 m/s together,
## and its foremost vehicle at least 450 m on from where it stood. Controls: a
## hope blind to the other side breaking, and a wave that never pursues, are
## both caught.
func test_winners_pursue() -> Dictionary:
	var r: Dictionary = _pursuit(Hope, Column)
	var blind: Dictionary = _pursuit(RunnerBlindHope, Column)
	var stays: Dictionary = _pursuit(Hope, UnpursuingColumn)
	var lifted := func(p: Dictionary) -> bool:
		return p.runners >= 10 and absf(p.hope_after - p.hope_before - p.rise * p.runners) < 1e-9
	var chased := func(p: Dictionary) -> bool:
		return p.chased >= PURSUE_LEAST_M and p.all_chasing > 0
	return {
		"name": "Winners pursue",
		"passed": lifted.call(r) and chased.call(r) and not lifted.call(blind) and not chased.call(stays),
		"detail": "two waves set up 1.2 km apart, the second broken 20 s in: the first's crews saw %d of its vehicles running, and its hope rose from %.2f to %.2f (%.2f each); in %d s it chased %.0f m, every living tank of it faster than %.0f m/s at once for %.1f s; controls: a hope blind to the other side breaking stayed at %.2f, and a wave that never pursues went %.0f m bounding, never all moving at once, both caught" % [
			r.runners, r.hope_before, r.hope_after, r.rise, PURSUE_WATCH_S, r.chased, CHASING_M_S, r.all_chasing / 120.0,
			blind.hope_after, stays.chased],
	}


## One pursuit, from a hope script and a column script for the first wave.
## Returns {"hope_before", "hope_after", "rise": rout_rise, "runners": enemy
## vehicles its crews saw running, "chased": how far its foremost vehicle went
## on from the break, m, "all_chasing": ticks every living tank of it moved
## faster than CHASING_M_S}.
static func _pursuit(hope_script: GDScript, column_script: GDScript) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(10.0)
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var sight_numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var hope_numbers: Dictionary = DataFiles.load_json(HOPE_FILE)
	var held: Array = HopeTest._held_places(march)
	var back: float = HopeTest.ROAD_BACK_M
	var first: RefCounted = HopeTest._unit(world, march, sight_numbers, [[0.0, back], [0.0, -ROAD_M]], back, held[1], 0,
			0, column_script, held[0])
	var other: RefCounted = HopeTest._unit(world, march, sight_numbers,
			[[0.0, -PURSUE_APART_M - back], [0.0, -PURSUE_APART_M]], back, held[1], 1, 0, Column, held[0])
	first.column.give_hope(hope_numbers, 1, hope_script)
	first.column.hope.hope = PURSUE_HOPE
	other.column.give_hope(hope_numbers, 2)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var out: Dictionary = {"hope_before": 0.0, "hope_after": 0.0, "rise": float(hope_numbers.rout_rise), "runners": 0,
		"chased": 0.0, "all_chasing": 0}
	var from: float = 0.0
	for tick in (BREAK_S + PURSUE_WATCH_S) * 120:
		for unit in [first, other]:
			unit.column.look(world)
		if tick == BREAK_S * 120:
			other.column._run_home()
			out.hope_before = first.column.hope.hope
			from = first.column._foremost_in_line()
		for unit in [first, other]:
			var controls: Array = unit.column.control()
			for i in controls.size():
				drives[unit.indices[i]] = controls[i]
		world.step([], drives)
		if tick > BREAK_S * 120:
			var all: bool = true
			for i in first.column.vehicles.size():
				var vehicle: RefCounted = first.column.vehicles[i]
				if first.column.roles[i] == Column.Role.TANK and not vehicle.wrecked and vehicle.speed <= CHASING_M_S:
					all = false
			if all:
				out.all_chasing += 1
	out.hope_after = first.column.hope.hope
	out.runners = first.column.hope._seen_running.size()
	out.chased = first.column._foremost_in_line() - from
	return out
