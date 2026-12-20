## Stage 10, the rocket parts: rockets fly from their pods along the line the
## jet's nose pointed, pushed by their motors and then coasting under gravity
## and drag through the air, until they strike the ground or a truck; they
## replay and rewind exactly; and their blast is thrown forward along their
## path, at trucks and jets alike. Every shot is checked against a slow check
## of the same flight worked out here.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const DataFiles = preload("res://sim/data_files.gd")
const FlightPushedRocket = preload("res://tests/controls/flight_pushed_rocket.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const Jet = preload("res://sim/bodies/jet.gd")
const HitboxCheck = preload("res://tests/hitbox_check.gd")
const PodDroppingJet = preload("res://tests/controls/pod_dropping_jet.gd")
const PairedSpreadWorld = preload("res://tests/controls/paired_spread_world.gd")

const STAGE: String = "Stage 10: Collision, fuses and damage"
const TESTS: Array[String] = [
	"test_rockets_fly_true",
	"test_rocket_pods_ripple",
	"test_rockets_throw_their_blast_forward",
	"test_rocket_blasts_reach_jets_thrown_forward",
	"test_release_button_skips_rocket_pods",
	"test_rockets_spread",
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
const BLASTS_FILE: String = "res://data/stores/blasts.json"
const TRUCKS_FILE: String = "res://data/ground/trucks.json"
## Shots onto a ring of trucks, and each truck's nominal gap (m) from where
## the rocket lands to its box.
const BLAST_SHOTS: int = 40
const BLAST_CONTROLS: int = 10
const RING: Array[float] = [0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5, 9.0, 11.0]
## How closely each truck's damage must match its distance's: within what
## AGREE_GAP_M of distance makes, since the sim keeps positions in 32-bit
## numbers, good to about a millimetre 10 km out. And how closely the way of
## flight each burst reports must match the slow check's (degrees).
const AGREE_GAP_M: float = 0.002
const WAY_AGREE_DEG: float = 0.5
## Rocket bursts by passing jets.
const JET_BURSTS: int = 40
## Ripples for the spread test, and how many of their rockets are flown to
## the ground against rockets with no spread.
const SPREAD_RIPPLES: int = 40
const SPREAD_LANDINGS: int = 60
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
static func _shot(index: int, world_script: GDScript = SimWorld, tune: Callable = Callable(), rewind_at: int = 0,
		park: Callable = Callable()) -> Dictionary:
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
	if park.is_valid():
		var rocket: Dictionary = DataFiles.load_json(ROCKETS_FILE)["rocket"]
		park.call(world, _slow_flight(rocket, start, velocity, axis, wind))
	world.fire_rocket(type_index, -1, start, velocity, axis)
	var out: Dictionary = {"at": start, "velocity": velocity, "axis": axis, "wind": wind, "end": {}, "world": world}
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
	out.world = world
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
## seconds after it was fired} and how fast it's going there {"velocity"},
## or {}.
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
			return {"x": lerpf(s[0], next[0], f), "z": lerpf(s[2], next[2], f), "t": (n + f) * h,
				"velocity": Vector3(lerpf(s[3], next[3], f), lerpf(s[4], next[4], f), lerpf(s[5], next[5], f))}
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
				# Its line and its velocity turned off the nose alike, by its
				# own spread: no more than 5 standard deviations.
				var nose: Vector3 = jet.orientation * Vector3.FORWARD
				var turn := Quaternion(nose, r.axis)
				out.placed = out.placed and r.position.distance_to(jet.position + arm) < 0.0001 \
						and r.velocity.distance_to(turn * pod_velocity) < 0.001 \
						and r.axis.angle_to(nose) <= 5.0 * r.type.dispersion + 0.00001
	out["mass"] = jet.mass
	out["end"] = world.snapshot()
	return out


## Rocket pods ripple (not in the gate): with a rocket pod under each wing,
## holding the rocket button fires a pair at once and another every 0.1 s
## (the pods' ripple time) until both pods' 7 are gone, then nothing more;
## tapping it fires no faster. Each rocket leaves from its pod at the jet's
## velocity there and pointing along the nose, both turned alike by the
## rocket's own spread (Rockets spread below), and the jet gets lighter by just
## the mass of the rockets that left it. Replayed from its inputs the flight ends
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
	var rocket: Dictionary = DataFiles.load_json(ROCKETS_FILE)[pod.rocket]
	var lighter: float = 2.0 * int(pod.rockets) * float(rocket.mass_kg)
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
		"detail": "a light fighter with a rocket pod under each wing: holding the button fired pairs on ticks %s and tapping it on ticks %s (wanted a pair every %d ticks until both pods' %d were gone: %s), %s; the jet got %.0f kg lighter (wanted %.0f, the mass of the rockets that left it); replayed from its inputs it ended %s, and rewound at 0.5 s with %d rockets in the air it re-simulated %s; control: pods that fire every tick the button is held fired on ticks %s, %s" % [
			str(held.shots.map(func(x: Array) -> int: return x[0])), str(tapped.shots.map(func(x: Array) -> int: return x[0])),
			roundi(float(pod.ripple_s) * 120.0), int(pod.rockets), "right" if held.shots == wanted and tapped.shots == wanted else "WRONG",
			"each from its pod at the jet's velocity there and pointing along the nose, both turned alike by its own spread" if held.placed and tapped.placed else "NOT from the pods as they should",
			full_mass - held.mass, lighter, "identical to the bit" if same else "DIFFERENT", held.falling_at_middle,
			"exactly" if rewind_same else "DIFFERENTLY", str(fast.shots.map(func(x: Array) -> int: return x[0])),
			"and was caught" if caught else "and was NOT caught"],
	}



## Parks trucks where the slow check lands the rocket: one at each of the RING
## gaps, on bearings spread all round, each at any heading, and on every
## other shot one more right over the landing point. Each is noted in
## `parked` as [base, heading], in the order parked.
static func _ring_park(index: int, half: Vector3, parked: Array) -> Callable:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, "ring", index])
	return func(world: RefCounted, slow: Dictionary) -> void:
		var landing := Vector3(slow.x, 0.0, slow.z)
		var first_bearing: float = rng.randf_range(-PI, PI)
		for n in RING.size():
			var bearing: float = first_bearing + TAU * n / RING.size()
			var toward := Vector3(sin(bearing), 0.0, -cos(bearing))
			var heading: float = rng.randf_range(-PI, PI)
			var right := Vector3(cos(heading), 0.0, sin(heading))
			var forward := Vector3(sin(heading), 0.0, -cos(heading))
			var reach: float = half.x * absf(right.dot(toward)) + half.z * absf(forward.dot(toward))
			var base: Vector3 = landing + toward * (RING[n] + reach)
			world.add_truck("truck", base.x, base.z, heading)
			parked.append([Vector3(base.x, 0.0, base.z), heading])
		if index % 2 == 0:
			var heading: float = rng.randf_range(-PI, PI)
			var right := Vector3(cos(heading), 0.0, sin(heading))
			var forward := Vector3(sin(heading), 0.0, -cos(heading))
			var base: Vector3 = landing - right * (rng.randf_range(-0.8, 0.8) * half.x) - forward * (rng.randf_range(-0.8, 0.8) * half.z)
			world.add_truck("truck", base.x, base.z, heading)
			parked.append([Vector3(base.x, 0.0, base.z), heading])


