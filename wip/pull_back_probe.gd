## Scratch (Operation Poseidon's wip/): pulling back and regrouping. One wave
## holds a line 1.5 km up its road from its base on open ground, its platoon
## on foot in the line; two waves come on at it from 3 km out along roads
## either side, their platoons riding. All have their sights, hope and
## gunners, under two base commands. Runs each fight with the holding wave
## deciding for itself and told to hold; prints when it pulled back or broke,
## what got home, and what its base's next wave took out.
## Run: godot --headless --path . --script res://wip/pull_back_probe.gd -- [fights] [first] [coming waves]
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const HopeTest = preload("res://tests/front_line_hope_test.gd")
const Sight = preload("res://sim/pilots/sight.gd")

const ROAD_BACK_M: float = 1500.0
const COMING_FROM_M: float = 3000.0
## The waves coming on drive on toward the holding wave's base, over the
## ridge, once their fight is over.
const COMING_TO_M: float = 1500.0
## After the holding wave pulls back or breaks, the fight runs this long, and
## what of it is alive then is what it kept.
const KEEP_S: float = 300.0
const MOST_S: float = 900.0
## Once every wave coming on has broken, pulled back or gone, the fight runs
## this much longer; and once the holding wave has pulled back or broken, it
## runs at most this much longer for its troops to get home.
const AFTER_S: float = 20.0
const HOME_MOST_S: float = 300.0
const RIDE_OUT_S: float = 180.0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var fights: int = int(args[0]) if args.size() > 0 else 1
	var first: int = int(args[1]) if args.size() > 1 else 0
	var coming: int = int(args[2]) if args.size() > 2 else 2
	for n in range(first, first + fights):
		for holds in [false, true]:
			if OS.get_environment("TWIN") != "" and (OS.get_environment("TWIN") == "holds") != holds:
				continue
			var t0: int = Time.get_ticks_msec()
			var r: Dictionary = _fight(n, holds, coming)
			print("fight %d %s (%.0f s real): %s" % [n, "told to hold" if holds else "decides", (Time.get_ticks_msec() - t0) / 1000.0, JSON.stringify(r)])
	quit()


