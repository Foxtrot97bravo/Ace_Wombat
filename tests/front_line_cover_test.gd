## Prototype missions, Front Line: vehicles take cover as real crews do
## (vehicle.gd, res://data/ground/cover.json). Stopped with their cover
## control held, on open ground or sand, they settle hull-down, and told to
## dig in, they dig deeper; once their hull moves, they've left it. The earth
## stops a shell that would hit them low through the front or a side, a
## blast reaches only the part above the earth, and crews see only that part,
## so they spot a vehicle in cover nearer. A wave set up for its fight moves
## its tanks and anti-air vehicles off the road into its line and takes cover
## there, and a spent one pulls off and digs in. Cover replays exactly.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Column = preload("res://sim/pilots/column.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const ColumnsTest = preload("res://tests/front_line_columns_test.gd")
const CarelessCoverVehicle = preload("res://tests/controls/careless_cover_vehicle.gd")
const EarthlessVehicle = preload("res://tests/controls/earthless_vehicle.gd")
const WhollyExposedVehicle = preload("res://tests/controls/wholly_exposed_vehicle.gd")
const CoverblindSight = preload("res://tests/controls/coverblind_sight.gd")
const RoadboundColumn = preload("res://tests/controls/roadbound_column.gd")
const CoverForgetfulVehicle = preload("res://tests/controls/cover_forgetful_vehicle.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_vehicles_take_cover",
	"test_the_earth_stops_low_hits",
	"test_crews_see_less_of_cover",
	"test_waves_take_cover",
	"test_cover_replays_exactly",
]

const COVER_FILE: String = "res://data/ground/cover.json"
const VEHICLES_FILE: String = "res://data/ground/vehicles.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const COLUMNS_FILE: String = "res://data/ground/columns.json"
## Level ground this high above the sea, and a road down x = ROAD_X_M this
## wide.
const GROUND_M: float = 10.0
const ROAD_X_M: float = -1000.0
const ROAD_WIDTH_M: float = 10.0
## How closely a share of cover must match.
const SHARE_AGREE: float = 0.002
## Shots: this far from the tank, this fast.
const SHOT_FROM_M: float = 40.0
const SHOT_SPEED: float = 600.0
## Heights above the ground the low and high shots strike at, m, and how far
## in front of the tank the near burst lands.
const LOW_M: float = 0.6
const HIGH_M: float = 2.0
const NEAR_BURST_M: float = 5.0
## On its lane: this close to it; off the road: at least verge_m less this
## from the road's centre line; back on the road: this close to it.
const VERGE_AGREE_M: float = 1.5
const ROAD_AGREE_M: float = 2.5
## The wave: told of the enemy this far ahead of its lead tank, it bounds
## this long; driving on, this long; digging in, this long.
const CONTACT_AHEAD_M: float = 1400.0
const SET_UP_S: int = 120
const DRIVE_ON_S: int = 90
const DIG_S: int = 60


## Level ground with a road down x = ROAD_X_M, and tanks at points facing
## north, on sides, from a vehicle script. Returns the world.
static func _ground(points: Array, sides: Array, script: GDScript = Vehicle, kind: String = "tank") -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(GROUND_M)
	world.structures.configure({"roads": {"test": {"width_m": ROAD_WIDTH_M,
		"points": [[ROAD_X_M, 4000.0], [ROAD_X_M, -4000.0]]}}})
	var data: Dictionary = DataFiles.load_json(VEHICLES_FILE)
	for i in points.size():
		var k: int = world.add_vehicle(kind, points[i].x, points[i].y, 0.0, sides[i])
		if script != Vehicle:
			var original: RefCounted = world.vehicles[k]
			var control: RefCounted = script.new().configure(kind, data[kind])
			control.place(world, points[i].x, points[i].y, 0.0)
			control.arm(original.gun, original.shell_type if original.fires_shells else original.gun_type)
			control.cover_numbers = original.cover_numbers
			world.vehicles[k] = control
	return world


## Drives with nothing but buttons held and the brakes on.
static func _held(buttons: int) -> RefCounted:
	var drive := DriveInput.new()
	drive.brake = 1.0
	drive.buttons = buttons
	return drive