## The point of a parked truck's box nearest a point, worked out here from
## how it was parked.
static func _box_nearest(base: Vector3, heading: float, half: Vector3, point: Vector3) -> Vector3:
	var right := Vector3(cos(heading), 0.0, sin(heading))
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var centre: Vector3 = base + Vector3(0.0, half.y, 0.0)
	var d: Vector3 = point - centre
	var across: float = clampf(d.dot(right), -half.x, half.x)
	var up: float = clampf(d.y, -half.y, half.y)
	var along: float = clampf(d.dot(forward), -half.z, half.z)
	return centre + right * across + Vector3.UP * up + forward * along


## The damage at a blast distance, from the blast's data.
static func _falloff(blast: Dictionary, distance: float) -> float:
	var full_within: float = float(blast.full_within_m)
	var edge: float = float(blast.edge_m)
	if distance <= full_within:
		return float(blast.full)
	if distance >= edge:
		return 0.0
	return float(blast.full) * (edge - distance) / (edge - full_within)


## How far a target counts, by the rocket blast's rule worked out here: its
## gap from the burst, counted 1 / back_share times as far the more squarely
## it lies back behind the way the rocket was flying.
static func _thrown(toward: Vector3, way: Vector3, back_share: float) -> float:
	var gap: float = toward.length()
	if gap <= 0.0:
		return 0.0
	var back: float = toward.dot(way) / (gap * way.length())
	if back >= 0.0:
		return gap
	return gap * sqrt(1.0 - back * back + (back / back_share) * (back / back_share))


