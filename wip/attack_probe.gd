## Scratch (Operation Poseidon's wip/): a wave attacking into an enemy set up
## hull-down. One wave holds a line on the forward slope of a low ridge
## (its crest CREST_Z behind the line), its platoon on foot in the line and
## its convoy over the crest; a wave comes on at it down a road over another
## low ridge FAR_Z out in front of it, from behind that ridge. The holding
## wave decides for itself. Runs each fight with the attacking wave deciding
## for itself and told to hold (pressing on until it breaks); its base sends
## its next wave NEXT_S in. Prints when the attacker pulled back or broke,
## where it fell back to, whether its next wave joined it there and what that
## cost in tickets, and what of the attacking wave was alive when its next
## wave joined it (the held twin: at the same time), or at the end.
## Run: godot --headless --path . --script res://wip/attack_probe.gd -- [fights] [first]
## Env: TIMELINE=1 prints the attacker every 2 s.
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const HopeTest = preload("res://tests/front_line_hope_test.gd")

const GROUND_M: float = 10.0
const RIDGE_M: float = 25.0
const CREST_Z: float = 150.0
var FAR_Z: float = 4000.0
const SLOPE_M: float = 400.0
const ROAD_BACK_M: float = 1500.0
## The attacker's road starts this far behind the far ridge's crest.
const BEHIND_FAR_M: float = 600.0
const NEXT_S: float = 60.0
const MOST_S: float = 360.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if OS.get_environment("FAR") != "":
		FAR_Z = float(OS.get_environment("FAR"))
	var fights: int = int(args[0]) if args.size() > 0 else 1
	var first: int = int(args[1]) if args.size() > 1 else 0
	for n in range(first, first + fights):
		var t0: int = Time.get_ticks_msec()
		var decides: Dictionary = _fight(n, false, -1)
		print("fight %d decides (%.0f s real): %s" % [n, (Time.get_ticks_msec() - t0) / 1000.0, JSON.stringify(decides)])
		t0 = Time.get_ticks_msec()
		var held: Dictionary = _fight(n, true, int(decides.measured_tick))
		print("fight %d told to hold (%.0f s real): %s" % [n, (Time.get_ticks_msec() - t0) / 1000.0, JSON.stringify(held)])
	quit()


## One fight, the attacking wave told to hold or not; what it kept is counted
## when its next wave joins it, or at `measure_tick` if given, or at the end.
func _fight(n: int, holds: bool, measure_tick: int) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	_make_ground(world.terrain)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sight_numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope_numbers: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/waves.json").duplicate(true)
	numbers.every_s = 1.0e9
	var back: float = float(numbers.bunched_m) * (march.wave.size() - 1)
	numbers.bases = {
		"holder": {"side": 0, "tickets": 400, "routes": [{"road": "home", "from": "start"}]},
		"attacker": {"side": 1, "tickets": 400, "routes": [{"road": "attack", "from": "start"}]}}
	var map := {"roads": {
		"home": {"points": [[0.0, ROAD_BACK_M], [0.0, 0.0]]},
		"attack": {"points": [[0.0, -FAR_Z - BEHIND_FAR_M - back], [0.0, ROAD_BACK_M]]}}}
	var holder: RefCounted = BaseCommand.new().configure("holder", numbers, map, march, sight_numbers, hope_numbers)
	var attacker: RefCounted = BaseCommand.new().configure("attacker", numbers, map, march, sight_numbers, hope_numbers)
	holder.next_tick = 1 << 50
	attacker.waves_sent = 2 * n
	# The holding wave, set up in its line at the end of its road, its
	# platoon on foot between its pairs' tanks, its convoy over the crest.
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
	var bases: Array = [holder, attacker]
	var drives: Array = []
	var squad_drives: Array = []
	var tick: int = 0
	var r: Dictionary = {"pulled_s": -1, "broke_s": -1, "joined_s": -1, "holder_pulled_s": -1, "holder_broke_s": -1}
	var first: RefCounted = null
	var members: Array = []
	var sent_next: bool = false
	var tickets_before_join: int = -1
	var measured: bool = false
	while tick < roundi(MOST_S * 120.0):
		_tick(world, bases, drives, squad_drives)
		tick += 1
		if first == null and attacker.columns.size() > 0:
			first = attacker.columns[0]
			first.holds = holds
			members = first.vehicles + first.squads
			attacker.next_tick = roundi(NEXT_S * 120.0)
		if first == null:
			continue
		if not sent_next and attacker.columns.size() > 1:
			sent_next = true
			attacker.next_tick = 1 << 50
			r.next_sent_s = snappedf(tick / 120.0, 0.1)
		if r.pulled_s < 0 and first.pulling_back:
			r.pulled_s = snappedf(tick / 120.0, 0.1)
			r.at_pull = _state(first)
			r.fall_back_to = snappedf(first.fall_back_to, 1.0)
		if r.broke_s < 0 and first.broken:
			r.broke_s = snappedf(tick / 120.0, 0.1)
			r.at_break = _state(first)
		if r.holder_pulled_s < 0 and column.pulling_back:
			r.holder_pulled_s = snappedf(tick / 120.0, 0.1)
		if r.holder_broke_s < 0 and column.broken:
			r.holder_broke_s = snappedf(tick / 120.0, 0.1)
		if r.get("held_spot_s", -1) < 0 and first.holding_spot:
			r.held_spot_s = snappedf(tick / 120.0, 0.1)
		if r.get("dug_in_s", -1) < 0 and first.holding_spot and first.dug_in:
			r.dug_in_s = snappedf(tick / 120.0, 0.1)
		if first.holding_spot:
			tickets_before_join = attacker.tickets
		if r.joined_s < 0 and not attacker.columns.has(first) and not first.broken:
			r.joined_s = snappedf(tick / 120.0, 0.1)
			r.join_cost = tickets_before_join - attacker.tickets
			r.joined_into = attacker.columns.back().vehicles.size()
		if OS.get_environment("TIMELINE") != "" and tick % 240 == 0:
			print(_timeline(tick, first, column))
		if OS.get_environment("FINE") != "":
			var span: PackedStringArray = OS.get_environment("FINE").split(",")
			if tick >= roundi(float(span[0]) * 120.0) and tick <= roundi(float(span[1]) * 120.0) and tick % 600 == 0:
				print(_fine(tick, first))
		if not measured and (tick == measure_tick or (measure_tick < 0 and r.joined_s >= 0)):
			measured = true
			r.measured_tick = tick
			r.kept = _kept(members)
			if measure_tick >= 0:
				break
		if measure_tick < 0 and r.joined_s >= 0 and tick >= roundi((r.joined_s + 30.0) * 120.0):
			break
		if _alive(members) == 0:
			break
	r.end_s = snappedf(tick / 120.0, 0.1)
	if not measured:
		r.measured_tick = tick
		r.kept = _kept(members)
	r.end = _state(first) if first != null else {}
	r.holding_spot = first != null and first.holding_spot
	r.holder_end = _state(column)
	return r