## Five tanks from a script, each with its own job, stepped through: A takes
## cover (checked halfway and done), then digs in (checked halfway and done);
## B tries both on the road; C takes cover and drives off; D takes cover and
## pivots; E takes cover and lets go of its controls. Returns what each
## reached.
static func _cover_run(script: GDScript) -> Dictionary:
	var numbers: Dictionary = DataFiles.load_json(COVER_FILE)
	var hull_s: float = float(numbers.hull_down_s)
	var dig_s: float = float(numbers.dig_in_s)
	var world: RefCounted = _ground([Vector2(300.0, 0.0), Vector2(ROAD_X_M, 300.0), Vector2(300.0, 300.0),
		Vector2(600.0, 0.0), Vector2(600.0, 300.0)], [0, 0, 0, 0, 0], script)
	var out: Dictionary = {"half_hull": 0.0, "hull": 0.0, "half_dig": 0.0, "dug": 0.0, "road": 0.0,
		"drove_off": -1.0, "left_at_speed": -1.0, "pivoted_off": -1.0, "kept": 0.0}
	var cover := DriveInput.COVER
	var dig := DriveInput.COVER | DriveInput.DIG
	var hull_ticks: int = roundi((hull_s + 1.0) * 120.0)
	var total: int = hull_ticks + roundi((dig_s + 1.0) * 120.0)
	var was_c: float = 0.0
	for tick in total:
		var a: RefCounted = _held(cover if tick < hull_ticks else dig)
		var b: RefCounted = _held(dig)
		var c: RefCounted = _held(cover)
		var d: RefCounted = _held(cover)
		var e: RefCounted = _held(cover if tick < hull_ticks else 0)
		if tick >= hull_ticks:
			c.brake = 0.0
			c.throttle = 1.0
			d.brake = 0.0
			d.steer = 1.0
		world.step([], [a, b, c, d, e])
		var v: Array = world.vehicles
		if tick == roundi(hull_s * 0.5 * 120.0) - 1:
			out.half_hull = v[0].covered
		if tick == hull_ticks - 1:
			out.hull = v[0].covered
		if tick == hull_ticks + roundi(dig_s * 0.5 * 120.0) - 1:
			out.half_dig = v[0].covered
		if tick >= hull_ticks and was_c > 0.0 and v[2].covered == 0.0 and out.left_at_speed < 0.0:
			out.left_at_speed = absf(v[2].speed)
		if tick == hull_ticks + 3 * 120:
			out.drove_off = v[2].covered
			out.pivoted_off = v[3].covered
		was_c = v[2].covered
	var v: Array = world.vehicles
	out.dug = v[0].covered
	out.road = v[1].covered
	out.kept = v[4].covered
	if out.left_at_speed < 0.0:
		out.left_at_speed = 0.0
	return out


## A tank stopped with its cover control held settles hull-down in
## hull_down_s (halfway there at half that), and digging in, deepens to
## dug_in_share over dig_in_s; on the road it takes none; driving off, it
## leaves its cover the tick it moves faster than moving_m_s; pivoting on the
## spot, it leaves it too; letting go of its controls, it keeps it. Control:
## a vehicle that takes cover at once, anywhere, and keeps it moving is caught
## by the timing, the road and the drive off.
func test_vehicles_take_cover() -> Dictionary:
	var numbers: Dictionary = DataFiles.load_json(COVER_FILE)
	var hull: float = float(numbers.hull_down_share)
	var deepest: float = float(numbers.dug_in_share)
	var still: float = float(numbers.moving_m_s)
	var r: Dictionary = _cover_run(Vehicle)
	var timed: bool = absf(r.half_hull - hull * 0.5) <= SHARE_AGREE and absf(r.hull - hull) <= SHARE_AGREE \
		and absf(r.half_dig - (hull + deepest) * 0.5) <= SHARE_AGREE and absf(r.dug - deepest) <= SHARE_AGREE
	var no_road: bool = r.road == 0.0
	var leaves: bool = r.drove_off == 0.0 and r.left_at_speed > still and r.left_at_speed < still + 0.2 \
		and r.pivoted_off == 0.0
	var keeps: bool = absf(r.kept - hull) <= SHARE_AGREE
	var c: Dictionary = _cover_run(CarelessCoverVehicle)
	var c_timed: bool = absf(c.half_hull - hull * 0.5) <= SHARE_AGREE
	var c_road: bool = c.road == 0.0
	var c_leaves: bool = c.drove_off == 0.0
	return {
		"name": "Vehicles take cover and dig in",
		"passed": timed and no_road and leaves and keeps and not c_timed and not c_road and not c_leaves,
		"detail": "a tank stopped with its cover control held was %.3f covered at %.0f s and %.3f at %.0f s (hull-down %.2f), and digging in %.3f halfway and %.3f after %.0f s (%.2f); on the road it reached %.3f; driving off it left its cover at %.2f m/s (over %.1f), %.3f left 3 s on; pivoting, %.3f left; letting go of its controls it kept %.3f; control: a vehicle that takes cover at once anywhere and keeps it moving was %.3f covered at %.0f s, %.3f on the road and %.3f 3 s after driving off, and was caught" % [
			r.half_hull, float(numbers.hull_down_s) * 0.5, r.hull, float(numbers.hull_down_s), hull, r.half_dig, r.dug,
			float(numbers.dig_in_s), deepest, r.road, r.left_at_speed, still, r.drove_off, r.pivoted_off, r.kept,
			c.half_hull, float(numbers.hull_down_s) * 0.5, c.road, c.drove_off],
	}