## Whether a truck's damage is what the rocket blast's rule gives it, worked
## out here: the direct hit if the rocket struck it, else the damage of its
## distance (counted by _thrown), to within what AGREE_GAP_M makes.
static func _blast_right(got: float, struck: bool, toward: Vector3, way: Vector3, blast: Dictionary,
		back_share: float) -> bool:
	if struck:
		return got == float(blast.direct_hit)
	var stretch: float = _thrown(toward, way, back_share) / toward.length() if toward.length() > 0.0 else 1.0
	return _damage_right(got, toward.length(), stretch, blast)


## Whether `got` is the damage of a distance stretched by `stretch`, to within
## what AGREE_GAP_M of distance makes.
static func _damage_right(got: float, distance: float, stretch: float, blast: Dictionary) -> bool:
	return got >= _falloff(blast, (distance + AGREE_GAP_M) * stretch) - 1e-9 \
			and got <= _falloff(blast, maxf(distance - AGREE_GAP_M, 0.0) * stretch) + 1e-9


## Rockets throw their blast forward (not in the gate): in 40 shots onto a ring
## of trucks parked 0.5 to 11 m from where the rocket lands, every truck takes
## the direct hit if the rocket strikes it, and otherwise the damage of its
## distance from the burst, where a distance back behind the way the rocket
## was flying counts twice as far (back_share 0.5): so the blast reaches 8 m
## ahead and to the sides, and 4 m straight back along its path. Each truck is
## wrecked exactly when that's its whole structure. The way of flight each
## burst reports is the slow check's, within 0.5°. Control: a blast thrown
## evenly all round is caught.
func test_rockets_throw_their_blast_forward() -> Dictionary:
	var blast: Dictionary = DataFiles.load_json(BLASTS_FILE)["rocket"]
	var rocket: Dictionary = DataFiles.load_json(ROCKETS_FILE)["rocket"]
	var truck_data: Dictionary = DataFiles.load_json(TRUCKS_FILE)["truck"]
	var size: Array = truck_data["size_m"]
	var half := Vector3(float(size[0]), float(size[1]), float(size[2])) * 0.5
	var strength: float = float(truck_data["structure"])
	var back_share: float = float(blast.get("back_share", 1.0))
	var counts: Dictionary = {"trucks": 0, "wrong": 0, "direct": 0, "full": 0, "falling": 0, "none": 0, "wrecked": 0}
	var way_wrong: int = 0
	var spared: int = 0
	var reach_ahead: float = 0.0
	var reach_behind: float = 0.0
	for i in BLAST_SHOTS:
		var parked: Array = []
		var shot: Dictionary = _shot(i, SimWorld, Callable(), 0, _ring_park(i, half, parked))
		if shot.end.is_empty():
			counts.wrong += parked.size()
			continue
		var end: Dictionary = shot.end
		var slow: Dictionary = _slow_flight(rocket, shot.at, shot.velocity, shot.axis, shot.wind)
		if rad_to_deg(end.way.angle_to(slow.velocity)) > WAY_AGREE_DEG:
			way_wrong += 1
		for k in parked.size():
			var toward: Vector3 = _box_nearest(parked[k][0], parked[k][1], half, end.at) - end.at
			var got: float = end.damage.trucks.get(k, 0.0)
			counts.trucks += 1
			if not _blast_right(got, k == end.truck, toward, end.way, blast, back_share) \
					or shot.world.trucks[k].wrecked != (got >= strength):
				counts.wrong += 1
			if got >= strength:
				counts.wrecked += 1
			if k == end.truck:
				counts.direct += 1
				continue
			var d: float = _thrown(toward, end.way, back_share)
			counts["full" if d <= float(blast.full_within_m) else ("falling" if d < float(blast.edge_m) else "none")] += 1
			if _falloff(blast, d) < _falloff(blast, toward.length()):
				spared += 1
			# In front of the burst (under 90° off the way the rocket flew), or well behind it (over 120° off).
			var off: float = rad_to_deg(toward.angle_to(end.way))
			if got > 0.0 and off < 90.0:
				reach_ahead = maxf(reach_ahead, toward.length())
			if got > 0.0 and off > 120.0:
				reach_behind = maxf(reach_behind, toward.length())
	var control_caught: int = 0
	for i in BLAST_CONTROLS:
		var parked: Array = []
		var shot: Dictionary = _shot(i, SimWorld, func(t: RefCounted) -> void: t.back_share = 1.0, 0, _ring_park(i, half, parked))
		if shot.end.is_empty():
			continue
		for k in parked.size():
			var toward: Vector3 = _box_nearest(parked[k][0], parked[k][1], half, shot.end.at) - shot.end.at
			if not _blast_right(shot.end.damage.trucks.get(k, 0.0), k == shot.end.truck, toward, shot.end.way, blast, back_share):
				control_caught += 1
				break
	var caught: bool = control_caught > 0
	return {
		"name": "Rockets throw their blast forward",
		"passed": counts.wrong == 0 and way_wrong == 0 and counts.direct > 0 and counts.full > 0 and counts.falling > 0
				and counts.none > 0 and counts.wrecked > 0 and spared > 0 and reach_behind < reach_ahead and caught,
		"detail": "in %d rocket shots onto a ring of trucks parked 0.5 to 11 m from where each lands, %d trucks each took the damage of their distance from the burst, a distance back behind the way the rocket was flying counting up to %.0f times as far (%d wrong, to %.0f mm): %d took the direct hit (%.0f), %d the full blast (%.0f), %d a share falling off to nothing, %d nothing; %d wrecked, each exactly when the damage was its whole structure (%.0f); %d took less than they would have to the side or ahead; the blast hurt trucks up to %.1f m away in front of the burst (under 90° off the way the rocket flew) but only %.1f m well behind it (over 120° off); the way of flight every burst reported matched the slow check's within %.1f° (%d didn't); control: a blast thrown evenly all round was caught in %d of %d shots (%s)" % [
			BLAST_SHOTS, counts.trucks, 1.0 / back_share, counts.wrong, AGREE_GAP_M * 1000.0, counts.direct,
			float(blast.direct_hit), counts.full, float(blast.full), counts.falling, counts.none, counts.wrecked, strength,
			spared, reach_ahead, reach_behind, WAY_AGREE_DEG, way_wrong, control_caught, BLAST_CONTROLS,
			"caught" if caught else "NOT caught"],
	}