## How many of a wave's original vehicles and men are alive: a vehicle's
## crew counts as men.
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


## Level ground GROUND_M above the sea with two low ridges across it, each
## RIDGE_M high with slopes SLOPE_M long: one CREST_Z behind the holding
## wave's line (z 0), one FAR_Z in front of it.
func _make_ground(terrain: RefCounted) -> void:
	terrain.cell_size = 10.0
	terrain.cells_x = 1
	terrain.cells_z = 1200
	terrain.origin_x = 0.0
	terrain.origin_z = -9000.0
	var heights := PackedFloat32Array()
	for j in terrain.cells_z + 1:
		var z: float = terrain.origin_z + j * terrain.cell_size
		var h: float = GROUND_M
		for crest in [CREST_Z, -FAR_Z]:
			var u: float = (z - crest) / SLOPE_M
			if absf(u) < 1.0:
				h += RIDGE_M * 0.5 * (1.0 + cos(PI * u))
		heights.append(h)
		heights.append(h)
	terrain.heights = heights
	terrain._setup()


func _tick(world: RefCounted, bases: Array, drives: Array, squad_drives: Array) -> void:
	for base in bases:
		base.update(world)
	drives.resize(world.vehicles.size())
	squad_drives.resize(world.squads.size())
	BaseCommand.look_all(world, bases)
	for base in bases:
		base.control(drives, squad_drives)
	world.step([], drives, squad_drives)


static func _timeline(tick: int, c: RefCounted, holder: RefCounted) -> String:
	var lead: float = -INF
	var lost: int = 0
	var salvos: int = 0
	for vehicle in c.vehicles:
		if vehicle.wrecked:
			lost += 1
		else:
			lead = maxf(lead, vehicle.position.z)
			salvos += vehicle.smoke_left
	var holder_lost: int = 0
	for vehicle in holder.vehicles:
		holder_lost += int(vehicle.wrecked)
	var doing: String = "broken" if c.broken else "pulling back to %.0f" % c.fall_back_to if c.pulling_back \
			else ("holding its spot%s" % (", dug in" if c.dug_in else "")) if c.holding_spot \
			else "dug in" if c.dug_in else "bounding%s" % ("" if c.deployed else " (setting up)") if c.bounding else "marching"
	return "  %5.0f s: %s hope %.2f, sees %.0f v %.0f, lost %d (%.1f), saw %d go up, can't win %s, lead at z %.0f, salvos %d; holder %s hope %.2f lost %d" % [
		tick / 120.0, doing, c.hope.hope, c.hope.seen_enemies, c.hope.seen_friends, lost, c.hope.weight_lost(), c.hope.killed,
		c._cant_win(), lead, salvos, "broken" if holder.broken else "pulling back" if holder.pulling_back else "holding",
		holder.hope.hope, holder_lost]


## Each of the attacker's vehicles: role, where along its route, where its
## place in the line is, its speed and whether it's in its place; and its
## squads: riding or not.
static func _fine(tick: int, c: RefCounted) -> String:
	var parts: Array = []
	for i in c.vehicles.size():
		var vehicle: RefCounted = c.vehicles[i]
		var place: String = "-" if c.places[i] == null else "%.0f" % (c.line_at - float(c.places[i][1]))
		parts.append("%d%s%s a%.0f p%s v%.1f%s" % [i, vehicle.id.left(2), "X" if vehicle.wrecked else "", c.drivers[i].along,
				place, vehicle.speed, " off" if c.drivers[i].pulled_off else ""])
	var squads: Array = []
	for squad in c.squads:
		squads.append("%s%s" % ["r" if squad.riding >= 0 else "f", "X" if squad.wrecked else ""])
	return "    %5.0f s line_at %.0f deployed %s deploying %d | %s | squads %s" % [tick / 120.0, c.line_at, c.deployed, c._deploying,
			" ".join(parts), "".join(squads)]


static func _state(c: RefCounted) -> Dictionary:
	var wrecked: int = 0
	for vehicle in c.vehicles:
		wrecked += int(vehicle.wrecked)
	return {"hope": snappedf(c.hope.hope, 0.01), "wrecked": wrecked, "enemies": snappedf(c.hope.seen_enemies, 0.1),
		"friends": snappedf(c.hope.seen_friends, 0.1)}
