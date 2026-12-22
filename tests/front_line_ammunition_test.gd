## Prototype missions, Front Line: guns carry a load and run dry (vehicle.gd,
## res://data/ground/gunnery.json), and supply trucks top them up
## (sim/world/resupply.gd, res://data/ground/resupply.json): a truck and a
## vehicle of its side, both stopped, within reach, hand over one shell every
## shell_every_s and rounds_per_s rounds a second, until the vehicle is full or
## the truck is out. A dug-in wave's convoy brings its ammunition up.
## Ammunition replays exactly.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const Column = preload("res://sim/pilots/column.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const ColumnsTest = preload("res://tests/front_line_columns_test.gd")
const BottomlessVehicle = preload("res://tests/controls/bottomless_vehicle.gd")
const LongArmedWorld = preload("res://tests/controls/long_armed_world.gd")
const IdleConvoyColumn = preload("res://tests/controls/idle_convoy_column.gd")
const AmmoForgetfulVehicle = preload("res://tests/controls/ammo_forgetful_vehicle.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_guns_run_dry",
	"test_supply_trucks_top_up",
	"test_waves_bring_up_ammunition",
	"test_ammunition_replays_exactly",
]

const VEHICLES_FILE: String = "res://data/ground/vehicles.json"
const GUNNERY_FILE: String = "res://data/ground/gunnery.json"
const RESUPPLY_FILE: String = "res://data/ground/resupply.json"
const GROUND_M: float = 10.0
## Handing over: watched this long.
const TOP_UP_S: int = 60
## The wave: told of the enemy this far ahead, it bounds this long, digs in,
## and its convoy brings ammunition up for this long.
const CONTACT_AHEAD_M: float = 1400.0
const SET_UP_S: int = 60
const BRING_UP_S: int = 900


## Level ground with vehicles of kinds at points facing north, on sides, from
## a world script and a vehicle script. Returns the world.
static func _ground(kinds: Array, points: Array, sides: Array, world_script: GDScript = SimWorld,
		vehicle_script: GDScript = Vehicle) -> RefCounted:
	var world: RefCounted = world_script.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(GROUND_M)
	var data: Dictionary = DataFiles.load_json(VEHICLES_FILE)
	for i in kinds.size():
		var k: int = world.add_vehicle(kinds[i], points[i].x, points[i].y, 0.0, sides[i])
		if vehicle_script != Vehicle:
			var original: RefCounted = world.vehicles[k]
			var control: RefCounted = vehicle_script.new().configure(kinds[i], data[kinds[i]])
			control.place(world, points[i].x, points[i].y, 0.0)
			if original.has_gun:
				control.arm(original.gun, original.shell_type if original.fires_shells else original.gun_type)
			control.cover_numbers = original.cover_numbers
			control.stock_shells = original.stock_shells
			control.stock_rounds = original.stock_rounds
			world.vehicles[k] = control
	return world


static func _drive(buttons: int = 0, throttle: float = 0.0, steer: float = 0.0) -> RefCounted:
	var drive := DriveInput.new()
	drive.buttons = buttons
	drive.throttle = throttle
	drive.steer = steer
	drive.brake = 1.0 if throttle == 0.0 and steer == 0.0 else 0.0
	return drive


## A tank and an anti-air vehicle from a script holding their fire buttons
## down, the tank for long enough to fire its load and 30 s more, the
## anti-air vehicle likewise. Returns {"shells", "tank_left", "rounds",
## "anti_air_left", "seconds"}.
static func _fire_out(script: GDScript) -> Dictionary:
	var gunnery: Dictionary = DataFiles.load_json(GUNNERY_FILE)
	var seconds: int = maxi(int(gunnery.tank.load) * int(gunnery.tank.reload_s),
		ceili(float(gunnery.anti_air_vehicle.load) / float(gunnery.anti_air_vehicle.rounds.rounds_per_s))) + 30
	var world: RefCounted = _ground(["tank", "anti_air_vehicle"], [Vector2(0.0, 0.0), Vector2(100.0, 0.0)], [0, 0],
		SimWorld, script)
	for tick in seconds * 120:
		world.step([], [_drive(DriveInput.FIRE), _drive(DriveInput.FIRE)])
	return {"shells": world.next_bomb_id - 1, "tank_left": world.vehicles[0].ammo,
		"rounds": world.vehicles[1].rounds_fired, "anti_air_left": world.vehicles[1].ammo, "seconds": seconds}


