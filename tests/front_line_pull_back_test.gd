## Prototype missions, Front Line piece 13: bail-outs, pulling back and
## regrouping (sim/bodies/vehicle.gd, sim/sim_world.gd, sim/pilots/column.gd,
## hope.gd and base_command.gd; the True Star's Bail-outs, Pulling back and
## Regrouping).
##
## Crews bail out: on level ground, a tank worn down by three hits, one hit
## once hard enough to wreck it outright, one carrying a rifle squad worn
## down by one hit, and a supply truck worn down by two. Each worn-down one
## is abandoned once its hit takes it down to its bail line (bail_share of
## its strength, vehicles.json), counted as lost and out of the fight, and
## doesn't burn; its crew (a tank's 4, a truck's 2) gets out beside it on
## its left. The one-hit wreck burns, and nobody gets out of it. The riders
## of the abandoned tank get off unhurt. Re-driven from a snapshot taken
## before the hits, and rewound to between them, the world matches to the
## bit. Then a crew that bails out of a tank of a wave on the march (its scout
## car leading) joins that wave as the bases take crews in (base_command.gd)
## and walks on along its road behind it.
## Controls: vehicles whose crews never get out, a tank whose crew gets out
## of a one-hit wreck, and a wave that leaves its crew where it got out are
## each caught.
##
## What gets home rides out again: on level ground a base sends a wave up its
## road with its platoon riding; OUT_S out (its main body a kilometre or so
## up the road, as far behind its scouts as it keeps), eight of its tanks are hit
## (four worn down, their crews bailing out, and four wrecked outright), and
## it breaks and runs home, its crews on foot. Once all of it alive is home
## (within home_m of its road's start, columns.json), the base sends its
## next wave: that wave takes every vehicle and squad of it along, its side's
## tickets falling only by what a wave costs (base_command.gd's wave_cost);
## the beaten wave is no longer the base's to lead; and the new wave sets off
## with every one of its squads aboard and takes everything that got home
## RIDE_OUT_M up its road within RIDE_OUT_S. Controls: a base that leaves
## them behind and one that pays tickets for them again are both caught.
##
## Smoke hides a wave: on level ground a tank throws its smoke 1 km in front
## of an enemy tank's crew. The crew loses it within SCREEN_UP_S and has it
## in sight again between SCREEN_THIN_S and SCREEN_GONE_S after; through it
## all a jet's line down to it from 1.5 km up over the enemy keeps at least
## JET_LIGHT of its light. Its two salvos go one a press, and a third press
## throws nothing. Re-driven from a snapshot, the world matches to the bit.
## Controls: a screen as tall as a wreck's smoke, which hides it from the jet
## too, and one that never thins are both caught.
##
## A wave joins the next where they meet: on level ground a base sends a wave
## up its road; OUT_S out it holds a spot as if it had fallen back there
## (column.gd's _hold_spot), setting up and digging in. The base's next wave
## down the road joins it where they meet (within join_m of its line,
## columns.json): one wave on the road then, with every vehicle and squad of
## both, its side's tickets falling only by the second wave's cost, and it
## goes on JOINED_ON_M past the spot within JOINED_ON_S. Control: a base
## whose waves never join is caught.
##
## A beaten wave falls back to the next spot: a wave holds a line on the
## forward slope of a low ridge (RIDGE_M high, its crest CREST_Z behind the
## line), its platoon on foot in the line, its road home over the crest. An
## enemy tank stands ENEMY_AT_M out on the level ground in front. Told to
## pull back (as if its fight were lost), its crews throw their smoke, it
## falls back over the crest to the nearest spot out of the enemy's sight,
## turns back to face it there, sets up and digs in within HOLD_MOST_S, none
## of it in the enemy crew's sight once its screens are gone. Controls: a
## wave that finds no spot and goes home, and one whose crews never throw
## smoke, are both caught.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const LuckyCrewVehicle = preload("res://tests/controls/lucky_crew_vehicle.gd")
const ForgetfulBaseCommand = preload("res://tests/controls/forgetful_base_command.gd")
const ChargingBaseCommand = preload("res://tests/controls/charging_base_command.gd")
const ApartBaseCommand = preload("res://tests/controls/apart_base_command.gd")
const HomewardColumn = preload("res://tests/controls/homeward_column.gd")
const SmokelessColumn = preload("res://tests/controls/smokeless_column.gd")
const HopeTest = preload("res://tests/front_line_hope_test.gd")
const Terrain2 = preload("res://sim/world/terrain.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_crews_bail_out",
	"test_home_rides_out_again",
	"test_smoke_hides_a_wave",
	"test_joins_the_next_wave_where_they_meet",
	"test_falls_back_to_the_next_spot",
]

