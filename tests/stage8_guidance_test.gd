## Stage 8 gate: guidance and seekers. A locked missile leads its target and
## cuts it off. Its turn limit shrinks as it slows, and an overshooting
## missile cannot come back. Seeker cones stay inside 30° to 60°, and a lock
## lost outside the cone stays lost. After the lock is gone the missile flies
## straight. A missile dragged into the ground hits it. The lock is part of
## the saved state, so a replay stays exact.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Missile = preload("res://sim/bodies/missile.gd")
const Jet = preload("res://sim/bodies/jet.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const LeadlessMissile = preload("res://tests/controls/leadless_missile.gd")
const ConeBlindMissile = preload("res://tests/controls/cone_blind_missile.gd")
const RelockingWorld = preload("res://tests/controls/relocking_world.gd")
const LaunchLineMissile = preload("res://tests/controls/launch_line_missile.gd")
const TerrainShyMissile = preload("res://tests/controls/terrain_shy_missile.gd")
const LockForgetfulMissile = preload("res://tests/controls/lock_forgetful_missile.gd")

const STAGE: String = "Stage 8: Guidance and seekers"
const TESTS: Array[String] = [
	"test_leads_its_target",
	"test_turn_limit_shrinks",
	"test_overshoot_cannot_come_back",
	"test_cone_is_respected",
	"test_lock_lost_outside_cone",
	"test_flies_straight_after_lock_loss",
	"test_missiles_hit_terrain",
	"test_lock_replays_exactly",
]

const DT: float = 1.0 / 120.0
const AIRFRAMES: Array[String] = ["light_fighter", "heavy_interceptor"]
## True Star: seeker cones run from 30° to 60°.
const CONE_MIN_DEG: float = 30.0
const CONE_MAX_DEG: float = 60.0
## How far inside or outside the cone a target is placed, degrees.
const CONE_MARGIN_DEG: float = 3.0


static func _fighter(airframe: String) -> RefCounted:
	return JetFactory.create(airframe)


## Open air, shooter at the origin height, target added and placed by the caller.
static func _world(airframe: String, world_script: GDScript = SimWorld) -> RefCounted:
	var world: RefCounted = world_script.new()
	world.terrain = TestWorlds.open_air(airframe, 2000.0, 0.0, false).terrain
	var shooter: RefCounted = _fighter(airframe)
	shooter.place(Vector3(0.0, 2000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
	world.add_jet(shooter)
	shooter.measure(world)
	return world


static func _lock_shot(world: RefCounted, target_at: Vector3, target_vel: Vector3, missile_vel: Vector3,
		body: GDScript = null) -> RefCounted:
	var target: RefCounted = _fighter("light_fighter")
	world.add_jet(target)
	target.place(target_at, target_vel, Quaternion.IDENTITY)
	if body != null:
		world.missile_types[0].body = body
	# Stage 8 flies the seeker cone and the lead. Radar breaks belong to Stage 9,
	# and an uncontrolled target can tumble hard enough to trip them.
	world.missile_types[0].seeker = "heat"
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(0.0, 2000.0, 0.0), missile_vel, missile_vel.normalized())
	missile.target = 1
	missile.lock_lost = false
	missile.age = missile.type.rail_drop_ticks + 1
	return missile


## Flies until the missile ends or `ticks` pass. Returns the closest distance
## to the target, whether the lock was lost, and the end, if any.
static func _fly(world: RefCounted, missile: RefCounted, ticks: int) -> Dictionary:
	var closest: float = INF
	var lost: bool = missile.lock_lost
	for i in ticks:
		if world.missiles.is_empty():
			break
		world.step([])
		if world.jets.size() > 1 and world.missiles.size() > 0:
			closest = minf(closest, missile.position.distance_to(world.jets[1].position))
			lost = lost or missile.lock_lost
	var how: int = Missile.End.NONE
	if not world.missile_ends.is_empty():
		how = world.missile_ends[0].how
		if world.missile_ends[0].has("miss"):
			closest = minf(closest, world.missile_ends[0].miss)
	return {"closest": closest, "lost": lost, "how": how, "flying": world.missiles.size() > 0}


## Lead: crossing targets, several offsets and both airframes. A locked
## missile's closest pass is inside the fuse, and during the intercept its
## heading sits nearer the lead point than the target's current position.
## Control: a missile that aims where the target is misses more of the same
## shots, and is caught.
func test_leads_its_target() -> Dictionary:
	var trials: Array = []
	for airframe in AIRFRAMES:
		for side in [-1.0, 1.0]:
			for across in [140.0, 220.0]:
				trials.append([airframe, side, across])
	var led_hits: int = 0
	var led_nearer: int = 0
	var tail_hits: int = 0
	var worst_lead_err: float = 0.0
	var worst_tail_gap: float = 0.0
	for trial in trials:
		var led: Dictionary = _lead_trial(trial[0], trial[1], trial[2], null)
		var tail: Dictionary = _lead_trial(trial[0], trial[1], trial[2], LeadlessMissile)
		if led.hit:
			led_hits += 1
		if led.nearer:
			led_nearer += 1
		if tail.hit:
			tail_hits += 1
		worst_lead_err = maxf(worst_lead_err, led.lead_err)
		worst_tail_gap = maxf(worst_tail_gap, tail.closest)
	var caught: bool = tail_hits < led_hits
	var passed: bool = led_hits == trials.size() and led_nearer == trials.size() and caught
	return {
		"name": "Leads its target",
		"passed": passed,
		"detail": "%d crossing shots, both airframes: the leading missile hit %d and flew nearer the lead point than the target on %d, worst lead-point error %.2f°; control: a missile aiming where the target is hit %d, closest miss up to %.0f m, and %s" % [
			trials.size(), led_hits, led_nearer, worst_lead_err, tail_hits, worst_tail_gap,
			"was caught" if caught else "was NOT caught"],
	}


static func _lead_trial(airframe: String, side: float, across: float, body: GDScript) -> Dictionary:
	var world: RefCounted = _world(airframe)
	var missile: RefCounted = _lock_shot(world, Vector3(side * -500.0, 2000.0, -1800.0),
			Vector3(side * across, 0.0, 0.0), Vector3(0.0, 0.0, -520.0), body)
	var nearer: bool = false
	var lead_err: float = 0.0
	var sampled: bool = false
	var closest: float = INF
	var hit: bool = false
	for i in 700:
		if world.missiles.is_empty():
			break
		world.step([])
		if world.missiles.is_empty():
			break
		var target: RefCounted = world.jets[1]
		closest = minf(closest, missile.position.distance_to(target.position))
		if not sampled and missile.age > missile.type.rail_drop_ticks + 40:
			var way: Vector3 = missile.direction()
			var to_now: Vector3 = (target.position - missile.position).normalized()
			var lead: Vector3 = missile.lead_point(target, missile.air_speed())
			var to_lead: Vector3 = (lead - missile.position).normalized()
			lead_err = rad_to_deg(way.angle_to(to_lead))
			var tail_err: float = rad_to_deg(way.angle_to(to_now))
			nearer = lead_err + 1.0 < tail_err
			sampled = true
	if not world.missile_ends.is_empty():
		var end: Dictionary = world.missile_ends[0]
		hit = end.how == Missile.End.FUSE or end.how == Missile.End.HIT
		if end.has("miss"):
			closest = minf(closest, end.miss)
	if body != null:
		# The control aims at the current position, so "nearer the lead point"
		# is not its job. Its hit count is what the test compares.
		nearer = false
	return {"hit": hit, "nearer": nearer, "lead_err": lead_err, "closest": closest}


## Turn limit: at several speeds below full turn speed, the limit is the
## type's turn G times the square of speed over full speed, and a slower
## missile turns less hard than a faster one. Both airframes. Control: a
## missile whose full-turn speed is 1 m/s keeps the same limit when slow, and
## is caught.
func test_turn_limit_shrinks() -> Dictionary:
	var checked: int = 0
	var shrank: int = 0
	var worst: float = 0.0
	for airframe in AIRFRAMES:
		var world: RefCounted = _world(airframe)
		var type: RefCounted = world.missile_types[world.jets[0].missile_type]
		var speeds: Array[float] = [220.0, 340.0, 460.0, 580.0]
		var previous: float = -1.0
		for speed in speeds:
			var share: float = minf(speed / type.turn_full_speed, 1.0)
			var expect: float = type.turn_g * share * share
			var got: float = type.turn_limit(speed)
			worst = maxf(worst, absf(got - expect))
			if previous >= 0.0 and got > previous + 0.01:
				shrank += 1
			previous = got
			checked += 1
		var slow: float = type.turn_limit(250.0)
		var fast: float = type.turn_limit(type.turn_full_speed)
		if fast > slow + 1.0:
			shrank += 1
	var control_type_world: RefCounted = _world("light_fighter")
	var control_type: RefCounted = control_type_world.missile_types[0]
	control_type.turn_full_speed = 1.0
	var control_caught: bool = absf(control_type.turn_limit(250.0) - control_type.turn_limit(580.0)) < 0.01
	var passed: bool = worst <= 0.01 and shrank == AIRFRAMES.size() * 4 and control_caught
	return {
		"name": "Turn limit shrinks as it slows",
		"passed": passed,
		"detail": "%d speeds on both airframes matched the square-of-speed limit within %.3f G, and the limit rose with speed on %d checks; control: a limit that stays at full G when slow %s" % [
			checked, worst, shrank, "was caught" if control_caught else "was NOT caught"],
	}


## Overshoot: a fast crossing passes outside the fuse. The target leaves the
## cone, the lock stays lost, and for the next second the missile flies on
## without turning back: its heading changes by less than 3°, and the gap
## opens past 400 m. Control: a missile that keeps leading after the target
## leaves the cone turns more than 20° in that second, and is caught.
func test_overshoot_cannot_come_back() -> Dictionary:
	var trials: int = 8
	var missed: int = 0
	var stayed_out: int = 0
	var flew_on: int = 0
	var control_turned: int = 0
	var worst_turn: float = 0.0
	var least_gap: float = INF
	for i in trials:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var across: float = 280.0 + float(i % 4) * 20.0
		var real: Dictionary = _overshoot(null, side, across)
		if real.closest > 6.0:
			missed += 1
		if real.lost and real.stayed_lost:
			stayed_out += 1
		worst_turn = maxf(worst_turn, real.turn)
		least_gap = minf(least_gap, real.gap)
		if real.turn < 3.0 and real.gap > 400.0:
			flew_on += 1
		var control: Dictionary = _overshoot(ConeBlindMissile, side, across)
		if control.turn > 20.0:
			control_turned += 1
	var caught: bool = control_turned == trials
	var passed: bool = missed == trials and stayed_out == trials and flew_on == trials and caught
	return {
		"name": "Overshoot cannot come back",
		"passed": passed,
		"detail": "%d fast crossings missed outside the 6 m fuse on %d; the lock stayed lost on %d; in the next second the missile turned at most %.2f° and the gap opened to at least %.0f m, flying on in %d; control: a missile that keeps leading after the cone turned more than 20° on %d, and %s" % [
			trials, missed, stayed_out, worst_turn, least_gap, flew_on, control_turned,
			"was caught" if caught else "was NOT caught"],
	}


static func _overshoot(body: GDScript, side: float, across: float) -> Dictionary:
	var world: RefCounted = _world("light_fighter")
	var missile: RefCounted = _lock_shot(world, Vector3(side * -40.0, 2000.0, -500.0),
			Vector3(side * across, 0.0, 0.0), Vector3(0.0, 0.0, -560.0), body)
	var closest: float = INF
	var closest_tick: int = -1
	var lost: bool = false
	var stayed_lost: bool = true
	var dir_at := Vector3.ZERO
	var turn: float = 0.0
	var gap: float = 0.0
	for i in 700:
		if world.missiles.is_empty():
			break
		world.step([])
		if world.missiles.is_empty() or world.jets.size() < 2:
			break
		var dist: float = missile.position.distance_to(world.jets[1].position)
		if dist < closest:
			closest = dist
			closest_tick = i
			dir_at = missile.direction()
		if missile.lock_lost:
			lost = true
		elif lost:
			stayed_lost = false
		if closest_tick >= 0 and i == closest_tick + 120:
			turn = rad_to_deg(dir_at.angle_to(missile.direction()))
			gap = dist
	return {"closest": closest, "lost": lost, "stayed_lost": stayed_lost and lost, "turn": turn, "gap": gap}


## Cone: both base missiles sit inside the True Star's 30° to 60°. A target
## just inside the cone keeps the lock; the same geometry with a 10° cone
## loses it, and that control is caught.
func test_cone_is_respected() -> Dictionary:
	var kept: int = 0
	var trials: int = 0
	var cones: PackedStringArray = []
	var control_lost: int = 0
	for airframe in AIRFRAMES:
		var probe: RefCounted = _world(airframe)
		var cone: float = probe.missile_types[probe.jets[0].missile_type].seeker_cone_deg
		cones.append("%s %.0f°" % [airframe.replace("_", " "), cone])
		for side in [-1.0, 1.0]:
			trials += 1
			var inside: float = cone - CONE_MARGIN_DEG
			if _cone_holds(airframe, side, inside, -1.0):
				kept += 1
			if not _cone_holds(airframe, side, inside, 10.0):
				control_lost += 1
	var in_band: bool = true
	for airframe in AIRFRAMES:
		var probe: RefCounted = _world(airframe)
		var cone: float = probe.missile_types[probe.jets[0].missile_type].seeker_cone_deg
		in_band = in_band and cone >= CONE_MIN_DEG and cone <= CONE_MAX_DEG
	var caught: bool = control_lost == trials
	var passed: bool = in_band and kept == trials and caught
	return {
		"name": "Cone is respected",
		"passed": passed,
		"detail": "seeker cones %s, both inside 30° to 60°: a target %.0f° inside the cone kept the lock on %d of %d; control: a 10° cone lost the same targets on %d of %d, and %s" % [
			", ".join(cones), CONE_MARGIN_DEG, kept, trials, control_lost, trials,
			"was caught" if caught else "was NOT caught"],
	}


static func _cone_holds(airframe: String, side: float, off_deg: float, cone_override: float) -> bool:
	var world: RefCounted = _world(airframe)
	if cone_override > 0.0:
		world.missile_types[0].seeker_cone_deg = cone_override
		world.missile_types[0].seeker_cone_cos = cos(deg_to_rad(cone_override))
	var range_m: float = 1200.0
	var off: float = deg_to_rad(off_deg)
	var at := Vector3(side * sin(off) * range_m, 2000.0, -cos(off) * range_m)
	var missile: RefCounted = _lock_shot(world, at, Vector3.ZERO, Vector3(0.0, 0.0, -400.0))
	for i in 20:
		world.step([])
		if world.missiles.is_empty() or missile.lock_lost or missile.target != 1:
			return false
	return true


## Lock lost for good: a target just outside the cone loses the lock, and
## putting it back inside does not restore the lock. Both airframes, both
## sides. Control: a world that puts a lost lock back reacquires, and is caught.
func test_lock_lost_outside_cone() -> Dictionary:
	var lost: int = 0
	var stayed: int = 0
	var trials: int = 0
	var control_relocked: int = 0
	for airframe in AIRFRAMES:
		var probe: RefCounted = _world(airframe)
		var cone: float = probe.missile_types[probe.jets[0].missile_type].seeker_cone_deg
		for side in [-1.0, 1.0]:
			trials += 1
			var real: Dictionary = _leave_and_return(SimWorld, airframe, side, cone + CONE_MARGIN_DEG)
			if real.lost:
				lost += 1
			if real.stayed:
				stayed += 1
			var control: Dictionary = _leave_and_return(RelockingWorld, airframe, side, cone + CONE_MARGIN_DEG)
			if control.relocked:
				control_relocked += 1
	var caught: bool = control_relocked == trials
	var passed: bool = lost == trials and stayed == trials and caught
	return {
		"name": "Lock lost outside cone",
		"passed": passed,
		"detail": "a target %.0f° outside the cone lost the lock on %d of %d, and the lock stayed lost after the target came back on %d; control: a world that restores the lock took it back on %d, and %s" % [
			CONE_MARGIN_DEG, lost, trials, stayed, control_relocked, "was caught" if caught else "was NOT caught"],
	}


static func _leave_and_return(world_script: GDScript, airframe: String, side: float, off_deg: float) -> Dictionary:
	var world: RefCounted = _world(airframe, world_script)
	var missile: RefCounted = _lock_shot(world, Vector3(0.0, 2000.0, -1200.0), Vector3.ZERO, Vector3(0.0, 0.0, -400.0))
	var range_m: float = 1200.0
	var off: float = deg_to_rad(off_deg)
	world.jets[1].place(Vector3(side * sin(off) * range_m, 2000.0, -cos(off) * range_m), Vector3.ZERO, Quaternion.IDENTITY)
	world.step([])
	var lost: bool = missile.lock_lost or missile.target < 0
	world.jets[1].place(Vector3(0.0, 2000.0, -1200.0), Vector3.ZERO, Quaternion.IDENTITY)
	for i in 15:
		world.step([])
	var relocked: bool = not missile.lock_lost and missile.target == 1
	return {"lost": lost, "stayed": lost and not relocked, "relocked": relocked}


## After lock loss the missile flies straight: over half a second its heading
## changes only by gravity, under 2°. Control: a missile that steers back to
## its launch line turns farther than that, and is caught.
func test_flies_straight_after_lock_loss() -> Dictionary:
	var straight: int = 0
	var trials: int = 6
	var worst: float = 0.0
	var control_turned: int = 0
	for i in trials:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var real: float = _heading_change_after_loss(null, side, 25.0 + float(i))
		worst = maxf(worst, real)
		if real < 2.0:
			straight += 1
		var control: float = _heading_change_after_loss(LaunchLineMissile, side, 25.0 + float(i))
		if control >= 2.0:
			control_turned += 1
	var caught: bool = control_turned == trials
	var passed: bool = straight == trials and caught
	return {
		"name": "Flies straight after lock loss",
		"passed": passed,
		"detail": "%d lost locks: heading changed at most %.2f° in half a second, and %d stayed under 2°; control: a missile that returns to its launch line turned 2° or more on %d, and %s" % [
			trials, worst, straight, control_turned, "was caught" if caught else "was NOT caught"],
	}


static func _heading_change_after_loss(body: GDScript, side: float, off_deg: float) -> float:
	var world: RefCounted = _world("light_fighter")
	var missile: RefCounted = _lock_shot(world, Vector3(side * 280.0, 2000.0, -1100.0), Vector3.ZERO, Vector3(0.0, 0.0, -420.0), body)
	for i in 50:
		world.step([])
	var off: float = deg_to_rad(off_deg + 50.0)
	world.jets[1].place(Vector3(side * sin(off) * 1000.0, 2200.0, -cos(off) * 1000.0), Vector3.ZERO, Quaternion.IDENTITY)
	world.step([])
	var before: Vector3 = missile.direction()
	for i in 60:
		if world.missiles.is_empty():
			break
		world.step([])
	if world.missiles.is_empty():
		return 180.0
	return rad_to_deg(before.angle_to(missile.direction()))


## Terrain: over the test range, a locked missile flown into rising ground
## crashes on it. Control: a missile that pulls up when the ground ahead is
## close does not crash on the same shot, and is caught.
func test_missiles_hit_terrain() -> Dictionary:
	var real: Dictionary = _terrain_shot(null)
	var control: Dictionary = _terrain_shot(TerrainShyMissile)
	var caught: bool = control.how != Missile.End.CRASH
	var passed: bool = real.how == Missile.End.CRASH and caught
	return {
		"name": "Missiles hit terrain",
		"passed": passed,
		"detail": "a locked missile flown into rising ground on the test range %s; control: a missile that pulls up for the ground ahead %s, and %s" % [
			"crashed on it" if real.how == Missile.End.CRASH else "ended as %s" % real.how,
			"did not crash" if caught else "crashed too",
			"was caught" if caught else "was NOT caught"],
	}


static func _terrain_shot(body: GDScript) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.test_range_terrain()
	var shooter: RefCounted = _fighter("light_fighter")
	shooter.place(Vector3(-1000.0, 80.0, -2800.0), Vector3.ZERO, Quaternion.IDENTITY)
	world.add_jet(shooter)
	var target: RefCounted = _fighter("light_fighter")
	world.add_jet(target)
	target.place(Vector3(-1000.0, 80.0, -400.0), Vector3(0.0, 0.0, 40.0), Quaternion.IDENTITY)
	if body != null:
		world.missile_types[0].body = body
	world.missile_types[0].seeker = "heat"
	var missile: RefCounted = world.launch_missile(0, 0, Vector3(-1000.0, 80.0, -2800.0),
			Vector3(0.0, 0.0, 420.0), Vector3(0.0, 0.0, 1.0))
	missile.target = 1
	missile.lock_lost = false
	missile.age = missile.type.rail_drop_ticks + 1
	for i in 900:
		if world.missiles.is_empty():
			break
		world.step([])
	var how: int = Missile.End.NONE
	if not world.missile_ends.is_empty():
		how = world.missile_ends[0].how
	return {"how": how}


## Replay: a locked intercept, saved halfway and flown on, matches to the bit
## when the save is restored and flown again. Control: a missile that leaves
## its lock out of the saved state ends differently, and is caught.
func test_lock_replays_exactly() -> Dictionary:
	var first: PackedFloat64Array = _replay_end(null, false)
	var second: PackedFloat64Array = _replay_end(null, true)
	var control_a: PackedFloat64Array = _replay_end(LockForgetfulMissile, false)
	var control_b: PackedFloat64Array = _replay_end(LockForgetfulMissile, true)
	var same: bool = first == second and first.size() > 0
	var caught: bool = control_a != control_b
	return {
		"name": "Lock replays exactly",
		"passed": same and caught,
		"detail": "a locked crossing shot, rewound halfway and flown on, %s; control: a missile that does not save its lock %s" % [
			"matched to the bit" if same else "ended DIFFERENTLY",
			"was caught" if caught else "was NOT caught"],
	}


static func _replay_end(body: GDScript, rewind: bool) -> PackedFloat64Array:
	var world: RefCounted = _world("light_fighter")
	var missile: RefCounted = _lock_shot(world, Vector3(-400.0, 2000.0, -1600.0), Vector3(180.0, 0.0, 0.0),
			Vector3(0.0, 0.0, -500.0), body)
	var snap := PackedFloat64Array()
	for i in 240:
		if i == 80:
			snap = world.snapshot()
			if rewind:
				world.restore(snap)
		if world.missiles.is_empty():
			break
		world.step([])
	return world.snapshot()