## A tank fires its load of shells and no more, and an anti-air vehicle its
## load of rounds, their fire buttons held down long after. Control: a
## vehicle whose gun never runs dry fires on, and is caught.
func test_guns_run_dry() -> Dictionary:
	var gunnery: Dictionary = DataFiles.load_json(GUNNERY_FILE)
	var r: Dictionary = _fire_out(Vehicle)
	var c: Dictionary = _fire_out(BottomlessVehicle)
	var ok: bool = r.shells == int(gunnery.tank.load) and r.tank_left == 0 \
		and r.rounds == int(gunnery.anti_air_vehicle.load) and r.anti_air_left == 0
	var caught: bool = c.shells > int(gunnery.tank.load) and c.rounds > int(gunnery.anti_air_vehicle.load)
	return {
		"name": "Guns run dry",
		"passed": ok and caught,
		"detail": "fire held %d s: a tank fired %d shells (load %d) and has %d left; an anti-air vehicle fired %d rounds (load %d) and has %d left; control: guns that never run dry fired %d shells and %d rounds, caught" % [
			r.seconds, r.shells, int(gunnery.tank.load), r.tank_left, r.rounds, int(gunnery.anti_air_vehicle.load),
			r.anti_air_left, c.shells, c.rounds],
	}


## A supply truck at the middle and, around it with empty guns: a tank 10 m
## off, another 40 m off, a third 10 m off driving a circle, an enemy tank 10
## m off, and an anti-air vehicle 12 m off; then a second truck beside the
## first tank with only 3 shells, everything else gone. Watched TOP_UP_S,
## from a world script. Returns what each got and the stock used.
static func _top_up(world_script: GDScript) -> Dictionary:
	var world: RefCounted = _ground(["supply_truck", "tank", "tank", "tank", "tank", "anti_air_vehicle"],
		[Vector2(0.0, 0.0), Vector2(10.0, 0.0), Vector2(40.0, 0.0), Vector2(-10.0, 0.0), Vector2(0.0, -10.0),
		Vector2(0.0, 12.0)], [0, 0, 0, 0, 1, 0], world_script)
	for k in range(1, 6):
		world.vehicles[k].ammo = 0
	var truck: RefCounted = world.vehicles[0]
	var start_shells: int = truck.stock_shells
	var start_rounds: int = truck.stock_rounds
	for tick in TOP_UP_S * 120:
		world.step([], [_drive(), _drive(), _drive(), _drive(0, 0.3, 1.0), _drive(), _drive()])
	var got: Array = []
	for k in range(1, 6):
		got.append(world.vehicles[k].ammo)
	var out: Dictionary = {"got": got, "shells_used": start_shells - truck.stock_shells,
		"rounds_used": start_rounds - truck.stock_rounds, "circling_speed": absf(world.vehicles[3].speed)}
	# A short truck: 3 shells for an empty tank, watched long enough for 10.
	var short: RefCounted = _ground(["supply_truck", "tank"], [Vector2(0.0, 0.0), Vector2(10.0, 0.0)], [0, 0],
		world_script)
	short.vehicles[0].stock_shells = 3
	short.vehicles[1].ammo = 0
	for tick in 10 * 5 * 120:
		short.step([], [_drive(), _drive()])
	out.short_got = short.vehicles[1].ammo
	out.short_left = short.vehicles[0].stock_shells
	# A tank one shell short, watched long enough for 10: it fills and stops.
	var full: RefCounted = _ground(["supply_truck", "tank"], [Vector2(0.0, 0.0), Vector2(10.0, 0.0)], [0, 0],
		world_script)
	full.vehicles[1].ammo = full.vehicles[1].load_full - 1
	var before: int = full.vehicles[0].stock_shells
	for tick in 10 * 5 * 120:
		full.step([], [_drive(), _drive()])
	out.full_has = full.vehicles[1].ammo
	out.full_load = full.vehicles[1].load_full
	out.full_used = before - full.vehicles[0].stock_shells
	return out