const VEHICLES_FILE: String = "res://data/ground/vehicles.json"
const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const HOPE_FILE: String = "res://data/ground/hope.json"
const GROUND_M: float = 10.0
## The bail-out scene: what stands where, and the hits each takes by tick
## (a share of its strength).
const KINDS: Array = ["tank", "tank", "tank", "supply_truck"]
const WORN: int = 0
const BIG: int = 1
const RIDDEN: int = 2
const TRUCK: int = 3
const APART_M: float = 200.0
const HITS: Dictionary = {60: [[WORN, 0.33], [BIG, 1.2], [RIDDEN, 0.75], [TRUCK, 0.5]],
	120: [[WORN, 0.33], [TRUCK, 0.3]], 180: [[WORN, 0.17]]}
const BAIL_TICKS: int = 600
## The tick the world is rewound to: between the hits.
const REWIND_TICK: int = 150
## A crew out beside its vehicle stands within this of where the world puts
## it, m.
const BESIDE_M: float = 0.5
## The marching wave: its kinds, its road, when its middle tank is worn
## down, and how long it marches on after.
const MARCH_KINDS: Array = ["scout_car", "tank", "tank", "tank", "supply_truck"]
const MARCH_HIT: int = 2
const MARCH_ROAD_M: float = 4000.0
const MARCH_HIT_S: float = 10.0
const MARCH_ON_S: float = 60.0
## A crew that goes on with its wave walks at least this far along its road
## in MARCH_ON_S, m (at walking pace it goes about 80 m).
const WENT_ON_M: float = 40.0
const WAVES_FILE: String = "res://data/ground/waves.json"
const SCREENS_FILE: String = "res://data/ground/smoke_screens.json"
const Sight = preload("res://sim/pilots/sight.gd")
const DriveInput = preload("res://sim/drive_input.gd")
## The smoke scene: the enemy crew this far off, the presses (ticks), how
## long it runs, and what the screen must do.
const SCREEN_APART_M: float = 1000.0
const PRESSES: Array = [120, 120 * 80, 120 * 90]
const SCREEN_RUN_S: float = 100.0
const SCREEN_UP_S: float = 3.0
const SCREEN_THIN_S: float = 45.0
const SCREEN_GONE_S: float = 70.0
const JET_LIGHT: float = 0.9
## Where the jet looks down from: 1.5 km up, over the enemy, m.
const JET_AT: Vector3 = Vector3(0.0, 1510.0, -1500.0)
## The joining scene: how long the next wave has to come up, and how far past
## the spot the one wave goes on within how long.
const JOIN_MOST_S: float = 600.0
## How long a wave sent to hold a spot has to set up and dig in there.
const HOLD_MOST_S: float = 240.0
## The ridge: how high its crest stands above the level ground, how far behind
## the holding wave's line, and how long its slopes are, m; the wave's road
## home, and where the enemy tank stands in front; when the wave is told to
## pull back, and how long it has to fall back and dig in.
const RIDGE_M: float = 25.0
const CREST_Z: float = 150.0
const SLOPE_M: float = 400.0
const RIDGE_ROAD_M: float = 1500.0
const ENEMY_AT_M: float = 2000.0
const PULL_AT_S: float = 10.0
const FALL_BACK_MOST_S: float = 300.0
## A tank facing the enemy at its spot points within this of the way to it,
## degrees.
const FACING_DEG: float = 60.0
const JOINED_ON_M: float = 300.0
const JOINED_ON_S: float = 300.0
## The regrouping scene: the base's road, how long its first wave marches
## before it's hit, the places in its marching order of the tanks worn down
## and of those wrecked outright, how long its troops have to get home, and
## how far up the road the next wave takes them within how long.
const BASE_ROAD: Array = [[0.0, 2000.0], [0.0, -4000.0]]
const OUT_S: float = 150.0
const WORN_DOWN: Array = [2, 3, 9, 10]
const WRECKED: Array = [7, 8, 12, 13]
const HOME_MOST_S: float = 400.0
## (A long column's convoy is the last of it to get going: each vehicle
## waits for its gap behind the one ahead.)
const RIDE_OUT_M: float = 200.0
const RIDE_OUT_S: float = 300.0