## One shell at a tank from a script, hull-down or in the open: from `start`
## at `velocity`. Returns {"vehicle": the box it struck (-1 for none),
## "damage": what the tank took, "covered"}.
static func _shot(script: GDScript, in_cover: bool, start: Vector3, velocity: Vector3) -> Dictionary:
	var world: RefCounted = _ground([Vector2(0.0, 0.0)], [0], script)
	var numbers: Dictionary = DataFiles.load_json(COVER_FILE)
	for tick in roundi((float(numbers.hull_down_s) + 1.0) * 120.0):
		world.step([], [_held(DriveInput.COVER if in_cover else 0)])
	var tank: RefCounted = world.vehicles[0]
	var before: float = tank.structure
	world.drop_bomb(tank.shell_type, -1, start, velocity)
	var struck: int = -2
	for tick in 240:
		world.step([], [_held(DriveInput.COVER if in_cover else 0)])
		for end in world.bomb_ends:
			struck = int(end.vehicle)
		if struck != -2:
			break
	return {"vehicle": struck, "damage": before - tank.structure, "covered": tank.covered}


## Every shot, hull-down and in the open, from a vehicle script: {name: [in
## cover, in the open]}.
static func _shots(script: GDScript) -> Dictionary:
	var g: float = GROUND_M
	var aims: Dictionary = {
		"low through the front": [Vector3(0.0, g + LOW_M, -SHOT_FROM_M), Vector3(0.0, 0.0, SHOT_SPEED)],
		"low through the side": [Vector3(SHOT_FROM_M, g + LOW_M, 0.0), Vector3(-SHOT_SPEED, 0.0, 0.0)],
		"low through the rear": [Vector3(0.0, g + LOW_M, SHOT_FROM_M), Vector3(0.0, 0.0, -SHOT_SPEED)],
		"high through the front": [Vector3(0.0, g + HIGH_M, -SHOT_FROM_M), Vector3(0.0, 0.0, SHOT_SPEED)],
		"down onto the roof": [Vector3(0.3, g + SHOT_FROM_M, 0.3), Vector3(0.0, -SHOT_SPEED, 0.0)],
		"on the ground in front": [Vector3(0.0, g + 0.5, -3.95 - NEAR_BURST_M), Vector3(0.0, -SHOT_SPEED, 0.0)],
	}
	var out: Dictionary = {}
	for name in aims:
		out[name] = [_shot(script, true, aims[name][0], aims[name][1]), _shot(script, false, aims[name][0], aims[name][1])]
	return out