## A rocket bursting on flat ground by a passing jet: the rocket fired (by no
## jet) a third of a metre up, diving 10 to 40° at 300 m/s on any heading, so
## it bursts on its first tick; and the jet (a light fighter or heavy
## interceptor at 150 to 250 m/s on any heading) passing 2.5 to 7 m above the
## ground, up to 7 m out from the burst on any bearing round it. `tune`
## changes the rocket type. Returns how the rocket ended and where the jet
## was at the start and end of the tick it burst in.
static func _burst_by(index: int, tune: Callable = Callable()) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, "jet", index])
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(0.0)
	var airframe: String = "light_fighter" if rng.randf() < 0.5 else "heavy_interceptor"
	var rocket_heading: float = rng.randf_range(-PI, PI)
	var dive: float = rng.randf_range(deg_to_rad(10.0), deg_to_rad(40.0))
	var way: Vector3 = Vector3(sin(rocket_heading), 0.0, -cos(rocket_heading)) * cos(dive) + Vector3.DOWN * sin(dive)
	var bearing: float = rng.randf_range(-PI, PI)
	var out_m: float = rng.randf_range(0.0, 7.0)
	var height: float = rng.randf_range(2.5, 7.0)
	var heading: float = rng.randf_range(-PI, PI)
	var speed: float = rng.randf_range(150.0, 250.0)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var jet: RefCounted = JetFactory.create(airframe)
	var spot: Vector3 = Vector3(sin(bearing), 0.0, -cos(bearing)) * out_m + Vector3(0.0, height, 0.0)
	jet.place(spot, forward * speed, Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, 0.05))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	var type_index: int = world.rocket_type_index("rocket")
	if tune.is_valid():
		tune.call(world.rocket_types[type_index])
	world.fire_rocket(type_index, -1, Vector3(0.0, 1.0 / 3.0, 0.0), way * 300.0, way)
	var input := SimInput.new()
	input.throttle = 1.0
	var out: Dictionary = {"end": {}, "jet": jet}
	for i in 4:
		var from: Vector3 = jet.position
		var from_turn: Quaternion = jet.orientation
		world.step([input])
		if not world.rocket_ends.is_empty():
			out.end = world.rocket_ends[0]
			out["from"] = from
			out["from_turn"] = from_turn
			out["to"] = jet.position
			out["to_turn"] = jet.orientation
			break
	return out