func test_crews_bail_out() -> Dictionary:
	var r: Dictionary = _bail_outs(Vehicle, false)
	var never: Dictionary = _bail_outs(Vehicle, true)
	var lucky: Dictionary = _bail_outs(LuckyCrewVehicle, false)
	var joins: Dictionary = _crew_joins(true)
	var left: Dictionary = _crew_joins(false)
	var ok: bool = r.abandoned == [true, false, true, true] and r.wrecked == [true, true, true, true] \
			and r.crews == [4, 0, 4, 2] and r.beside_worst <= BESIDE_M and r.riders_off and r.riders_men == r.riders_full \
			and r.burning == 1 and r.replayed and r.rewound \
			and joins.joined and joins.went >= WENT_ON_M
	var caught_never: bool = never.crews == [0, 0, 0, 0]
	var caught_lucky: bool = lucky.crews[BIG] > 0
	var caught_left: bool = left.went < WENT_ON_M
	return {
		"name": "Crews bail out",
		"passed": ok and caught_never and caught_lucky and caught_left,
		"detail": ("a tank worn down by three hits, one wrecked by one, one carrying a rifle squad worn down by one and a supply truck worn down by two: abandoned %s, counted as lost %s, crews out %s (a tank's 4, a truck's 2), every crew within %.2f m of its place on its vehicle's left; the riders got off %s with %d of their %d men; %d burning (the one-hit wreck, not the abandoned ones); "
				+ "re-driven from a snapshot the state matched %s, rewound to %.2f s and re-driven %s; a crew that bailed out of a marching wave's tank joined it %s and went on with it %.0f m on foot in %.0f s (at least %.0f); "
				+ "controls: crews that never get out had %s out, a crew out of a one-hit wreck %d men out, and a wave that leaves its crew where it got out took it %.0f m, %s") % [
			r.abandoned, r.wrecked, r.crews, r.beside_worst, "yes" if r.riders_off else "NO", r.riders_men, r.riders_full,
			r.burning, "to the bit" if r.replayed else "NOT", REWIND_TICK / 120.0, "to the bit" if r.rewound else "NOT",
			"yes" if joins.joined else "NO", joins.went, MARCH_ON_S, WENT_ON_M,
			never.crews, lucky.crews[BIG], left.went,
			"all caught" if caught_never and caught_lucky and caught_left else "NOT all caught"],
	}


func test_home_rides_out_again() -> Dictionary:
	var r: Dictionary = _regroup(BaseCommand)
	var forgetful: Dictionary = _regroup(ForgetfulBaseCommand)
	var charging: Dictionary = _regroup(ChargingBaseCommand)
	var everyone: int = r.home_vehicles + r.home_squads
	var ok: bool = r.broke and r.all_home and r.crews_out > 0 and r.home_vehicles > 0 and r.home_squads > 0 \
			and r.took == everyone and r.cost == r.wave_cost and r.let_go and r.set_off and r.aboard == r.home_squads \
			and r.rode_out == everyone
	var caught_forgetful: bool = forgetful.took < forgetful.home_vehicles + forgetful.home_squads
	var caught_charging: bool = charging.cost > charging.wave_cost
	return {
		"name": "What gets home rides out again",
		"passed": ok and caught_forgetful and caught_charging,
		"detail": ("a wave hit %.0f s up its road, 4 of its tanks worn down (%d crews out) and 4 wrecked, broke %s and ran home: %d vehicles and %d squads (%d men) of it alive, all home %s%s; its base's next wave took %d of the %d along, its side's tickets falling %d (a wave costs %d), and the beaten wave was let go %s; "
				+ "the new wave set off %s with %d of the %d squads aboard and took %d of the %d at least %.0f m up its road within %.0f s%s; controls: a base that leaves them behind took %d of %d, and one that pays for them again spent %d, %s") % [
			OUT_S, r.crews_out, "yes" if r.broke else "NO", r.home_vehicles, r.home_squads, r.home_men, "yes" if r.all_home else "NO",
			"" if r.out.is_empty() else " (still out: %s)" % ", ".join(r.out),
			r.took, everyone, r.cost, r.wave_cost, "yes" if r.let_go else "NO",
			"yes" if r.set_off else "NO", r.aboard, r.home_squads, r.rode_out, everyone, RIDE_OUT_M, RIDE_OUT_S,
			"" if r.behind.is_empty() else " (behind: %s)" % ", ".join(r.behind),
			forgetful.took, forgetful.home_vehicles + forgetful.home_squads, charging.cost,
			"both caught" if caught_forgetful and caught_charging else "NOT both caught"],
	}


