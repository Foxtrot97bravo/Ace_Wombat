## Prototype missions, Front Line: bombs and rockets strike the vehicles they
## touch as the vehicles drive, and their blasts hurt every vehicle near
## where they burst by the same rule as trucks (Stage 10). Every shot is
## checked against a slow check stepping 5 cm at a time along the weapon's
## path each tick, with every vehicle's box moving as it moved that tick.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const BombBlast = preload("res://sim/bodies/bomb_blast.gd")
const DataFiles = preload("res://sim/data_files.gd")
const VehiclesTest = preload("res://tests/front_line_vehicles_test.gd")
const VehicleBlindWorld = preload("res://tests/controls/vehicle_blind_world.gd")
const FrozenBoxVehicle = preload("res://tests/controls/frozen_box_vehicle.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_bombs_and_rockets_strike_vehicles",
]

const KINDS: Array[String] = ["tank", "anti_air_vehicle", "scout_car", "supply_truck"]
const DT: float = 1.0 / 120.0
const SEED: int = 15001
## Shots: half rockets, half heavy bombs, each at one of the four vehicles,
## and the controls' share.
const SHOTS: int = 200
const CONTROL_SHOTS: int = 80
## The vehicles drive up a road climbing this grade, side by side, each
## turning gently, at full throttle; shots start after this many seconds and
## up to this many more.
const GRADE: float = 0.05
const DRIVE_FIRST: int = 12
const DRIVE_SPREAD_TICKS: int = 600
## The slow check's step along each tick's path, and how closely the sim's
## burst must sit on the box it struck.
const STEP_M: float = 0.05
const SURFACE_M: float = 0.05
const DAMAGE_AGREE: float = 0.01
## Each shot is followed for at most this long.
const SHOT_TICKS: int = 240


## A road plane with one of each kind on it, from a world script and a
## vehicle script, driven DRIVE_FIRST s. Returns the world.
static func _world(world_script: GDScript, vehicle_script: GDScript) -> RefCounted:
	var world: RefCounted = world_script.new()
	world.terrain = VehiclesTest._plane(GRADE)
	world.structures.configure({"roads": {"test": {"width_m": 4000.0, "points": [[0.0, 6000.0], [0.0, -8000.0]]}}})
	var data: Dictionary = DataFiles.load_json(VehiclesTest.VEHICLES_FILE)
	for k in KINDS.size():
		var x: float = -45.0 + 30.0 * k
		world.add_vehicle(KINDS[k], x, VehiclesTest.START_Z, 0.0)
		if vehicle_script != Vehicle:
			var control: RefCounted = vehicle_script.new().configure(KINDS[k], data[KINDS[k]])
			control.place(world, x, VehiclesTest.START_Z, 0.0)
			world.vehicles[k] = control
	world.bomb_type_index("heavy_bomb")
	world.rocket_type_index("rocket")
	for tick in DRIVE_FIRST * 120:
		world.step([], _drives())
	return world


## Every vehicle at full throttle, each steering a little differently.
static func _drives() -> Array:
	var drives: Array = []
	for k in KINDS.size():
		var drive := DriveInput.new()
		drive.throttle = 1.0
		drive.steer = 0.04 * (k - 1.5)
		drives.append(drive)
	return drives


## A vehicle's box pose as it stood `share` of the way through the tick just
## stepped: [middle, turn].
static func _pose(vehicle: RefCounted, share: float) -> Array:
	var turn: Quaternion = vehicle.was_orientation.slerp(vehicle.orientation(), share)
	return [vehicle.was_position.lerp(vehicle.position, share) + turn * Vector3(0.0, vehicle.half.y, 0.0), turn]


static func _local(vehicle: RefCounted, share: float, point: Vector3) -> Vector3:
	var pose: Array = _pose(vehicle, share)
	return (pose[1] as Quaternion).inverse() * (point - pose[0])


static func _inside(local: Vector3, half: Vector3) -> bool:
	return absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z


## The slow check of one tick: stepping STEP_M at a time along the weapon's
## path from p0 to p1, with every vehicle's box moving as it moved this tick,
## the first step inside a box or under the ground: Vector2(fraction of the
## tick, vehicle index, or -2 for the ground), or (-1, -1).
static func _slow_touch(world: RefCounted, p0: Vector3, p1: Vector3) -> Vector2:
	var steps: int = maxi(1, ceili(p0.distance_to(p1) / STEP_M))
	for s in steps + 1:
		var f: float = float(s) / steps
		var point: Vector3 = p0.lerp(p1, f)
		for k in world.vehicles.size():
			var vehicle: RefCounted = world.vehicles[k]
			if _inside(_local(vehicle, f, point), vehicle.half):
				return Vector2(f, k)
		if point.y <= world.terrain.height_at(point.x, point.z):
			return Vector2(f, -2)
	return Vector2(-1.0, -1.0)