## Rocket blasts reach jets thrown forward too (not in the gate): in 40 rocket
## bursts by jets passing 2.5 to 7 m up, up to 7 m out on any side, each part
## of the jet takes the damage of its distance from the burst (worked out here
## from the hitboxes), counted as far as the jet lies back behind the way the
## rocket was flying makes it (back_share 0.5). Control: a blast thrown evenly
## all round is caught.
func test_rocket_blasts_reach_jets_thrown_forward() -> Dictionary:
	var blast: Dictionary = DataFiles.load_json(BLASTS_FILE)["rocket"]
	var back_share: float = float(blast.get("back_share", 1.0))
	var parts: int = 0
	var wrong: int = 0
	var kinds: Dictionary = {"full": 0, "falling": 0, "none": 0}
	var spared: int = 0
	var reach_ahead: float = 0.0
	var reach_behind: float = 0.0
	var control_caught: int = 0
	for i in JET_BURSTS:
		for control in [false, true]:
			var tune: Callable = (func(t: RefCounted) -> void: t.back_share = 1.0) if control else Callable()
			var burst: Dictionary = _burst_by(i, tune)
			if burst.end.is_empty():
				wrong += 1
				continue
			var end: Dictionary = burst.end
			var jet: RefCounted = burst.jet
			var place: Vector3 = burst.from.lerp(burst.to, end.share)
			var turn: Quaternion = (burst.from_turn as Quaternion).slerp(burst.to_turn, end.share)
			var d: PackedFloat64Array = HitboxCheck.part_distances_from(jet, end.at - place, turn)
			var toward: Vector3 = place - end.at
			var stretch: float = _thrown(toward, end.way, back_share) / toward.length()
			var nothing := PackedFloat64Array()
			nothing.resize(d.size())
			var handed: PackedFloat64Array = end.damage.jets.get(0, nothing)
			var case_wrong: bool = handed.size() != d.size()
			var farthest_hurt: float = 0.0
			for part in mini(d.size(), handed.size()):
				if not _damage_right(handed[part], d[part], stretch, blast):
					case_wrong = true
				if control:
					continue
				parts += 1
				var expected: float = _falloff(blast, d[part] * stretch)
				kinds["full" if expected >= float(blast.full) else ("falling" if expected > 0.0 else "none")] += 1
				if expected < _falloff(blast, d[part]):
					spared += 1
				if handed[part] > 0.0:
					farthest_hurt = maxf(farthest_hurt, d[part])
			if control:
				if case_wrong:
					control_caught += 1
				continue
			if case_wrong:
				wrong += 1
			# In front of the burst (under 90° off the way the rocket flew), or well behind it (over 120° off).
			var off: float = rad_to_deg(toward.angle_to(end.way))
			if off < 90.0:
				reach_ahead = maxf(reach_ahead, farthest_hurt)
			if off > 120.0:
				reach_behind = maxf(reach_behind, farthest_hurt)
	var caught: bool = control_caught > 0
	return {
		"name": "Rocket blasts reach jets thrown forward too",
		"passed": wrong == 0 and kinds.full > 0 and kinds.falling > 0 and kinds.none > 0 and spared > 0 and caught,
		"detail": "in %d rocket bursts by jets passing 2.5 to 7 m up and up to 7 m out on any side (light fighter and heavy interceptor, 150 to 250 m/s), %d jet parts each took the damage of their distance from the burst, counted up to %.0f times as far the more squarely the jet lay back behind the way the rocket was flying (%d bursts wrong, to %.0f mm): the full blast (%.0f) on %d parts, a share on %d, nothing on %d; %d took less than they would have ahead; the farthest part hurt was %.1f m from the burst on a jet in front of it (under 90° off the way the rocket flew), %.1f m on a jet well behind it (over 120° off); control: a blast thrown evenly all round was caught in %d of %d bursts (%s)" % [
			JET_BURSTS, parts, 1.0 / back_share, wrong, AGREE_GAP_M * 1000.0, float(blast.full), kinds.full, kinds.falling,
			kinds.none, spared, reach_ahead, reach_behind, control_caught, JET_BURSTS, "caught" if caught else "NOT caught"],
	}