func test_smoke_hides_a_wave() -> Dictionary:
	var r: Dictionary = _screen({})
	var tall: Dictionary = _screen({"height_m": 200.0})
	var lasting: Dictionary = _screen({"burn_s": 1000.0})
	var press: float = PRESSES[0] / 120.0
	var ok: bool = r.lost_s >= 0.0 and r.lost_s - press <= SCREEN_UP_S and r.back_s - press >= SCREEN_THIN_S \
			and r.back_s - press <= SCREEN_GONE_S and r.jet_least >= JET_LIGHT and r.salvos == [1, 0, 0] and r.replayed
	var caught_tall: bool = tall.jet_least < JET_LIGHT
	var caught_lasting: bool = lasting.back_s < 0.0 or lasting.back_s - press > SCREEN_GONE_S
	return {
		"name": "Smoke hides a wave",
		"passed": ok and caught_tall and caught_lasting,
		"detail": ("a tank threw its smoke %.0f m in front of an enemy tank's crew: they lost it %.2f s after (at most %.0f) and had it in sight again %.1f s after (between %.0f and %.0f); a jet's line down to it from 1.5 km up over the enemy kept at least %.3f of its light (at least %.1f); its salvos left after each of three presses %s; re-driven from a snapshot the state matched %s; "
				+ "controls: a screen as tall as a wreck's smoke left the jet %.3f of the light, and one that never thins %s, %s") % [
			SCREEN_APART_M, r.lost_s - press, SCREEN_UP_S, r.back_s - press, SCREEN_THIN_S, SCREEN_GONE_S, r.jet_least, JET_LIGHT,
			r.salvos, "to the bit" if r.replayed else "NOT", tall.jet_least,
			"never let the crew see it again" if lasting.back_s < 0.0 else "let them see it again after %.1f s" % (lasting.back_s - press),
			"both caught" if caught_tall and caught_lasting else "NOT both caught"],
	}


func test_joins_the_next_wave_where_they_meet() -> Dictionary:
	var r: Dictionary = _join(BaseCommand)
	var apart: Dictionary = _join(ApartBaseCommand)
	var ok: bool = r.held and r.joined_s >= 0.0 and r.waves == 1 and r.took == r.both and r.cost == r.wave_cost \
			and r.went_on >= JOINED_ON_M
	var caught: bool = apart.waves > 1
	return {
		"name": "A wave joins the next where they meet",
		"passed": ok and caught,
		"detail": ("a wave holding a spot %.0f m up its road (dug in %s, %.0f s after it got there) was joined by its base's next wave %.0f s after it was sent, %.0f m short of its line: %d wave on the road then, with %d of the %d vehicles and squads of both, its side's tickets falling %d (a wave costs %d); it went on %.0f m past the spot in %.0f s (at least %.0f); control: a base whose waves never join had %d waves on the road, %s") % [
			r.spot, "yes" if r.held else "NO", r.held_s, r.joined_s, r.short_m, r.waves, r.took, r.both, r.cost, r.wave_cost,
			r.went_on, JOINED_ON_S, JOINED_ON_M, apart.waves, "caught" if caught else "NOT caught"],
	}


func test_falls_back_to_the_next_spot() -> Dictionary:
	var r: Dictionary = _falls_back(Column)
	var homeward: Dictionary = _falls_back(HomewardColumn)
	var smokeless: Dictionary = _falls_back(SmokelessColumn)
	var ok: bool = r.smoked == r.armoured and r.spot_z > CREST_Z and r.spot_hidden and r.held and r.dug_in \
			and r.seen == 0 and r.facing == r.tanks and r.lost == 0
	var caught_homeward: bool = not homeward.held
	var caught_smokeless: bool = smokeless.smoked == 0
	return {
		"name": "A beaten wave falls back to the next spot",
		"passed": ok and caught_homeward and caught_smokeless,
		"detail": ("a wave on the forward slope of a %.0f m ridge, told to pull back with an enemy tank %.0f m out: %d of its %d armoured vehicles threw their smoke; it fell back to a spot %.0f m behind its line (the crest %.0f m behind), hidden from the enemy's eyes %s, set up and dug in there %s %.0f s after it was told, %d of its %d tanks facing the enemy (within %.0f degrees), %d of it in the enemy crew's sight at the end and %d lost; "
				+ "controls: a wave that finds no spot held one %s (it went home), and one whose crews never throw smoke threw %d, %s") % [
			RIDGE_M, ENEMY_AT_M, r.smoked, r.armoured, r.spot_z, CREST_Z, "yes" if r.spot_hidden else "NO",
			"yes" if r.held and r.dug_in else "NO", r.held_s, r.facing, r.tanks, FACING_DEG, r.seen, r.lost,
			"NO" if not homeward.held else "yes", smokeless.smoked,
			"both caught" if caught_homeward and caught_smokeless else "NOT both caught"],
	}


