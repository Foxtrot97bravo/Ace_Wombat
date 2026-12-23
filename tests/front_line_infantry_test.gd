## Prototype missions, Front Line's infantry (Front Line piece 12;
## sim/bodies/squad.gd, data/ground/squads.json): a squad of ten men, one
## body with a head count, moving only through its own controls.
##
## Squads walk, ride and get off as men do: on the level a squad walks at its
## walking pace and runs at its running pace; a slope changes its pace as a
## walker's (Tobler's hiking rule: up a 1 in 10 at about 70 percent, down a 1
## in 20 at about 119); it won't climb ground steeper than its steepest, and
## it stops at the shore. Riding a tank that drives off, with its get-off
## button held, it stays on while the tank is faster than get_off_m_s and
## gets off once it isn't, beside the tank on the side it sat; on foot beside
## a vehicle of its own side going no faster, with a seat free, it gets on
## with its get-on button, but not on a faster one, an enemy's, or one whose
## seat is taken. Its replay matches to the bit. Control: a squad that walks
## as fast up any slope, climbs anything, walks into the sea and jumps off at
## any speed (careless_squad.gd) is caught.
##
## Caught in the open (the gate): in 100 scripted strikes, a heavy bomb on a
## squad running bunched in the open kills at least three times as many men
## as the same bomb on that squad spread out in cover. The squad runs at its
## running pace in close order, or stands spread out in open order gone to
## ground; each strike bursts at its own point near the squad's middle, the
## same 100 points for both (spread evenly over a disc STRIKE_M wide, as a
## stick of bombs scatters), through the world: the bomb falls, bursts, and
## its blast kills whom it reaches. Control: a squad whose men die as if in
## the open whatever they do and who stay bunched (exposed_squad.gd) is
## caught.
##
## Crews see men only close in: a tank's crew on level ground sees an enemy
## squad standing in the open at 950 m but not at 1050 (men show about a
## fifth of a fighter's size, so the True Star's 5 km for a fighter is about
## 1 km for them), and gone to ground at 280 m but not at 330; a squad riding
## an enemy tank 500 m off it sees only as the tank; and a squad's men see an
## enemy tank as far as a tank's crew does (3.9 km, not 4.0). Control: a squad
## that shows as much as a tank (showy_squad.gd) is seen past both and
## caught.
##
## Anti-tank weapons hit as the gunner lays them (gunner.gd, used as it is,
## measured from outside): a squad with a recoilless rifle wrecks a supply
## truck, a scout car and an anti-air vehicle crossing side-on 300 m off,
## each with one hit, and puts a tank standing side-on out of the fight with
## one, the hit leaving it so worn down that its crew bails out and leaves it
## (Front Line piece 13's bail-outs; before them it took two); one with a
## one-shot launcher wrecks a scout car 150 m off with its one rocket. A
## tank's front turns them: a tank facing the recoilless rifle 300 m off
## takes all six rounds and is not wrecked, and facing the launcher 150 m off
## it takes only the rocket's front share. Neither fires at a target beyond
## its reach (600 m and 300 m off), nor on the run. Control: rounds a tank's
## front doesn't turn wreck the tank facing the recoilless rifle, caught.
##
## Squads fight on foot from cover to cover (column.gd): a wave marching on
## level ground with its platoon riding as the base command puts it on (two
## squads on tanks, two in trucks), told of the enemy ahead, sets up and
## bounds on for FIGHT_ON_FOOT_S. Every squad gets off, each only once its
## vehicle has stopped within drop_m of its place in the line, and gets to
## its place, midway between the two tanks of its pair; the squads bound in
## their pairs, never both of a pair on the move for the next line at once
## (closing up at their places first, a squad catching up may run while the
## other does); the line moves up only once every pair of squads is up at its
## places (or stuck, none of it getting nearer for stall_s); and a squad that
## has stood still longer than it takes to go to ground has always gone to
## ground. Controls: a wave whose squads never get off, one whose squads run
## up two at a time and one whose line moves up without waiting for them are
## each caught.
##
## The hope counts men (hope.gd): in a wave of 20 vehicles and four squads of
## ten, losing a squad's ten men drops its hope as much as losing a vehicle
## (each man man_share of one); with its losses dropping no hope, it breaks on
## its losses with its men counted (with 30 men gone, at the vehicle that
## takes its losses past its break share of 20 vehicles and 40 men); and an
## enemy squad its men see running lifts its hope by rout_rise, once.
## Control: a hope blind to infantry (infantry_blind_hope.gd) is caught.
##
## The wave takes its squads along: two waves set up 1.2 km apart as in the
## pursuit test (front_line_waves_test.gd), the first with its four squads
## on foot in its line at their places, gone to ground; the second breaks 20 s
## in. The first chases at once, and its squads get on its convoy's trucks
## while the tanks go on (no squad still on foot once the chase is over), and
## when its fight is over it drives on with every squad aboard. Control: a
## wave that leaves its squads on foot (footslogging_column.gd) drives on
## without them, caught.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Squad = preload("res://sim/bodies/squad.gd")
const CarelessSquad = preload("res://tests/controls/careless_squad.gd")
const ExposedSquad = preload("res://tests/controls/exposed_squad.gd")
const ShowySquad = preload("res://tests/controls/showy_squad.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Gunner = preload("res://sim/pilots/gunner.gd")
const Column = preload("res://sim/pilots/column.gd")
const SquadLeader = preload("res://sim/pilots/squad_leader.gd")
const RidingOnColumn = preload("res://tests/controls/riding_on_column.gd")
const LockstepSquadsColumn = preload("res://tests/controls/lockstep_squads_column.gd")
const ImpatientLineColumn = preload("res://tests/controls/impatient_line_column.gd")
const Hope = preload("res://sim/pilots/hope.gd")
const InfantryBlindHope = preload("res://tests/controls/infantry_blind_hope.gd")
const FootsloggingColumn = preload("res://tests/controls/footslogging_column.gd")
const HopeTest = preload("res://tests/front_line_hope_test.gd")
const WavesTest = preload("res://tests/front_line_waves_test.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_squads_walk_and_ride_as_men_do",
	"test_caught_in_the_open",
	"test_crews_see_men_only_close_in",
	"test_anti_tank_weapons_hit_as_laid",
	"test_squads_fight_on_foot",
	"test_hope_counts_men",
	"test_wave_takes_its_squads_along",
]

const SQUADS_FILE: String = "res://data/ground/squads.json"
## Paces are measured after this long at a steady throttle, s.
const PACE_S: float = 20.0
## A pace on the level agrees within this share; a slope's share of the
## level pace within this much of Tobler's.
const LEVEL_AGREE: float = 0.01
const SLOPE_AGREE: float = 0.02
## The slopes measured: up, down, and steeper than a squad's steepest.
const UP: float = 0.1
const DOWN: float = -0.05
const TOO_STEEP: float = 0.7
## Off a vehicle, a squad lands this near where it should, m.
const OFF_AGREE_M: float = 0.2
## A squad stops this near the shore, m.
const SHORE_AGREE_M: float = 3.0
## Caught in the open: how many strikes, the disc their bursts are spread
## over (its radius, m), how long a squad gets to run or settle first (s),
## and how many times as many men the bunched squad in the open must lose.
const STRIKES: int = 100
const STRIKE_M: float = 60.0
const SETTLE_S: float = 15.0
const OPEN_TIMES: float = 3.0
## Crews see men only close in: the ranges tried, m, each side of where
## eyes reach for men standing, men gone to ground and a tank.
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const STANDING_M: Array = [950.0, 1050.0]
const DOWN_M: Array = [280.0, 330.0]
const TANK_M: Array = [3900.0, 4000.0]
const RIDING_M: float = 500.0
## Anti-tank weapons: the ranges, m, and the crossing speed, m/s; a duel
## lasts at most this long, s.
const RECOILLESS_M: float = 300.0
const LAUNCHER_M: float = 150.0
const BEYOND_RECOILLESS_M: float = 600.0
const BEYOND_LAUNCHER_M: float = 300.0
const CROSSING_M_S: float = 8.0
const DUEL_S: int = 80
## Squads fight on foot: the march numbers, how long the wave is watched, s,
## how far ahead of its lead the enemy is reported, m, and how far back of
## its lead each vehicle starts, one after another, m. A squad moving faster
## than this is on the move, m/s; one this near its place is at it, m.
const COLUMNS_FILE: String = "res://data/ground/columns.json"
const FIGHT_ON_FOOT_S: int = 600
const ENEMY_AHEAD_M: float = 2500.0
const BUNCHED_M: float = 25.0
const MOVING_M_S: float = 0.3
const AT_PLACE_M: float = SquadLeader.THERE_M + 0.5
## The hope counts men: the hope numbers, and how many of its men a wave
## loses before it loses vehicles one by one.
const HOPE_FILE: String = "res://data/ground/hope.json"
const MEN_FIRST: int = 30
## The wave takes its squads along: it's watched until it drives on or digs
## in, or this long, s.
const ALONG_MOST_S: int = 600


## Ground in one long ramp rising `slope` m per m northward (toward -z), or
## level for 0, `base` m up at z = 0; sea north of a line, if given.
static func ramp(slope: float, sea_north_of: float = -INF, base: float = 300.0) -> RefCounted:
	var terrain: RefCounted = Terrain.new()
	terrain.cells_x = 1
	terrain.cells_z = 40
	terrain.cell_size = 50.0
	terrain.origin_x = -1000.0
	terrain.origin_z = -1000.0
	terrain.heights = PackedFloat32Array()
	for j in terrain.cells_z + 1:
		var z: float = terrain.origin_z + j * terrain.cell_size
		var h: float = 0.0 if z < sea_north_of else base - slope * z
		terrain.heights.append(h)
		terrain.heights.append(h)
	terrain._setup()
	return terrain


static func world_on(terrain: RefCounted) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = terrain
	world.structures.configure({})
	return world


## A squad of a kind on foot at a point, facing a heading, on a side, from a
## squad script (a control in place of squad.gd's). Returns its place in the
## world's squads.
static func squad(world: RefCounted, kind: String, x: float, z: float, heading: float, side: int,
		script: GDScript = Squad) -> int:
	var k: int = world.add_squad(kind, x, z, heading, side)
	if script != Squad:
		var data: Dictionary = DataFiles.load_json(SQUADS_FILE)
		var original: RefCounted = world.squads[k]
		var control: RefCounted = script.new().configure(kind, data[kind], data)
		control.side = side
		control.place(world, x, z, heading)
		if original.has_gun:
			control.arm(original.gun, original.shell_type)
		world.squads[k] = control
	return k


static func walking(throttle: float, buttons: int = 0) -> RefCounted:
	var drive := DriveInput.new()
	drive.throttle = throttle
	drive.buttons = buttons
	return drive


## A squad's pace after PACE_S at a throttle, heading north up a ramp (or
## south, `heading` PI, down it), m/s; and how far it went.
static func pace(script: GDScript, slope: float, throttle: float, heading: float = 0.0) -> Vector2:
	var world: RefCounted = world_on(ramp(slope))
	var k: int = squad(world, "rifle_squad", 0.0, 0.0, heading, 0, script)
	var drive: RefCounted = walking(throttle)
	for t in roundi(PACE_S * SimConstants.TICK_RATE):
		world.step([], [], [drive])
	var body: RefCounted = world.squads[k]
	return Vector2(body.speed, Vector2(body.position.x, body.position.z).length())


## Everything the first test measures, for a squad script.
static func _walk_and_ride(script: GDScript) -> Dictionary:
	var numbers: Dictionary = DataFiles.load_json(SQUADS_FILE).rifle_squad
	var out: Dictionary = {}
	out.walk = pace(script, 0.0, 0.5).x
	out.run = pace(script, 0.0, 1.0).x
	out.up = pace(script, UP, 0.5).x / out.walk
	out.down = pace(script, DOWN, 0.5).x / out.walk
	out.steep_moved = pace(script, TOO_STEEP, 0.5).y
	out.walk_kmh = float(numbers.walk_kmh)
	out.run_kmh = float(numbers.run_kmh)
	# The shore: low land 2 m up to z = -200, then the sea from the next row
	# (where the ground falls to half a metre, z = -237.5).
	var world: RefCounted = world_on(ramp(0.0, -200.0, 2.0))
	var k: int = squad(world, "rifle_squad", 0.0, 0.0, 0.0, 0, script)
	var drive: RefCounted = walking(1.0)
	out.wet = 0
	for t in 120 * SimConstants.TICK_RATE:
		world.step([], [], [drive])
		var body: RefCounted = world.squads[k]
		if world.structures.surface_at(body.position.x, body.position.z, world.terrain)[1] == "sea":
			out.wet += 1
	out.shore_gap = absf(world.squads[k].position.z - (-200.0 - 50.0 * 1.5 / 2.0))
	_ride(script, out)
	_get_on(script, out)
	return out


## A tank drives off with the squad riding its deck, then brakes, the squad
## holding its get-off button from when it starts braking; then the same
## again from a snapshot, replayed.
static func _ride(script: GDScript, out: Dictionary) -> void:
	var numbers: Dictionary = DataFiles.load_json(SQUADS_FILE).rifle_squad
	var world: RefCounted = world_on(ramp(0.0))
	var v: int = world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	var k: int = squad(world, "rifle_squad", 0.0, 0.0, 0.0, 0, script)
	var tank: RefCounted = world.vehicles[v]
	world.squad_ride(k, v, tank.seats[0])
	var start: PackedFloat64Array = world.snapshot()
	var go := DriveInput.new()
	go.throttle = 1.0
	var stop := DriveInput.new()
	stop.brake = 1.0
	var sit: RefCounted = walking(0.0)
	var off: RefCounted = walking(0.0, DriveInput.GET_OFF)
	var record: Array = []
	out.got_off_at_m_s = -1.0
	out.top_m_s = 0.0
	out.off_side = INF
	for t in 40 * SimConstants.TICK_RATE:
		var braking: bool = t >= 20 * SimConstants.TICK_RATE
		var riding: bool = world.squads[k].riding >= 0
		record.append(world.step([], [stop if braking else go], [off if braking else sit]))
		out.top_m_s = maxf(out.top_m_s, tank.speed)
		if riding and world.squads[k].riding < 0 and out.got_off_at_m_s < 0.0:
			out.got_off_at_m_s = tank.speed
			var body: RefCounted = world.squads[k]
			var right := Vector3(cos(tank.heading), 0.0, sin(tank.heading))
			out.off_side = (body.position - tank.position).dot(right)
	out.get_off_m_s = float(numbers.get_off_m_s)
	out.off_side_should = tank.half.x + Squad.OFF_SIDE_M
	var end: PackedFloat64Array = world.snapshot()
	world.restore(start)
	for flat in record:
		world.step_flat(flat)
	out.replays = world.snapshot() == end


## Getting on, with the get-on button held beside: a stopped tank of its own
## side; one of its own side once it's driving at speed (from 5 s in), then
## braking to a stop (from 10 s); an enemy's stopped tank; and a stopped tank
## of its own whose seat another squad rides.
static func _get_on(script: GDScript, out: Dictionary) -> void:
	var numbers: Dictionary = DataFiles.load_json(SQUADS_FILE).rifle_squad
	var world: RefCounted = world_on(ramp(0.0))
	var own: int = world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	var moving: int = world.add_vehicle("tank", 100.0, 0.0, 0.0, 0)
	var enemy: int = world.add_vehicle("tank", 200.0, 0.0, 0.0, 1)
	var full: int = world.add_vehicle("tank", 300.0, 0.0, 0.0, 0)
	var a: int = squad(world, "rifle_squad", 4.0, 0.0, 0.0, 0, script)
	var b: int = squad(world, "rifle_squad", 104.0, 0.0, 0.0, 0, script)
	var c: int = squad(world, "rifle_squad", 204.0, 0.0, 0.0, 0, script)
	var d: int = squad(world, "rifle_squad", 304.0, 0.0, 0.0, 0, script)
	var rider: int = squad(world, "rifle_squad", 300.0, 0.0, 0.0, 0, script)
	world.squad_ride(rider, full, world.vehicles[full].seats[0])
	var on: RefCounted = walking(0.0, DriveInput.GET_ON)
	var drives: Array = [null, DriveInput.new(), null, null]
	drives[1].throttle = 1.0
	var squad_drives: Array = []
	for k in world.squads.size():
		squad_drives.append(on if k != rider else null)
	var later: RefCounted = walking(0.0)
	squad_drives[b] = later
	out.boarded_at_m_s = -1.0
	out.fast_boarded = false
	for t in 30 * SimConstants.TICK_RATE:
		if t == 5 * SimConstants.TICK_RATE:
			later.buttons = DriveInput.GET_ON
		if t == 10 * SimConstants.TICK_RATE:
			drives[1].throttle = 0.0
			drives[1].brake = 1.0
		# Squad b keeps beside the moving tank until it gets on.
		var tank: RefCounted = world.vehicles[moving]
		if world.squads[b].riding < 0:
			world.squads[b].place(world, tank.position.x + 4.0, tank.position.z, tank.heading)
		world.step([], drives, squad_drives)
		if world.squads[b].riding == moving and out.boarded_at_m_s < 0.0:
			out.boarded_at_m_s = tank.speed
		if world.squads[b].riding >= 0 and out.boarded_at_m_s > float(numbers.get_off_m_s):
			out.fast_boarded = true
	out.on_own = world.squads[a].riding == own
	out.on_enemy = world.squads[c].riding >= 0
	out.on_full = world.squads[d].riding >= 0


static func _walks_and_rides(r: Dictionary) -> Dictionary:
	var tobler_up: float = exp(-Squad.TOBLER_K * absf(UP + Squad.TOBLER_OFF)) / exp(-Squad.TOBLER_K * Squad.TOBLER_OFF)
	var tobler_down: float = exp(-Squad.TOBLER_K * absf(DOWN + Squad.TOBLER_OFF)) / exp(-Squad.TOBLER_K * Squad.TOBLER_OFF)
	return {
		"level": absf(r.walk * 3.6 / r.walk_kmh - 1.0) <= LEVEL_AGREE and absf(r.run * 3.6 / r.run_kmh - 1.0) <= LEVEL_AGREE,
		"slopes": absf(r.up / tobler_up - 1.0) <= SLOPE_AGREE and absf(r.down / tobler_down - 1.0) <= SLOPE_AGREE,
		"steep": r.steep_moved < 1.0,
		"shore": r.wet == 0 and r.shore_gap <= SHORE_AGREE_M,
		"off": r.top_m_s > r.get_off_m_s and r.got_off_at_m_s >= 0.0 and r.got_off_at_m_s <= r.get_off_m_s
			and absf(r.off_side - r.off_side_should) <= OFF_AGREE_M,
		"on": r.on_own and not r.fast_boarded and r.boarded_at_m_s >= 0.0 and r.boarded_at_m_s <= r.get_off_m_s
			and not r.on_enemy and not r.on_full,
		"replays": r.replays,
		"tobler_up": tobler_up,
		"tobler_down": tobler_down,
	}


## The men a heavy bomb kills in STRIKES strikes on a squad from a script,
## running bunched in the open or spread out in cover: each strike from the
## same moment (a snapshot), the bomb let go two metres above its point,
## falling at 100 m/s. Returns [men killed, the squad's spread, its cover].
static func _strikes(script: GDScript, in_cover: bool) -> Array:
	var world: RefCounted = world_on(ramp(0.0))
	var k: int = squad(world, "rifle_squad", 0.0, 0.0, 0.0, 0, script)
	var drive: RefCounted = walking(0.0, DriveInput.COVER | DriveInput.SPREAD) if in_cover else walking(1.0)
	for t in roundi(SETTLE_S * SimConstants.TICK_RATE):
		world.step([], [], [drive])
	var body: RefCounted = world.squads[k]
	var settled: Array = [body.spread, body.covered]
	var start: PackedFloat64Array = world.snapshot()
	var heavy: int = world.bomb_type_index("heavy_bomb")
	var killed: int = 0
	for n in STRIKES:
		world.restore(start)
		# Spread evenly over the disc, a sunflower's seeds.
		var r: float = STRIKE_M * sqrt((float(n) + 0.5) / float(STRIKES))
		var a: float = float(n) * PI * (3.0 - sqrt(5.0))
		var at: Vector3 = world.squads[k].position + Vector3(r * cos(a), 2.0, r * sin(a))
		world.drop_bomb(heavy, -1, at, Vector3(0.0, -100.0, 0.0))
		for t in 30:
			world.step([], [], [drive])
			for end in world.bomb_ends:
				killed += int(end.damage.get("squads", {}).get(k, 0))
			if world.bombs.is_empty():
				break
	return [killed, settled[0], settled[1]]


func test_caught_in_the_open() -> Dictionary:
	var open: Array = _strikes(Squad, false)
	var cover: Array = _strikes(Squad, true)
	var c_open: Array = _strikes(ExposedSquad, false)
	var c_cover: Array = _strikes(ExposedSquad, true)
	var times: float = float(open[0]) / maxf(float(cover[0]), 1.0)
	var c_times: float = float(c_open[0]) / maxf(float(c_cover[0]), 1.0)
	var passed: bool = cover[0] > 0 and float(open[0]) >= OPEN_TIMES * float(cover[0])
	var caught: bool = float(c_open[0]) < OPEN_TIMES * float(c_cover[0])
	return {
		"name": "Caught in the open",
		"passed": passed and caught,
		"detail": "in %d strikes of a heavy bomb spread over %.0f m around a squad's middle, a squad running bunched in the open (%.1f m spread) lost %d men and the same squad spread out in cover (%.1f m spread, %.2f gone to ground) %d: %.2f times as many (at least %.0f); control: a squad that dies as if in the open and stays bunched lost %d and %d, %.2f times as many, %s" % [
			STRIKES, STRIKE_M, open[1], open[0], cover[1], cover[2], cover[0], times, OPEN_TIMES,
			c_open[0], c_cover[0], c_times, "caught" if caught else "NOT CAUGHT"],
	}


## Whether a tank's crew at the origin, looking north for LOOK_S, has an enemy
## squad from a script `distance` m away spotted and in sight: standing, or
## gone to ground first.
static func _crew_sees_squad(script: GDScript, distance: float, gone_to_ground: bool) -> bool:
	var world: RefCounted = world_on(ramp(0.0))
	var v: int = world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)
	var k: int = squad(world, "rifle_squad", 0.0, -distance, PI, 1, script)
	var drive: RefCounted = walking(0.0, DriveInput.COVER if gone_to_ground else 0)
	for t in 5 * SimConstants.TICK_RATE:
		world.step([], [], [drive])
	var sight: RefCounted = Sight.new().configure("tank", DataFiles.load_json(SIGHTS_FILE))
	for t in 3 * SimConstants.TICK_RATE:
		sight.look(world, world.vehicles[v], 0)
		world.step([], [], [drive])
	var seen: Variant = sight.contacts.get(Sight.squad_key(k))
	return seen != null and seen.in_sight and seen.get("spotted", false)