## The blast's damage to a vehicle from a burst, worked out here: its box's
## distance from the burst as the box stood at that moment, an up-and-out
## bomb blast counting height above it as 1 / up_share as far, a rocket's
## counting distance behind its path as 1 / back_share as far.
static func _expected(type: RefCounted, vehicle: RefCounted, share: float, at: Vector3, way: Vector3) -> float:
	var p: Vector3 = _local(vehicle, share, at)
	var half: Vector3 = vehicle.half
	var across: float = maxf(absf(p.x) - half.x, 0.0)
	var along: float = maxf(absf(p.z) - half.z, 0.0)
	var up: float = 0.0
	if -half.y - p.y > 0.0:
		up = (-half.y - p.y) / type.up_share
	elif p.y - half.y > 0.0:
		up = p.y - half.y
	var gap: float = Vector3(across, up, along).length()
	if type.back_share < 1.0:
		var pose: Array = _pose(vehicle, share)
		var nearest: Vector3 = pose[0] + (pose[1] as Quaternion) * Vector3(clampf(p.x, -half.x, half.x),
				clampf(p.y, -half.y, half.y), clampf(p.z, -half.z, half.z))
		var toward: Vector3 = nearest - at
		if toward.length() > 0.0:
			var back: float = toward.dot(way) / toward.length()
			if back < 0.0:
				gap *= sqrt(1.0 - back * back + (back / type.back_share) * (back / type.back_share))
	return BombBlast.at_distance(type, gap)


## One shot: a rocket or a heavy bomb at one vehicle, aimed at a point in or
## near its box. Returns {"touch": what the slow check found first (-1 none,
## -2 the ground, else the vehicle), "struck": the vehicle the sim burst on,
## or -1, "late": whether it burst after the slow check's touch, "off": how
## far its burst sat off the box it struck, "wrong": vehicles handed the
## wrong damage, "rocket"}.
static func _shot(world: RefCounted, index: int, rng: RandomNumberGenerator) -> Dictionary:
	var rocket: bool = index % 2 == 0
	var target: RefCounted = world.vehicles[index % KINDS.size()]
	var half: Vector3 = target.half
	var aim: Vector3 = target.centre() + target.orientation() * Vector3(rng.randf_range(-1.0, 1.0) * (half.x + 1.5),
			rng.randf_range(-1.0, 1.0) * (half.y + 1.0), rng.randf_range(-1.0, 1.0) * (half.z + 1.5))
	var azimuth: float = rng.randf_range(0.0, TAU)
	var dive: float = deg_to_rad(rng.randf_range(4.0, 30.0) if rocket else rng.randf_range(30.0, 80.0))
	var way := Vector3(cos(azimuth) * cos(dive), -sin(dive), sin(azimuth) * cos(dive))
	var start: Vector3 = aim - way * rng.randf_range(12.0, 25.0)
	var speed: float = rng.randf_range(250.0, 400.0) if rocket else rng.randf_range(150.0, 300.0)
	var weapon: RefCounted
	if rocket:
		weapon = world.fire_rocket(world.rocket_type_index("rocket"), -1, start, way * speed, way)
	else:
		weapon = world.drop_bomb(world.bomb_type_index("heavy_bomb"), -1, start, way * speed)
	var structure_before: Array = []
	for vehicle in world.vehicles:
		structure_before.append(vehicle.structure)
	var out: Dictionary = {"touch": -1, "struck": -1, "late": false, "off": 0.0, "wrong": 0, "rocket": rocket}
	var drives: Array = _drives()
	for tick in SHOT_TICKS:
		var p0: Vector3 = weapon.position
		world.step([], drives)
		var ends: Array = world.rocket_ends if rocket else world.bomb_ends
		var touch: Vector2 = _slow_touch(world, p0, weapon.position)
		if touch.x >= 0.0 and out.touch == -1:
			out.touch = int(touch.y)
		if ends.is_empty():
			if touch.x >= 0.0:
				# The slow check touched something this tick and the sim didn't.
				out.late = true
				return out
			continue
		var end: Dictionary = ends[0]
		out.struck = int(end.vehicle)
		var step_share: float = STEP_M / maxf(p0.distance_to(weapon.position), 1e-6)
		if out.struck >= 0:
			out.late = touch.x < 0.0 or int(touch.y) != out.struck or end.share > touch.x + 1e-9 or end.share < touch.x - step_share - 1e-9
			var vehicle: RefCounted = world.vehicles[out.struck]
			var local: Vector3 = _local(vehicle, end.share, end.at)
			var q: Vector3 = local.abs() - vehicle.half
			out.off = Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length()
			if _inside(local, vehicle.half - Vector3.ONE * SURFACE_M):
				out.off = maxf(out.off, SURFACE_M * 2.0)
		elif touch.x >= 0.0 and int(touch.y) >= 0:
			out.late = true
		# The damage every vehicle took.
		var type: RefCounted = weapon.type
		for k in world.vehicles.size():
			var vehicle: RefCounted = world.vehicles[k]
			var expected: float = type.direct_hit if k == out.struck else _expected(type, vehicle, end.share, end.at, end.way)
			var took: float = structure_before[k] - vehicle.structure
			var given: float = float(end.damage.get("vehicles", {}).get(k, 0.0))
			if absf(given - expected) > DAMAGE_AGREE or absf(took - minf(expected, structure_before[k])) > DAMAGE_AGREE:
				out.wrong += 1
		return out
	return out