## The falling-back scene, the wave led by `script`: how many of its armoured
## vehicles threw smoke, of how many; where its spot was (m behind its line)
## and whether the enemy's eyes see a vehicle's top there; whether it holds
## the spot and dug in, and how long after it was told; how many of its tanks
## face the enemy, of how many; how many of it the enemy crew had in sight at
## the end; and how many it lost.
static func _falls_back(script: GDScript) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain2.new()
	_ridge(world.terrain)
	world.structures.configure({})
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var sight_numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var held: Array = HopeTest._held_places(march)
	var unit: RefCounted = HopeTest._unit(world, march, sight_numbers, [[0.0, RIDGE_ROAD_M], [0.0, 0.0]], RIDGE_ROAD_M,
			held[1], 0, HopeTest.Role.HOLDS, script, held[0])
	var column: RefCounted = unit.column
	# Its platoon on foot in the line, each squad between its pair's tanks.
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
	column.give_hope(DataFiles.load_json(HOPE_FILE), 11)
	var enemy: int = world.add_vehicle("tank", 0.0, -ENEMY_AT_M, PI, 1)
	var enemy_sight: RefCounted = Sight.new().configure("tank", sight_numbers)
	var r: Dictionary = {"smoked": 0, "armoured": 0, "spot_z": -INF, "spot_hidden": false, "held": false, "dug_in": false,
		"held_s": -1.0, "facing": 0, "tanks": 0, "seen": 0, "lost": 0}
	var salvos: Dictionary = {}
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var squad_drives: Array = []
	var pull_tick: int = roundi(PULL_AT_S * 120.0)
	var end_tick: int = pull_tick + roundi(FALL_BACK_MOST_S * 120.0)
	var tick: int = 0
	while tick < end_tick:
		column.look(world)
		if tick == pull_tick:
			for vehicle in column.vehicles:
				salvos[vehicle] = vehicle.smoke_left
			column._pull_back()
			if column.fall_back_to > -INF:
				r.spot_z = RIDGE_ROAD_M - column.fall_back_to
				var p: Vector2 = column._route_point(column.fall_back_to, 0.0)
				var top := Vector3(p.x, world.terrain.height_at(p.x, p.y) + float(march.fall_back_top_m), p.y)
				r.spot_hidden = world.terrain.first_hit(Sight.eyes_of(world.vehicles[enemy]), top) >= 0.0
		var out: Array = column.control()
		for i in out.size():
			drives[unit.indices[i]] = out[i]
		squad_drives.resize(world.squads.size())
		for k in squad_at.size():
			squad_drives[squad_at[k]] = column.squad_drives[k]
		world.step([], drives, squad_drives)
		enemy_sight.look(world, world.vehicles[enemy], 1)
		tick += 1
		if r.held_s < 0.0 and column.holding_spot and column.dug_in:
			r.held_s = (tick - pull_tick) / 120.0
	r.held = column.holding_spot
	r.dug_in = column.dug_in
	for i in column.vehicles.size():
		var vehicle: RefCounted = column.vehicles[i]
		if vehicle.wrecked:
			r.lost += 1
			continue
		if vehicle.smoke_salvos > 0:
			r.armoured += 1
			r.smoked += int(vehicle.smoke_left < salvos.get(vehicle, 0))
		if vehicle.id == "tank":
			r.tanks += 1
			r.facing += int(absf(rad_to_deg(wrapf(vehicle.heading, -PI, PI))) <= FACING_DEG)
		if enemy_sight.contacts.has(Sight.vehicle_key(unit.indices[i])) and enemy_sight.contacts[Sight.vehicle_key(unit.indices[i])].in_sight:
			r.seen += 1
	return r


## A low ridge running east and west on level ground GROUND_M above the sea:
## its crest RIDGE_M higher, CREST_Z behind the holding wave's line (z 0),
## each slope SLOPE_M long.
static func _ridge(terrain: RefCounted) -> void:
	terrain.cell_size = 10.0
	terrain.cells_x = 1
	terrain.cells_z = 900
	terrain.origin_x = 0.0
	terrain.origin_z = -6000.0
	var heights := PackedFloat32Array()
	for j in terrain.cells_z + 1:
		var z: float = terrain.origin_z + j * terrain.cell_size
		var u: float = (z - CREST_Z) / SLOPE_M
		var h: float = GROUND_M + (RIDGE_M * 0.5 * (1.0 + cos(PI * u)) if absf(u) < 1.0 else 0.0)
		heights.append(h)
		heights.append(h)
	terrain.heights = heights
	terrain._setup()