## What a sight sees looking north for 3 s at an enemy tank `distance` m
## away, a squad riding it: [the tank spotted and in sight, its riders a
## contact of their own], from a tank's crew or (`from_squad`) a squad's men.
static func _sees_tank(distance: float, from_squad: bool) -> Array:
	var world: RefCounted = world_on(ramp(0.0))
	var t: int = world.add_vehicle("tank", 0.0, -distance, PI, 1)
	var riders: int = squad(world, "rifle_squad", 0.0, -distance, PI, 1)
	world.squad_ride(riders, t, world.vehicles[t].seats[0])
	var body: RefCounted
	if from_squad:
		body = world.squads[squad(world, "rifle_squad", 0.0, 0.0, 0.0, 0)]
	else:
		body = world.vehicles[world.add_vehicle("tank", 0.0, 0.0, 0.0, 0)]
	var sight: RefCounted = Sight.new().configure(body.id, DataFiles.load_json(SIGHTS_FILE))
	for n in 3 * SimConstants.TICK_RATE:
		sight.look(world, body, 0)
		world.step([], [], [])
	var seen: Variant = sight.contacts.get(Sight.vehicle_key(t))
	return [seen != null and seen.in_sight and seen.get("spotted", false), sight.contacts.has(Sight.squad_key(riders))]