## A hull-down tank's earth stops shells that would hit it low through the
## front or a side: they burst on the earth, hurting it less than the direct
## hit they deal it in the open. Low through its open rear, high on its
## turret or down onto its roof, they strike it as in the open. A shell
## bursting on the ground in front hurts it less hull-down, the blast reaching
## only what shows. Controls: a vehicle whose cover has no earth takes the
## direct hits low, and one a blast reaches all of takes the full burst; both
## are caught.
func test_the_earth_stops_low_hits() -> Dictionary:
	var r: Dictionary = _shots(Vehicle)
	var direct: float = -1.0
	var ok: bool = true
	var lines: Array = []
	for name in r:
		var covered: Dictionary = r[name][0]
		var open: Dictionary = r[name][1]
		if direct < 0.0 and open.vehicle == 0:
			direct = open.damage
		lines.append("%s: %s for %.0f hull-down (%.2f covered), %s for %.0f in the open" % [name,
			"the tank" if covered.vehicle == 0 else "the earth", covered.damage, covered.covered,
			"the tank" if open.vehicle == 0 else "the earth", open.damage])
	for name in ["low through the front", "low through the side"]:
		ok = ok and r[name][0].vehicle == -1 and r[name][0].damage > 0.0 and r[name][0].damage < r[name][1].damage \
			and r[name][1].vehicle == 0
	for name in ["low through the rear", "high through the front", "down onto the roof"]:
		ok = ok and r[name][0].vehicle == 0 and r[name][1].vehicle == 0 and r[name][0].damage == r[name][1].damage
	var near: Array = r["on the ground in front"]
	ok = ok and near[0].vehicle == -1 and near[1].vehicle == -1 and near[0].damage > 0.0 \
		and near[0].damage < near[1].damage
	for name in r:
		ok = ok and r[name][0].covered > 0.0 and r[name][1].covered == 0.0
	var earthless: Array = _shots(EarthlessVehicle)["low through the front"]
	var earthless_caught: bool = earthless[0].vehicle == 0
	var exposed: Array = _shots(WhollyExposedVehicle)["on the ground in front"]
	var exposed_caught: bool = exposed[0].damage >= exposed[1].damage
	return {
		"name": "The earth stops low hits",
		"passed": ok and earthless_caught and exposed_caught,
		"detail": "tank shells at a tank 40 m off, struck by %s; controls: with no earth around it, the shell low through the front struck %s for %.0f, caught; with a blast reaching all of it, the burst on the ground in front hurt it %.0f hull-down against %.0f in the open, caught" % [
			"; ".join(lines), "the tank" if earthless[0].vehicle == 0 else "the earth", earthless[0].damage,
			exposed[0].damage, exposed[1].damage],
	}


## A crew from a sight script looking north at two enemy tanks, one between
## the reach for a tank hull-down and in the open, the other nearer than
## both, the two in cover or not. Returns {"mid", "near": whether each was in
## sight, "marked": the height the crew marked the near one at, above the
## ground, "reach_open", "reach_cover", "mid_m", "near_m"}.
static func _look_run(script: GDScript, in_cover: bool) -> Dictionary:
	var cover: Dictionary = DataFiles.load_json(COVER_FILE)
	var probe: RefCounted = Sight.new().configure("tank", DataFiles.load_json(SIGHTS_FILE))
	var length: float = DataFiles.load_json(VEHICLES_FILE).tank.size_m[2]
	var reach_open: float = probe.reach(length)
	var reach_cover: float = probe.reach(length * (1.0 - float(cover.hull_down_share)))
	var mid: float = (reach_open + reach_cover) * 0.5
	var near: float = reach_cover * 0.8
	var world: RefCounted = _ground([Vector2(0.0, 0.0), Vector2(0.0, -mid), Vector2(60.0, -near)], [0, 1, 1])
	var sight: RefCounted = script.new().configure("tank", DataFiles.load_json(SIGHTS_FILE))
	var held: int = DriveInput.COVER if in_cover else 0
	for tick in roundi((float(cover.hull_down_s) + 2.0) * 120.0):
		sight.look(world, world.vehicles[0], 0)
		world.step([], [_held(0), _held(held), _held(held)])
	var seen: Callable = func(key: String) -> bool:
		return sight.contacts.has(key) and sight.contacts[key].in_sight
	var marked: float = float(sight.contacts["vehicle 2"].at.y) - GROUND_M if seen.call("vehicle 2") else -1.0
	return {"mid": seen.call("vehicle 1"), "near": seen.call("vehicle 2"), "marked": marked,
		"reach_open": reach_open, "reach_cover": reach_cover, "mid_m": mid, "near_m": near,
		"covered": world.vehicles[1].covered}