func _fight(n: int, holds: bool, coming: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + 7919 * n
	var off: float = rng.randf_range(350.0, 550.0)
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	if OS.get_environment("RIDGE") != "":
		_make_ridge(world.terrain, float(OS.get_environment("RIDGE")))
	else:
		world.terrain.make_flat(10.0)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	if OS.get_environment("PULL_HOPE") != "":
		march.pull_back_hope = float(OS.get_environment("PULL_HOPE"))
	if OS.get_environment("PULL_KMH") != "":
		march.pull_back_kmh = float(OS.get_environment("PULL_KMH"))
	var sight_numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope_numbers: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/waves.json").duplicate(true)
	numbers.every_s = 1.0e9
	numbers.bases = {
		"holder": {"side": 0, "tickets": 400, "routes": [{"road": "home", "from": "start"}]},
		"comers": {"side": 1, "tickets": -1, "routes": [{"road": "left", "from": "start"}, {"road": "right", "from": "start"},
			{"road": "middle", "from": "start"}].slice(0, coming)}}
	var back: float = float(numbers.bunched_m) * (march.wave.size() - 1)
	var map := {"roads": {
		"home": {"points": [[0.0, ROAD_BACK_M], [0.0, 0.0]]},
		"left": {"points": [[-off, -COMING_FROM_M - back], [-off, COMING_TO_M]]},
		"right": {"points": [[off, -COMING_FROM_M - back], [off, COMING_TO_M]]},
		"middle": {"points": [[0.0, -COMING_FROM_M - back], [0.0, COMING_TO_M]]}}}
	var holder: RefCounted = BaseCommand.new().configure("holder", numbers, map, march, sight_numbers, hope_numbers)
	var comers: RefCounted = BaseCommand.new().configure("comers", numbers, map, march, sight_numbers, hope_numbers)
	holder.next_tick = 1 << 50
	comers.waves_sent = 2 * n
	# The holding wave, set up in its line at the end of its road, its
	# platoon on foot between its pairs' tanks.
	var held: Array = HopeTest._held_places(march)
	# On the ridge, the convoy keeps back convoy_back_m behind the line as in
	# the game, over the crest.
	if OS.get_environment("RIDGE") != "":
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
		var x: float = 0.5 * (float(held[0][a]) + float(held[0][b]))
		var z: float = maxf(float(held[1][a]), float(held[1][b]))
		var q: int = world.add_squad(String(march.platoon[k].kind), x, z, 0.0, 0)
		squad_at.append(q)
		bodies.append(world.squads[q])
		rides.append(int(march.platoon[k].rides))
	column.take_platoon(bodies, rides, sight_numbers)
	column.set_up_in_place()
	column.give_hope(hope_numbers, 100003 + 101 * n)
	column.holds = holds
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
	var men_full: int = 0
	for squad in bodies:
		men_full += squad.men
	var bases: Array = [holder, comers]
	var drives: Array = []
	var squad_drives: Array = []
	var tick: int = 0
	var r: Dictionary = {"off": snappedf(off, 1.0), "pulled_s": -1, "broke_s": -1}
	var comers_pulled: int = 0
	var comers_broke: int = 0
	var comer_least: float = 1.0
	var beaten_at: int = -1
	while tick < roundi(MOST_S * 120.0):
		_tick(world, bases, drives, squad_drives)
		tick += 1
		if r.pulled_s < 0 and column.pulling_back:
			r.pulled_s = snappedf(tick / 120.0, 0.1)
			r.at_pull = _state(column)
		if r.broke_s < 0 and column.broken:
			r.broke_s = snappedf(tick / 120.0, 0.1)
			r.at_break = _state(column)
		for c in comers.columns:
			comer_least = minf(comer_least, c.hope.hope)
		if OS.get_environment("TIMELINE") != "" and tick % (240 if tick < 120 * 120 else 1200) == 0:
			print(_timeline(tick, column, comers))
		if OS.get_environment("FINE") != "":
			var span: PackedStringArray = OS.get_environment("FINE").split(",")
			if tick >= roundi(float(span[0]) * 120.0) and tick <= roundi(float(span[1]) * 120.0) and tick % 30 == 0:
				print(_fine(tick, world, column, unit.indices, comers))
		var left_s: float = maxf(r.pulled_s, r.broke_s) if r.pulled_s < 0 or r.broke_s < 0 else minf(r.pulled_s, r.broke_s)
		if left_s >= 0.0 and tick >= roundi((left_s + KEEP_S) * 120.0):
			break
		if _alive(column) == 0:
			break
		if beaten_at < 0 and not column.pulling_back and not column.broken and comers.columns.size() == coming:
			var all_beaten: bool = true
			for c in comers.columns:
				if not c.broken and not c.pulling_back and _alive(c) > 0:
					all_beaten = false
			if all_beaten:
				beaten_at = tick
				r.won_s = snappedf(tick / 120.0, 0.1)
		if beaten_at >= 0 and tick - beaten_at >= roundi(AFTER_S * 120.0):
			break
	for c in comers.columns:
		comers_pulled += int(c.pulling_back)
		comers_broke += int(c.broken)
	r.end_s = snappedf(tick / 120.0, 0.1)
	r.end = _state(column)
	r.fall_back_to = snappedf(column.fall_back_to, 1.0)
	r.holding_spot = column.holding_spot
	r.dug_in = column.dug_in
	var kept_vehicles: int = 0
	var kept_men: int = 0
	for vehicle in column.vehicles:
		if not vehicle.wrecked:
			kept_vehicles += 1
			kept_men += vehicle.crew
	for squad in column.squads:
		if not squad.wrecked:
			kept_men += squad.men
	r.kept = {"vehicles": kept_vehicles, "men": kept_men}
	var comers_alive: Array = []
	for c in comers.columns:
		comers_alive.append(_alive(c))
	r.comers = {"pulled": comers_pulled, "broke": comers_broke, "least_hope": snappedf(comer_least, 0.01),
		"alive": comers_alive}
	# What got home, and the next wave its base sends.
	var home_vehicles: Array = []
	var home_squads: Array = []
	var home_men: int = 0
	for vehicle in column.vehicles:
		if not vehicle.wrecked and holder._home(column, vehicle):
			home_vehicles.append(vehicle)
	for squad in column.squads:
		if not squad.wrecked and holder._home(column, squad):
			home_squads.append(squad)
			home_men += squad.men
	r.home = {"vehicles": home_vehicles.size(), "of": column.vehicles.size(), "squads": home_squads.size(),
		"men": home_men, "men_full": men_full}
	var tickets: int = holder.tickets
	holder.next_tick = world.tick
	holder.update(world)
	var next: RefCounted = holder.columns.back()
	var joined_v: int = 0
	var joined_s: int = 0
	for vehicle in home_vehicles:
		joined_v += int(next.vehicles.has(vehicle))
	for squad in home_squads:
		joined_s += int(next.squads.has(squad))
	r.next = {"cost": tickets - holder.tickets, "wave_cost": holder.wave_cost(), "vehicles": next.vehicles.size(),
		"squads": next.squads.size(), "joined_vehicles": joined_v, "joined_squads": joined_s,
		"columns": holder.columns.size()}
	# It rides out: where the troops that got home are after a while.
	var starts: Dictionary = {}
	for body in home_vehicles + home_squads:
		starts[body] = Vector2(body.position.x, body.position.z)
	for t in roundi((RIDE_OUT_S if OS.get_environment("RIDE") != "" else 0.0) * 120.0):
		_tick(world, bases, drives, squad_drives)
	var moved_least: float = INF
	var on_foot: int = 0
	var gone: int = 0
	for body in home_vehicles + home_squads:
		if body.wrecked:
			gone += 1
			continue
		moved_least = minf(moved_least, Vector2(body.position.x, body.position.z).distance_to(starts[body]))
		if body.get("riding") != null and body.riding < 0:
			on_foot += 1
	r.ride_out = {"moved_least": snappedf(moved_least, 1.0), "squads_on_foot": on_foot, "lost": gone,
		"set_off": next._set_off, "lead_along": snappedf(next.drivers[0].along, 1.0)}
	return r


## A low ridge running east and west (along x) on level ground 10 m above the
## sea: its crest `height` m higher, 150 m behind the holding wave's line
## (z 0) on the way home, its slopes 400 m long each side, so the line stands
## on its forward slope and the road home goes over the crest.
static func _make_ridge(terrain: RefCounted, height: float) -> void:
	terrain.cell_size = 10.0
	terrain.cells_x = 1
	terrain.cells_z = 900
	terrain.origin_x = 0.0
	terrain.origin_z = -6000.0
	var heights := PackedFloat32Array()
	for j in terrain.cells_z + 1:
		var z: float = terrain.origin_z + j * terrain.cell_size
		var u: float = (z - 150.0) / 400.0
		var h: float = 10.0 + (height * 0.5 * (1.0 + cos(PI * u)) if absf(u) < 1.0 else 0.0)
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


## One line of the fight: the holder's hope, what it sees, its losses and
## the comers' losses, how near the nearest comer is, and what each is doing.
static func _timeline(tick: int, column: RefCounted, comers: RefCounted) -> String:
	var lost: int = 0
	for vehicle in column.vehicles:
		lost += int(vehicle.wrecked)
	var killed: int = 0
	var nearest: float = INF
	var doing: Array = []
	for c in comers.columns:
		for vehicle in c.vehicles:
			if vehicle.wrecked:
				killed += 1
				continue
			for mine in column.vehicles:
				if not mine.wrecked:
					nearest = minf(nearest, mine.position.distance_to(vehicle.position))
		doing.append("%s %.2f" % ["broken" if c.broken else "pulling back" if c.pulling_back else "pursuing" if c.pursuing \
				else "bounding" if c.bounding else "marching", c.hope.hope]
				+ (" (sees %.0f v %.0f, lost %.1f, saw %d go up, can't win %s, sighted %s)" % [c.hope.seen_enemies, c.hope.seen_friends,
				c.hope.weight_lost(), c.hope.killed, c._cant_win(), c._sighted] if OS.get_environment("COMERS") != "" else ""))
	var mine_doing: String = "broken" if column.broken else "pulling back to %.0f" % column.fall_back_to if column.pulling_back \
			else ("holding its spot%s" % (", dug in" if column.dug_in else "")) if column.holding_spot else "holding"
	var lead: float = INF
	for i in column.vehicles.size():
		if not column.vehicles[i].wrecked:
			lead = minf(lead, column.vehicles[i].position.z)
	var salvos: int = 0
	for vehicle in column.vehicles:
		if not vehicle.wrecked:
			salvos += vehicle.smoke_left
	return "  %5.0f s: %s hope %.2f, sees %.0f enemies v %.0f friends, lost %.1f, saw %d go up (%d killed), can't win %s, nearest %.0f m, its nearest to the enemy at z %.0f, salvos left %d; comers %s" % [
		tick / 120.0, mine_doing, column.hope.hope, column.hope.seen_enemies, column.hope.seen_friends, column.hope.weight_lost(),
		column.hope.killed, killed, column._cant_win(), nearest, lead, salvos, doing]


## Each of the holder's vehicles at a quarter-second: wrecked or not, how
## covered, its speed and heading, how many comer crews have it in sight,
## salvos left; and the smoke columns standing with their tops.
static func _fine(tick: int, world: RefCounted, column: RefCounted, indices: Array, comers: RefCounted) -> String:
	var parts: Array = []
	for i in column.vehicles.size():
		var vehicle: RefCounted = column.vehicles[i]
		var key: String = Sight.vehicle_key(indices[i])
		var seen_by: int = 0
		for c in comers.columns:
			for sight in c.sights:
				if sight.contacts.has(key) and sight.contacts[key].in_sight:
					seen_by += 1
		parts.append("%d%s%s c%.1f v%.1f h%.0f s%d sm%d" % [i, vehicle.id.left(2), "X" if vehicle.wrecked else "",
				vehicle.covered, vehicle.speed, rad_to_deg(wrapf(vehicle.heading, -PI, PI)), seen_by, vehicle.smoke_left])
	var smoke: Array = []
	var view: PackedFloat64Array = world.wind.smoke.columns_at(tick)
	for k in view.size() / 8:
		smoke.append("%.0f/%.2f" % [view[k * 8 + 4], view[k * 8 + 7]])
	return "    %6.2f s %s | %s | smoke %d %s" % [tick / 120.0, "pulling" if column.pulling_back else "broken" if column.broken else "", " ".join(parts), smoke.size(), ",".join(smoke.slice(0, 6))]


static func _state(column: RefCounted) -> Dictionary:
	var wrecked: int = 0
	for vehicle in column.vehicles:
		wrecked += int(vehicle.wrecked)
	var men: int = 0
	for squad in column.squads:
		if not squad.wrecked:
			men += squad.men
	return {"hope": snappedf(column.hope.hope, 0.01), "lost": snappedf(column.hope.share_lost(), 0.01),
		"wrecked": wrecked, "men": men, "squads": column.squads.size(),
		"enemies": snappedf(column.hope.seen_enemies, 0.1), "friends": snappedf(column.hope.seen_friends, 0.1)}


static func _alive(column: RefCounted) -> int:
	var alive: int = 0
	for body in column.vehicles + column.squads:
		alive += int(not body.wrecked)
	return alive


static func _all_home(base: RefCounted, column: RefCounted) -> bool:
	for body in column.vehicles + column.squads:
		if not body.wrecked and not base._home(column, body):
			return false
	return true