func test_crews_see_men_only_close_in() -> Dictionary:
	var standing: Array = [_crew_sees_squad(Squad, STANDING_M[0], false), _crew_sees_squad(Squad, STANDING_M[1], false)]
	var down: Array = [_crew_sees_squad(Squad, DOWN_M[0], true), _crew_sees_squad(Squad, DOWN_M[1], true)]
	var riding: Array = _sees_tank(RIDING_M, false)
	var men: Array = [_sees_tank(TANK_M[0], true)[0], _sees_tank(TANK_M[1], true)[0]]
	var crew: Array = [_sees_tank(TANK_M[0], false)[0], _sees_tank(TANK_M[1], false)[0]]
	var c_standing: bool = _crew_sees_squad(ShowySquad, STANDING_M[1], false)
	var c_down: bool = _crew_sees_squad(ShowySquad, DOWN_M[1], true)
	var passed: bool = standing[0] and not standing[1] and down[0] and not down[1] and riding[0] and not riding[1] \
			and men[0] and not men[1] and crew[0] and not crew[1]
	var caught: bool = c_standing and c_down
	var say: Callable = func(seen: bool) -> String: return "seen" if seen else "not seen"
	return {
		"name": "Crews see men only close in",
		"passed": passed and caught,
		"detail": "a tank's crew saw a squad standing in the open at %.0f m %s and at %.0f m %s; gone to ground at %.0f m %s and at %.0f m %s; a squad riding an enemy tank %.0f m off: the tank %s, its riders %s as a squad of their own; a squad's men saw an enemy tank at %.0f m %s and at %.0f m %s (a tank's crew: %s, %s); control: a squad that shows as much as a tank was %s standing at %.0f m and %s gone to ground at %.0f m, %s" % [
			STANDING_M[0], say.call(standing[0]), STANDING_M[1], say.call(standing[1]),
			DOWN_M[0], say.call(down[0]), DOWN_M[1], say.call(down[1]),
			RIDING_M, say.call(riding[0]), "never seen" if not riding[1] else "SEEN",
			TANK_M[0], say.call(men[0]), TANK_M[1], say.call(men[1]), say.call(crew[0]), say.call(crew[1]),
			say.call(c_standing), STANDING_M[1], say.call(c_down), DOWN_M[1], "caught" if caught else "NOT CAUGHT"],
	}