## Crews see only the part of a vehicle above the earth: an enemy tank
## between the reach for a tank hull-down and for one in the open is in sight
## in the open and not hull-down; a nearer one is in sight both ways, its
## turret seen over the earth and marked at the middle of what shows.
## Control: a crew who see a vehicle in cover as far as one in the open still
## have the farther one in sight hull-down, and are caught.
func test_crews_see_less_of_cover() -> Dictionary:
	var numbers: Dictionary = DataFiles.load_json(COVER_FILE)
	var size: Array = DataFiles.load_json(VEHICLES_FILE).tank.size_m
	var half_y: float = float(size[1]) * 0.5
	var open: Dictionary = _look_run(Sight, false)
	var hidden: Dictionary = _look_run(Sight, true)
	var c: Dictionary = _look_run(CoverblindSight, true)
	var shows_at: float = half_y * (1.0 + float(numbers.hull_down_share))
	var ok: bool = open.mid and open.near and not hidden.mid and hidden.near \
		and absf(hidden.marked - shows_at) < 0.05 and absf(open.marked - half_y) < 0.05 and hidden.covered > 0.0
	return {
		"name": "Crews see less of a vehicle in cover",
		"passed": ok and c.mid,
		"detail": "a tank crew's eyes reach a tank %.0f m in the open and %.0f m hull-down; at %.0f m one was %s in the open and %s hull-down; at %.0f m %s and %s, marked %.2f m up in the open and %.2f m up hull-down (the middle of what shows: %.2f); control: a crew who see cover as far as the open had the farther one %s hull-down, caught" % [
			open.reach_open, open.reach_cover, open.mid_m, "in sight" if open.mid else "not seen",
			"in sight" if hidden.mid else "not seen", open.near_m, "in sight" if open.near else "not seen",
			"in sight" if hidden.near else "not seen", open.marked, hidden.marked, shows_at,
			"in sight" if c.mid else "not seen"],
	}


## How far each vehicle is from the canyon road's centre line, to its right
## (negative to its left), from a line following it.
static func _laterals(world: RefCounted, line: RefCounted, points: Array) -> Array:
	var out: Array = []
	for vehicle in world.vehicles:
		line.follow(points, vehicle)
		var on: Vector2 = line.point_at(line.along)
		var h: float = line.heading_at(line.along)
		out.append((Vector2(vehicle.ground_x, vehicle.ground_z) - on).dot(Vector2(cos(h), sin(h))))
	return out


## A wave from a column script on the canyon road, through its fight: formed
## up, told of the enemy ahead, set up for SET_UP_S; then driving on for
## DRIVE_ON_S; then told of the enemy again, set up once more, and digging in
## for DIG_S. Returns what it did at each point.
static func _wave_run(script: GDScript) -> Dictionary:
	var made: Array = ColumnsTest._wave(script)
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	var points: Array = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads.canyon_road.points
	var cover: Dictionary = DataFiles.load_json(COVER_FILE)
	var still: float = float(cover.moving_m_s)
	var line := RoadDriver.new()
	var hull: float = float(cover.hull_down_share)
	# Settled: a tick past hull_down_s still, as the vehicle counts its own.
	var settled_ticks: int = roundi(float(cover.hull_down_s) * 120.0) + 1
	var stopped: Array = []
	stopped.resize(world.vehicles.size())
	stopped.fill(0)
	var settled: Array = []
	settled.resize(world.vehicles.size())
	settled.fill(false)
	var wrong: Array = [0]
	# Every tick set up: each of the main body still that long must be
	# hull-down, and each one moving in the open.
	var watch_cover: Callable = func(tick: int) -> void:
		for i in world.vehicles.size():
			var vehicle: RefCounted = world.vehicles[i]
			stopped[i] = stopped[i] + 1 if absf(vehicle.speed) <= still else 0
			if column.places[i] == null or vehicle.wrecked:
				continue
			if stopped[i] >= settled_ticks:
				if absf(vehicle.covered - hull) > SHARE_AGREE:
					wrong[0] += 1
				else:
					settled[i] = true
			elif stopped[i] == 0 and vehicle.covered != 0.0:
				wrong[0] += 1
	ColumnsTest._march(world, column, ColumnsTest.FORM_SECONDS * 120, func(tick: int) -> void: pass)
	var lead: int = column._first_alive(Column.Role.TANK)
	column.report_contact(column.drivers[lead].along + CONTACT_AHEAD_M)
	ColumnsTest._march(world, column, SET_UP_S * 120, watch_cover)
	var out: Dictionary = {"roles": column.roles.duplicate(), "pairs": column.pairs.duplicate(true),
		"places": column.places.duplicate(true)}
	out.set_up_laterals = _laterals(world, line, points)
	out.set_up_lanes = []
	for driver in column.drivers:
		out.set_up_lanes.append(driver.lane)
	out.set_up_covered = []
	for i in world.vehicles.size():
		out.set_up_covered.append(world.vehicles[i].covered)
	out.set_up_settled = settled.count(true)
	out.set_up_wrong_ticks = wrong[0]
	column._drive_on()
	ColumnsTest._march(world, column, DRIVE_ON_S * 120, func(tick: int) -> void: pass)
	out.driven_laterals = _laterals(world, line, points)
	out.driven_covered = []
	for vehicle in world.vehicles:
		out.driven_covered.append(vehicle.covered)
	lead = column._first_alive(Column.Role.TANK)
	column.report_contact(column.drivers[lead].along + CONTACT_AHEAD_M)
	ColumnsTest._march(world, column, 30 * 120, func(tick: int) -> void: pass)
	column._dig_in()
	ColumnsTest._march(world, column, DIG_S * 120, func(tick: int) -> void: pass)
	out.dug_laterals = _laterals(world, line, points)
	out.dug_lanes = []
	for i in column.drivers.size():
		# A truck that drove out to a vehicle with ammunition holds off the road
		# wherever its way ended: its lane is where it stands.
		out.dug_lanes.append(out.dug_laterals[i] if column.errand.size() > i and column.errand[i] else column.drivers[i].lane)
	out.dug_covered = []
	for vehicle in world.vehicles:
		out.dug_covered.append(vehicle.covered)
	return out