## A light fighter with a rocket pod under each wing and a heavy bomb on the
## centreline (built from `script`, the jet's own or a control's), flying
## level at 1,500 m. Presses the release button on tick 2 and again on tick
## 20, and holds nothing else. Returns what was let go, in order, as [tick,
## pylon, store], and the rockets left in each pod at the end.
static func _release_with_pods(script: GDScript) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(0.0)
	var jet: RefCounted = script.new()
	jet.configure(JetFactory.airframe_data("light_fighter"), DataFiles.load_json(JetFactory.STORES_FILE))
	jet.load_store(0, "rocket_pod")
	jet.load_store(1, "rocket_pod")
	jet.load_store(2, "heavy_bomb")
	jet.place(Vector3(0.0, 1500.0, 0.0), Vector3(0.0, 0.0, -222.0), Quaternion(Vector3.RIGHT, 0.04))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	var input := SimInput.new()
	input.throttle = 1.0
	var out: Dictionary = {"let_go": [], "left": []}
	for tick in 40:
		input.buttons = Jet.BUTTON_RELEASE_STORE if tick == 2 or tick == 20 else 0
		var loaded: Array = []
		for pylon in jet.loads.size():
			loaded.append(jet.store_on(pylon))
		world.step([input])
		for pylon in jet.loads.size():
			if loaded[pylon] != "" and jet.store_on(pylon) == "":
				out.let_go.append([tick, pylon, loaded[pylon]])
	out.left = Array(jet.pod_rockets)
	return out


## The release button skips rocket pods (not in the gate): with a rocket pod
## under each wing and a heavy bomb on the centreline, the first press lets go
## of the bomb and the second of nothing, as only pods are left; both pods keep
## all 7 rockets, for the rocket button. Control: a release button that lets go
## of the next store whatever it is drops a full pod first, and is caught.
func test_release_button_skips_rocket_pods() -> Dictionary:
	var pod: Dictionary = DataFiles.load_json(STORES_FILE)["rocket_pod"]
	var full: int = int(pod.rockets)
	var ours: Dictionary = _release_with_pods(Jet)
	var wanted: Array = [[2, 2, "heavy_bomb"]]
	var right: bool = ours.let_go == wanted and ours.left[0] == full and ours.left[1] == full
	var control: Dictionary = _release_with_pods(PodDroppingJet)
	var caught: bool = control.let_go != wanted
	return {
		"name": "The release button skips rocket pods",
		"passed": right and caught,
		"detail": "a light fighter with a rocket pod under each wing and a heavy bomb on the centreline pressed the release button twice: it let go of %s (wanted only the centreline bomb, on the first press: %s), and its pods kept %s rockets (wanted %d each); control: a release button that lets go of whatever is next let go of %s, and was %s" % [
			str(ours.let_go), "right" if ours.let_go == wanted else "WRONG", str(ours.left.slice(0, 2)), full,
			str(control.let_go), "caught" if caught else "NOT caught"],
	}


## Ripples for the spread test, each from its own seed: a light fighter with a
## rocket pod under each wing at 1,500 m, 400 to 1,000 km/h, level or diving
## up to 40°, rolled up to 60° either way, holding the rocket button until
## both pods are empty, its rockets numbered from a block of their own.
## Returns each rocket as it left: how far its line was
## turned off the nose, right and up in the jet's axes (radians), whether its
## velocity was turned alike, its pair (both rockets of a tick), and where it
## landed against where a rocket with no spread fired at the same moment
## would have.
static func _spread_ripple(index: int, world_script: GDScript = SimWorld, tune: Callable = Callable()) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, "spread", index])
	var speed: float = rng.randf_range(400.0, 1000.0) * KMH
	var dive: float = rng.randf_range(0.0, deg_to_rad(40.0))
	var heading: float = rng.randf_range(-PI, PI)
	var bank: float = rng.randf_range(-deg_to_rad(60.0), deg_to_rad(60.0))
	var world: RefCounted = world_script.new()
	world.terrain.make_flat(0.0)
	var jet: RefCounted = JetFactory.create("light_fighter")
	jet.load_store(0, "rocket_pod")
	jet.load_store(1, "rocket_pod")
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var turn: Quaternion = Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, -dive) * Quaternion(Vector3.BACK, -bank)
	jet.place(Vector3(0.0, 1500.0, 0.0), (turn * Vector3.FORWARD) * speed, turn)
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	var type_index: int = world.rocket_type_index("rocket")
	if tune.is_valid():
		tune.call(world.rocket_types[type_index])
	# A rocket's spread comes from its number, so each ripple's rockets are
	# numbered from a block of their own, as later ripples in a match are.
	world.next_rocket_id = index * 1009
	var input := SimInput.new()
	input.throttle = 1.0
	input.buttons = Jet.BUTTON_FIRE_ROCKETS
	var out: Array = []
	for i in RIPPLE_TICKS:
		var before: int = world.next_rocket_id
		world.step([input])
		var fired: Array = world.rockets.slice(world.rockets.size() - (world.next_rocket_id - before))
		for r in fired:
			var nose: Vector3 = jet.orientation * Vector3.FORWARD
			var local: Vector3 = jet.orientation.inverse() * r.axis
			var off := Vector2(atan2(local.x, -local.z), atan2(local.y, -local.z))
			var arm: Vector3 = jet.orientation * (jet.pylons[0 if r.position.distance_to(jet.world_point(jet.pylons[0].position)) < 0.5 else 1].position - jet.center_of_mass)
			var pod_velocity: Vector3 = jet.velocity + (jet.orientation * jet.angular_velocity).cross(arm)
			var alike: bool = r.velocity.distance_to(Quaternion(nose, r.axis) * pod_velocity) < 0.001
			out.append({"off": off, "alike": alike, "ripple": index, "tick": i, "id": r.id, "at": r.position,
				"velocity": r.velocity, "axis": r.axis, "pod_velocity": pod_velocity, "nose": nose})
	return out