## A supply truck tops up the empty tank stopped 10 m off at one shell every
## shell_every_s and the anti-air vehicle at rounds_per_s rounds a second,
## its stock falling by exactly what they got; nothing goes to the tank 40 m
## off, the one driving, or the enemy's. A truck with 3 shells hands over 3
## and stops; a tank one shell short takes 1 and stops. Control: a world
## whose trucks reach 50 m tops up the far tank too, and is caught.
func test_supply_trucks_top_up() -> Dictionary:
	var numbers: Dictionary = DataFiles.load_json(RESUPPLY_FILE)
	var r: Dictionary = _top_up(SimWorld)
	var c: Dictionary = _top_up(LongArmedWorld)
	var shells_due: int = ceili(TOP_UP_S / float(numbers.shell_every_s))
	var rounds_due: int = TOP_UP_S * int(numbers.rounds_per_s)
	var ok: bool = r.got[0] == shells_due and r.got[1] == 0 and r.got[2] == 0 and r.got[3] == 0 \
		and r.shells_used == r.got[0] and r.got[4] > 0 and r.got[4] <= rounds_due and r.rounds_used == r.got[4] \
		and r.circling_speed > float(numbers.stopped_m_s) and r.short_got == 3 and r.short_left == 0 \
		and r.full_used == 1 and r.full_has == r.full_load
	return {
		"name": "Supply trucks top up",
		"passed": ok and c.got[1] > 0,
		"detail": "in %d s a supply truck gave the empty tank 10 m off %d shells (one every %.0f s: %d), its stock falling %d, and the anti-air vehicle 12 m off %d rounds (at most %d), its stock falling %d; the tank 40 m off got %d, the one driving a circle at %.1f m/s %d, the enemy's %d; a truck with 3 shells handed over %d and kept %d; a tank one short took %d to %d; control: trucks reaching 50 m gave the far tank %d, caught" % [
			TOP_UP_S, r.got[0], float(numbers.shell_every_s), shells_due, r.shells_used, r.got[4], rounds_due,
			r.rounds_used, r.got[1], r.circling_speed, r.got[2], r.got[3], r.short_got, r.short_left, r.full_used,
			r.full_has, c.got[1]],
	}


## A wave on the canyon road from a column script, set up and then dug in,
## its tanks' and anti-air vehicles' guns emptied, watched BRING_UP_S.
## Returns {"short": armed vehicles not full at the end, "armed", "given":
## shells given, "used": the trucks' stock used, "on_road": trucks still on
## the road, "trucks"}.
static func _bring_up(script: GDScript) -> Dictionary:
	var made: Array = ColumnsTest._wave(script)
	var world: RefCounted = made[0]
	var column: RefCounted = made[1]
	# The columns test's wave has no side; trucks serve their own side's.
	for k in world.vehicles.size():
		world.vehicle_sides[k] = 0
	ColumnsTest._march(world, column, ColumnsTest.FORM_SECONDS * 120, func(tick: int) -> void: pass)
	var lead: int = column._first_alive(Column.Role.TANK)
	column.report_contact(column.drivers[lead].along + CONTACT_AHEAD_M)
	ColumnsTest._march(world, column, SET_UP_S * 120, func(tick: int) -> void: pass)
	column._dig_in()
	var stock: int = 0
	for vehicle in world.vehicles:
		if vehicle.load_full > 0:
			vehicle.ammo = 0
		stock += vehicle.stock_shells + vehicle.stock_rounds
	ColumnsTest._march(world, column, BRING_UP_S * 120, func(tick: int) -> void: pass)
	var out: Dictionary = {"short": 0, "armed": 0, "given": 0, "used": 0, "on_road": 0, "trucks": 0, "moving": 0}
	var left: int = 0
	for i in world.vehicles.size():
		var vehicle: RefCounted = world.vehicles[i]
		left += vehicle.stock_shells + vehicle.stock_rounds
		if vehicle.load_full > 0:
			out.armed += 1
			out.given += vehicle.ammo
			if vehicle.ammo < vehicle.load_full:
				out.short += 1
		if column.roles[i] == Column.Role.TRUCK:
			out.trucks += 1
			# How far it stands off the road's centre line: a truck that drove
			# out to the line follows a way of its own now, not the road.
			var road := RoadDriver.new()
			road.follow(column.route, vehicle)
			if absf(road.off_line(vehicle)) < 2.5:
				out.on_road += 1
		if absf(vehicle.speed) > 0.5:
			out.moving += 1
	out.used = stock - left
	return out