## One duel: a squad of a kind at the origin facing north, its weapon laid
## by a gunner through its men's sight; a target of a kind `range_m` north of
## it, side-on facing east (crossing its front at `crossing` m/s from a little
## west, or standing), or head-on facing it. `armour` false strips the round
## of what a tank's front turns (the control); `running` keeps the squad
## running. Returns {shots, hits, damage, wrecked}.
static func duel(kind: String, target_kind: String, range_m: float, crossing: float, head_on: bool,
		armour: bool = true, running: bool = false) -> Dictionary:
	var world: RefCounted = world_on(ramp(0.0))
	var t: int = world.add_vehicle(target_kind, 0.0 if head_on else -crossing * 15.0, -range_m,
			PI if head_on else PI * 0.5, 1)
	var k: int = squad(world, kind, 0.0, 0.0, PI * 0.5 if running else 0.0, 0)
	var body: RefCounted = world.squads[k]
	var target: RefCounted = world.vehicles[t]
	if not armour:
		world.bomb_types[body.shell_type].front_shares = {}
	var sight: RefCounted = Sight.new().configure(kind, DataFiles.load_json(SIGHTS_FILE))
	var gunner: RefCounted = Gunner.new()
	gunner.take_post(body, sight, world.bomb_types[body.shell_type], null, 1)
	var aim: RefCounted = walking(1.0 if running else 0.0)
	var drive := DriveInput.new()
	var out: Dictionary = {"shots": 0, "hits": 0, "damage": 0.0, "wrecked": false}
	var full: float = target.structure
	var flying: int = 0
	for tick in DUEL_S * SimConstants.TICK_RATE:
		sight.look(world, body, 0)
		aim.throttle = 1.0 if running else 0.0
		gunner.control(world.tick, aim)
		drive.brake = 1.0
		drive.throttle = 0.0
		if crossing > 0.0:
			drive.throttle = clampf(0.3 + 0.2 * (crossing - target.speed), 0.0, 1.0)
			drive.brake = 0.0
		var before: int = world.next_bomb_id
		world.step([], [drive], [aim])
		if world.next_bomb_id > before:
			out.shots += 1
			flying += 1
		for end in world.bomb_ends:
			if int(end.launcher) == world.squad_launcher(k):
				flying -= 1
				if int(end.get("vehicle", -1)) == t:
					out.hits += 1
		if (target.wrecked or body.ammo == 0) and flying <= 0:
			break
	out.damage = full - maxf(target.structure, 0.0)
	out.wrecked = target.wrecked
	out.abandoned = target.get("abandoned") == true
	return out