## Whether a wave's run took cover as it should: set up, its tanks and
## anti-air vehicles off the road on their lanes in its line (each pair's two
## side by side), on every tick every one of them still for hull_down_s
## hull-down and every moving one in the open, and its scouts hull-down where
## they pulled off;
## driving on, all back on the road in the open; dug in, every vehicle but the
## scouts off the road on its lane (the main body in its line, the rest on the
## verges), still, and dug deeper than hull-down, the scouts too. Returns
## [ok, counts for the detail].
static func _wave_ok(r: Dictionary) -> Array:
	var cover: Dictionary = DataFiles.load_json(COVER_FILE)
	var off_road: float = float(DataFiles.load_json(COLUMNS_FILE).verge_m) - VERGE_AGREE_M
	var hull: float = float(cover.hull_down_share)
	var off_lane: int = 0
	var not_abreast: int = 0
	var wrong_cover: int = 0
	var hull_down: int = 0
	var scouts_down: int = 0
	var on_road: int = 0
	var driven_covered: int = 0
	var dug_off: int = 0
	var shallow: int = 0
	var dug_out: int = 0
	for i in r.roles.size():
		var role: int = r.roles[i]
		if role == Column.Role.TANK or role == Column.Role.ANTI_AIR:
			if absf(r.set_up_laterals[i] - r.set_up_lanes[i]) > VERGE_AGREE_M or absf(r.set_up_laterals[i]) < off_road:
				off_lane += 1
		if role == Column.Role.SCOUT and absf(r.set_up_covered[i] - hull) <= SHARE_AGREE:
			scouts_down += 1
		if role != Column.Role.SCOUT:
			if absf(r.driven_laterals[i]) > ROAD_AGREE_M:
				on_road += 1
			if r.driven_covered[i] != 0.0:
				driven_covered += 1
			if absf(r.dug_laterals[i] - r.dug_lanes[i]) > VERGE_AGREE_M or absf(r.dug_laterals[i]) < off_road:
				dug_off += 1
			else:
				dug_out += 1
		if r.dug_covered[i] <= hull + SHARE_AGREE:
			shallow += 1
	for pair in r.pairs:
		var front: Variant = r.places[pair.front]
		var rear: Variant = r.places[pair.rear]
		if front == null or rear == null or front[1] != rear[1] or absf(front[0] - rear[0]) < Column.MIN_PAIR_ROOM_M:
			not_abreast += 1
	wrong_cover = r.set_up_wrong_ticks
	hull_down = r.set_up_settled
	var scouts: int = r.roles.count(Column.Role.SCOUT)
	var ok: bool = off_lane == 0 and not_abreast == 0 and wrong_cover == 0 and hull_down > 0 and scouts_down == scouts \
		and on_road == 0 and driven_covered == 0 and dug_off == 0 and shallow == 0
	return [ok, {"off_lane": off_lane, "not_abreast": not_abreast, "wrong_cover": wrong_cover, "hull_down": hull_down,
		"scouts_down": scouts_down, "scouts": scouts, "on_road": on_road, "driven_covered": driven_covered,
		"dug_off": dug_off, "dug_out": dug_out, "shallow": shallow}]


