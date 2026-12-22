## Scratch (Operation Poseidon's wip/): the Pulling back pays gate's fights,
## to try before the gate is written. Two kinds, turn about:
## - attack: a wave attacks down a road over a low ridge FAR out (drawn per
##   fight) into a wave set up hull-down on the forward slope of another
##   (its crest CREST_Z behind it); the attacking wave is the one measured.
## - hold: a wave set up hull-down on open ground, the crest of a low ridge
##   CREST behind it (drawn per fight) and its road home over it, faces two or
##   three waves coming on from COMING_FROM_M out; it is the one measured.
## Either way, the measured wave's base sends its next wave down its road the
## moment it gives way (pulls back or breaks), and another once all it has
## left is home.
## Each fight runs with the measured wave deciding for itself, then, if it
## pulled back, told to hold (holding until it breaks). Prints when it pulled
## back or broke, where it fell back to, when and how it joined its side's
## next wave and what that cost, what it kept (pulling back: once out of the
## fight, at its spot dug in, home, or joined with its next wave, whichever
## first; held: KEEP_S after it broke, or at the end), and whether either
## side pulled back from a fight it was winning.
## Run: godot --headless --path . --script res://wip/gate_probe.gd -- [fights] [first]
## Env: ONLY=attack|hold runs one kind; TIMELINE=1 prints the measured wave
## every 4 s.
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const HopeTest = preload("res://tests/front_line_hope_test.gd")
const SimConstants = preload("res://sim/sim_constants.gd")

const GROUND_M: float = 10.0
const RIDGE_M: float = 25.0
const SLOPE_M: float = 400.0
## attack: the defender's crest behind its line; the attacker's far ridge
## between these, out in front; the attacking wave starts on the march, its
## lead this far behind that crest and the rest of it strung out behind on
## its road, which starts this far behind the crest.
const CREST_Z: float = 150.0
const FAR_LEAST_M: float = 3600.0
const FAR_MOST_M: float = 4800.0
const BEHIND_FAR_M: float = 200.0
const ATTACK_BACK_M: float = 2200.0
## hold: the crest behind the measured wave's line between these; the waves
## coming on start this far out, on roads this far to each side.
const CREST_LEAST_M: float = 150.0
const CREST_MOST_M: float = 1200.0
const COMING_FROM_M: float = 3000.0
const COMING_OFF_LEAST_M: float = 350.0
const COMING_OFF_MOST_M: float = 550.0
## Both: the measured wave's road runs this far back to its base.
const ROAD_BACK_M: float = 1500.0
## A fight runs at most this long; once its measured wave has joined its next
## wave, this much longer.
const MOST_S: float = 480.0
const AFTER_JOIN_S: float = 5.0
const KEEP_S: float = 90.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var fights: int = int(args[0]) if args.size() > 0 else 1
	var first: int = int(args[1]) if args.size() > 1 else 0
	for n in range(first, first + fights):
		var kind: String = "attack" if n % 2 == 0 else "hold"
		if OS.get_environment("ONLY") != "" and OS.get_environment("ONLY") != kind:
			continue
		var t0: int = Time.get_ticks_msec()
		var decides: Dictionary = fight(n, false)
		print("fight %d %s decides (%.0f s real): %s" % [n, kind, (Time.get_ticks_msec() - t0) / 1000.0, JSON.stringify(decides)])
		if decides.pulled_s < 0 or OS.get_environment("DECIDES_ONLY") != "":
			continue
		t0 = Time.get_ticks_msec()
		var held: Dictionary = fight(n, true)
		print("fight %d %s told to hold (%.0f s real): %s" % [n, kind, (Time.get_ticks_msec() - t0) / 1000.0, JSON.stringify(held)])
	quit()