## The joining scene under a base command of `script`: where the first wave
## held its spot and whether it dug in, when the next wave joined it (s after
## it was sent, -1 for never) and how far short of the line its front was,
## how many waves were on the road after, how many of both waves' living
## vehicles and squads the one wave took, what the second wave cost, and how
## far past the spot the one wave went on.
static func _join(script: GDScript) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(GROUND_M)
	world.structures.configure({})
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var numbers: Dictionary = DataFiles.load_json(WAVES_FILE).duplicate(true)
	numbers.every_s = 1.0e9
	numbers.bases = {"base": {"side": 0, "tickets": 400, "routes": [{"road": "road", "from": "start"}]}}
	var base: RefCounted = script.new().configure("base", numbers, {"roads": {"road": {"points": BASE_ROAD}}}, march,
			DataFiles.load_json(SIGHTS_FILE), DataFiles.load_json(HOPE_FILE))
	var drives: Array = []
	var squad_drives: Array = []
	var r: Dictionary = {"spot": 0.0, "held": false, "held_s": -1.0, "joined_s": -1.0, "short_m": 0.0, "waves": 0, "took": 0, "both": 0,
		"cost": 0, "wave_cost": base.wave_cost(), "went_on": 0.0}
	for t in roundi(OUT_S * 120.0):
		_command(world, base, drives, squad_drives)
	var first: RefCounted = base.columns[0]
	var lead: float = -INF
	for i in first.vehicles.size():
		if first.roles[i] == first.Role.TANK:
			lead = maxf(lead, first.drivers[i].along)
	r.spot = lead
	first.fall_back_to = lead
	first._hold_spot()
	var held_by: int = world.tick + roundi(HOLD_MOST_S * 120.0)
	while world.tick < held_by and not first.dug_in:
		_command(world, base, drives, squad_drives)
	r.held = first.holding_spot and first.dug_in
	r.held_s = (world.tick - held_by) / 120.0 + HOLD_MOST_S
	var tickets: int = base.tickets
	base.next_tick = world.tick
	var sent: int = world.tick
	_command(world, base, drives, squad_drives)
	r.cost = tickets - base.tickets
	var everyone: Array = []
	for column in base.columns:
		for body in column.vehicles + column.squads:
			if not body.wrecked:
				everyone.append(body)
	r.both = everyone.size()
	var second: RefCounted = base.columns.back()
	while world.tick - sent < roundi(JOIN_MOST_S * 120.0) and base.columns.size() > 1:
		var front: float = BaseCommand._foremost(second)
		_command(world, base, drives, squad_drives)
		if base.columns.size() == 1:
			r.joined_s = (world.tick - sent) / 120.0
			r.short_m = r.spot - front
	r.waves = base.columns.size()
	if r.waves == 1:
		var one: RefCounted = base.columns[0]
		for body in everyone:
			r.took += int(one.vehicles.has(body) or one.squads.has(body))
		for t in roundi(JOINED_ON_S * 120.0):
			_command(world, base, drives, squad_drives)
		r.went_on = BaseCommand._foremost(one) - r.spot
	return r


## The smoke scene, its screen's numbers changed by `change` (for a control):
## when the enemy crew lost the tank and had it in sight again (s, -1 for
## never), the least light a jet's line down to it kept, its salvos left after
## each press, and whether a replay matched.
static func _screen(change: Dictionary) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(GROUND_M)
	world.structures.configure({})
	if not change.is_empty():
		var numbers: Dictionary = DataFiles.load_json(SCREENS_FILE).duplicate()
		numbers.merge(change, true)
		world.wind.smoke._screens = numbers
	world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	world.add_vehicle("tank", 0.0, -SCREEN_APART_M, PI, 1)
	var sight: RefCounted = Sight.new().configure("tank", DataFiles.load_json(SIGHTS_FILE))
	var start: PackedFloat64Array = world.snapshot()
	var record: Array = []
	var r: Dictionary = {"lost_s": -1.0, "back_s": -1.0, "jet_least": INF, "salvos": [], "replayed": false}
	var was_seen: bool = false
	for t in roundi(SCREEN_RUN_S * 120.0):
		var mine := DriveInput.new()
		if t in PRESSES:
			mine.buttons = DriveInput.SMOKE
		record.append(world.step([], [mine, DriveInput.new()]))
		if t - 1 in PRESSES:
			r.salvos.append(world.vehicles[0].smoke_left)
		sight.look(world, world.vehicles[1], 1)
		var seen: bool = sight.contacts.has("vehicle 0") and sight.contacts["vehicle 0"].in_sight
		if t > PRESSES[0]:
			if was_seen and not seen and r.lost_s < 0.0:
				r.lost_s = t / 120.0
			elif seen and not was_seen and r.lost_s >= 0.0 and r.back_s < 0.0:
				r.back_s = t / 120.0
		was_seen = seen
		if t >= PRESSES[0] and t < PRESSES[1]:
			r.jet_least = minf(r.jet_least, world.sight_through(JET_AT, Sight.eyes_of(world.vehicles[0]), world.tick))
	var end: PackedFloat64Array = world.snapshot()
	world.restore(start)
	for t in record.size():
		world.step_flat(record[t])
	r.replayed = world.snapshot() == end
	return r