## A wave takes cover in its fight: set up, its tanks and anti-air vehicles
## move off the road into their line, each pair's tanks side by side, and
## every one that has stood still long enough is hull-down, as are its scouts
## where they pulled off; driving on, they're back on the road in the open;
## dug in, every vehicle is off the road, the main body in its line and the
## rest on the verges, and dug deeper. Control: a wave that stays on the road
## and never takes cover is caught.
func test_waves_take_cover() -> Dictionary:
	var r: Array = _wave_ok(_wave_run(Column))
	var c: Array = _wave_ok(_wave_run(RoadboundColumn))
	var n: Dictionary = r[1]
	return {
		"name": "Waves take cover",
		"passed": r[0] and not c[0],
		"detail": "a wave on the canyon road, told of the enemy 1,400 m ahead: set up for %d s, %d of its tanks and anti-air vehicles off their lanes in its line or on the road at the end, %d pairs not side by side, %d ticks with one in the wrong cover, %d settled hull-down standing still while the others bounded, %d of %d scouts hull-down where they pulled off; driving on for %d s, %d still off the road and %d still in cover; dug in for %d s, %d off the road on their lanes and %d not, %d not dug deeper than hull-down; control: a wave that stays on the road and never takes cover had %d off their lanes or on the road and %d hull-down, caught" % [
			SET_UP_S, n.off_lane, n.not_abreast, n.wrong_cover, n.hull_down, n.scouts_down, n.scouts, DRIVE_ON_S,
			n.on_road, n.driven_covered, DIG_S, n.dug_out, n.dug_off, n.shallow, c[1].off_lane, c[1].hull_down],
	}


## Two tanks from a script for 40 s: one taking cover from 5 s and digging
## in, the other driving a circle near it. Returns {"world", "recorded",
## "halfway", "end"}.
static func _dig_run(script: GDScript) -> Dictionary:
	var world: RefCounted = _ground([Vector2(300.0, 0.0), Vector2(340.0, 0.0)], [0, 0], script)
	var recorded: Array = []
	var halfway := PackedFloat64Array()
	for tick in 40 * 120:
		var digger: RefCounted = _held(DriveInput.COVER | DriveInput.DIG if tick >= 5 * 120 else 0)
		var driver := DriveInput.new()
		driver.throttle = 0.3
		driver.steer = 0.4
		recorded.append(world.step([], [digger, driver]))
		if tick == 20 * 120 - 1:
			halfway = world.snapshot()
	return {"world": world, "recorded": recorded, "halfway": halfway, "end": world.snapshot()}


## Cover replays exactly: a tank digging in beside one driving, for 40 s,
## re-driven from the packed inputs in a new world, matches to the bit, and
## rewound to 20 s, in the middle of its digging, and re-driven, it matches
## again. Control: a vehicle that forgets its cover on a rewind is caught.
func test_cover_replays_exactly() -> Dictionary:
	var r: Dictionary = _dig_run(Vehicle)
	var replay: RefCounted = _ground([Vector2(300.0, 0.0), Vector2(340.0, 0.0)], [0, 0])
	for packed in r.recorded:
		replay.step_flat(packed)
	var replayed: bool = replay.snapshot() == r.end
	var at_end: float = r.world.vehicles[0].covered
	r.world.restore(r.halfway)
	var at_half: float = r.world.vehicles[0].covered
	for tick in range(20 * 120, 40 * 120):
		r.world.step_flat(r.recorded[tick])
	var rewound: bool = r.world.snapshot() == r.end
	var c: Dictionary = _dig_run(CoverForgetfulVehicle)
	c.world.restore(c.halfway)
	for tick in range(20 * 120, 40 * 120):
		c.world.step_flat(c.recorded[tick])
	var control_caught: bool = c.world.snapshot() != c.end
	return {
		"name": "Cover replays exactly",
		"passed": replayed and rewound and at_half > 0.0 and at_end > at_half and control_caught,
		"detail": "a tank digging in from 5 s (%.4f covered at 20 s, %.4f at 40 s) beside one driving a circle: re-driven from the packed inputs in a new world the state %s, and rewound to 20 s and re-driven it %s; control: a vehicle that forgets its cover on a rewind was %s" % [
			at_half, at_end, "matched to the bit" if replayed else "differed", "matched again" if rewound else "differed",
			"caught" if control_caught else "not caught"],
	}