func test_anti_tank_weapons_hit_as_laid() -> Dictionary:
	var lighter: Dictionary = {}
	for kind in ["supply_truck", "scout_car", "anti_air_vehicle"]:
		lighter[kind] = duel("recoilless_squad", kind, RECOILLESS_M, CROSSING_M_S, false)
	var side_on: Dictionary = duel("recoilless_squad", "tank", RECOILLESS_M, 0.0, false)
	var rocket: Dictionary = duel("launcher_squad", "scout_car", LAUNCHER_M, 0.0, false)
	var front: Dictionary = duel("recoilless_squad", "tank", RECOILLESS_M, 0.0, true)
	var rocket_front: Dictionary = duel("launcher_squad", "tank", LAUNCHER_M, 0.0, true)
	var beyond: Array = [duel("recoilless_squad", "tank", BEYOND_RECOILLESS_M, 0.0, false).shots,
		duel("launcher_squad", "scout_car", BEYOND_LAUNCHER_M, 0.0, false).shots]
	var on_the_run: int = duel("recoilless_squad", "supply_truck", RECOILLESS_M, 0.0, false, true, true).shots
	var c_front: Dictionary = duel("recoilless_squad", "tank", RECOILLESS_M, 0.0, true, false)
	var shells: Dictionary = DataFiles.load_json("res://data/ground/shells.json")
	var direct: float = float(shells.launcher_rocket.blast.direct_hit)
	var share: float = float(shells.launcher_rocket.blast.front_shares.tank)
	var light_ok: bool = true
	for kind in lighter:
		light_ok = light_ok and lighter[kind].wrecked and lighter[kind].hits == 1
	var passed: bool = light_ok and side_on.wrecked and side_on.abandoned and side_on.hits == 1 and rocket.wrecked \
			and rocket.hits == 1 \
			and front.shots == 6 and front.hits > 0 and not front.wrecked \
			and rocket_front.hits == 1 and absf(rocket_front.damage - direct * share) < 0.01 and not rocket_front.wrecked \
			and beyond[0] == 0 and beyond[1] == 0 and on_the_run == 0
	var caught: bool = c_front.wrecked
	var says: Callable = func(r: Dictionary) -> String:
		return "%d shots, %d hits, %.0f damage%s" % [r.shots, r.hits, r.damage,
				(", abandoned, its crew out" if r.get("abandoned", false) else ", wrecked") if r.wrecked else ""]
	return {
		"name": "Anti-tank weapons hit as laid",
		"passed": passed and caught,
		"detail": "a recoilless rifle against a supply truck, a scout car and an anti-air vehicle crossing %.0f m off at %.0f m/s: %s; %s; %s; against a tank standing side-on: %s; a one-shot launcher against a scout car %.0f m off: %s; a tank facing the recoilless rifle: %s; facing the launcher: %s (its front share %.0f); shots beyond reach (%.0f and %.0f m): %d and %d; on the run: %d; control: rounds a tank's front doesn't turn, against the tank facing the rifle: %s, %s" % [
			RECOILLESS_M, CROSSING_M_S, says.call(lighter.supply_truck), says.call(lighter.scout_car),
			says.call(lighter.anti_air_vehicle), says.call(side_on), LAUNCHER_M, says.call(rocket), says.call(front),
			says.call(rocket_front), direct * share, BEYOND_RECOILLESS_M, BEYOND_LAUNCHER_M, beyond[0], beyond[1],
			on_the_run, says.call(c_front), "caught" if caught else "NOT CAUGHT"],
	}