## Where a rocket lands, flown alone from its first state in calm air over flat
## ground: the sim's own flight, which Rockets fly true checks.
static func _landing(at: Vector3, velocity: Vector3, axis: Vector3) -> Vector3:
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(0.0)
	world.fire_rocket(world.rocket_type_index("rocket"), -1, at, velocity, axis)
	for k in 120 * 60:
		world.step([])
		if not world.rocket_ends.is_empty():
			return world.rocket_ends[0].at
	return Vector3.INF


## How a sample of rockets spread as they left their pods, against the rule:
## right and up each a spread of `sigma` (one standard deviation, within
## 10%), centred on the nose (within 3 standard errors), spread evenly all
## round (each quarter round the nose within 4 standard deviations of its
## share), half within 1.1774 standard deviations of the nose (within 10%),
## none past 5, both rockets of a pair turned independently, and each one's
## velocity turned with its line.
static func _judge_spread(shots: Array, sigma: float) -> Dictionary:
	var n: int = shots.size()
	var out: Dictionary = {"passed": false, "count": n, "sd": Vector2.ZERO, "mean": Vector2.ZERO,
		"mean_limit": 3.0 * sigma / sqrt(maxf(n, 1)), "quarters": [0, 0, 0, 0], "median": 0.0, "farthest": 0.0,
		"pairs_alike": 0, "pairs": 0, "not_alike": 0}
	if n == 0 or sigma <= 0.0:
		return out
	var sum := Vector2.ZERO
	for shot in shots:
		sum += shot.off
	out.mean = sum / n
	var square := Vector2.ZERO
	var radii: Array = []
	var by_tick: Dictionary = {}
	for shot in shots:
		var d: Vector2 = shot.off - out.mean
		square += d * d
		radii.append(shot.off.length())
		out.farthest = maxf(out.farthest, shot.off.length())
		out.quarters[posmod(floori(atan2(shot.off.y, shot.off.x) / (PI / 2.0)), 4)] += 1
		if not shot.alike:
			out.not_alike += 1
		var key: String = "%d:%d" % [shot.ripple, shot.tick]
		if not by_tick.has(key):
			by_tick[key] = []
		by_tick[key].append(shot.off)
	out.sd = Vector2(sqrt(square.x / n), sqrt(square.y / n))
	radii.sort()
	out.median = radii[n / 2]
	for key in by_tick:
		var pair: Array = by_tick[key]
		if pair.size() == 2:
			out.pairs += 1
			if (pair[0] as Vector2).distance_to(pair[1]) < 1e-7:
				out.pairs_alike += 1
	var share_sd: float = sqrt(n * 0.25 * 0.75)
	var even: bool = true
	for q in out.quarters:
		even = even and absf(q - 0.25 * n) <= 4.0 * share_sd
	out.passed = absf(out.sd.x - sigma) <= 0.1 * sigma and absf(out.sd.y - sigma) <= 0.1 * sigma \
			and absf(out.mean.x) <= out.mean_limit and absf(out.mean.y) <= out.mean_limit and even \
			and absf(out.median - 1.1774 * sigma) <= 0.1 * 1.1774 * sigma and out.farthest <= 5.0 * sigma \
			and out.pairs_alike == 0 and out.not_alike == 0
	return out