## A dug-in wave's convoy brings its ammunition up: with every tank's and
## anti-air vehicle's gun emptied, its supply trucks drive up to them in
## turn, and within BRING_UP_S every one is full again, the trucks' stock
## falling by exactly what they got, and the trucks end off the road, the
## wave still. Control: a wave whose convoy never comes up is caught.
func test_waves_bring_up_ammunition() -> Dictionary:
	var r: Dictionary = _bring_up(Column)
	var c: Dictionary = _bring_up(IdleConvoyColumn)
	var ok: bool = r.short == 0 and r.armed > 0 and r.given == r.used and r.on_road == 0 and r.moving == 0
	return {
		"name": "Waves bring up ammunition",
		"passed": ok and c.short > 0,
		"detail": "a wave dug in on the canyon road with its %d guns emptied: in %d s its %d supply trucks drove out to its line and brought %d shells and rounds up (stock used %d), %d guns still short, %d trucks left on the road, %d vehicles moving; control: a convoy that never comes up left %d of %d short, caught" % [
			r.armed, BRING_UP_S, r.trucks, r.given, r.used, r.short, r.on_road, r.moving, c.short, c.armed],
	}


## A tank firing out its load and a supply truck beside it, from a vehicle
## script, for 360 s: the tank fires for its first 300 s, then holds still to
## be topped up. Returns {"world", "recorded", "halfway" (at 290 s), "end"}.
static func _fire_and_fill(script: GDScript) -> Dictionary:
	var world: RefCounted = _ground(["tank", "supply_truck"], [Vector2(0.0, 0.0), Vector2(10.0, 0.0)], [0, 0],
		SimWorld, script)
	var recorded: Array = []
	var halfway := PackedFloat64Array()
	for tick in 360 * 120:
		var tank: RefCounted = _drive(DriveInput.FIRE if tick < 300 * 120 else 0)
		recorded.append(world.step([], [tank, _drive()]))
		if tick == 290 * 120 - 1:
			halfway = world.snapshot()
	return {"world": world, "recorded": recorded, "halfway": halfway, "end": world.snapshot()}


## Ammunition replays exactly: a tank firing out its load beside a supply
## truck, the truck topping it up as it goes, for 360 s; re-driven from the
## packed inputs in a new world, the state matches to the bit, and rewound to
## 290 s and re-driven, it matches again. Control: a vehicle that forgets its
## spent load on a rewind is caught.
func test_ammunition_replays_exactly() -> Dictionary:
	var r: Dictionary = _fire_and_fill(Vehicle)
	var replay: RefCounted = _ground(["tank", "supply_truck"], [Vector2(0.0, 0.0), Vector2(10.0, 0.0)], [0, 0])
	for packed in r.recorded:
		replay.step_flat(packed)
	var replayed: bool = replay.snapshot() == r.end
	var fired: int = r.world.next_bomb_id - 1
	var stock_end: int = r.world.vehicles[1].stock_shells
	r.world.restore(r.halfway)
	for tick in range(290 * 120, 360 * 120):
		r.world.step_flat(r.recorded[tick])
	var rewound: bool = r.world.snapshot() == r.end
	var c: Dictionary = _fire_and_fill(AmmoForgetfulVehicle)
	c.world.restore(c.halfway)
	for tick in range(290 * 120, 360 * 120):
		c.world.step_flat(c.recorded[tick])
	var caught: bool = c.world.snapshot() != c.end
	return {
		"name": "Ammunition replays exactly",
		"passed": replayed and rewound and caught and fired > 0,
		"detail": "a tank firing beside a supply truck for 300 s (%d shells, the truck down to %d) and then topped up for 60 s: re-driven from the packed inputs in a new world the state %s, and rewound to 290 s and re-driven it %s; control: a vehicle that forgets its spent load on a rewind was %s" % [
			fired, stock_end, "matched to the bit" if replayed else "differed", "matched again" if rewound else "differed",
			"caught" if caught else "not caught"],
	}