## A wave of the march's kinds on level ground, bunched in marching order at
## the start of a road running north (its last vehicle at the road's start),
## from a column script, its platoon riding the vehicles the march gives it.
## Returns [the world, the column, each vehicle's place in the world, each
## squad's].
static func platoon_wave(script: GDScript) -> Array:
	var world: RefCounted = world_on(ramp(0.0))
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var members: Array = []
	var places: Array = []
	var count: int = march.wave.size()
	for i in count:
		var k: int = world.add_vehicle(march.wave[i], 0.0, -BUNCHED_M * (count - 1 - i), 0.0, 0)
		places.append(k)
		members.append(world.vehicles[k])
	var column: RefCounted = script.new()
	column.form(members, [[0.0, 0.0], [0.0, -20000.0]], march, DataFiles.load_json(SIGHTS_FILE), 0)
	var bodies: Array = []
	var rides: Array = []
	var squad_places: Array = []
	for entry in march.platoon:
		var i: int = int(entry.rides)
		var k: int = world.add_squad(entry.kind, members[i].position.x, members[i].position.z, 0.0, 0)
		world.squad_ride(k, places[i], members[i].seats[0])
		bodies.append(world.squads[k])
		rides.append(i)
		squad_places.append(k)
	column.take_platoon(bodies, rides, DataFiles.load_json(SIGHTS_FILE))
	return [world, column, places, squad_places]


## The wave from a column script, told of the enemy ahead, watched setting up
## and bounding on with its squads for FIGHT_ON_FOOT_S.
static func _fight_on_foot(script: GDScript) -> Dictionary:
	var made: Array = platoon_wave(script)
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	var places: Array = made[2]
	var squad_at: Array = made[3]
	var numbers: Dictionary = DataFiles.load_json(SQUADS_FILE).rifle_squad
	var stall: int = roundi(float(column.numbers.stall_s) * SimConstants.TICK_RATE)
	var drop_m: float = float(column.numbers.drop_m)
	var still_long: int = roundi((float(numbers.cover_s) + 0.5) * SimConstants.TICK_RATE)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var squad_drives: Array = []
	squad_drives.resize(world.squads.size())
	var count: int = column.squads.size()
	var out: Dictionary = {"got_off": 0, "off_moving": 0, "off_far": 0, "placed": 0, "midway": true,
		"both_moving": 0, "advances": 0, "advanced_early": 0, "still_uncovered": 0}
	var placed: Array = []
	var still: Array = []
	for k in count:
		placed.append(false)
		still.append(0)
	column.report_contact(BUNCHED_M * (column.vehicles.size() - 1) + ENEMY_AHEAD_M)
	for tick in FIGHT_ON_FOOT_S * SimConstants.TICK_RATE:
		column.look(world)
		var riding: Array = []
		for body in column.squads:
			riding.append(body.riding)
		var line_was: float = column.line_at
		var stuck: Array = []
		for pair in column.squad_pairs:
			stuck.append(column.ticks - int(pair.get("gained", column.ticks)) >= stall)
		var out_drives: Array = column.control()
		for i in out_drives.size():
			drives[places[i]] = out_drives[i]
		for k in count:
			squad_drives[squad_at[k]] = column.squad_drives[k]
		# The line moved up: every pair of squads up at its places, or stuck.
		if column.deployed and column.line_at != line_was:
			out.advances += 1
			for p in column.squad_pairs.size():
				var pair: Dictionary = column.squad_pairs[p]
				if stuck[p]:
					continue
				for k in [pair.front, pair.rear]:
					if k >= 0 and column._in_the_line(k):
						var place: Vector2 = column._route_point(column.line_at - float(column.squad_places[k][1]),
							float(column.squad_places[k][0]))
						var body: RefCounted = column.squads[k]
						if place.distance_to(Vector2(body.position.x, body.position.z)) > AT_PLACE_M:
							out.advanced_early += 1
		world.step([], drives, squad_drives)
		var forming: bool = column.bounding and not column.deployed
		for k in count:
			var body: RefCounted = column.squads[k]
			if riding[k] >= 0 and body.riding < 0:
				out.got_off += 1
				var carrier: RefCounted = world.vehicles[riding[k]]
				if absf(carrier.speed) >= SquadLeader.STOPPED_M_S:
					out.off_moving += 1
				if column.squad_places[k] != null:
					var place: Vector2 = column._route_point(column.line_at - float(column.squad_places[k][1]),
						float(column.squad_places[k][0]))
					if place.distance_to(Vector2(body.position.x, body.position.z)) > drop_m:
						out.off_far += 1
			if body.riding >= 0 or body.wrecked:
				still[k] = 0
				continue
			if column.leaders[k].goal != null and column.leaders[k].there():
				placed[k] = true
			if absf(body.speed) < 0.01:
				still[k] += 1
				if still[k] > still_long and column.bounding and body.covered < 1.0:
					out.still_uncovered += 1
			else:
				still[k] = 0
		# Both squads of a pair on the move for the next line at once, while it
		# bounds (not while it closes up).
		if column.deployed and not forming:
			for pair in column.squad_pairs:
				if pair.rear >= 0 and not pair.get("closing", false) and column._in_the_line(pair.front) \
						and column._in_the_line(pair.rear) \
						and absf(column.squads[pair.front].speed) > MOVING_M_S \
						and absf(column.squads[pair.rear].speed) > MOVING_M_S:
					out.both_moving += 1
	for k in count:
		if placed[k]:
			out.placed += 1
		var pair: Dictionary = column.pairs[k % column.pairs.size()]
		var a: Array = column.places[pair.front]
		var b: Array = column.places[pair.rear]
		if absf(float(column.squad_places[k][0]) - 0.5 * (float(a[0]) + float(b[0]))) > 0.01:
			out.midway = false
	out.squads = count
	return out