## Where rockets landed against where the same rockets with no spread would
## have, seen from where they were fired: the angle between the two landings
## for a sample of SPREAD_LANDINGS, and how far apart they were.
static func _landing_spread(shots: Array) -> Dictionary:
	var angles: Array = []
	var gaps: Array = []
	var ranges: Array = []
	var step: int = maxi(1, shots.size() / SPREAD_LANDINGS)
	for k in range(0, shots.size(), step):
		var shot: Dictionary = shots[k]
		var landed: Vector3 = _landing(shot.at, shot.velocity, shot.axis)
		var true_landing: Vector3 = _landing(shot.at, shot.pod_velocity, shot.nose)
		if landed == Vector3.INF or true_landing == Vector3.INF:
			continue
		angles.append((landed - shot.at).angle_to(true_landing - shot.at))
		gaps.append(landed.distance_to(true_landing))
		ranges.append(shot.at.distance_to(true_landing))
	angles.sort()
	gaps.sort()
	ranges.sort()
	if angles.is_empty():
		return {"median_angle": 0.0, "text": "none landed"}
	return {"median_angle": angles[angles.size() / 2],
		"text": "seen from where they were fired, half of %d flown to the ground %.1f to %.1f km away landed within %.1f mrad of where the same rockets with no spread would have (%.0f m at 1.5 km)" % [
			angles.size(), ranges[0] / 1000.0, ranges[ranges.size() - 1] / 1000.0, angles[angles.size() / 2] * 1000.0,
			angles[angles.size() / 2] * 1500.0]}


## Rockets spread (not in the gate): no two rockets leave quite alike, so a
## ripple spreads over an area. In 40 ripples (light fighter, 400 to 1,000
## km/h, level or diving, banked), 560 rockets left their pods turned off the
## nose at random as _judge_spread says: right and up each a spread of the
## data's dispersion, centred on the nose, evenly all round, half within 1.18
## of it, none past 5, both rockets of a pair independently, and each one's
## velocity turned with its line. Where a sample of them land is reported
## against the same rockets with no spread. Controls: rockets with no spread,
## and pairs that share one turn, are both caught.
func test_rockets_spread() -> Dictionary:
	var rocket: Dictionary = DataFiles.load_json(ROCKETS_FILE)["rocket"]
	var sigma: float = float(rocket.get("dispersion_mrad", 0.0)) * 0.001
	var shots: Array = []
	for i in SPREAD_RIPPLES:
		shots.append_array(_spread_ripple(i))
	var judged: Dictionary = _judge_spread(shots, sigma)
	var landing: Dictionary = _landing_spread(shots)
	var flat: Array = []
	for i in 4:
		flat.append_array(_spread_ripple(i, SimWorld, func(t: RefCounted) -> void: t.dispersion = 0.0))
	var none: Dictionary = _judge_spread(flat, sigma)
	var paired: Array = []
	for i in 4:
		paired.append_array(_spread_ripple(i, PairedSpreadWorld))
	var shared: Dictionary = _judge_spread(paired, sigma)
	var caught: bool = not none.passed and not shared.passed and shared.pairs_alike > 0
	return {
		"name": "Rockets spread",
		"passed": judged.passed and judged.count == SPREAD_RIPPLES * 14 and caught,
		"detail": "in %d ripples (a light fighter at 400 to 1,000 km/h, level or diving up to 40°, banked up to 60°), %d rockets left their pods turned off the nose at random: one standard deviation %.1f mrad right and %.1f mrad up (the data's %.1f; limit 10%%), centred %.2f mrad right and %.2f up (limit %.2f), %s in the four quarters round the nose, half within %.1f mrad (wanted %.1f), the farthest %.1f mrad (limit %.1f); both rockets of a pair turned alike %d times in %d pairs; each one's velocity turned with its line (%d didn't); %s; controls: rockets with no spread %s, and pairs sharing one turn %s (%s)" % [
			SPREAD_RIPPLES, judged.count, judged.sd.x * 1000.0, judged.sd.y * 1000.0, sigma * 1000.0,
			judged.mean.x * 1000.0, judged.mean.y * 1000.0, judged.mean_limit * 1000.0, str(judged.quarters),
			judged.median * 1000.0, 1.1774 * sigma * 1000.0, judged.farthest * 1000.0, 5.0 * sigma * 1000.0,
			judged.pairs_alike, judged.pairs, judged.not_alike, landing.text,
			"were caught" if not none.passed else "were NOT caught",
			"were caught (%d of %d pairs alike)" % [shared.pairs_alike, shared.pairs] if not shared.passed else "were NOT caught",
			"both caught" if caught else "NOT both caught"],
	}
