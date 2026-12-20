## Prototype missions, Front Line's gunnery: vehicles turn their turrets and
## lift their guns through their own controls, no faster than they can; tank
## guns fire shells (Stage 10's bomb body and blast) from their muzzles and
## reload, anti-air guns fire Stage 11's rounds; and gunners (sim/pilots/
## gunner.gd) lay on what their crews see, leading it, with human limits.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const Vehicle = preload("res://sim/bodies/vehicle.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const GunType = preload("res://sim/bodies/gun_type.gd")
const DataFiles = preload("res://sim/data_files.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const Gunner = preload("res://sim/pilots/gunner.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const VehiclesTest = preload("res://tests/front_line_vehicles_test.gd")
const InstantTurretVehicle = preload("res://tests/controls/instant_turret_vehicle.gd")
const UnreloadingVehicle = preload("res://tests/controls/unreloading_vehicle.gd")
const LeadlessGunner = preload("res://tests/controls/leadless_gunner.gd")
const MemoryGunner = preload("res://tests/controls/memory_gunner.gd")
const TurretForgetfulVehicle = preload("res://tests/controls/turret_forgetful_vehicle.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_turrets_and_guns_move_at_their_rates",
	"test_guns_fire_from_their_muzzles",
	"test_gunners_hit_what_their_crews_see",
	"test_anti_air_gunners_lead_jets",
	"test_gunnery_replays_exactly",
]

const GUNNERY_FILE: String = "res://data/ground/gunnery.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const DT: float = 1.0 / 120.0
const SEED: int = 17001


static func _gunnery() -> Dictionary:
	return DataFiles.load_json(GUNNERY_FILE)


## A level world, all road, with vehicles of kinds (each built from a script)
## at points facing north, on sides.
static func _flat(kinds: Array, points: Array, sides: Array, script: GDScript = Vehicle) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = VehiclesTest._plane(0.0)
	world.structures.configure({"roads": {"test": {"width_m": 4000.0, "points": [[0.0, 6000.0], [0.0, -8000.0]]}}})
	_add(world, kinds, points, sides, script)
	return world


static func _add(world: RefCounted, kinds: Array, points: Array, sides: Array, script: GDScript) -> void:
	var data: Dictionary = DataFiles.load_json("res://data/ground/vehicles.json")
	for i in kinds.size():
		var k: int = world.add_vehicle(kinds[i], points[i].x, points[i].y, 0.0, sides[i])
		if script != Vehicle:
			var original: RefCounted = world.vehicles[k]
			var control: RefCounted = script.new().configure(kinds[i], data[kinds[i]])
			control.place(world, points[i].x, points[i].y, 0.0)
			control.arm(original.gun, original.shell_type if original.fires_shells else original.gun_type)
			world.vehicles[k] = control


## One kind's turret and gun swings from a vehicle script: full traverse for 3
## s, full lift for 4 s, full depression for 6 s. Returns {"turned": degrees
## the turret turned, "fastest_turn": its fastest turn, °/s, "highest",
## "lowest": where the gun stopped, degrees, "fastest_lift", °/s}.
static func _swing(kind: String, script: GDScript) -> Dictionary:
	var world: RefCounted = _flat([kind], [Vector2(0.0, VehiclesTest.START_Z)], [0], script)
	var vehicle: RefCounted = world.vehicles[0]
	var drive := DriveInput.new()
	var out: Dictionary = {"turned": 0.0, "fastest_turn": 0.0, "highest": 0.0, "lowest": 0.0, "fastest_lift": 0.0}
	for tick in 13 * 120:
		drive.traverse = 1.0 if tick < 3 * 120 else 0.0
		drive.elevate = 0.0 if tick < 3 * 120 else (1.0 if tick < 7 * 120 else -1.0)
		var turret: float = vehicle.turret
		var pitch: float = vehicle.gun_pitch
		world.step([], [drive])
		var turn: float = absf(wrapf(vehicle.turret - turret, -PI, PI))
		out.turned += rad_to_deg(turn)
		out.fastest_turn = maxf(out.fastest_turn, rad_to_deg(turn) / DT)
		out.fastest_lift = maxf(out.fastest_lift, rad_to_deg(absf(vehicle.gun_pitch - pitch)) / DT)
		if tick == 7 * 120 - 1:
			out.highest = rad_to_deg(vehicle.gun_pitch)
	out.lowest = rad_to_deg(vehicle.gun_pitch)
	return out


## Turrets and guns move at their rates: a tank's and an anti-air vehicle's
## turret, at full traverse for 3 s, turn at their 40 and 90°/s and no
## faster; their guns lift at their 8 and 60°/s and stop at their highest,
## and go down to their lowest. Control: turrets and guns that swing fifty
## times as fast are caught.
func test_turrets_and_guns_move_at_their_rates() -> Dictionary:
	var g: Dictionary = _gunnery()
	var ok: bool = true
	var notes: Array[String] = []
	var caught: int = 0
	for kind in ["tank", "anti_air_vehicle"]:
		var n: Dictionary = g[kind]
		var r: Dictionary = _swing(kind, Vehicle)
		var turn: float = float(n.traverse_dps)
		ok = ok and absf(r.turned - turn * 3.0) <= 0.01 and r.fastest_turn <= turn + 1e-6 and r.fastest_lift <= float(n.elevate_dps) + 1e-6
		ok = ok and absf(r.highest - float(n.highest_deg)) <= 0.01 and absf(r.lowest - float(n.lowest_deg)) <= 0.01
		notes.append("%s turned %.2f° in 3 s (%.0f°/s at most), lifted at %.1f°/s at most to %.2f° and down to %.2f°" % [
			kind.replace("_", " "), r.turned, r.fastest_turn, r.fastest_lift, r.highest, r.lowest])
		var fast: Dictionary = _swing(kind, InstantTurretVehicle)
		if fast.fastest_turn > turn * 1.01 or fast.fastest_lift > float(n.elevate_dps) * 1.01:
			caught += 1
	return {
		"name": "Turrets and guns move at their rates",
		"passed": ok and caught == 2,
		"detail": "%s; control: turrets and guns swinging fifty times as fast were caught for %d of 2" % ["; ".join(notes), caught],
	}


## Fires a vehicle's gun, button held, for some seconds while it drives
## north at a crawl and turns its turret and lifts its gun slowly. Returns
## {"shots": [{"tick", "at", "velocity", "expected_at", "expected_velocity"}]}.
static func _fire(kind: String, seconds: float, script: GDScript) -> Dictionary:
	var world: RefCounted = _flat([kind], [Vector2(0.0, VehiclesTest.START_Z)], [0], script)
	var vehicle: RefCounted = world.vehicles[0]
	var drive := DriveInput.new()
	drive.throttle = 0.3
	drive.traverse = 0.2
	drive.elevate = 0.1
	drive.buttons = DriveInput.FIRE
	var shots: Array = []
	for tick in int(seconds * 120.0):
		var bomb_id: int = world.next_bomb_id
		var round_id: int = world.next_round_id
		world.step([], [drive])
		# What the gun should have sent, by its muzzle and line at the tick's end.
		if vehicle.fires_shells:
			for bomb in world.bombs:
				if bomb.id >= bomb_id:
					var off: Vector2 = GunType.spread(bomb.id + SimWorld.SHELL_SPREAD_SALT, float(vehicle.gun.dispersion_mrad) * 0.001)
					shots.append({"tick": tick, "at": bomb.position, "velocity": bomb.velocity, "expected_at": vehicle.muzzle(),
						"expected_velocity": vehicle.velocity() + SimWorld._turned(vehicle.gun_line(), off) * float(vehicle.gun.muzzle_m_s),
						"age": bomb.age})
		else:
			for i in world.rounds.count():
				if world.rounds.ids[i] >= round_id:
					shots.append({"tick": tick, "at": world.rounds.positions[i], "velocity": world.rounds.velocities[i]})
	return {"shots": shots, "vehicle": vehicle}


## Guns fire from their muzzles: a tank driving at a crawl with its turret
## and gun turning, fire held for 30 s, fires a shell every 7 s, its reload,
## each leaving the muzzle along the gun line (turned by the gun's spread) at
## 1,100 m/s plus the tank's own velocity; an anti-air vehicle, fire held for
## 2 s, fires 18 rounds a second from its two barrels. Control: a gun that's
## loaded again the tick after it fires, firing for 3 s, is caught.
func test_guns_fire_from_their_muzzles() -> Dictionary:
	var tank: Dictionary = _fire("tank", 30.0, Vehicle)
	var ok: bool = tank.shots.size() == 5
	var worst_at: float = 0.0
	var worst_speed: float = 0.0
	var gaps: Array = []
	for i in tank.shots.size():
		var shot: Dictionary = tank.shots[i]
		worst_at = maxf(worst_at, shot.at.distance_to(shot.expected_at))
		worst_speed = maxf(worst_speed, shot.velocity.distance_to(shot.expected_velocity))
		if i > 0:
			gaps.append((shot.tick - tank.shots[i - 1].tick) * DT)
	ok = ok and worst_at <= 1e-3 and worst_speed <= 1e-3
	for gap in gaps:
		ok = ok and absf(gap - 7.0) <= 1e-6
	var aa: Dictionary = _fire("anti_air_vehicle", 2.0, Vehicle)
	ok = ok and aa.shots.size() == 36 and aa.vehicle.rounds_fired == 36
	var unreloading: Dictionary = _fire("tank", 3.0, UnreloadingVehicle)
	return {
		"name": "Guns fire from their muzzles",
		"passed": ok and unreloading.shots.size() > 1,
		"detail": "a tank on the move, its turret and gun turning, fire held for 30 s, fired %d shells %s s apart, each leaving the muzzle within %.4f mm and at its muzzle velocity plus the tank's along the gun line turned by its spread to within %.4f mm/s; an anti-air vehicle, fire held for 2 s, fired %d rounds from its two barrels; control: a gun loaded again the tick after it fires fired %d shells in 3 s and was caught" % [
			tank.shots.size(), ", ".join(gaps.map(func(g: float) -> String: return "%.1f" % g)), worst_at * 1000.0,
			worst_speed * 1000.0, aa.shots.size(), unreloading.shots.size()],
	}


## A shooting gallery: a tank with a gunner (from a script) against an enemy
## tank at a range, the target parked or crossing, the shooter parked or
## driving; both crews' sights look. Runs until the first shell bursts.
## Returns {"fired": shells fired, "hit": whether the first struck the
## target, "miss": how far its burst was from the target's box, m, "flight":
## its time of flight, s}.
static func _gallery(range_m: float, crossing: float, moving: bool, gunner_script: GDScript, perfect: bool, salt: int = 1) -> Dictionary:
	var shooter_at := Vector2(0.0, VehiclesTest.START_Z)
	var target_at := Vector2(-crossing * 20.0, VehiclesTest.START_Z - range_m)
	var world: RefCounted = _flat(["tank", "tank"], [shooter_at, target_at], [0, 1])
	var shooter: RefCounted = world.vehicles[0]
	var target: RefCounted = world.vehicles[1]
	# The target faces east, to cross.
	target.place(world, target_at.x, target_at.y, PI * 0.5)
	var sight: RefCounted = Sight.new().configure("tank", DataFiles.load_json(SIGHTS_FILE))
	var gunner: RefCounted = gunner_script.new()
	gunner.take_post(shooter, sight, world.bomb_types[shooter.shell_type], null, salt)
	if perfect:
		# Laid perfectly, from a gun with no spread: what's left is the fire
		# control's lead and drop.
		gunner.lay_error = 0.0
		shooter.gun = shooter.gun.duplicate()
		shooter.gun.dispersion_mrad = 0.0
	var drives: Array = [DriveInput.new(), DriveInput.new()]
	var out: Dictionary = {"fired": 0, "hit": false, "miss": INF, "flight": 0.0}
	var fired_at: int = -1
	for tick in 40 * 120:
		sight.look(world, shooter, 0)
		drives[0].throttle = 0.25 if moving else 0.0
		drives[0].brake = 0.0 if moving else 1.0
		drives[1].throttle = 0.0
		drives[1].brake = 1.0
		if crossing > 0.0:
			# The target holds a crossing speed with its throttle and brakes.
			var error: float = crossing - target.speed
			drives[1].throttle = clampf(0.3 + 0.2 * error, 0.0, 1.0)
			drives[1].brake = 0.0
		gunner.control(world.tick, drives[0])
		var before: int = world.next_bomb_id
		world.step([], drives)
		if world.next_bomb_id > before:
			out.fired += 1
			if fired_at < 0:
				fired_at = tick
		for end in world.bomb_ends:
			if end.launcher == SimWorld.vehicle_launcher(0):
				out.hit = int(end.vehicle) == 1
				var q: Vector3 = target.local_at(end.at, end.share).abs() - target.half
				out.miss = Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length()
				out.flight = (tick - fired_at) * DT
				return out
	return out


## Gunners hit what their crews see. A tank's gunner laying perfectly (no
## laying error, from a gun with no spread) against an enemy tank 600 m
## to 3 km away, parked or crossing at 30 km/h, from a tank parked or on the
## move, puts its first shell on the target or within its laying tolerance
## of it (0.5 mrad) every time: its fire control's lead and drop are right.
## Laying with a gunner's human error (each a different gunner's), its first
## shells hit at least 6 times in 8 at 600 m, and less often the farther the
## target. Control: a gunner that doesn't lead misses crossing targets, and
## is caught.
func test_gunners_hit_what_their_crews_see() -> Dictionary:
	var ranges: Array[float] = [600.0, 1000.0, 1500.0, 2000.0, 2500.0, 3000.0]
	var perfect_misses: int = 0
	var perfect_hits: int = 0
	var perfect_cases: int = 0
	var worst_miss: float = 0.0
	var human_hits: Array = []
	var leadless_misses: int = 0
	var flights: Array[String] = []
	for range_m in ranges:
		var hits: int = 0
		for crossing in [0.0, 30.0 / 3.6]:
			for moving in [false, true]:
				var r: Dictionary = _gallery(range_m, crossing, moving, Gunner, true)
				perfect_cases += 1
				# Laid perfectly, it may still fire anywhere within its laying
				# tolerance of the aim: the burst must land that near the box.
				var allowed: float = float(_gunnery().tank.lay_tolerance_mrad) * 0.001 * range_m + 0.5
				if r.hit:
					perfect_hits += 1
				elif r.miss > allowed:
					perfect_misses += 1
				worst_miss = maxf(worst_miss, r.miss if not r.hit else 0.0)
				if crossing > 0.0 and moving:
					flights.append("%.2f s at %.0f m" % [r.flight, range_m])
				for salt in [11, 12]:
					var human: Dictionary = _gallery(range_m, crossing, moving, Gunner, false, salt + int(range_m))
					if human.hit:
						hits += 1
				if crossing > 0.0:
					var leadless: Dictionary = _gallery(range_m, crossing, moving, LeadlessGunner, true)
					if not leadless.hit:
						leadless_misses += 1
		human_hits.append(hits)
	var close_hits: bool = human_hits[0] >= 6 and human_hits[0] >= human_hits[human_hits.size() - 1]
	return {
		"name": "Gunners hit what their crews see",
		"passed": perfect_misses == 0 and close_hits and leadless_misses > 0,
		"detail": "laying perfectly, a tank's gunner put its first shell on an enemy tank %d of %d times, 600 m to 3 km, parked or crossing at 30 km/h, from a tank parked or on the move, and the rest within its laying tolerance, at most %.2f m off, %d not (shells in flight %s); laying with a gunner's error, first-shell hits out of 8 at 600, 1,000, 1,500, 2,000, 2,500 and 3,000 m: %s; control: a gunner that doesn't lead missed %d of %d crossing targets and was caught" % [
			perfect_hits, perfect_cases, worst_miss, perfect_misses, ", ".join(flights), ", ".join(human_hits.map(func(h: int) -> String: return str(h))),
			leadless_misses, ranges.size() * 2],
	}


## An anti-air vehicle with a gunner (from a script) on a level plain, and a
## light fighter flying a straight, level pass over it at a height, offset to
## one side. Returns {"rounds": fired, "hits", "closest": the middle value of
## each round's closest pass by the jet's centre, m, "spotted": whether the
## crew spotted the jet}.
static func _pass(height: float, offset: float, gunner_script: GDScript) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	# Level ground 10 m above the sea (at sea level it would be sea).
	world.terrain.make_flat(10.0)
	var jet: RefCounted = JetFactory.create("light_fighter")
	var speed: float = 250.0
	jet.place(Vector3(offset, height, 6000.0), Vector3(0.0, 0.0, -speed), Quaternion.IDENTITY)
	jet.core_spool = 0.8
	world.add_jet(jet)
	jet.measure(world)
	world.jet_sides = PackedInt32Array([1])
	world.add_vehicle("anti_air_vehicle", 0.0, 0.0, 0.0, 0)
	var vehicle: RefCounted = world.vehicles[0]
	var pilot: RefCounted = DronePilot.new()
	pilot.altitude = height
	pilot.speed = speed
	pilot.heading = 0.0
	pilot.start(DronePilot.Move.STRAIGHT)
	var sight: RefCounted = Sight.new().configure("anti_air_vehicle", DataFiles.load_json(SIGHTS_FILE))
	var gunner: RefCounted = gunner_script.new()
	gunner.take_post(vehicle, sight, null, world.gun_types[vehicle.gun_type], 3)
	var drive := DriveInput.new()
	drive.brake = 1.0
	var closest: Dictionary = {}
	var hits: int = 0
	var was: Dictionary = {}
	for tick in 50 * 120:
		sight.look(world, vehicle, 0)
		gunner.control(world.tick, drive)
		var inputs: Array = [pilot.fly(jet)]
		var jet_was: Vector3 = jet.position
		world.step(inputs, [drive])
		# Each round's closest pass by the jet's centre this tick, both moving
		# in straight lines through it; only rounds fired in reach count.
		var now: Dictionary = {}
		for i in world.rounds.count():
			if world.rounds.shooters[i] == SimWorld.vehicle_launcher(0):
				var id: int = world.rounds.ids[i]
				var p1: Vector3 = world.rounds.positions[i]
				now[id] = p1
				if not was.has(id):
					if gunner.in_reach:
						closest[id] = INF
					continue
				if not closest.has(id):
					continue
				var r0: Vector3 = was[id] - jet_was
				var r1: Vector3 = p1 - jet.position
				var d: Vector3 = r1 - r0
				var t: float = clampf(-r0.dot(d) / maxf(d.length_squared(), 1e-12), 0.0, 1.0)
				closest[id] = minf(closest[id], (r0 + d * t).length())
		was = now
		for end in world.rounds.ends:
			if end.shooter == SimWorld.vehicle_launcher(0) and end.get("jet", -1) == 0:
				hits += 1
		if jet.crashed or jet.position.z < -6000.0:
			break
	var values: Array = closest.values()
	values.sort()
	var spotted: bool = false
	for c in sight.contacts.values():
		spotted = spotted or c.get("spotted", false)
	return {"rounds": vehicle.rounds_fired, "hits": hits, "closest": values[values.size() / 2] if not values.is_empty() else INF,
		"spotted": spotted}


## Anti-air gunners lead jets: a light fighter flies straight, level passes
## at 250 m/s over an anti-air vehicle, 500 to 1,500 m up and up to 1 km off
## to the side. Once its crew spots the jet, the gunner lays on it and fires,
## leading it: the middle of its rounds' closest passes by the jet is within
## 30 m, and rounds hit. Control: a gunner that doesn't lead puts its rounds
## far behind the jet and is caught.
func test_anti_air_gunners_lead_jets() -> Dictionary:
	var passes: Array = [[500.0, 300.0], [800.0, 600.0], [1200.0, 0.0], [1500.0, 1000.0]]
	var ok: bool = true
	var notes: Array[String] = []
	var leadless_far: int = 0
	var total_hits: int = 0
	for p in passes:
		var r: Dictionary = _pass(p[0], p[1], Gunner)
		ok = ok and r.spotted and r.rounds > 0 and r.closest <= 30.0
		total_hits += r.hits
		notes.append("%.0f m up, %.0f m off: %d rounds, %d hits, middle pass %.1f m" % [p[0], p[1], r.rounds, r.hits, r.closest])
		var leadless: Dictionary = _pass(p[0], p[1], LeadlessGunner)
		if leadless.closest > 60.0:
			leadless_far += 1
	return {
		"name": "Anti-air gunners lead jets",
		"passed": ok and total_hits > 0 and leadless_far == passes.size(),
		"detail": "a light fighter flew straight, level passes at 250 m/s over an anti-air vehicle; once its crew spotted it, the gunner laid on it and fired: %s; control: a gunner that doesn't lead put its rounds' middle pass more than 60 m from the jet on %d of %d passes and was caught" % [
			"; ".join(notes), leadless_far, passes.size()],
	}


## A duel: two tanks with gunners and an anti-air vehicle facing each other
## on the plain, firing for 40 s, built from a vehicle script. Returns the
## world, its recorded inputs and its snapshot at 20 s and at the end.
static func _duel(script: GDScript) -> Dictionary:
	var world: RefCounted = _flat(["tank", "tank", "anti_air_vehicle"], [Vector2(0.0, VehiclesTest.START_Z),
		Vector2(150.0, VehiclesTest.START_Z - 1400.0), Vector2(60.0, VehiclesTest.START_Z + 40.0)], [0, 1, 0], script)
	var numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var sights: Array = []
	var gunners: Array = []
	var drives: Array = []
	for k in 3:
		var sight: RefCounted = Sight.new().configure(world.vehicles[k].id, numbers)
		var gunner: RefCounted = Gunner.new()
		var vehicle: RefCounted = world.vehicles[k]
		gunner.take_post(vehicle, sight, world.bomb_types[vehicle.shell_type] if vehicle.fires_shells else null,
			null if vehicle.fires_shells else world.gun_types[vehicle.gun_type], k)
		sights.append(sight)
		gunners.append(gunner)
		var drive := DriveInput.new()
		drive.throttle = 0.2 if k == 1 else 0.0
		drive.steer = 0.1 if k == 1 else 0.0
		drives.append(drive)
	var recorded: Array = []
	var halfway := PackedFloat64Array()
	for tick in 40 * 120:
		for k in 3:
			sights[k].look(world, world.vehicles[k], world.vehicle_sides[k])
			gunners[k].control(world.tick, drives[k])
		recorded.append(world.step([], drives))
		if tick == 20 * 120 - 1:
			halfway = world.snapshot()
	return {"world": world, "recorded": recorded, "halfway": halfway, "end": world.snapshot()}


## Gunnery replays exactly: two tanks duelling at 1,400 m and an anti-air
## vehicle, gunners laying and firing, turrets turning, shells in the air,
## for 40 s. Re-driven from the packed inputs in a new world the state
## matches to the bit; rewound to 20 s and re-driven, it matches again.
## Control: a vehicle that doesn't keep its turret's turn in its state is
## caught on the rewind.
func test_gunnery_replays_exactly() -> Dictionary:
	var r: Dictionary = _duel(Vehicle)
	var shells: int = r.world.next_bomb_id - 1
	var replay: RefCounted = _flat(["tank", "tank", "anti_air_vehicle"], [Vector2(0.0, VehiclesTest.START_Z),
		Vector2(150.0, VehiclesTest.START_Z - 1400.0), Vector2(60.0, VehiclesTest.START_Z + 40.0)], [0, 1, 0])
	for packed in r.recorded:
		replay.step_flat(packed)
	var replayed: bool = replay.snapshot() == r.end
	r.world.restore(r.halfway)
	for tick in range(20 * 120, 40 * 120):
		r.world.step_flat(r.recorded[tick])
	var rewound: bool = r.world.snapshot() == r.end
	var c: Dictionary = _duel(TurretForgetfulVehicle)
	c.world.restore(c.halfway)
	for tick in range(20 * 120, 40 * 120):
		c.world.step_flat(c.recorded[tick])
	var control_caught: bool = c.world.snapshot() != c.end
	return {
		"name": "Gunnery replays exactly",
		"passed": replayed and rewound and shells > 0 and control_caught,
		"detail": "two tanks duelling at 1,400 m and an anti-air vehicle, gunners laying and firing (%d shells), for 40 s: re-driven from the packed inputs in a new world the state %s, and rewound to 20 s and re-driven it %s; control: a vehicle that doesn't keep its turret's turn in its state was %s on the rewind" % [
			shells, "matched to the bit" if replayed else "differed", "matched to the bit" if rewound else "differed",
			"caught" if control_caught else "not caught"],
	}
