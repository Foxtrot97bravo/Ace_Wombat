## Prototype missions, Front Line's vehicles: tanks, anti-air vehicles, scout
## cars and supply trucks drive through their own controls, on the power that
## reaches their tracks or wheels, slowed by rolling resistance, the slope, the
## ground they're on and the air, never by a speed cap. Every drive is checked
## against a slow check of the same physics worked out here from the vehicle
## data: a Runge-Kutta integration of speed along the ground, with each
## vehicle's top speed where its power balances what holds it back.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SpeedCappedVehicle = preload("res://tests/controls/speed_capped_vehicle.gd")
const SlopeBlindVehicle = preload("res://tests/controls/slope_blind_vehicle.gd")
const GroundBlindVehicle = preload("res://tests/controls/ground_blind_vehicle.gd")
const GluedVehicle = preload("res://tests/controls/glued_vehicle.gd")
const GripBlindSteeringVehicle = preload("res://tests/controls/grip_blind_steering_vehicle.gd")
const ForgetfulVehicle = preload("res://tests/controls/forgetful_vehicle.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_vehicles_drive_on_their_power",
	"test_slopes_slow_vehicles",
	"test_ground_slows_vehicles",
	"test_brakes_stop_and_hold",
	"test_vehicles_steer",
	"test_vehicles_replay_exactly",
]

const VEHICLES_FILE: String = "res://data/ground/vehicles.json"
const KINDS: Array[String] = ["tank", "anti_air_vehicle", "scout_car", "supply_truck"]
const DT: float = 1.0 / 120.0
## Each drive: full throttle from a standstill, facing north, for this long:
## long enough to settle at its top speed (a wheeled vehicle's last few
## percent take a minute or two).
const SECONDS: int = 200
## The slow check's Runge-Kutta steps per tick.
const FINE: int = 4
## The planes the vehicles drive on: their height where every drive starts,
## at START_Z, 13 km from their north end.
const BASE: float = 1200.0
const START_Z: float = 5000.0
## How closely each drive must follow the slow check: its speed at every tick
## end, within this share of its top speed; and how far it went, within this
## many metres.
const SPEED_AGREE: float = 0.005
const DISTANCE_AGREE_M: float = 1.0
## And how closely it must end at its top speed, the speed where its power
## balances rolling, slope and drag, after SECONDS of full throttle.
const TOP_AGREE: float = 0.005
const GRADES: Array[float] = [-0.075, -0.05, -0.03, 0.03, 0.05, 0.075]
const GROUND_GRADES: Array[float] = [0.0, 0.03]
## The brake test: full brakes after this long at full throttle on a level
## road; parked on a slope every kind's brakes hold, for HOLD_SECONDS, and on
## one too steep for any, for SLIDE_SECONDS.
const BRAKE_AFTER: int = 40
const HOLD_GRADE: float = 0.3
const HOLD_SECONDS: int = 60
const SLIDE_GRADE: float = 1.0
const SLIDE_SECONDS: int = 10
## The steering test: how closely each circle's radius must match.
const RADIUS_AGREE: float = 0.01


static func _data() -> Dictionary:
	return DataFiles.load_json(VEHICLES_FILE)


## A plane, 4 km across and 14 km north to south, rising `grade` m per metre
## northward (falling if negative), BASE m high at START_Z.
static func _plane(grade: float) -> RefCounted:
	var t: RefCounted = Terrain.new()
	t.cells_x = 40
	t.cells_z = 140
	t.cell_size = 100.0
	t.origin_x = -2000.0
	t.origin_z = -8000.0
	var heights := PackedFloat32Array()
	for j in t.cells_z + 1:
		var z: float = t.origin_z + j * t.cell_size
		for i in t.cells_x + 1:
			heights.append(BASE + grade * (START_Z - z))
	t.heights = heights
	t._setup()
	return t


## A world on such a plane, all of it road, sand or open ground.
static func _world(surface: String, grade: float) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = _plane(grade)
	var map: Dictionary = {}
	if surface == "road":
		map["roads"] = {"test": {"width_m": 4000.0, "points": [[0.0, 6000.0], [0.0, -8000.0]]}}
	elif surface == "sand":
		map["sand"] = [{"z0": -8000.0, "dz": 14000.0, "from_x": [-2000.0, -2000.0], "to_x": [2000.0, 2000.0]}]
	world.structures.configure(map)
	return world