func test_squads_fight_on_foot() -> Dictionary:
	var r: Dictionary = _fight_on_foot(Column)
	var stay: Dictionary = _fight_on_foot(RidingOnColumn)
	var lockstep: Dictionary = _fight_on_foot(LockstepSquadsColumn)
	var impatient: Dictionary = _fight_on_foot(ImpatientLineColumn)
	var passed: bool = r.got_off == r.squads and r.off_moving == 0 and r.off_far == 0 and r.placed == r.squads \
			and r.midway and r.both_moving == 0 and r.advances >= 2 and r.advanced_early == 0 and r.still_uncovered == 0
	var caught: bool = stay.got_off == 0 and lockstep.both_moving > 0 and impatient.advanced_early > 0
	return {
		"name": "Squads fight on foot from cover to cover",
		"passed": passed and caught,
		"detail": "a wave told of the enemy ahead set up and bounded on for %d s: %d of its %d squads got off, %d while their vehicle moved and %d farther than drop_m from their places; %d got to their places, %s midway between their pairs' tanks; the line moved up %d times, %d times with a squad short of its place and its pair not stuck; %d ticks with both squads of a pair on the move for the next line; %d ticks a squad stood still past going to ground and hadn't; controls: a wave whose squads never get off had %d get off, one whose squads run up two at a time had %d ticks with both of a pair on the move, and one whose line won't wait had it move up %d times with a squad short of its place, %s" % [
			FIGHT_ON_FOOT_S, r.got_off, r.squads, r.off_moving, r.off_far, r.placed, "each" if r.midway else "NOT ALL",
			r.advances, r.advanced_early, r.both_moving, r.still_uncovered, stay.got_off, lockstep.both_moving,
			impatient.advanced_early, "caught" if caught else "NOT CAUGHT"],
	}


## A wave with its platoon (platoon_wave) given a hope from a script, its
## losses dropping its hope or not. Returns [the column, its hope numbers].
static func _hoping_wave(script: GDScript, losses_drop: bool) -> Array:
	var made: Array = platoon_wave(Column)
	var column: RefCounted = made[1]
	var numbers: Dictionary = DataFiles.load_json(HOPE_FILE)
	if not losses_drop:
		numbers.loss_drop = 0.0
		numbers.fast_drop = 0.0
	column.give_hope(numbers, 7, script)
	return [column, numbers]


static func _update(column: RefCounted, tick: int, looked: bool = false) -> bool:
	return column.hope.update(tick, column._unit(), column.sights + column.squad_sights, looked)


## What a hope from a script makes of the infantry: the drop from a squad's
## ten men lost; how many vehicles lost, after MEN_FIRST men, broke it (its
## losses dropping no hope); and the lift from an enemy squad seen running.
static func _counts_men(script: GDScript) -> Dictionary:
	var out: Dictionary = {}
	# A squad wiped out, its ten men lost at once.
	var made: Array = _hoping_wave(script, true)
	var column: RefCounted = made[0]
	out.loss_drop = float(made[1].loss_drop)
	out.man_share = float(made[1].get("man_share", 0.0))
	_update(column, 0)
	var before: float = column.hope.hope
	column.squads[0].lose(10.0)
	_update(column, 1)
	out.squad_drop = before - column.hope.hope
	# Breaking on losses, men counted.
	made = _hoping_wave(script, false)
	column = made[0]
	var hope: RefCounted = column.hope
	out.break_share = hope.break_share
	var left: int = MEN_FIRST
	for squad in column.squads:
		var gone: int = mini(left, squad.men)
		squad.lose(float(gone))
		left -= gone
	var tick: int = 0
	_update(column, tick)
	out.broke_at = -1
	for i in column.vehicles.size():
		if hope.broken:
			break
		tick += 1
		column.vehicles[i].take_hit(column.vehicles[i].structure + 1.0)
		if _update(column, tick):
			out.broke_at = i + 1
	out.weight = float(column.vehicles.size()) + float(made[1].get("man_share", 0.0)) * 40.0
	# An enemy squad seen running, looked at twice, its hope down to a half
	# first (a full hope can't rise).
	made = _hoping_wave(script, true)
	column = made[0]
	column.hope.hope = 0.5
	_update(column, 0, true)
	var calm: float = column.hope.hope
	var eyes: RefCounted = column.squad_sights[0]
	var from: Vector3 = column.squads[0].position
	eyes.contacts = {"squad 99": {"kind": "squad", "in_sight": true, "spotted": true, "tick": 1,
		"at": from + Vector3(0.0, 0.0, -300.0), "heading": Vector3(0.0, 0.0, -3.0)}}
	_update(column, 24, true)
	_update(column, 48, true)
	out.lift = column.hope.hope - calm
	out.rout_rise = float(made[1].rout_rise)
	return out


func test_hope_counts_men() -> Dictionary:
	var r: Dictionary = _counts_men(Hope)
	var c: Dictionary = _counts_men(InfantryBlindHope)
	var should_break: int = ceili(r.break_share * r.weight - r.man_share * MEN_FIRST - 1e-6)
	var blind_break: int = ceili(r.break_share * 20.0 - 1e-6)
	var passed: bool = absf(r.squad_drop - r.loss_drop) < 1e-9 and r.broke_at == should_break \
			and absf(r.lift - r.rout_rise) < 1e-9
	var caught: bool = c.squad_drop < 1e-9 and c.broke_at != should_break and absf(c.lift) < 1e-9
	return {
		"name": "The hope counts men",
		"passed": passed and caught,
		"detail": "a wave of 20 vehicles and 40 men lost a squad's ten men and its hope dropped %.3f (a vehicle's %.3f); with %d men gone it broke on its losses at its %d%s vehicle lost (its break share %.3f of %.1f, so the %d%s; men uncounted, the %d%s); an enemy squad seen running lifted it %.3f, once (rout_rise %.3f); control: a hope blind to infantry dropped %.3f for the squad, broke at its %d%s vehicle and was lifted %.3f, %s" % [
			r.squad_drop, r.loss_drop, MEN_FIRST, r.broke_at, _th(r.broke_at), r.break_share, r.weight, should_break,
			_th(should_break), blind_break, _th(blind_break), r.lift, r.rout_rise, c.squad_drop, c.broke_at,
			_th(c.broke_at), c.lift, "caught" if caught else "NOT CAUGHT"],
	}


static func _th(n: int) -> String:
	if n % 100 >= 11 and n % 100 <= 13:
		return "th"
	return ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][n % 10]