## The regrouping scene under a base command of `script`: whether the first
## wave broke and all of it alive got home, what got home, what the next wave
## took along and what it cost, whether the beaten wave was let go, and
## whether the new wave set off with every squad that got home aboard and
## took how many of them RIDE_OUT_M up its road.
static func _regroup(script: GDScript) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(GROUND_M)
	world.structures.configure({})
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var numbers: Dictionary = DataFiles.load_json(WAVES_FILE).duplicate(true)
	numbers.every_s = 1.0e9
	numbers.bases = {"base": {"side": 0, "tickets": 400, "routes": [{"road": "road", "from": "start"}]}}
	var base: RefCounted = script.new().configure("base", numbers, {"roads": {"road": {"points": BASE_ROAD}}}, march,
			DataFiles.load_json(SIGHTS_FILE), DataFiles.load_json(HOPE_FILE))
	var drives: Array = []
	var squad_drives: Array = []
	var r: Dictionary = {"broke": false, "all_home": false, "out": [], "behind": [], "crews_out": 0, "home_vehicles": 0, "home_squads": 0,
		"home_men": 0, "took": 0, "cost": 0, "wave_cost": base.wave_cost(), "let_go": false, "set_off": false,
		"aboard": 0, "rode_out": 0}
	var tick: int = 0
	while tick < roundi(OUT_S * 120.0):
		_command(world, base, drives, squad_drives)
		tick += 1
	var first: RefCounted = base.columns[0]
	for i in WORN_DOWN:
		first.vehicles[i].take_hit((1.0 - 0.5 * first.vehicles[i].bail_share) * first.vehicles[i].strength)
	for i in WRECKED:
		first.vehicles[i].take_hit(1.2 * first.vehicles[i].strength)
	var home_by: int = tick + roundi(HOME_MOST_S * 120.0)
	while tick < home_by and not (first.broken and _all_home(base, first)):
		_command(world, base, drives, squad_drives)
		tick += 1
	r.broke = first.broken
	r.all_home = _all_home(base, first)
	r.out = []
	var road_start := Vector2(float(BASE_ROAD[0][0]), float(BASE_ROAD[0][1]))
	for body in first.vehicles + first.squads:
		if not body.wrecked and not base._home(first, body):
			r.out.append("%s %.0f m out" % [body.id, Vector2(body.position.x, body.position.z).distance_to(road_start)])
	var home: Array = []
	for body in first.vehicles + first.squads:
		if body.wrecked or not base._home(first, body):
			continue
		home.append(body)
		if "men" in body:
			r.home_squads += 1
			r.home_men += body.men
			if body.crew_of != null:
				r.crews_out += 1
		else:
			r.home_vehicles += 1
	# The next wave.
	var tickets: int = base.tickets
	base.next_tick = world.tick
	_command(world, base, drives, squad_drives)
	var next: RefCounted = base.columns.back()
	r.cost = tickets - base.tickets
	r.let_go = not base.columns.has(first)
	var starts: Dictionary = {}
	for body in home:
		r.took += int(next.vehicles.has(body) or next.squads.has(body))
		starts[body] = Vector2(body.position.x, body.position.z)
	for t in roundi(RIDE_OUT_S * 120.0):
		_command(world, base, drives, squad_drives)
		if not r.set_off and next._set_off:
			r.set_off = true
			for body in home:
				if "men" in body and body.riding >= 0:
					r.aboard += 1
	r.behind = []
	for body in home:
		if not body.wrecked and starts[body].y - body.position.z >= RIDE_OUT_M:
			r.rode_out += 1
		else:
			r.behind.append("%s %s %.0f m on%s" % [body.id, "riding" if "men" in body and body.riding >= 0 else "",
				starts[body].y - body.position.z, " (lost)" if body.wrecked else ""])
	return r


## One tick of a base command leading its waves: it sends what's due, its
## crews look, and the world steps on its controls.
static func _command(world: RefCounted, base: RefCounted, drives: Array, squad_drives: Array) -> void:
	base.update(world)
	drives.resize(world.vehicles.size())
	squad_drives.resize(world.squads.size())
	BaseCommand.look_all(world, [base])
	base.control(drives, squad_drives)
	world.step([], drives, squad_drives)


static func _all_home(base: RefCounted, column: RefCounted) -> bool:
	for body in column.vehicles + column.squads:
		if not body.wrecked and not base._home(column, body):
			return false
	return true