## One drive: a vehicle of a kind (or a control built on it) at full throttle
## from a standstill, north, for SECONDS. Returns {"speeds": speed at every
## tick end, "travelled": metres along the ground, "surfaces": what it was
## on}.
static func _drive(kind: String, surface: String, grade: float, script: GDScript = Vehicle, tune: Callable = Callable()) -> Dictionary:
	var world: RefCounted = _world(surface, grade)
	world.add_vehicle(kind, 0.0, START_Z, 0.0)
	if script != Vehicle:
		var control: RefCounted = script.new().configure(kind, _data()[kind])
		control.place(world, 0.0, START_Z, 0.0)
		if tune.is_valid():
			tune.call(control)
		world.vehicles[0] = control
	var vehicle: RefCounted = world.vehicles[0]
	var drive := DriveInput.new()
	drive.throttle = 1.0
	var speeds := PackedFloat64Array()
	var seen: Dictionary = {}
	for tick in SECONDS * 120:
		world.step([], [drive])
		speeds.append(vehicle.speed)
		seen[world.structures.surface_at(vehicle.position.x, vehicle.position.z, world.terrain)[1]] = true
	var level: float = START_Z - vehicle.ground_z
	return {"speeds": speeds, "travelled": level * sqrt(1.0 + grade * grade), "surfaces": seen.keys()}


## The slow check's acceleration along the ground, m/s², worked out from the
## vehicle data: the engine's push (the power reaching the ground over speed,
## no more than the gears or the grip allow), the slope's pull, the air's
## drag, and rolling resistance and the brakes against motion.
static func _acceleration(d: Dictionary, surface: String, grade: float, v: float, s: float, throttle: float = 1.0,
		brake: float = 0.0) -> float:
	var level: float = 1.0 / sqrt(1.0 + grade * grade)
	var rise: float = grade * level
	var weight: float = float(d.mass_kg) * SimConstants.GRAVITY
	var pressing: float = weight * level
	var on: Dictionary = d.ground[surface]
	var power: float = float(d.engine_kw) * 1000.0 * float(d.drivetrain_efficiency)
	var most: float = minf(float(d.tractive_share) * weight, float(on.grip) * pressing)
	var push: float = throttle * minf(power / maxf(absf(v), 0.01), most)
	var air: float = 0.5 * Atmosphere.density(BASE + s * rise) * float(d.drag_area_m2) * v * absf(v)
	var free: float = push - weight * rise - air
	var hold: float = (float(on.rolling) + float(d.rolling_per_ms) * absf(v)) * pressing + brake * float(on.grip) * pressing
	if v == 0.0:
		if absf(free) <= hold:
			return 0.0
		return (free - signf(free) * hold) / float(d.mass_kg)
	return (free - signf(v) * hold) / float(d.mass_kg)


## The slow check: speed and distance along the ground at every tick end,
## by Runge-Kutta in FINE steps a tick. Returns {"speeds", "travelled"}.
static func _slow(d: Dictionary, surface: String, grade: float) -> Dictionary:
	var v: float = 0.0
	var s: float = 0.0
	var h: float = DT / FINE
	var speeds := PackedFloat64Array()
	for tick in SECONDS * 120:
		for k in FINE:
			var a1: float = _acceleration(d, surface, grade, v, s)
			var a2: float = _acceleration(d, surface, grade, v + a1 * h * 0.5, s + v * h * 0.5)
			var a3: float = _acceleration(d, surface, grade, v + a2 * h * 0.5, s + (v + a1 * h * 0.5) * h * 0.5)
			var a4: float = _acceleration(d, surface, grade, v + a3 * h, s + (v + a2 * h * 0.5) * h)
			var v_next: float = v + (a1 + 2.0 * a2 + 2.0 * a3 + a4) * h / 6.0
			s += (v + 2.0 * (v + a1 * h * 0.5) + 2.0 * (v + a2 * h * 0.5) + (v + a3 * h)) * h / 6.0
			v = v_next
		speeds.append(v)
	return {"speeds": speeds, "travelled": s}


## The top speed: where the engine's push at full throttle balances the
## slope, the drag and rolling resistance, found by halving; in the air
## `along` m along the ground from the start (the air is thicker lower down).
static func _top_speed(d: Dictionary, surface: String, grade: float, along: float = 0.0) -> float:
	var lo: float = 0.0
	var hi: float = 200.0
	for i in 80:
		var v: float = (lo + hi) * 0.5
		if _acceleration(d, surface, grade, v, along) > 0.0:
			lo = v
		else:
			hi = v
	return lo