## Two waves set up apart, the first (from a column script) with its platoon
## on foot at its places, the second broken BREAK_S in; watched until the
## first drives on or digs in. Returns {"chased": whether it pursued, "on_foot_after_chase": squads
## still on foot when its chase ended, "aboard": squads riding when it drove
## on, "drove_on", "dug_in", "squads", "chase_s", "over_s"}.
static func _along(script: GDScript) -> Dictionary:
	var world: RefCounted = world_on(ramp(0.0))
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var sight_numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var hope_numbers: Dictionary = DataFiles.load_json(HOPE_FILE)
	var held: Array = HopeTest._held_places(march)
	var back: float = HopeTest.ROAD_BACK_M
	var first = HopeTest._unit(world, march, sight_numbers, [[0.0, back], [0.0, -WavesTest.ROAD_M]], back, held[1], 0,
			0, script, held[0])
	var other = HopeTest._unit(world, march, sight_numbers,
			[[0.0, -WavesTest.PURSUE_APART_M - back], [0.0, -WavesTest.PURSUE_APART_M]], back, held[1], 1, 0, Column,
			held[0])
	var column: RefCounted = first.column
	# Its platoon on foot at its places in the line, gone to ground.
	var bodies: Array = []
	var rides: Array = []
	var squad_at: Array = []
	for entry in march.platoon:
		var k: int = world.add_squad(entry.kind, 0.0, 0.0, 0.0, 0)
		bodies.append(world.squads[k])
		rides.append(int(entry.rides))
		squad_at.append(k)
	column.take_platoon(bodies, rides, sight_numbers)
	column._squad_places()
	for k in bodies.size():
		var place: Vector2 = column._route_point(column.line_at - float(column.squad_places[k][1]),
			float(column.squad_places[k][0]))
		bodies[k].place(world, place.x, place.y, PI)
		bodies[k].covered = 1.0
	column._new_bound()
	column.give_hope(hope_numbers, 1)
	other.column.give_hope(hope_numbers, 2)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var squad_drives: Array = []
	squad_drives.resize(world.squads.size())
	var out: Dictionary = {"chased": false, "on_foot_after_chase": -1, "aboard": -1, "drove_on": false,
		"dug_in": false, "squads": bodies.size(), "chase_s": -1.0, "over_s": -1.0}
	for tick in ALONG_MOST_S * SimConstants.TICK_RATE:
		for unit in [first, other]:
			unit.column.look(world)
		if tick == WavesTest.BREAK_S * SimConstants.TICK_RATE:
			other.column._run_home()
		var was_pursuing: bool = column.pursuing
		var was_bounding: bool = column.bounding
		for unit in [first, other]:
			var controls: Array = unit.column.control()
			for i in controls.size():
				drives[unit.indices[i]] = controls[i]
		for k in squad_at.size():
			squad_drives[squad_at[k]] = column.squad_drives[k]
		world.step([], drives, squad_drives)
		if column.pursuing and not out.chased:
			out.chased = true
			out.chase_s = tick / float(SimConstants.TICK_RATE)
		var aboard: int = 0
		for body in bodies:
			if body.riding >= 0 and not body.wrecked:
				aboard += 1
		if was_pursuing and (not column.pursuing or column._remount_since >= 0) and out.on_foot_after_chase < 0:
			out.on_foot_after_chase = bodies.size() - aboard
		if was_bounding and not column.bounding:
			out.drove_on = not column.dug_in and not column.broken
			out.dug_in = column.dug_in
			out.aboard = aboard
			out.over_s = tick / float(SimConstants.TICK_RATE)
			break
		if column.dug_in:
			out.dug_in = true
			break
	return out


func test_wave_takes_its_squads_along() -> Dictionary:
	var r: Dictionary = _along(Column)
	var c: Dictionary = _along(FootsloggingColumn)
	var passed: bool = r.chased and r.on_foot_after_chase == 0 and r.drove_on and r.aboard == r.squads
	var caught: bool = c.drove_on and c.aboard < c.squads
	return {
		"name": "The wave takes its squads along",
		"passed": passed and caught,
		"detail": "two waves set up 1.2 km apart, the first with its %d squads on foot in its line, the second broken %d s in: the first %s at %.0f s, with %d squads still on foot when the chase was over, and %s at %.0f s with %d of %d aboard%s; control: a wave that leaves its squads on foot %s with %d aboard, %s" % [
			r.squads, WavesTest.BREAK_S, "chased" if r.chased else "NEVER CHASED", r.chase_s, r.on_foot_after_chase,
			"drove on" if r.drove_on else ("dug in" if r.dug_in else "never drove on"), r.over_s, r.aboard, r.squads,
			"" if r.over_s >= 0.0 else " (watched %d s)" % ALONG_MOST_S,
			"drove on" if c.drove_on else "never drove on", c.aboard, "caught" if caught else "NOT CAUGHT"],
	}


func test_squads_walk_and_ride_as_men_do() -> Dictionary:
	var r: Dictionary = _walk_and_ride(Squad)
	var c: Dictionary = _walk_and_ride(CarelessSquad)
	var ok: Dictionary = _walks_and_rides(r)
	var bad: Dictionary = _walks_and_rides(c)
	var passed: bool = ok.level and ok.slopes and ok.steep and ok.shore and ok.off and ok.on and ok.replays
	var caught: bool = not bad.slopes and not bad.steep and not bad.shore and not bad.off
	return {
		"name": "Squads walk and ride as men do",
		"passed": passed and caught,
		"detail": ("a squad walked at %.2f km/h (its pace %.1f) and ran at %.2f (%.1f); up a 1 in 10 at %.3f of its level pace (Tobler %.3f) and down a 1 in 20 at %.3f (%.3f); on a %.0f percent slope it went %.2f m in %.0f s; walking at the sea it stopped %.2f m from the shore with %d ticks in the sea; "
			+ "riding a tank up to %.1f m/s it got off at %.2f m/s (at most %.1f), %.2f m to the tank's side (%.2f); it got on a stopped tank of its own, %s, one braking from speed at %.2f m/s, never faster (%s), and %s an enemy's and %s one whose seat was taken; its replay %s; "
			+ "control: a careless squad went up the 1 in 10 at %.3f of its level pace, %.0f m up the %.0f percent slope, %d ticks into the sea and off the tank at %.1f m/s, %s") % [
			r.walk * 3.6, r.walk_kmh, r.run * 3.6, r.run_kmh, r.up, ok.tobler_up, r.down, ok.tobler_down,
			TOO_STEEP * 100.0, r.steep_moved, PACE_S, r.shore_gap, r.wet,
			r.top_m_s, r.got_off_at_m_s, r.get_off_m_s, r.off_side, r.off_side_should,
			"yes" if r.on_own else "NO", r.boarded_at_m_s, "yes" if not r.fast_boarded else "NO",
			"not" if not r.on_enemy else "GOT ON", "not" if not r.on_full else "GOT ON",
			"matched to the bit" if r.replays else "DIFFERED",
			c.up, c.steep_moved, TOO_STEEP * 100.0, c.wet, c.got_off_at_m_s,
			"caught" if caught else "NOT CAUGHT"],
	}
