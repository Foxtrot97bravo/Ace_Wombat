## Stage 11 gate: guns. Rounds carry the jet's velocity, drop with gravity and
## slow with drag; each gun has its own ballistics; the gyro gunsight predicts
## the lead from the real closing velocity; tracers are drawn on the rounds'
## true paths.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Gunsight = preload("res://sim/bodies/gunsight.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")
const Hitboxes = preload("res://sim/world/hitboxes.gd")
const TracerPaths = preload("res://game/test_range/tracer_paths.gd")
const LaserTracerPaths = preload("res://tests/controls/laser_tracer_paths.gd")
const TimerKillJet = preload("res://tests/controls/timer_kill_jet.gd")

const STAGE: String = "Stage 11: Guns"
const TESTS: Array[String] = [
	"test_honest_sight",
	"test_guns_differ",
	"test_time_to_kill",
	"test_tracers_tell_the_truth",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
## The True Star's corner speed (about 650 km/h, a draft), at 3,000 m.
const CORNER_SPEED: float = 650.0 * KMH
const ALTITUDE: float = 3000.0
const FIRE: int = 32  # Jet.BUTTON_FIRE_GUN

## Honest sight: a drone in a steady 5 G turn at 500 m, one round per try;
## at least 8 rounds in 10 must hit, counted over 40 tries. Flown at 1,000 m,
## where the light fighter can hold 5 G at corner speed.
const TURN_G: float = 5.0
const SIGHT_ALTITUDE: float = 1000.0
const SIGHT_RANGE_M: float = 500.0
const SIGHT_TRIES: int = 40
const SIGHT_HITS_NEEDED: int = 32
## Guns differ: time of flight to 1 km, fastest against slowest.
const GUNS: Array[String] = ["vulcan_20mm", "autocannon_30mm", "twin_linked", "sniper_cannon"]
const GUNS_DIFFER: float = 0.2
## Time to kill: the True Star's standard 20 mm on a fighter, about 2 s of
## steady hits ("about": within 25%), from 300 m in trail.
const KILL_S: float = 2.0
const KILL_TOLERANCE: float = 0.25
const TRAIL_M: float = 300.0
const SETTLE_TICKS: int = 600
const FIRE_LIMIT_TICKS: int = 1800
## Half the rounds (0.1 s on, 0.1 s off) must take clearly longer: the kill
## comes from the hits, not from a clock.
const BURST_TICKS: int = 12
const HALF_RATE_SLOWER: float = 1.6
## Tracers: a hit lies on its round's drawn tracer to within this, m.
const ON_TRACER_M: float = 0.001

var _engagements: Dictionary = {}


# --- Honest sight ---

## The light fighter flies a steady 5 G level turn at corner speed. Ten times,
## a second apart, a shooter sits on its path 500 m behind with the gunsight's
## pipper on it (its gun line along the sight's aim) and fires one round.
func test_honest_sight() -> Dictionary:
	var real: Dictionary = _sight_tries(true)
	var no_turn: Dictionary = _sight_tries(false)
	var caught: bool = no_turn.hits < SIGHT_HITS_NEEDED
	return {
		"name": "Honest sight",
		"passed": real.hits >= SIGHT_HITS_NEEDED and caught,
		"detail": "aimed at the pipper, %d of %d rounds hit the light fighter in a steady %.1f G turn at %.0f m (gate: at least 8 in 10, so %d), %s, each flying %.2f s; control: a sight that leads the target's velocity but not its turn put %d of %d on it, and was %s" % [
			real.hits, SIGHT_TRIES, real.g, real.range, SIGHT_HITS_NEEDED, real.parts, real.time,
			no_turn.hits, SIGHT_TRIES, "caught" if caught else "NOT caught"],
	}


func _sight_tries(use_turn: bool) -> Dictionary:
	var world: RefCounted = TestWorlds.open_air("light_fighter", SIGHT_ALTITUDE, CORNER_SPEED, false)
	var target: RefCounted = world.jets[0]
	target.core_spool = 1.0
	var pilot := TestPilot.new(target)
	pilot.level_turn(TURN_G, 1.0, CORNER_SPEED)
	var shooter: RefCounted = JetFactory.create("light_fighter")
	var shooter_index: int = world.add_jet(shooter)
	shooter.place(Vector3(0.0, SIGHT_ALTITUDE + 2000.0, 20000.0), Vector3(0.0, 0.0, -CORNER_SPEED), Quaternion.IDENTITY)
	var history: Array = []
	var still := SimInput.new()
	var hits: int = 0
	var parts: Dictionary = {}
	var g_sum: float = 0.0
	var range_sum: float = 0.0
	var time_sum: float = 0.0
	var fired: Dictionary = {}
	var tries: int = 0
	for tick in 7 * 120 + SIGHT_TRIES * 120:
		history.append([target.position, target.velocity, target.orientation, target.angular_velocity])
		if tick >= 7 * 120 and (tick - 7 * 120) % 120 == 0 and tries < SIGHT_TRIES:
			var past: Array = _state_behind(history, target.position, SIGHT_RANGE_M)
			shooter.place(past[0], past[1], past[2])
			shooter.angular_velocity = past[3]
			shooter.core_spool = 1.0
			shooter.measure(world)
			var sight: Dictionary = {}
			for k in 3:
				sight = Gunsight.solve(world, shooter, target, use_turn)
				var line: Vector3 = shooter.orientation * Vector3.FORWARD
				shooter.orientation = (Quaternion(line, sight.aim) * shooter.orientation).normalized()
				shooter.measure(world)
			fired[world.next_round_id] = true
			world._fire_round(shooter_index, shooter)
			g_sum += target.load_factor
			range_sum += shooter.position.distance_to(target.position)
			time_sum += sight.time
			tries += 1
		world.step([pilot.fly(target, world), still])
		for end in world.rounds.ends:
			if fired.has(end.id) and end.how == Rounds.End.HIT and end.jet == 0:
				hits += 1
				var name: String = Hitboxes.PART_NAMES[end.part]
				parts[name] = parts.get(name, 0) + 1
	var where := PackedStringArray()
	for name in parts:
		where.append("%d on the %s" % [parts[name], name])
	return {"hits": hits, "g": g_sum / tries, "range": range_sum / tries, "time": time_sum / tries,
		"parts": ", ".join(where) if not where.is_empty() else "none"}


## The target's own state from earlier in its flight, when it was `distance`
## (straight line) behind where it is now: [position, velocity, orientation,
## angular velocity].
static func _state_behind(history: Array, now: Vector3, distance: float) -> Array:
	for i in range(history.size() - 1, -1, -1):
		if history[i][0].distance_to(now) >= distance:
			return history[i]
	return history[0]


# --- Guns differ ---

## Each gun profile fires one round from the light fighter at corner speed,
## level at 3,000 m; the time for it to get 1 km from the muzzle.
func test_guns_differ() -> Dictionary:
	var times: Dictionary = {}
	for gun in GUNS:
		times[gun] = _time_to_1km(gun, {})
	var lo: float = INF
	var hi: float = 0.0
	var parts := PackedStringArray()
	for gun in GUNS:
		lo = minf(lo, times[gun])
		hi = maxf(hi, times[gun])
		parts.append("%s %.2f s" % [_gun_name(gun), times[gun]])
	var spread: float = hi / lo - 1.0
	# Control: every profile given the Vulcan's ballistics.
	var same: Dictionary = DataFiles.load_json("res://data/guns/guns.json")
	var c_lo: float = INF
	var c_hi: float = 0.0
	for gun in GUNS:
		var t: float = _time_to_1km(gun, same["vulcan_20mm"])
		c_lo = minf(c_lo, t)
		c_hi = maxf(c_hi, t)
	var c_spread: float = c_hi / c_lo - 1.0
	var caught: bool = c_spread < GUNS_DIFFER
	return {
		"name": "Guns differ",
		"passed": spread >= GUNS_DIFFER and caught,
		"detail": "time of flight to 1 km from the light fighter at 650 km/h: %s; slowest %.0f%% longer than fastest (gate at least 20%%); control: every gun given the Vulcan's ballistics differed by %.0f%%, and was %s" % [
			", ".join(parts), 100.0 * spread, 100.0 * c_spread, "caught" if caught else "NOT caught"],
	}


func _time_to_1km(gun: String, override: Dictionary) -> float:
	var world: RefCounted = TestWorlds.open_air("light_fighter", ALTITUDE, CORNER_SPEED, false)
	var jet: RefCounted = world.jets[0]
	jet.gun_type = world.gun_type_index(gun)
	if not override.is_empty():
		world.gun_types[jet.gun_type] = load("res://sim/bodies/gun_type.gd").new().configure(gun, override)
	var muzzle: Vector3 = jet.world_point(jet.gun_ports[0])
	var id: int = world.next_round_id
	world._fire_round(0, jet)
	var still := SimInput.new()
	var before: float = 0.0
	for tick in 600:
		world.step([still])
		var i: int = world.rounds.ids.find(id)
		if i < 0:
			break
		var gone: float = world.rounds.positions[i].distance_to(muzzle)
		if gone >= 1000.0:
			return (tick + (1000.0 - before) / (gone - before)) * DT
		before = gone
	return INF


func _gun_name(gun: String) -> String:
	return String(DataFiles.load_json("res://data/guns/guns.json")[gun]["name"])


# --- Time to kill ---

## The standard 20 mm (the light fighter's Vulcan) on a fighter (the light
## fighter): the shooter flies level in trail 300 m behind, sitting just low
## enough, and far enough across, that its trimmed gun line lies along the
## gunsight's aim, and holds the trigger. Time to kill is from the first hit to the kill. Fired in
## bursts that send half the rounds, the kill must take clearly longer: it
## comes from the hits, not from a clock.
func test_time_to_kill() -> Dictionary:
	var steady: Dictionary = _engagement("steady", null, false)
	var bursts: Dictionary = _engagement("bursts", null, true)
	var ok: bool = absf(steady.ttk - KILL_S) <= KILL_S * KILL_TOLERANCE and bursts.ttk >= HALF_RATE_SLOWER * steady.ttk
	var timer_steady: Dictionary = _engagement("timer steady", TimerKillJet, false)
	var timer_bursts: Dictionary = _engagement("timer bursts", TimerKillJet, true)
	var caught: bool = not (absf(timer_steady.ttk - KILL_S) <= KILL_S * KILL_TOLERANCE and timer_bursts.ttk >= HALF_RATE_SLOWER * timer_steady.ttk)
	return {
		"name": "Time to kill",
		"passed": ok and caught,
		"detail": "the 20 mm Vulcan from 300 m in trail killed the light fighter %.2f s after its first hit (True Star about 2 s of steady hits, within 25%%): %d of %d rounds hit, %s, killed by losing its %s; firing half the rounds in bursts took %.2f s (%.1f times as long); control: a jet that dies 2 s after its first hit on a clock took %.2f s steady and %.2f s in bursts, and was %s" % [
			steady.ttk, steady.hits, steady.fired, steady.parts, steady.cause, bursts.ttk, bursts.ttk / steady.ttk,
			timer_steady.ttk, timer_bursts.ttk, "caught" if caught else "NOT caught"],
	}


## Flies the trail engagement once and remembers it: the time to kill, the
## rounds and hits, and every hit checked against the drawn tracers.
func _engagement(key: String, target_script: GDScript, bursts: bool) -> Dictionary:
	if _engagements.has(key):
		return _engagements[key]
	var target: RefCounted = _make_jet(target_script)
	var world: RefCounted = TestWorlds.open_air(target, ALTITUDE, CORNER_SPEED, false)
	target.core_spool = 1.0
	var shooter: RefCounted = JetFactory.create("light_fighter")
	world.add_jet(shooter)
	var low: float = _trail_height(world, shooter, target)
	var target_pilot := TestPilot.new(target)
	target_pilot.level(ALTITUDE, CORNER_SPEED)
	var shooter_pilot := TestPilot.new(shooter)
	shooter_pilot.level(shooter.position.y, CORNER_SPEED)
	var tracers := TracerPaths.new()
	var lasers := LaserTracerPaths.new()
	var first_hit: int = -1
	var hits: int = 0
	var parts: Dictionary = {}
	var hit_ends: Array = []
	var fired_before: int = 0
	for tick in SETTLE_TICKS + FIRE_LIMIT_TICKS:
		var shooting: RefCounted = shooter_pilot.fly(shooter, world)
		shooting.buttons = 0
		if tick == SETTLE_TICKS:
			fired_before = shooter.rounds_fired
		if tick >= SETTLE_TICKS and (not bursts or ((tick - SETTLE_TICKS) / BURST_TICKS) % 2 == 0):
			shooting.buttons = FIRE
		world.step([target_pilot.fly(target, world), shooting])
		tracers.update(world)
		lasers.update(world)
		for end in world.rounds.ends:
			if end.how == Rounds.End.HIT and end.jet == 0:
				hits += 1
				hit_ends.append(end)
				var name: String = Hitboxes.PART_NAMES[end.part]
				parts[name] = parts.get(name, 0) + 1
				if first_hit < 0:
					first_hit = world.tick
		if target.killed:
			break
	var lost: String = "nothing"
	for part in 4:
		if target.structure[part] <= 0.0:
			lost = Hitboxes.PART_NAMES[part]
	var where := PackedStringArray()
	for name in parts:
		where.append("%d on the %s" % [parts[name], name])
	var on_drawn: int = 0
	var worst: float = 0.0
	var off_laser: int = 0
	var laser_worst: float = 0.0
	for end in hit_ends:
		var d: float = tracers.distance_to(end.id, end.at)
		worst = maxf(worst, d)
		if d <= ON_TRACER_M:
			on_drawn += 1
		var l: float = lasers.distance_to(end.id, end.at)
		laser_worst = maxf(laser_worst, l)
		if l > ON_TRACER_M:
			off_laser += 1
	var result: Dictionary = {
		"ttk": (world.tick - first_hit) * DT if target.killed and first_hit >= 0 else INF,
		"hits": hits, "fired": shooter.rounds_fired - fired_before, "parts": ", ".join(where), "cause": lost,
		"on_drawn": on_drawn, "worst": worst, "off_laser": off_laser, "laser_worst": laser_worst, "low": low,
	}
	_engagements[key] = result
	return result


## Sits the shooter in trail: how far below the target it flies, and how far
## across (its gun is off the centreline), so its trimmed gun line lies along
## the sight's aim. Returns how far below, m; leaves the shooter there.
static func _trail_height(world: RefCounted, shooter: RefCounted, target: RefCounted) -> float:
	var low: float = 0.0
	var side: float = 0.0
	for k in 6:
		shooter.place(target.position + Vector3(-side, -low, TRAIL_M), target.velocity, target.orientation)
		shooter.core_spool = 1.0
		shooter.measure(world)
		var sight: Dictionary = Gunsight.solve(world, shooter, target)
		var line: Vector3 = shooter.orientation * Vector3.FORWARD
		low += TRAIL_M * tan(asin(clampf(line.y, -1.0, 1.0)) - asin(clampf(sight.aim.y, -1.0, 1.0)))
		side += TRAIL_M * tan(asin(clampf(line.x, -1.0, 1.0)) - asin(clampf(sight.aim.x, -1.0, 1.0)))
	return low


static func _make_jet(script: GDScript) -> RefCounted:
	if script == null:
		return JetFactory.create("light_fighter")
	var jet: RefCounted = script.new()
	jet.configure(JetFactory.airframe_data("light_fighter"), DataFiles.load_json(JetFactory.STORES_FILE))
	return jet


# --- Tracers tell the truth ---

## Every hit in the time-to-kill engagements, steady and in bursts, checked
## against the tracers the test range draws for its round.
func test_tracers_tell_the_truth() -> Dictionary:
	var total: int = 0
	var on_drawn: int = 0
	var worst: float = 0.0
	var off_laser: int = 0
	var laser_worst: float = 0.0
	for key in ["steady", "bursts"]:
		var e: Dictionary = _engagement(key, null, key == "bursts")
		total += e.hits
		on_drawn += e.on_drawn
		worst = maxf(worst, e.worst)
		off_laser += e.off_laser
		laser_worst = maxf(laser_worst, e.laser_worst)
	var caught: bool = off_laser > 0
	return {
		"name": "Tracers tell the truth",
		"passed": total > 0 and on_drawn == total and caught,
		"detail": "%d of %d hits landed on their round's drawn tracer (furthest %.4f mm off); control: straight laser tracers missed %d of the hits by up to %.2f m, and were %s" % [
			on_drawn, total, worst * 1000.0, off_laser, laser_worst, "caught" if caught else "NOT caught"],
	}