## How a drive compares with the slow check: {"speed_gap": the widest gap at
## any tick end as a share of the top speed, "distance_gap": m, "top": the top
## speed, "end": where it ended, "top_gap": as a share, "ok"}.
static func _judge(run: Dictionary, slow: Dictionary, top: float) -> Dictionary:
	var widest: float = 0.0
	for i in run.speeds.size():
		widest = maxf(widest, absf(run.speeds[i] - slow.speeds[i]))
	var end: float = run.speeds[run.speeds.size() - 1]
	var out: Dictionary = {
		"speed_gap": widest / maxf(top, 0.1), "distance_gap": absf(run.travelled - slow.travelled),
		"top": top, "end": end, "top_gap": absf(end - top) / maxf(top, 0.1),
	}
	out["ok"] = out.speed_gap <= SPEED_AGREE and out.distance_gap <= DISTANCE_AGREE_M and out.top_gap <= TOP_AGREE
	return out


## Seconds until a drive first reaches a share of a speed.
static func _time_to(speeds: PackedFloat64Array, speed: float) -> float:
	for i in speeds.size():
		if speeds[i] >= speed:
			return (i + 1) * DT
	return INF


## Vehicles drive on their power: each kind, at full throttle from a
## standstill on a level road, follows the slow check of its power against
## rolling resistance and drag at every tick, and ends at the top speed where
## they balance. Control: a vehicle with no rolling resistance or drag, held
## to the same top speed by a speed cap, gets there the wrong way and is
## caught.
func test_vehicles_drive_on_their_power() -> Dictionary:
	var data: Dictionary = _data()
	var passed: bool = true
	var notes: Array[String] = []
	var widest: float = 0.0
	var caught: int = 0
	for kind in KINDS:
		var d: Dictionary = data[kind]
		var slow: Dictionary = _slow(d, "road", 0.0)
		var top: float = _top_speed(d, "road", 0.0)
		var run: Dictionary = _drive(kind, "road", 0.0)
		var judged: Dictionary = _judge(run, slow, top)
		passed = passed and judged.ok and run.surfaces == ["road"]
		widest = maxf(widest, judged.speed_gap)
		notes.append("%s %.1f km/h (%.1f s to 90%%)" % [d.name, judged.end * 3.6, _time_to(run.speeds, 0.9 * top)])
		var capped: Dictionary = _judge(_drive(kind, "road", 0.0, SpeedCappedVehicle, func(v: RefCounted) -> void: v.cap = top), slow, top)
		if not capped.ok:
			caught += 1
	passed = passed and caught == KINDS.size()
	return {
		"name": "Vehicles drive on their power",
		"passed": passed,
		"detail": "at full throttle from a standstill on a level road, each kind followed the slow check of its power against rolling resistance and drag to within %.2f%% of its top speed at every tick, and after %d s was doing the speed where they balance: %s; control: no rolling resistance or drag and a speed cap at the same top speed was caught for %d of %d kinds" % [
			100.0 * widest, SECONDS, ", ".join(notes), caught, KINDS.size()],
	}


## Slopes slow vehicles: on roads climbing and falling 3, 5 and 7.5 percent,
## each kind follows the slow check and ends at the speed where its power
## balances the slope's pull as well: slower uphill, faster downhill.
## Control: a vehicle blind to the slope is caught.
func test_slopes_slow_vehicles() -> Dictionary:
	var data: Dictionary = _data()
	var passed: bool = true
	var widest: float = 0.0
	var notes: Array[String] = []
	var caught: int = 0
	var controls: int = 0
	for kind in KINDS:
		var d: Dictionary = data[kind]
		var level: float = _top_speed(d, "road", 0.0)
		var ends := PackedFloat64Array()
		for grade in GRADES:
			var slow: Dictionary = _slow(d, "road", grade)
			var top: float = _top_speed(d, "road", grade, slow.travelled)
			var judged: Dictionary = _judge(_drive(kind, "road", grade), slow, top)
			passed = passed and judged.ok and (top < level if grade > 0.0 else top > level)
			widest = maxf(widest, judged.speed_gap)
			ends.append(judged.end)
			if absf(grade) == 0.05:
				controls += 1
				if not _judge(_drive(kind, "road", grade, SlopeBlindVehicle), slow, top).ok:
					caught += 1
		notes.append("%s %.0f km/h up 7.5%% and %.0f down it (%.0f level)" % [d.name, ends[GRADES.find(0.075)] * 3.6, ends[GRADES.find(-0.075)] * 3.6, level * 3.6])
	passed = passed and caught == controls
	return {
		"name": "Slopes slow vehicles",
		"passed": passed,
		"detail": "on roads climbing and falling 3, 5 and 7.5%%, every kind followed the slow check to within %.2f%% of its top speed at every tick and ended where its power balanced the slope as well, slower uphill and faster downhill: %s; control: a vehicle blind to the slope was caught in %d of %d drives" % [
			100.0 * widest, "; ".join(notes), caught, controls],
	}