## Fight n, its measured wave told to hold or not.
static func fight(n: int, holds: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6007 + 7919 * n
	var attack: bool = n % 2 == 0
	var far: float = rng.randf_range(FAR_LEAST_M, FAR_MOST_M)
	var crest: float = CREST_Z if attack else rng.randf_range(CREST_LEAST_M, CREST_MOST_M)
	var coming: int = 2 + (n / 2) % 2
	var off: float = rng.randf_range(COMING_OFF_LEAST_M, COMING_OFF_MOST_M)
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	_make_ground(world.terrain, crest, -far if attack else INF)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sight_numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope_numbers: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/waves.json").duplicate(true)
	numbers.every_s = 1.0e9
	var back: float = float(numbers.bunched_m) * (march.wave.size() - 1)
	var map := {"roads": {"home": {"points": [[0.0, ROAD_BACK_M], [0.0, 0.0]]}}}
	if attack:
		numbers.bases = {
			"holder": {"side": 0, "tickets": 400, "routes": [{"road": "home", "from": "start"}]},
			"other": {"side": 1, "tickets": 400, "routes": [{"road": "attack", "from": "start"}]}}
		map.roads["attack"] = {"points": [[0.0, -far - ATTACK_BACK_M], [0.0, ROAD_BACK_M]]}
	else:
		numbers.bases = {
			"holder": {"side": 0, "tickets": 400, "routes": [{"road": "home", "from": "start"}]},
			"other": {"side": 1, "tickets": -1, "routes": [{"road": "left", "from": "start"},
				{"road": "right", "from": "start"}, {"road": "middle", "from": "start"}].slice(0, coming)}}
		map.roads["left"] = {"points": [[-off, -COMING_FROM_M - back], [-off, ROAD_BACK_M]]}
		map.roads["right"] = {"points": [[off, -COMING_FROM_M - back], [off, ROAD_BACK_M]]}
		map.roads["middle"] = {"points": [[0.0, -COMING_FROM_M - back], [0.0, ROAD_BACK_M]]}
	var holder: RefCounted = BaseCommand.new().configure("holder", numbers, map, march, sight_numbers, hope_numbers)
	var other: RefCounted = BaseCommand.new().configure("other", numbers, map, march, sight_numbers, hope_numbers)
	other.waves_sent = 2 * n
	var column: RefCounted = _set_up_holder(world, holder, march, sight_numbers, hope_numbers, numbers, n)
	holder.next_tick = 1 << 50
	var bases: Array = [holder, other]
	var drives: Array = []
	var squad_drives: Array = []
	var tick: int = 0
	var r: Dictionary = {"kind": "attack" if attack else "hold", "far": snappedf(far, 1.0), "crest": snappedf(crest, 1.0),
		"coming": 1 if attack else coming, "pulled_s": -1, "broke_s": -1, "joined_s": -1, "won_s": -1,
		"enemy_pulled_after": 0, "spot": -1.0, "held_spot_s": -1, "dug_in_s": -1}
	var measured: RefCounted = column
	if attack:
		other.next_tick = 1 << 50
		measured = _set_up_attacker(world, other, march, sight_numbers, hope_numbers, numbers,
				map.roads.attack.points, ATTACK_BACK_M - BEHIND_FAR_M)
	var base: RefCounted = other if attack else holder
	var members: Array = measured.vehicles + measured.squads
	var tickets: int = base.tickets
	var waves_sent_at: int = base.waves_sent
	var gave_way: int = -1
	var enemy_pulled: Dictionary = {}
	var kept_at: int = -1
	var home_sent: bool = false
	while tick < roundi(MOST_S * SimConstants.TICK_RATE):
		_tick(world, bases, drives, squad_drives)
		tick += 1
		measured.holds = holds
		var enemies: Array = holder.columns if attack else other.columns
		if r.pulled_s < 0 and measured.pulling_back:
			r.pulled_s = snappedf(tick / 120.0, 0.1)
			r.at_pull = _state(measured)
			r.spot = snappedf(measured.fall_back_to, 1.0)
		if r.broke_s < 0 and measured.broken:
			r.broke_s = snappedf(tick / 120.0, 0.1)
		# Giving way, its base sends its next wave.
		if gave_way < 0 and (measured.pulling_back or measured.broken):
			gave_way = tick
			base.next_tick = tick + 1
		if r.held_spot_s < 0 and measured.holding_spot:
			r.held_spot_s = snappedf(tick / 120.0, 0.1)
		if r.dug_in_s < 0 and measured.holding_spot and measured.dug_in:
			r.dug_in_s = snappedf(tick / 120.0, 0.1)
		# Won: every enemy wave sent has broken, pulled back or died while it
		# hadn't given way.
		if r.won_s < 0 and gave_way < 0 and not enemies.is_empty():
			var all_beaten: bool = true
			for c in enemies:
				if not c.broken and not c.pulling_back and _alive(c.vehicles + c.squads) > 0:
					all_beaten = false
			if all_beaten:
				r.won_s = snappedf(tick / 120.0, 0.1)
		# An enemy wave starting to pull back after the measured one gave way.
		for c in enemies:
			if gave_way >= 0 and c.pulling_back and not enemy_pulled.get(c, false):
				r.enemy_pulled_after += 1
			enemy_pulled[c] = c.pulling_back
		# Gone home, broken or with no spot: once all it has left is home, its
		# base sends its next wave down its road, which takes them along.
		if not home_sent and (measured.broken or (measured.pulling_back and measured.fall_back_to == -INF)) \
				and _all_home(base, measured):
			home_sent = true
			base.next_tick = tick + 1
		# Joined: every living member of it is in a wave its base sent later.
		if r.joined_s < 0 and (measured.pulling_back or measured.holding_spot or measured.handed.size() > 0) \
				and not holds and _joined(base, measured, members):
			r.joined_s = snappedf(tick / 120.0, 0.1)
			r.join_cost = tickets - base.tickets - (base.waves_sent - waves_sent_at) * base.wave_cost()
		if OS.get_environment("TIMELINE") != "" and tick % 480 == 0:
			var own: Array = []
			for c in base.columns:
				if c != measured:
					own.append("%s %.2f front %.0f rear %.0f" % ["broken" if c.broken else "pulling back" if c.pulling_back
							else "holding spot" if c.holding_spot else "dug in" if c.dug_in else "bounding" if c.bounding else "marching",
							c.hope.hope, BaseCommand._foremost(c), BaseCommand._rearmost(c)])
			print(_timeline(tick, measured, enemies) + " | own %s | its rear %.0f line %.0f" % [own, BaseCommand._rearmost(measured), measured.line_at])
		if OS.get_environment("FINE") != "":
			var span: PackedStringArray = OS.get_environment("FINE").split(",")
			if tick >= roundi(float(span[0]) * 120.0) and tick <= roundi(float(span[1]) * 120.0) and tick % 240 == 0:
				if OS.get_environment("FINE_PART") == "smoke":
					world.wind.smoke.columns_at(tick)
				elif OS.get_environment("FINE_PART") == "seen":
					for e in enemies:
						for sight in e.sights:
							for key in sight.contacts:
								for vehicle in measured.vehicles:
									sight.contacts[key].at.distance_to(vehicle.exposed_centre())
				else:
					print(_fine(tick, world, measured, enemies))
		# What it kept: pulling back, once out of the fight; broken, KEEP_S on.
		if kept_at < 0 and (r.joined_s >= 0 or (measured.holding_spot and measured.dug_in) or (home_sent and r.broke_s < 0)
				or (r.broke_s >= 0 and tick >= roundi((r.broke_s + KEEP_S) * SimConstants.TICK_RATE))):
			kept_at = tick
			r.kept = _kept(members)
			r.kept_s = snappedf(tick / 120.0, 0.1)
		# Done once it has joined its next wave, or, held, once its kept is
		# counted.
		if kept_at >= 0 and (r.joined_s >= 0 or holds) and tick >= kept_at + roundi(AFTER_JOIN_S * SimConstants.TICK_RATE):
			break
		if _alive(members) == 0:
			break
		# Never gave way, the fight settled: it won and has held a while.
		if r.won_s >= 0 and gave_way < 0 and tick >= roundi((r.won_s + 20.0) * SimConstants.TICK_RATE):
			break
	if kept_at < 0:
		kept_at = tick
		r.kept = _kept(members)
	r.measured_tick = kept_at
	r.end_s = snappedf(tick / 120.0, 0.1)
	r.end = _state(measured) if measured != null else {}
	return r


## The holding wave, set up hull-down in its line at the end of its road, its
## platoon on foot between its pairs' tanks, its convoy convoy_back_m behind.
static func _set_up_holder(world: RefCounted, holder: RefCounted, march: Dictionary, sight_numbers: Dictionary,
		hope_numbers: Dictionary, numbers: Dictionary, n: int) -> RefCounted:
	var held: Array = HopeTest._held_places(march)
	for i in march.wave.size():
		if Column.ROLES[march.wave[i]] == Column.Role.TRUCK:
			held[1][i] = float(held[1][i]) - HopeTest.HOLD_CONVOY_M + float(march.convoy_back_m)
	var unit: RefCounted = HopeTest._unit(world, march, sight_numbers, [[0.0, ROAD_BACK_M], [0.0, 0.0]], ROAD_BACK_M,
			held[1], 0, HopeTest.Role.HOLDS, Column, held[0])
	var column: RefCounted = unit.column
	var tanks: Array = []
	for i in march.wave.size():
		if march.wave[i] == "tank":
			tanks.append(i)
	var bodies: Array = []
	var rides: Array = []
	var squad_at: Array = []
	for k in march.platoon.size():
		var a: int = tanks[(2 * k) % tanks.size()]
		var b: int = tanks[(2 * k + 1) % tanks.size()]
		var q: int = world.add_squad(String(march.platoon[k].kind), 0.5 * (float(held[0][a]) + float(held[0][b])),
				maxf(float(held[1][a]), float(held[1][b])), 0.0, 0)
		squad_at.append(q)
		bodies.append(world.squads[q])
		rides.append(int(march.platoon[k].rides))
	column.take_platoon(bodies, rides, sight_numbers)
	column.set_up_in_place()
	column.give_hope(hope_numbers, 100003 + 101 * n)
	column.man_guns(world.bomb_types, world.gun_types, 7919 + 97 * n)
	var crews: Dictionary = numbers.levels[0]
	for sight in column.sights + column.squad_sights:
		sight.reaction = float(crews.reaction_s)
		sight.optics *= float(crews.optics)
	holder.columns.append(column)
	holder.indices.append(unit.indices)
	holder.squad_indices.append(squad_at)
	holder.route_of.append(0)
	holder.level_of.append(0)
	holder.waves_sent = 1
	return column


## The attacking wave, on the march down `points`, its lead `lead_at` m
## along and the rest strung out behind it at its march gaps, its platoon
## riding, as its base would lead it.
static func _set_up_attacker(world: RefCounted, base: RefCounted, march: Dictionary, sight_numbers: Dictionary,
		hope_numbers: Dictionary, numbers: Dictionary, points: Array, lead_at: float) -> RefCounted:
	var unit: RefCounted = HopeTest._unit(world, march, sight_numbers, points, lead_at, HopeTest._march_back(march), 1,
			HopeTest.Role.COMES_ON, base.column_script)
	var column: RefCounted = unit.column
	var bodies: Array = []
	var rides: Array = []
	var squad_at: Array = []
	for entry in march.platoon:
		var i: int = int(entry.rides)
		var carrier: RefCounted = column.vehicles[i]
		var k: int = world.add_squad(String(entry.kind), carrier.position.x, carrier.position.z, carrier.heading, 1)
		world.squad_ride(k, unit.indices[i], carrier.seats[0])
		bodies.append(world.squads[k])
		rides.append(i)
		squad_at.append(k)
	column.take_platoon(bodies, rides, sight_numbers)
	var number: int = base.waves_sent
	column.give_hope(hope_numbers, 100003 * 2 + 101 * number)
	column.man_guns(world.bomb_types, world.gun_types, 7919 * 2 + 97 * number)
	var crews: Dictionary = numbers.levels[0]
	for sight in column.sights + column.squad_sights:
		sight.reaction = float(crews.reaction_s)
		sight.optics *= float(crews.optics)
	base.columns.append(column)
	base.indices.append(unit.indices)
	base.squad_indices.append(squad_at)
	base.route_of.append(0)
	base.level_of.append(0)
	base.waves_sent += 1
	return column


## Whether every living member of `column` now rides in a wave its base sent
## later (joined where they met, or handed over at home and taken out).
static func _joined(base: RefCounted, column: RefCounted, members: Array) -> bool:
	var any: bool = false
	for body in members:
		if body.wrecked:
			continue
		any = true
		var found: bool = false
		for c in base.columns:
			if c != column and (c.vehicles.has(body) or c.squads.has(body)):
				found = true
				break
		if not found:
			return false
	return any


static func _all_home(base: RefCounted, column: RefCounted) -> bool:
	for body in column.vehicles + column.squads:
		if not body.wrecked and not base._home(column, body):
			return false
	return true


## How many of a wave's own vehicles and men are alive: a vehicle's crew
## counts as men, inside it or bailed out.
static func _kept(members: Array) -> Dictionary:
	var vehicles: int = 0
	var men: int = 0
	for body in members:
		if body.wrecked:
			continue
		if body.get("men") != null:
			men += body.men
		else:
			vehicles += 1
			men += body.crew
	return {"vehicles": vehicles, "men": men}


static func _alive(members: Array) -> int:
	var alive: int = 0
	for body in members:
		alive += int(not body.wrecked)
	return alive


## Level ground GROUND_M above the sea with a low ridge across it RIDGE_M
## high, slopes SLOPE_M long, its crest at `crest` (behind the holding
## wave's line at z 0), and another at `far` if that's finite.
static func _make_ground(terrain: RefCounted, crest: float, far: float) -> void:
	terrain.cell_size = 10.0
	terrain.cells_x = 1
	terrain.cells_z = 1200
	terrain.origin_x = 0.0
	terrain.origin_z = -9000.0
	var heights := PackedFloat32Array()
	for j in terrain.cells_z + 1:
		var z: float = terrain.origin_z + j * terrain.cell_size
		var h: float = GROUND_M
		for at in [crest, far]:
			if at == INF or at == -INF:
				continue
			var u: float = (z - at) / SLOPE_M
			if absf(u) < 1.0:
				h += RIDGE_M * 0.5 * (1.0 + cos(PI * u))
		heights.append(h)
		heights.append(h)
	terrain.heights = heights
	terrain._setup()


static func _tick(world: RefCounted, bases: Array, drives: Array, squad_drives: Array) -> void:
	for base in bases:
		base.update(world)
	drives.resize(world.vehicles.size())
	squad_drives.resize(world.squads.size())
	BaseCommand.look_all(world, bases)
	for base in bases:
		base.control(drives, squad_drives)
	world.step([], drives, squad_drives)


static func _timeline(tick: int, c: RefCounted, enemies: Array) -> String:
	var lost: int = 0
	var salvos: int = 0
	for vehicle in c.vehicles:
		if vehicle.wrecked:
			lost += 1
		else:
			salvos += vehicle.smoke_left
	var doing: Array = []
	for e in enemies:
		doing.append("%s %.2f" % ["broken" if e.broken else "pulling back" if e.pulling_back else "holding spot" if e.holding_spot
				else "dug in" if e.dug_in else "bounding" if e.bounding else "marching", e.hope.hope])
	var state: String = "broken" if c.broken else "pulling back to %.0f" % c.fall_back_to if c.pulling_back \
			else ("holding its spot%s" % (", dug in" if c.dug_in else "")) if c.holding_spot \
			else "dug in" if c.dug_in else "bounding%s" % ("" if c.deployed else " (setting up)") if c.bounding else "marching"
	return "  %5.0f s: %s hope %.2f, sees %.0f v %.0f, lost %d, saw %d go up, can't win %s, salvos %d; enemies %s" % [
		tick / 120.0, state, c.hope.hope, c.hope.seen_enemies, c.hope.seen_friends, lost, c.hope.killed, c._cant_win(),
		salvos, doing]


## Each of the measured wave's vehicles: its role, where along its road (as it
## drives), its speed, whether it waits for a squad, and how many enemy crews
## see it; its squads: riding, or on foot and how far from the nearest
## vehicle; and how many smoke columns stand.
static func _fine(tick: int, world: RefCounted, c: RefCounted, enemies: Array) -> String:
	var parts: Array = []
	var waiting: Dictionary = {}
	for claim in c._claims.values():
		waiting[claim.x] = true
	for i in c.vehicles.size():
		var vehicle: RefCounted = c.vehicles[i]
		var seen_by: int = 0
		for e in enemies:
			for sight in e.sights:
				for key in sight.contacts:
					var contact: Dictionary = sight.contacts[key]
					if contact.in_sight and contact.at.distance_to(vehicle.exposed_centre()) < 3.0:
						seen_by += 1
		parts.append("%d%s%s v%.1f%s s%d" % [i, vehicle.id.left(2), "X" if vehicle.wrecked else "", vehicle.speed,
				" w" if waiting.has(i) else "", seen_by])
	var squads: Array = []
	for squad in c.squads:
		if squad.wrecked:
			squads.append("X")
		elif squad.riding >= 0:
			squads.append("r")
		else:
			var near: float = INF
			for vehicle in c.vehicles:
				if not vehicle.wrecked:
					near = minf(near, vehicle.position.distance_to(squad.position))
			squads.append("f%.0f" % near)
	return "    %6.2f s %s | %s | squads %s | smoke %d" % [tick / 120.0, "pulling" if c.pulling_back else "broken" if c.broken else "",
			" ".join(parts), " ".join(squads), world.wind.smoke.columns_at(tick).size() / 8]


static func _state(c: RefCounted) -> Dictionary:
	var wrecked: int = 0
	for vehicle in c.vehicles:
		wrecked += int(vehicle.wrecked)
	return {"hope": snappedf(c.hope.hope, 0.01), "wrecked": wrecked, "enemies": snappedf(c.hope.seen_enemies, 0.1),
		"friends": snappedf(c.hope.seen_friends, 0.1)}