## Runs shots from a world script and a vehicle script: each from the world
## after DRIVE_FIRST s of driving, driven on up to DRIVE_SPREAD_TICKS more.
## Returns counts.
static func _shots(world_script: GDScript, vehicle_script: GDScript, count: int) -> Dictionary:
	var world: RefCounted = _world(world_script, vehicle_script)
	var start: PackedFloat64Array = world.snapshot()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var out: Dictionary = {"touched": 0, "struck": 0, "rockets": 0, "bombs": 0, "late": 0, "off": 0.0, "wrong": 0,
		"ground": 0, "missed": 0, "by_kind": [0, 0, 0, 0]}
	for i in count:
		world.restore(start)
		for tick in rng.randi_range(0, DRIVE_SPREAD_TICKS):
			world.step([], _drives())
		var shot: Dictionary = _shot(world, i, rng)
		if shot.touch >= 0:
			out.touched += 1
		elif shot.touch == -2:
			out.ground += 1
		else:
			out.missed += 1
		if shot.struck >= 0:
			out.struck += 1
			out.by_kind[shot.struck] += 1
			if shot.rocket:
				out.rockets += 1
			else:
				out.bombs += 1
		if shot.late:
			out.late += 1
		out.off = maxf(out.off, shot.off)
		out.wrong += shot.wrong
	out["ok"] = out.touched > 0 and out.struck == out.touched and out.late == 0 and out.off <= SURFACE_M and out.wrong == 0
	return out


## Bombs and rockets strike vehicles (not in the gate): rockets and heavy
## bombs aimed in or near the boxes of a tank, an anti-air vehicle, a scout
## car and a supply truck driving up a 5 percent road, each turning. Every
## one the slow check finds touching a vehicle bursts on it at that touch,
## with the box where it was at that moment, and none bursts on a vehicle it
## doesn't touch. The vehicle struck takes the direct hit, and every vehicle
## near the burst the blast of its distance. Controls: bombs and rockets that
## pass through vehicles, and a box struck where it ended the tick instead
## of where it was, are caught.
func test_bombs_and_rockets_strike_vehicles() -> Dictionary:
	var r: Dictionary = _shots(SimWorld, Vehicle, SHOTS)
	var blind: Dictionary = _shots(VehicleBlindWorld, Vehicle, CONTROL_SHOTS)
	var frozen: Dictionary = _shots(SimWorld, FrozenBoxVehicle, CONTROL_SHOTS)
	return {
		"name": "Bombs and rockets strike vehicles",
		"passed": r.ok and not blind.ok and not frozen.ok,
		"detail": "of %d shots at a tank, an anti-air vehicle, a scout car and a supply truck driving up a %.0f%% road, the slow check stepping %.0f cm at a time found %d touching a vehicle, and every one burst on it at that touch, within %.1f cm of its box where it was at that moment (%d rockets and %d bombs: %d on the tank, %d the anti-air vehicle, %d the scout car, %d the supply truck); %d hit the road first and %d missed everything, none bursting on a vehicle; every vehicle took its direct hit or its distance's blast, %d wrong; controls: bombs and rockets that pass through vehicles got %d of %d touches wrong, and boxes struck where they ended the tick %d of %d, and both were caught" % [
			SHOTS, GRADE * 100.0, STEP_M * 100.0, r.touched, r.off * 100.0, r.rockets, r.bombs, r.by_kind[0], r.by_kind[1],
			r.by_kind[2], r.by_kind[3], r.ground, r.missed, r.wrong, blind.late, blind.touched, frozen.late, frozen.touched],
	}