## The ground slows vehicles: on open ground and sand, level and climbing 3
## percent, each kind follows the slow check of that ground's rolling
## resistance and grip, slower than on a road. Control: a vehicle that rolls
## on every surface as on a road is caught.
func test_ground_slows_vehicles() -> Dictionary:
	var data: Dictionary = _data()
	var passed: bool = true
	var widest: float = 0.0
	var notes: Array[String] = []
	var caught: int = 0
	var controls: int = 0
	for kind in KINDS:
		var d: Dictionary = data[kind]
		var road: float = _top_speed(d, "road", 0.0)
		var ends: Dictionary = {}
		for surface in ["ground", "sand"]:
			for grade in GROUND_GRADES:
				var slow: Dictionary = _slow(d, surface, grade)
				var top: float = _top_speed(d, surface, grade, slow.travelled)
				var run: Dictionary = _drive(kind, surface, grade)
				var judged: Dictionary = _judge(run, slow, top)
				passed = passed and judged.ok and top < road and run.surfaces == [surface]
				widest = maxf(widest, judged.speed_gap)
				ends[surface + (" level" if grade == 0.0 else " climbing")] = judged.end
				if grade == 0.0:
					controls += 1
					if not _judge(_drive(kind, surface, grade, GroundBlindVehicle), slow, top).ok:
						caught += 1
		notes.append("%s %.0f km/h on open ground and %.0f on sand (%.0f on a road)" % [d.name, ends["ground level"] * 3.6, ends["sand level"] * 3.6, road * 3.6])
	passed = passed and caught == controls
	return {
		"name": "The ground slows vehicles",
		"passed": passed,
		"detail": "on open ground and sand, level and climbing 3%%, every kind followed the slow check of that ground's rolling resistance and grip to within %.2f%% of its top speed at every tick, slower than on a road: %s; control: a vehicle that rolls everywhere as on a road was caught in %d of %d drives" % [
			100.0 * widest, "; ".join(notes), caught, controls],
	}


## Integrates the slow check from a speed and distance for some ticks, at a
## throttle and brake, and returns [speed, distance] at every tick end, as
## {"speeds", "travelled"}. A speed that would cross zero stops at zero, as
## friction can only stop a vehicle.
static func _slow_from(d: Dictionary, surface: String, grade: float, v: float, s: float, ticks: int, throttle: float,
		brake: float) -> Dictionary:
	var h: float = DT / FINE
	var speeds := PackedFloat64Array()
	for tick in ticks:
		for k in FINE:
			var a1: float = _acceleration(d, surface, grade, v, s, throttle, brake)
			var a2: float = _acceleration(d, surface, grade, v + a1 * h * 0.5, s + v * h * 0.5, throttle, brake)
			var a3: float = _acceleration(d, surface, grade, v + a2 * h * 0.5, s + (v + a1 * h * 0.5) * h * 0.5, throttle, brake)
			var a4: float = _acceleration(d, surface, grade, v + a3 * h, s + (v + a2 * h * 0.5) * h, throttle, brake)
			var v_next: float = v + (a1 + 2.0 * a2 + 2.0 * a3 + a4) * h / 6.0
			var s_next: float = s + (v + 2.0 * (v + a1 * h * 0.5) + 2.0 * (v + a2 * h * 0.5) + (v + a3 * h)) * h / 6.0
			if v != 0.0 and signf(v_next) != signf(v):
				# It stops inside this step: where, by the step's own deceleration.
				s_next = s + v * v / (2.0 * absf(a1)) * signf(v)
				v_next = 0.0
			v = v_next
			s = s_next
		speeds.append(v)
	return {"speeds": speeds, "travelled": s}