## The bail-out scene, its vehicles of `vehicle_script` (the one-hit tank's
## only, for a control), their crews never getting out if `never`: what was
## abandoned and wrecked, how many got out of each, how far the worst crew
## stood from its place, whether the riders got off and with how many men,
## how many wrecks burn, and whether a replay and a rewind matched.
static func _bail_outs(vehicle_script: GDScript, never: bool) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(GROUND_M)
	world.structures.configure({})
	var data: Dictionary = DataFiles.load_json(VEHICLES_FILE)
	for i in KINDS.size():
		var k: int = world.add_vehicle(KINDS[i], APART_M * i, 0.0, 0.0, 0)
		if i == BIG and vehicle_script != Vehicle:
			var original: RefCounted = world.vehicles[k]
			var control: RefCounted = vehicle_script.new().configure(KINDS[i], data[KINDS[i]])
			control.place(world, APART_M * i, 0.0, 0.0)
			if original.has_gun:
				control.arm(original.gun, original.shell_type if original.fires_shells else original.gun_type)
			control.cover_numbers = original.cover_numbers
			control.stock_shells = original.stock_shells
			control.stock_rounds = original.stock_rounds
			world.vehicles[k] = control
		if never:
			world.vehicles[k].bail_share = 0.0
	var riders: int = world.add_squad("rifle_squad", APART_M * RIDDEN, 0.0, 0.0, 0)
	world.squad_ride(riders, RIDDEN, world.vehicles[RIDDEN].seats[0])
	var full: int = world.squads[riders].men
	# Where each crew should stand: beside its vehicle on its left, as the
	# vehicle stood when its crew got out (they stand still, no one drives).
	var places: Array = []
	for i in KINDS.size():
		var v: RefCounted = world.vehicles[i]
		var right := Vector3(cos(v.heading), 0.0, sin(v.heading))
		places.append(v.position - right * (v.half.x + 2.0))
	var start: PackedFloat64Array = world.snapshot()
	var record: Array = []
	var middle: PackedFloat64Array
	for t in BAIL_TICKS:
		_hit(world, t)
		if t == REWIND_TICK:
			middle = world.snapshot()
		record.append(world.step([], [], []))
	var end: PackedFloat64Array = world.snapshot()
	var r: Dictionary = {"abandoned": [], "wrecked": [], "crews": [], "beside_worst": 0.0, "riders_full": full,
		"riders_men": world.squads[riders].men, "riders_off": world.squads[riders].riding < 0,
		"burning": world.wind.smoke.count()}
	for i in KINDS.size():
		var v: RefCounted = world.vehicles[i]
		r.abandoned.append(v.abandoned)
		r.wrecked.append(v.wrecked)
		var men: int = 0
		for squad in world.squads:
			if squad.crew_of == v:
				men += squad.men
				var off := Vector2(squad.position.x - places[i].x, squad.position.z - places[i].z)
				r.beside_worst = maxf(r.beside_worst, off.length())
		r.crews.append(men)
	# Re-driven from the start, and rewound to between the hits.
	world.restore(start)
	for t in BAIL_TICKS:
		_hit(world, t)
		world.step_flat(record[t])
	r.replayed = world.snapshot() == end
	world.restore(middle)
	for t in range(REWIND_TICK, BAIL_TICKS):
		if t != REWIND_TICK:
			_hit(world, t)
		world.step_flat(record[t])
	r.rewound = world.snapshot() == end
	return r


static func _hit(world: RefCounted, t: int) -> void:
	for hit in HITS.get(t, []):
		var v: RefCounted = world.vehicles[hit[0]]
		v.take_hit(float(hit[1]) * v.strength)


## A wave of MARCH_KINDS marching up a straight road on level ground, its
## tank MARCH_HIT worn down to its bail line MARCH_HIT_S in, its crew taken in
## as the bases do if `take`: whether it joined the wave, and how far it
## went along the road on foot in MARCH_ON_S after.
static func _crew_joins(take: bool) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(GROUND_M)
	world.structures.configure({})
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var members: Array = []
	for i in MARCH_KINDS.size():
		var k: int = world.add_vehicle(MARCH_KINDS[i], 0.0, 40.0 * i, 0.0, 0)
		members.append(world.vehicles[k])
	var column: RefCounted = Column.new()
	column.form(members, [[0.0, 100.0], [0.0, -MARCH_ROAD_M]], march, DataFiles.load_json(SIGHTS_FILE), 0)
	column.give_hope(DataFiles.load_json(HOPE_FILE), 7)
	var columns: Array = [column]
	var squad_at: Array = [[]]
	var seen: int = 0
	var drives: Array = []
	var squad_drives: Array = []
	var crew: RefCounted = null
	var from: Vector3
	var hit_tick: int = roundi(MARCH_HIT_S * 120.0)
	for t in roundi((MARCH_HIT_S + MARCH_ON_S) * 120.0):
		if t == hit_tick:
			var hit: RefCounted = members[MARCH_HIT]
			hit.take_hit((1.0 - 0.5 * hit.bail_share) * hit.strength)
		if take:
			seen = BaseCommand.take_crews(world, columns, squad_at, seen)
		column.look(world)
		drives.resize(world.vehicles.size())
		var out: Array = column.control()
		for i in out.size():
			drives[i] = out[i]
		squad_drives.resize(world.squads.size())
		for k in squad_at[0].size():
			squad_drives[squad_at[0][k]] = column.squad_drives[k]
		world.step([], drives, squad_drives)
		if crew == null:
			for squad in world.squads:
				if squad.crew_of == members[MARCH_HIT]:
					crew = squad
					from = squad.position
	var went: float = 0.0
	if crew != null:
		went = from.z - crew.position.z
	return {"joined": crew != null and column.squads.has(crew), "went": went}
