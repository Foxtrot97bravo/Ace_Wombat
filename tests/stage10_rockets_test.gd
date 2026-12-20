## Stage 10, the rocket parts: rockets fly from their pods along the line the
## jet's nose pointed, pushed by their motors and then coasting under gravity
## and drag through the air, until they strike the ground or a truck; and they
## replay and rewind exactly. Every shot is checked against a slow check of
## the same flight worked out here.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const DataFiles = preload("res://sim/data_files.gd")
const FlightPushedRocket = preload("res://tests/controls/flight_pushed_rocket.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const Jet = preload("res://sim/bodies/jet.gd")

const STAGE: String = "Stage 10: Collision, fuses and damage"
const TESTS: Array[String] = [
	"test_rockets_fly_true",
	"test_rocket_pods_ripple",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const SEED: int = 10050
const ROCKETS_FILE: String = "res://data/stores/rockets.json"
const SHOTS: int = 100
const CONTROL_SHOTS: int = 30
## Shots rewound halfway and flown on again.
const REWINDS: int = 10
## The slow check's steps per tick.
const FINE: int = 4
## How closely a rocket must land where the slow check lands it, and when.
const AGREE_M: float = 0.1
const AGREE_S: float = 0.002
const STORES_FILE: String = "res://data/stores/stores.json"
## The ripple flights: 3 s, the button held for the first 1.5 s, or tapped
## (one tick pressed, two let go) for that long; saved and rewound at 0.5 s.
const RIPPLE_TICKS: int = 3 * 120
const HOLD_TICKS: int = 180
const RIPPLE_MIDDLE: int = 60


# --- Shots -------------------------------------------------------------------

## One shot, set up from its own seed: a rocket fired from 150 to 2,500 m over
## flat ground at 400 to 1,100 km/h, diving 5 to 45° on any heading, its nose
## (and so its axis) 0 to 6° above the way it's going and up to 1° to the
## side, in calm air or a steady wind of 5 to 30 m/s from any direction. It
## is fired by no jet, through the world, and followed until it ends.
## `world_script` is the world under test, `tune` changes its rocket type,
## and with `rewind_at` > 0 the world is saved that many ticks in, restored
## into a new world, and flown on from there. Returns how it was fired and
## how it ended ({} if it didn't).
static func _shot(index: int, world_script: GDScript = SimWorld, tune: Callable = Callable(), rewind_at: int = 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, index])
	var altitude: float = rng.randf_range(150.0, 2500.0)
	var speed: float = rng.randf_range(400.0, 1100.0) * KMH
	var dive: float = rng.randf_range(deg_to_rad(5.0), deg_to_rad(45.0))
	var heading: float = rng.randf_range(-PI, PI)
	var nose_up: float = rng.randf_range(0.0, deg_to_rad(6.0))
	var nose_side: float = rng.randf_range(-deg_to_rad(1.0), deg_to_rad(1.0))
	var wind := Vector3.ZERO
	if rng.randf() < 0.5:
		wind = Vector3(rng.randf_range(5.0, 30.0), 0.0, 0.0).rotated(Vector3.UP, rng.randf_range(-PI, PI))
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var right := Vector3(cos(heading), 0.0, sin(heading))
	var way: Vector3 = forward * cos(dive) + Vector3.DOWN * sin(dive)
	var axis: Vector3 = way.rotated(right, nose_up).rotated(way.cross(right).normalized(), nose_side)
	var start := Vector3(0.0, altitude, 0.0)
	var velocity: Vector3 = way * speed + wind
	var world: RefCounted = _world(world_script, wind)
	var type_index: int = world.rocket_type_index("rocket")
	if tune.is_valid():
		tune.call(world.rocket_types[type_index])
	world.fire_rocket(type_index, -1, start, velocity, axis)
	var out: Dictionary = {"at": start, "velocity": velocity, "axis": axis, "wind": wind, "end": {}}
	var ticks: int = 0
	while ticks < 120 * 120 and out.end.is_empty():
		if rewind_at > 0 and ticks == rewind_at:
			var saved: PackedFloat64Array = world.snapshot()
			world = _world(world_script, wind)
			world.rocket_type_index("rocket")
			if tune.is_valid():
				tune.call(world.rocket_types[type_index])
			world.restore(saved)
		world.step([])
		ticks += 1
		if not world.rocket_ends.is_empty():
			out.end = world.rocket_ends[0]
	return out


## A world of flat ground at sea level, in a steady wind (or calm).
static func _world(world_script: GDScript, wind: Vector3) -> RefCounted:
	var world: RefCounted = world_script.new()
	world.terrain.make_flat(0.0)
	if wind != Vector3.ZERO:
		world.wind.configure([{"altitude": 0.0, "wind": [wind.x, wind.y, wind.z]}])
	return world


# --- The slow check ----------------------------------------------------------

## The flight from the rocket's first state, by the classic Runge-Kutta rule
## at FINE steps a tick, in 64-bit numbers: for the motor's burn (its time in
## the data) a push along the axis of the speed it adds over that time; and
## all along gravity and drag worked out here from the rocket's data (its drag
## factor read off its points by straight lines), against the air the steady
## wind moves. Returns where it reaches the ground {"x", "z"} and when {"t",
## seconds after it was fired}, or {}.
static func _slow_flight(rocket: Dictionary, at: Vector3, velocity: Vector3, axis: Vector3, wind: Vector3) -> Dictionary:
	var burn_s: float = float(rocket.motor_s)
	var push: float = float(rocket.motor_adds_m_s) / burn_s
	var burn_steps: int = roundi(burn_s / DT) * FINE
	var s := PackedFloat64Array([at.x, at.y, at.z, velocity.x, velocity.y, velocity.z])
	var h: float = DT / FINE
	var n: int = 0
	while n * h < 120.0:
		var thrust: Vector3 = axis * push if n < burn_steps else Vector3.ZERO
		var next: PackedFloat64Array = _rk4(s, rocket, wind, thrust, h)
		if next[1] <= 0.0:
			var f: float = s[1] / (s[1] - next[1])
			return {"x": lerpf(s[0], next[0], f), "z": lerpf(s[2], next[2], f), "t": (n + f) * h}
		s = next
		n += 1
	return {}


static func _rk4(s: PackedFloat64Array, rocket: Dictionary, wind: Vector3, thrust: Vector3, h: float) -> PackedFloat64Array:
	var k1: PackedFloat64Array = _rate(s, rocket, wind, thrust)
	var k2: PackedFloat64Array = _rate(_ahead(s, k1, 0.5 * h), rocket, wind, thrust)
	var k3: PackedFloat64Array = _rate(_ahead(s, k2, 0.5 * h), rocket, wind, thrust)
	var k4: PackedFloat64Array = _rate(_ahead(s, k3, h), rocket, wind, thrust)
	var out := PackedFloat64Array()
	out.resize(6)
	for i in 6:
		out[i] = s[i] + h / 6.0 * (k1[i] + 2.0 * k2[i] + 2.0 * k3[i] + k4[i])
	return out


static func _ahead(s: PackedFloat64Array, rate: PackedFloat64Array, h: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(6)
	for i in 6:
		out[i] = s[i] + rate[i] * h
	return out


## How the state [x, y, z, vx, vy, vz] changes, per second.
static func _rate(s: PackedFloat64Array, rocket: Dictionary, wind: Vector3, thrust: Vector3) -> PackedFloat64Array:
	var ax: float = s[3] - wind.x
	var ay: float = s[4] - wind.y
	var az: float = s[5] - wind.z
	var speed: float = sqrt(ax * ax + ay * ay + az * az)
	var k: float = 0.0
	if speed > 0.0:
		var mach: float = speed / Atmosphere.speed_of_sound(s[1])
		k = 0.5 * Atmosphere.density(s[1]) * speed * float(rocket.drag_area_m2) \
				* _drag_factor(rocket.drag_mach, mach) / float(rocket.mass_kg)
	return PackedFloat64Array([s[3], s[4], s[5], thrust.x - k * ax, thrust.y - SimConstants.GRAVITY - k * ay,
		thrust.z - k * az])


## The rocket's drag factor at a Mach number: straight lines between its
## points, held flat past the ends.
static func _drag_factor(points: Array, mach: float) -> float:
	if mach <= float(points[0][0]):
		return float(points[0][1])
	for i in range(1, points.size()):
		if mach <= float(points[i][0]):
			var a: Array = points[i - 1]
			var b: Array = points[i]
			return lerpf(float(a[1]), float(b[1]), (mach - float(a[0])) / (float(b[0]) - float(a[0])))
	return float(points[points.size() - 1][1])


## How far (m) and how long (s) a shot landed from where and when the slow
## check lands it: [off_m, off_s, the slow check's flight time].
static func _off(shot: Dictionary, rocket: Dictionary) -> Array:
	if shot.end.is_empty():
		return [INF, INF, 0.0]
	var slow: Dictionary = _slow_flight(rocket, shot.at, shot.velocity, shot.axis, shot.wind)
	if slow.is_empty():
		return [INF, INF, 0.0]
	var end: Dictionary = shot.end
	var flew: float = (end.tick + end.share) * DT
	return [Vector2(end.at.x - slow.x, end.at.z - slow.z).length(), absf(flew - slow.t), slow.t]


# --- Tests -------------------------------------------------------------------

## Rockets fly true (not in the gate; the base the rocket blast stands on):
## in 100 shots, diving and nearly level, fast and slow, high and low, in calm
## air and in wind, with the nose up to 6° off the way the rocket is going,
## every rocket flies its motor's push along the line it was fired on and then
## coasts, landing within 0.1 m and 0.002 s of where and when a slow check of
## the same flight says; 10 of them, saved halfway and restored into a new
## world, land on the same tick at the same point. Controls: a rocket pushed
## along the way it's moving rather than the way it pointed, one blind to its
## drag, and one whose motor burns twice as long, are each caught.
func test_rockets_fly_true() -> Dictionary:
	var rocket: Dictionary = DataFiles.load_json(ROCKETS_FILE)["rocket"]
	var bad: int = 0
	var worst_m: float = 0.0
	var worst_s: float = 0.0
	var shortest: float = INF
	var longest: float = 0.0
	var farthest: float = 0.0
	var windy: int = 0
	for i in SHOTS:
		var shot: Dictionary = _shot(i)
		var off: Array = _off(shot, rocket)
		if off[0] > AGREE_M or off[1] > AGREE_S or absf(shot.end.get("at", Vector3.ONE).y) > 0.001:
			bad += 1
		worst_m = maxf(worst_m, off[0])
		worst_s = maxf(worst_s, off[1])
		shortest = minf(shortest, off[2])
		longest = maxf(longest, off[2])
		if not shot.end.is_empty():
			farthest = maxf(farthest, Vector2(shot.end.at.x - shot.at.x, shot.end.at.z - shot.at.z).length())
		if shot.wind != Vector3.ZERO:
			windy += 1
	var same_after_rewind: int = 0
	for i in REWINDS:
		var straight: Dictionary = _shot(i)
		var rewound: Dictionary = _shot(i, SimWorld, Callable(), maxi(int((straight.end.tick + 1) / 2), 1))
		if not straight.end.is_empty() and not rewound.end.is_empty() and rewound.end.tick == straight.end.tick \
				and rewound.end.share == straight.end.share and rewound.end.at == straight.end.at:
			same_after_rewind += 1
	var pushed_caught: int = 0
	var dragless_caught: int = 0
	var long_burn_caught: int = 0
	var pushed_off: float = 0.0
	for i in CONTROL_SHOTS:
		var pushed: Array = _off(_shot(i, SimWorld, func(t: RefCounted) -> void: t.body = FlightPushedRocket), rocket)
		if pushed[0] > AGREE_M or pushed[1] > AGREE_S:
			pushed_caught += 1
		pushed_off = maxf(pushed_off, pushed[0])
		var dragless: Array = _off(_shot(i, SimWorld, func(t: RefCounted) -> void: t.drag_area = 0.0), rocket)
		if dragless[0] > AGREE_M or dragless[1] > AGREE_S:
			dragless_caught += 1
		var long_burn: Array = _off(_shot(i, SimWorld, func(t: RefCounted) -> void: t.motor_ticks *= 2), rocket)
		if long_burn[0] > AGREE_M or long_burn[1] > AGREE_S:
			long_burn_caught += 1
	var caught: bool = pushed_caught > 0 and dragless_caught > 0 and long_burn_caught > 0
	return {
		"name": "Rockets fly true",
		"passed": bad == 0 and same_after_rewind == REWINDS and windy >= 20 and caught,
		"detail": "in %d shots (150 to 2,500 m over flat ground, 400 to 1,100 km/h, diving 5 to 45°, the nose up to 6° off the way the rocket is going, %d in a steady wind of 5 to 30 m/s), %d rockets flew their motor's push along the line they were fired on and then coasted, landing within %.3f m and %.4f s of a slow check of the same flight (Runge-Kutta in 64-bit numbers; limits %.1f m and %.3f s); %d didn't; flights lasted %.1f to %.1f s and carried rockets up to %.2f km; %d of %d saved halfway and restored into a new world landed on the same tick at the same point; controls: a rocket pushed along the way it's moving landed up to %.0f m off (caught in %d of %d), one blind to its drag was caught in %d of %d, and one whose motor burns twice as long in %d of %d (%s)" % [
			SHOTS, windy, SHOTS - bad, worst_m, worst_s, AGREE_M, AGREE_S, bad, shortest, longest, farthest / 1000.0,
			same_after_rewind, REWINDS, pushed_off, pushed_caught, CONTROL_SHOTS, dragless_caught, CONTROL_SHOTS,
			long_burn_caught, CONTROL_SHOTS, "all caught" if caught else "NOT all caught"],
	}


## A light fighter with a rocket pod under each wing, diving gently through
## 1,500 m at 230 m/s; `ripple` overrides the pods' ripple time (ticks) when
## not negative.
static func _pod_jet(ripple: int = -1) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(0.0)
	var jet: RefCounted = JetFactory.create("light_fighter")
	if ripple >= 0:
		jet.store_types["rocket_pod"].ripple_ticks = ripple
	jet.load_store(0, "rocket_pod")
	jet.load_store(1, "rocket_pod")
	jet.place(Vector3(0.0, 1500.0, 0.0), Vector3(0.0, -60.0, -222.0), Quaternion(Vector3.RIGHT, deg_to_rad(-12.0)))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	return world


## The packed inputs, tick by tick: throttle up, stick still, the rocket
## button held for HOLD_TICKS, or tapped (pressed one tick in three).
static func _ripple_flats(tap: bool) -> Array:
	var out: Array = []
	var input := SimInput.new()
	input.throttle = 1.0
	for i in RIPPLE_TICKS:
		var pressed: bool = i < HOLD_TICKS and (not tap or i % 3 == 0)
		input.buttons = Jet.BUTTON_FIRE_ROCKETS if pressed else 0
		var flat := PackedFloat32Array()
		flat.resize(SimInput.FIELDS)
		input.write_to(flat, 0)
		out.append(flat)
	return out


## Flies the inputs. Returns the ticks rockets left on, with how many, whether
## each left from its pod (the pylon's point at the end of that tick) at the
## jet's velocity there, spin included, pointing along the jet's nose, the
## jet's mass at the end, and the state at RIPPLE_MIDDLE and at the end.
static func _ripple(flats: Array, ripple: int = -1) -> Dictionary:
	var world: RefCounted = _pod_jet(ripple)
	var jet: RefCounted = world.jets[0]
	var out: Dictionary = {"shots": [], "placed": true, "middle": PackedFloat64Array(), "falling_at_middle": 0}
	for i in RIPPLE_TICKS:
		if i == RIPPLE_MIDDLE:
			out.middle = world.snapshot()
			out.falling_at_middle = world.rockets.size()
		var before: int = world.next_rocket_id
		world.step_flat(flats[i])
		var new: int = world.next_rocket_id - before
		if new > 0:
			out.shots.append([i, new])
			for r in world.rockets.slice(world.rockets.size() - new):
				var pylon: int = 0 if r.position.distance_to(jet.world_point(jet.pylons[0].position)) < 0.5 else 1
				var arm: Vector3 = jet.orientation * (jet.pylons[pylon].position - jet.center_of_mass)
				var pod_velocity: Vector3 = jet.velocity + (jet.orientation * jet.angular_velocity).cross(arm)
				out.placed = out.placed and r.position.distance_to(jet.position + arm) < 0.0001 \
						and r.velocity.distance_to(pod_velocity) < 0.001 \
						and r.axis.distance_to(jet.orientation * Vector3.FORWARD) < 0.00001
	out["mass"] = jet.mass
	out["end"] = world.snapshot()
	return out


## Rocket pods ripple (not in the gate): with a rocket pod under each wing,
## holding the rocket button fires a pair at once and another every 0.1 s
## (the pods' ripple time) until both pods' 7 are gone, then nothing more;
## tapping it fires no faster. Each rocket leaves from its pod at the jet's
## velocity there, pointing along the nose, and each pod gets lighter by a
## rocket's share of its load. Replayed from its inputs the flight ends
## identical to the bit, and rewound with rockets in the air it re-simulates
## exactly. Control: pods that fire every tick the button is held are caught.
func test_rocket_pods_ripple() -> Dictionary:
	var pod: Dictionary = DataFiles.load_json(STORES_FILE)["rocket_pod"]
	var wanted: Array = []
	for k in int(pod.rockets):
		wanted.append([k * roundi(float(pod.ripple_s) * 120.0), 2])
	var held_flats: Array = _ripple_flats(false)
	var held: Dictionary = _ripple(held_flats)
	var tapped: Dictionary = _ripple(_ripple_flats(true))
	var world: RefCounted = _pod_jet()
	var full_mass: float = world.jets[0].mass
	var lighter: float = 2.0 * (float(pod.mass_kg) - float(pod.empty_mass_kg))
	var mass_right: bool = absf(held.mass - (full_mass - lighter)) < 0.01
	var replay: Dictionary = _ripple(held_flats)
	var same: bool = replay.end == held.end
	var rewound: RefCounted = _pod_jet()
	rewound.restore(held.middle)
	for i in range(RIPPLE_MIDDLE, RIPPLE_TICKS):
		rewound.step_flat(held_flats[i])
	var rewind_same: bool = rewound.snapshot() == held.end
	var fast: Dictionary = _ripple(held_flats, 0)
	var caught: bool = fast.shots != wanted
	return {
		"name": "Rocket pods ripple",
		"passed": held.shots == wanted and tapped.shots == wanted and held.placed and tapped.placed and mass_right
				and same and rewind_same and held.falling_at_middle > 0 and caught,
		"detail": "a light fighter with a rocket pod under each wing: holding the button fired pairs on ticks %s and tapping it on ticks %s (wanted a pair every %d ticks until both pods' %d were gone: %s), %s; the jet got %.0f kg lighter (wanted %.0f); replayed from its inputs it ended %s, and rewound at 0.5 s with %d rockets in the air it re-simulated %s; control: pods that fire every tick the button is held fired on ticks %s, %s" % [
			str(held.shots.map(func(x: Array) -> int: return x[0])), str(tapped.shots.map(func(x: Array) -> int: return x[0])),
			roundi(float(pod.ripple_s) * 120.0), int(pod.rockets), "right" if held.shots == wanted and tapped.shots == wanted else "WRONG",
			"each from its pod at the jet's velocity there, pointing along the nose" if held.placed and tapped.placed else "NOT from the pods as they should",
			full_mass - held.mass, lighter, "identical to the bit" if same else "DIFFERENT", held.falling_at_middle,
			"exactly" if rewind_same else "DIFFERENTLY", str(fast.shots.map(func(x: Array) -> int: return x[0])),
			"and was caught" if caught else "and was NOT caught"],
	}