## A vehicle of a kind (or a control) parked facing north on a plane, driven
## by `plan` each tick for `ticks`. Returns {"speeds" and "distances" (m along
## the ground, signed) at every tick end, "travelled": the last of them,
## "world", "vehicle"}.
static func _run(world: RefCounted, kind: String, script: GDScript, plan: Callable, ticks: int, grade: float) -> Dictionary:
	world.add_vehicle(kind, 0.0, START_Z, 0.0)
	if script != Vehicle:
		var control: RefCounted = script.new().configure(kind, _data()[kind])
		control.place(world, 0.0, START_Z, 0.0)
		world.vehicles[0] = control
	var vehicle: RefCounted = world.vehicles[0]
	var speeds := PackedFloat64Array()
	var distances := PackedFloat64Array()
	var drive := DriveInput.new()
	var along: float = sqrt(1.0 + grade * grade)
	for tick in ticks:
		plan.call(tick, drive)
		world.step([], [drive])
		speeds.append(vehicle.speed)
		distances.append((START_Z - vehicle.ground_z) * along)
	return {"speeds": speeds, "distances": distances, "travelled": distances[ticks - 1], "world": world, "vehicle": vehicle}


## One kind's brake checks, by a vehicle script: {"stop_gap": the widest
## speed gap from the slow check while braking, m/s, "stop_m": how far it
## took to stop, "stop_slow_m", "stop_s": how long, "held": whether it stayed
## put on the HOLD_GRADE slope, "slid_gap": the widest speed gap from the
## slow check while sliding down SLIDE_GRADE, "slid": m it slid, "ok"}.
static func _brakes(kind: String, script: GDScript) -> Dictionary:
	var d: Dictionary = _data()[kind]
	var full_then_brake := func(tick: int, drive: RefCounted) -> void:
		drive.throttle = 1.0 if tick < BRAKE_AFTER * 120 else 0.0
		drive.brake = 0.0 if tick < BRAKE_AFTER * 120 else 1.0
	var ticks: int = BRAKE_AFTER * 120 + 30 * 120
	var run: Dictionary = _run(_world("road", 0.0), kind, script, full_then_brake, ticks, 0.0)
	var going: Dictionary = _slow_from(d, "road", 0.0, 0.0, 0.0, BRAKE_AFTER * 120, 1.0, 0.0)
	var v0: float = going.speeds[going.speeds.size() - 1]
	var stopping: Dictionary = _slow_from(d, "road", 0.0, v0, going.travelled, 30 * 120, 0.0, 1.0)
	var gap: float = 0.0
	var stopped_at: int = -1
	for i in 30 * 120:
		gap = maxf(gap, absf(run.speeds[BRAKE_AFTER * 120 + i] - stopping.speeds[i]))
		if stopped_at < 0 and run.speeds[BRAKE_AFTER * 120 + i] == 0.0:
			stopped_at = i
	var out: Dictionary = {"stop_gap": gap, "stop_m": run.travelled - run.distances[BRAKE_AFTER * 120 - 1],
		"stop_slow_m": stopping.travelled - going.travelled, "stop_s": (stopped_at + 1) * DT}
	# Parked on a slope its brakes hold: still, to the bit.
	var parked := func(tick: int, drive: RefCounted) -> void:
		drive.throttle = 0.0
		drive.brake = 1.0
	var hold: Dictionary = _run(_world("road", HOLD_GRADE), kind, script, parked, HOLD_SECONDS * 120, HOLD_GRADE)
	out["held"] = hold.vehicle.ground_z == START_Z and hold.vehicle.speed == 0.0
	# Parked on one too steep for them: it slides back down, as the slow check
	# slides.
	var slide: Dictionary = _run(_world("road", SLIDE_GRADE), kind, script, parked, SLIDE_SECONDS * 120, SLIDE_GRADE)
	var sliding: Dictionary = _slow_from(d, "road", SLIDE_GRADE, 0.0, 0.0, SLIDE_SECONDS * 120, 0.0, 1.0)
	var slid_gap: float = 0.0
	for i in SLIDE_SECONDS * 120:
		slid_gap = maxf(slid_gap, absf(slide.speeds[i] - sliding.speeds[i]))
	out["slid_gap"] = slid_gap
	out["slid"] = -slide.travelled
	out["slid_slow"] = -sliding.travelled
	out["ok"] = gap <= SPEED_AGREE * v0 and absf(out.stop_m - out.stop_slow_m) <= DISTANCE_AGREE_M and out.held \
			and slid_gap <= SPEED_AGREE * absf(sliding.speeds[sliding.speeds.size() - 1]) and absf(out.slid - out.slid_slow) <= DISTANCE_AGREE_M \
			and out.slid > 1.0
	return out


## Brakes stop and hold: after 40 s at full throttle on a level road, each
## kind on full brakes slows as the slow check of its brakes' grip, rolling
## resistance and drag does, and stops where it does; parked with its brakes
## on, every kind stays put, to the bit, on a 30 percent slope for a minute,
## and slides back down a 100 percent one as the slow check slides. Control:
## brakes that hold on any slope are caught.
func test_brakes_stop_and_hold() -> Dictionary:
	var data: Dictionary = _data()
	var passed: bool = true
	var notes: Array[String] = []
	var caught: int = 0
	for kind in KINDS:
		var b: Dictionary = _brakes(kind, Vehicle)
		passed = passed and b.ok
		notes.append("%s %.1f m in %.1f s (slow check %.1f m), slid %.1f m in %d s (%.1f m)" % [
			data[kind].name, b.stop_m, b.stop_s, b.stop_slow_m, b.slid, SLIDE_SECONDS, b.slid_slow])
		if not _brakes(kind, GluedVehicle).ok:
			caught += 1
	passed = passed and caught == KINDS.size()
	return {
		"name": "Brakes stop and hold",
		"passed": passed,
		"detail": "full brakes after %d s at full throttle on a level road stopped each kind as the slow check of its grip, rolling resistance and drag does: %s; parked with the brakes on, all 4 stayed put to the bit for %d s on a %.0f%% slope and slid back down a %.0f%% one as the slow check slides; control: brakes that hold on any slope were caught for %d of %d kinds" % [
			BRAKE_AFTER, "; ".join(notes), HOLD_SECONDS, HOLD_GRADE * 100.0, SLIDE_GRADE * 100.0, caught, KINDS.size()],
	}


## The radius of the circle through three points (level).
static func _circle_radius(a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab: float = Vector2(a.x - b.x, a.z - b.z).length()
	var bc: float = Vector2(b.x - c.x, b.z - c.z).length()
	var ca: float = Vector2(c.x - a.x, c.z - a.z).length()
	var area2: float = absf((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z))
	return ab * bc * ca / maxf(2.0 * area2, 1e-12)


## One kind's circles at full lock on a level road, by a vehicle script:
## {"slow_radius": measured at a crawl, "slow_expected", "fast_radius":
## measured at full throttle, settled, "fast_expected", "pivot_rate": the
## tracked kinds' pivot on the spot, °/s, "ok"}.
static func _circles(kind: String, script: GDScript) -> Dictionary:
	var d: Dictionary = _data()[kind]
	var on: Dictionary = d.ground["road"]
	var out: Dictionary = {}
	var ok: bool = true
	var g: float = SimConstants.GRAVITY
	if bool(d.tracked):
		# A pivot on the spot: no throttle, full right lock, for 5 s.
		var pivot := func(tick: int, drive: RefCounted) -> void:
			drive.steer = 1.0
		var spun: Dictionary = _run(_world("road", 0.0), kind, script, pivot, 5 * 120, 0.0)
		var turned: float = spun.vehicle.heading
		out["pivot_rate"] = rad_to_deg(wrapf(turned, 0.0, TAU)) / 5.0
		ok = ok and absf(out.pivot_rate - float(d.pivot_turn_dps)) <= 0.01 * float(d.pivot_turn_dps) \
				and spun.vehicle.ground_z == START_Z and spun.vehicle.ground_x == 0.0
	# At a crawl: a little throttle, full lock. Wheeled kinds turn on their
	# wheelbase and front wheels' furthest turn; tracked ones at their pivot
	# rate.
	var crawl_throttle: float = 0.1 if bool(d.tracked) else 0.03
	var crawl := func(tick: int, drive: RefCounted) -> void:
		drive.throttle = crawl_throttle
		drive.steer = 1.0
	var slow: Dictionary = _run(_world("road", 0.0), kind, script, crawl, 60 * 120, 0.0)
	var points: Array = _last_points(slow, kind, script, crawl)
	var v: float = slow.vehicle.speed
	out["slow_radius"] = _circle_radius(points[0], points[1], points[2])
	if bool(d.tracked):
		out["slow_expected"] = v / minf(deg_to_rad(float(d.pivot_turn_dps)), float(on.grip) * g / v)
	else:
		out["slow_expected"] = maxf(float(d.wheelbase_m) / tan(deg_to_rad(float(d.steer_max_deg))), v * v / (float(on.grip) * g))
	ok = ok and absf(out.slow_radius - out.slow_expected) <= RADIUS_AGREE * out.slow_expected
	# At full throttle, settled: as tight as the grip holds at that speed.
	var full := func(tick: int, drive: RefCounted) -> void:
		drive.throttle = 1.0
		drive.steer = 1.0
	var fast: Dictionary = _run(_world("road", 0.0), kind, script, full, SECONDS * 120, 0.0)
	points = _last_points(fast, kind, script, full)
	v = fast.vehicle.speed
	out["fast_speed"] = v
	out["fast_radius"] = _circle_radius(points[0], points[1], points[2])
	out["fast_expected"] = v * v / (float(on.grip) * g)
	ok = ok and absf(out.fast_radius - out.fast_expected) <= RADIUS_AGREE * out.fast_expected
	out["ok"] = ok
	return out


## Three points a second apart on the circle a run has settled into, driven
## on for 2 s more.
static func _last_points(run: Dictionary, kind: String, script: GDScript, plan: Callable) -> Array:
	var world: RefCounted = run.world
	var vehicle: RefCounted = run.vehicle
	var drive := DriveInput.new()
	var points: Array = [vehicle.position]
	for second in 2:
		for tick in 120:
			plan.call(0, drive)
			world.step([], [drive])
		points.append(vehicle.position)
	return points


## Vehicles steer: tracked kinds pivot on the spot at their pivot rate; at a
## crawl at full lock, wheeled kinds drive the circle their wheelbase and
## front wheels' turn give, tracked ones the circle their pivot rate gives;
## and at full throttle at full lock, every kind's circle is as tight as its
## grip holds at that speed, and no tighter. Control: steering that turns as
## tight at speed as at a crawl is caught.
func test_vehicles_steer() -> Dictionary:
	var data: Dictionary = _data()
	var passed: bool = true
	var notes: Array[String] = []
	var caught: int = 0
	for kind in KINDS:
		var c: Dictionary = _circles(kind, Vehicle)
		passed = passed and c.ok
		var note: String = "%s %.1f m at a crawl (%.1f expected), %.0f m at %.0f km/h (%.0f)" % [
			data[kind].name, c.slow_radius, c.slow_expected, c.fast_radius, c.fast_speed * 3.6, c.fast_expected]
		if c.has("pivot_rate"):
			note += ", pivoting %.1f°/s" % c.pivot_rate
		notes.append(note)
		if not _circles(kind, GripBlindSteeringVehicle).ok:
			caught += 1
	passed = passed and caught == KINDS.size()
	return {
		"name": "Vehicles steer",
		"passed": passed,
		"detail": "at full lock on a level road, each kind's circle matched its steering at a crawl and its grip at full throttle, to within 1%%: %s; control: steering as tight at speed as at a crawl was caught for %d of %d kinds" % [
			"; ".join(notes), caught, KINDS.size()],
	}


## The replay test's drive: the tank on the landing beach's sand, heading
## inland; the anti-air vehicle on open ground past it; the scout car on the
## canyon road and the supply truck on the coast road, each heading along it,
## its 20th point from the beach exit.
const REPLAY_SECONDS: int = 60


## Where each kind starts the replay drive: [x, z, heading].
static func _replay_spots() -> Array:
	var roads: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads
	var spots: Array = [[-8950.0, 1440.0, PI * 0.5], [-8300.0, 1250.0, PI * 0.5]]
	for name in ["canyon_road", "coast_road"]:
		var a: Array = roads[name].points[20]
		var b: Array = roads[name].points[21]
		spots.append([float(a[0]), float(a[1]), atan2(float(b[0]) - float(a[0]), float(a[1]) - float(b[1]))])
	return spots


## The Front Line map with one of each kind parked at the replay spots, each
## built from a vehicle script.
static func _replay_world(script: GDScript) -> RefCounted:
	var world: RefCounted = TestWorlds.front_line()
	var spots: Array = _replay_spots()
	for k in KINDS.size():
		world.add_vehicle(KINDS[k], spots[k][0], spots[k][1], spots[k][2])
		if script != Vehicle:
			var control: RefCounted = script.new().configure(KINDS[k], _data()[KINDS[k]])
			control.place(world, spots[k][0], spots[k][1], spots[k][2])
			world.vehicles[k] = control
	return world


## Each vehicle's controls on a tick of the replay drive: the throttle and
## steering wander, and every few seconds it brakes hard.
static func _wander(tick: int, k: int, drive: RefCounted) -> void:
	var t: float = tick * DT
	drive.throttle = clampf(0.8 + 0.3 * sin(t * (0.21 + 0.07 * k) + k) + 0.15 * sin(t * 1.3 + 2.0 * k), -0.3, 1.0)
	drive.steer = 0.15 * sin(t * (0.17 + 0.05 * k) + 1.7 * k) + 0.05 * sin(t * 0.9 + k)
	drive.brake = 1.0 if (tick / 120 + 3 * k) % 9 == 0 else 0.0


## Vehicles replay and rewind exactly: one of each kind drives a minute near
## the landing beach, on its sand, open ground and the roads, its throttle,
## steering and brakes wandering. Re-driven from the packed inputs in a new
## world, every bit of the world's state matches at the end; rewound to the
## half-minute and re-driven, it matches again. Control: a vehicle that
## doesn't keep its speed in its state is caught on the rewind.
func test_vehicles_replay_exactly() -> Dictionary:
	var result: Dictionary = _replay(Vehicle)
	var control: Dictionary = _replay(ForgetfulVehicle)
	var surfaces: Array = result.surfaces.keys()
	surfaces.sort()
	return {
		"name": "Vehicles replay and rewind exactly",
		"passed": result.replayed and result.rewound and surfaces.has("sand") and surfaces.has("ground") \
				and surfaces.has("road") and not control.rewound,
		"detail": "one of each kind drove %d s near the landing beach on wandering controls, over %s, %.0f m between them; re-driven from the packed inputs in a new world the state %s, and rewound to %d s and re-driven it %s; control: a vehicle that doesn't keep its speed in its state was %s on the rewind" % [
			REPLAY_SECONDS, ", ".join(surfaces), result.driven, "matched to the bit" if result.replayed else "differed",
			REPLAY_SECONDS / 2, "matched to the bit" if result.rewound else "differed",
			"caught" if not control.rewound else "not caught"],
	}


## Drives the replay drive with vehicles from a script, then replays it in a
## new world and rewinds it to halfway. Returns {"replayed", "rewound",
## "surfaces": the surfaces driven on, "driven": m driven between them}.
static func _replay(script: GDScript) -> Dictionary:
	var world: RefCounted = _replay_world(script)
	var drives: Array = []
	for k in KINDS.size():
		drives.append(DriveInput.new())
	var recorded: Array = []
	var halfway := PackedFloat64Array()
	var surfaces: Dictionary = {}
	var driven: float = 0.0
	var ticks: int = REPLAY_SECONDS * 120
	for tick in ticks:
		for k in KINDS.size():
			_wander(tick, k, drives[k])
		var before: Array = []
		for vehicle in world.vehicles:
			before.append(Vector2(vehicle.ground_x, vehicle.ground_z))
		recorded.append(world.step([], drives))
		for k in world.vehicles.size():
			var vehicle: RefCounted = world.vehicles[k]
			driven += Vector2(vehicle.ground_x, vehicle.ground_z).distance_to(before[k])
			surfaces[world.structures.surface_at(vehicle.ground_x, vehicle.ground_z, world.terrain)[1]] = true
		if tick == ticks / 2 - 1:
			halfway = world.snapshot()
	var end: PackedFloat64Array = world.snapshot()
	var replay: RefCounted = _replay_world(script)
	for packed in recorded:
		replay.step_flat(packed)
	var replayed: bool = replay.snapshot() == end
	world.restore(halfway)
	for tick in range(ticks / 2, ticks):
		world.step_flat(recorded[tick])
	return {"replayed": replayed, "rewound": world.snapshot() == end, "surfaces": surfaces, "driven": driven}
