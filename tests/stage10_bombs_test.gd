## Stage 10, the bomb parts: bombs fall from their pylons as bodies of their
## own, under gravity and their drag through the air, carried by the wind,
## until they strike the ground; and bombs replay and rewind exactly. Every
## drop is checked against a slow check of the same fall worked out here.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimInput = preload("res://sim/sim_input.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Atmosphere = preload("res://sim/air/atmosphere.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const TestPilot = preload("res://tests/test_pilot.gd")
const WindlessBomb = preload("res://tests/controls/windless_bomb.gd")
const CentreDropWorld = preload("res://tests/controls/centre_drop_world.gd")
const TruckBlindWorld = preload("res://tests/controls/truck_blind_world.gd")

const STAGE: String = "Stage 10: Collision, fuses and damage"
const TESTS: Array[String] = [
	"test_bombs_fall_true",
	"test_bombs_strike_trucks",
	"test_bombs_replay_exactly",
]

const KMH: float = 1.0 / 3.6
const DT: float = 1.0 / 120.0
const SEED: int = 10030
const STORES_FILE: String = "res://data/stores/stores.json"
const TRUCKS_FILE: String = "res://data/ground/trucks.json"
## Drops onto a parked truck, and how closely each bomb must burst where the
## slow check has it enter the truck's box.
const STRIKES: int = 40
const STRIKE_M: float = 0.05
## SimInput.buttons: let go of the next store (jet.gd).
const RELEASE: int = 1
const DROPS: int = 100
const CONTROL_DROPS: int = 30
## The slow check's steps per tick.
const FINE: int = 2
## How closely a bomb must land where the slow check lands it, and when.
const AGREE_M: float = 0.1
const AGREE_S: float = 0.002
## How closely a bomb must leave from its pylon, at the jet's velocity there.
const LEAVE_M: float = 0.0001
const LEAVE_M_S: float = 0.001
## The replay flight: a minute, bombs let go at 20 s and 45 s, rewound at 30 s.
const FLIGHT_TICKS: int = 60 * 120
const MIDDLE: int = 30 * 120
const PRESSES: Array[int] = [20 * 120, 45 * 120]


# --- Drops -------------------------------------------------------------------

## One drop, set up from its own seed: a light fighter or a heavy interceptor
## carrying heavy bombs, level or diving up to 45° at 400 to 1,100 km/h, from
## 300 to 6,000 m over flat ground, in calm air or a steady wind of 5 to
## 30 m/s from any direction. It lets go of a bomb on its first tick, and the
## bomb is followed until it ends (unless `fall` is false). `world_script`
## is the world under test; `tune` changes its bomb type. Returns where the
## bomb left and how fast, where the pylon was and how fast it moved, the
## tick it started falling, the wind, and how the bomb ended ({} if it
## didn't).
static func _drop(index: int, world_script: GDScript = SimWorld, tune: Callable = Callable(), fall: bool = true,
		after_release: Callable = Callable()) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, index])
	var airframe: String = "light_fighter" if rng.randf() < 0.5 else "heavy_interceptor"
	var altitude: float = rng.randf_range(300.0, 6000.0)
	var speed: float = rng.randf_range(400.0, 1100.0) * KMH
	var dive: float = 0.0 if rng.randf() < 0.4 else rng.randf_range(0.0, deg_to_rad(45.0))
	var heading: float = rng.randf_range(-PI, PI)
	var wind := Vector3.ZERO
	if rng.randf() < 0.5:
		wind = Vector3(rng.randf_range(5.0, 30.0), 0.0, 0.0).rotated(Vector3.UP, rng.randf_range(-PI, PI))
	var world: RefCounted = world_script.new()
	world.terrain.make_flat(0.0)
	if wind != Vector3.ZERO:
		world.wind.configure([{"altitude": 0.0, "wind": [wind.x, wind.y, wind.z]}])
	var jet: RefCounted = JetFactory.create(airframe)
	jet.load_store(0, "heavy_bomb")
	jet.load_store(jet.pylons.size() - 1, "heavy_bomb")
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var way: Vector3 = forward * cos(dive) + Vector3.DOWN * sin(dive)
	jet.place(Vector3(0.0, altitude, 0.0), way * speed + wind,
			Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, deg_to_rad(3.0) - dive))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	if tune.is_valid():
		tune.call(world.bomb_types[world.bomb_type_index("heavy_bomb")])
	var input := SimInput.new()
	input.throttle = 1.0
	input.buttons = RELEASE
	world.step([input])
	var out: Dictionary = {"wind": wind, "dive": dive, "end": {}, "dropped": not world.bombs.is_empty()}
	if world.bombs.is_empty():
		return out
	var bomb: RefCounted = world.bombs[world.bombs.size() - 1]
	# Where the pylon is and how fast it moves: the jet's velocity plus its
	# spin about its centre of mass, in world axes.
	var arm: Vector3 = jet.orientation * (jet.pylons[0].position - jet.center_of_mass)
	out["pylon_at"] = jet.position + arm
	out["pylon_velocity"] = jet.velocity + (jet.orientation * jet.angular_velocity).cross(arm)
	out["leave_at"] = bomb.position
	out["leave_velocity"] = bomb.velocity
	out["start_tick"] = world.tick
	if not fall:
		return out
	if after_release.is_valid():
		after_release.call(world, bomb, wind)
	input.buttons = 0
	var ticks: int = 0
	while ticks < 120 * 120 and out.end.is_empty():
		world.step([input])
		ticks += 1
		for e in world.bomb_ends:
			if e.id == bomb.id:
				out.end = e
	return out


## How a drop came out against the slow check: {"left": it left from the
## pylon at the pylon's velocity, "landed": it ended on the ground, "off_m"
## and "off_s": how far from the slow check's landing it landed, and how
## long before or after it, "fall_s", "carried_m": how far it went over the
## ground}.
static func _judge(drop: Dictionary, store: Dictionary) -> Dictionary:
	var out: Dictionary = {"left": false, "landed": false, "off_m": INF, "off_s": INF, "fall_s": 0.0, "carried_m": 0.0}
	if not drop.dropped:
		return out
	out.left = (drop.leave_at - drop.pylon_at).length() <= LEAVE_M \
			and (drop.leave_velocity - drop.pylon_velocity).length() <= LEAVE_M_S
	if drop.end.is_empty():
		return out
	var end: Dictionary = drop.end
	out.landed = absf(end.at.y) <= 0.001
	var slow: Dictionary = _slow_fall(store, drop.leave_at, drop.leave_velocity, drop.wind, 0.0)
	if slow.is_empty():
		return out
	var fell: float = (end.tick + end.share - drop.start_tick) * DT
	out.off_m = Vector2(end.at.x - slow.x, end.at.z - slow.z).length()
	out.off_s = absf(fell - slow.t)
	out.fall_s = fell
	out.carried_m = Vector2(end.at.x - drop.leave_at.x, end.at.z - drop.leave_at.z).length()
	return out


# --- The slow check ----------------------------------------------------------

## The fall from a bomb's first state, by the classic Runge-Kutta rule at FINE
## steps a tick, in 64-bit numbers: gravity, and drag worked out here from the
## store's data (its drag factor read off its points by straight lines),
## against the air the steady wind moves. Returns where it reaches the ground
## {"x", "z"} and when {"t", seconds after it started falling}, or {}.
static func _slow_fall(store: Dictionary, at: Vector3, velocity: Vector3, wind: Vector3, ground: float) -> Dictionary:
	var s := PackedFloat64Array([at.x, at.y, at.z, velocity.x, velocity.y, velocity.z])
	var h: float = DT / FINE
	var t: float = 0.0
	while t < 120.0:
		var n: PackedFloat64Array = _rk4(s, store, wind, h)
		if n[1] <= ground:
			var f: float = (s[1] - ground) / (s[1] - n[1])
			return {"x": lerpf(s[0], n[0], f), "z": lerpf(s[2], n[2], f), "t": t + f * h}
		s = n
		t += h
	return {}


## Where the same slow fall first enters a truck's box: each step's straight
## piece is tested against the box in the truck's own axes, worked out here
## from its heading (radians from north, clockwise) and its base. Returns
## {"at", "t": seconds after it started falling, "roof": it came in through
## the roof}, or {} if the fall never reaches the box.
static func _slow_entry(store: Dictionary, at: Vector3, velocity: Vector3, wind: Vector3,
		base: Vector3, heading: float, half: Vector3) -> Dictionary:
	var right := Vector3(cos(heading), 0.0, sin(heading))
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var centre := PackedFloat64Array([base.x, base.y + half.y, base.z])
	var s := PackedFloat64Array([at.x, at.y, at.z, velocity.x, velocity.y, velocity.z])
	var h: float = DT / FINE
	var t: float = 0.0
	while t < 120.0 and s[1] > base.y - 1.0:
		var n: PackedFloat64Array = _rk4(s, store, wind, h)
		var a: PackedFloat64Array = _box_axes(s, centre, right, forward)
		var b: PackedFloat64Array = _box_axes(n, centre, right, forward)
		var entry: float = _slab(a, b, half)
		if entry >= 0.0:
			return {"at": Vector3(lerpf(s[0], n[0], entry), lerpf(s[1], n[1], entry), lerpf(s[2], n[2], entry)),
				"t": t + entry * h, "roof": absf(lerpf(a[1], b[1], entry) - half.y) < 0.001}
		s = n
		t += h
	return {}


## A state's point in a box's axes: across it, up, and along it.
static func _box_axes(s: PackedFloat64Array, centre: PackedFloat64Array, right: Vector3, forward: Vector3) -> PackedFloat64Array:
	var dx: float = s[0] - centre[0]
	var dy: float = s[1] - centre[1]
	var dz: float = s[2] - centre[2]
	return PackedFloat64Array([dx * right.x + dz * right.z, dy, -(dx * forward.x + dz * forward.z)])


## The first fraction of the straight piece from a to b inside the box of
## half sizes `half` (in its own axes), or -1.
static func _slab(a: PackedFloat64Array, b: PackedFloat64Array, half: Vector3) -> float:
	var lo: float = 0.0
	var hi: float = 1.0
	for axis in 3:
		var step: float = b[axis] - a[axis]
		if absf(step) < 1e-12:
			if absf(a[axis]) > half[axis]:
				return -1.0
			continue
		var s0: float = (-half[axis] - a[axis]) / step
		var s1: float = (half[axis] - a[axis]) / step
		lo = maxf(lo, minf(s0, s1))
		hi = minf(hi, maxf(s0, s1))
		if hi < lo:
			return -1.0
	return lo


## One classic Runge-Kutta step of h seconds.
static func _rk4(s: PackedFloat64Array, store: Dictionary, wind: Vector3, h: float) -> PackedFloat64Array:
	var k1: PackedFloat64Array = _rate(s, store, wind)
	var k2: PackedFloat64Array = _rate(_ahead(s, k1, 0.5 * h), store, wind)
	var k3: PackedFloat64Array = _rate(_ahead(s, k2, 0.5 * h), store, wind)
	var k4: PackedFloat64Array = _rate(_ahead(s, k3, h), store, wind)
	var n := PackedFloat64Array()
	n.resize(6)
	for i in 6:
		n[i] = s[i] + h / 6.0 * (k1[i] + 2.0 * k2[i] + 2.0 * k3[i] + k4[i])
	return n


static func _ahead(s: PackedFloat64Array, rate: PackedFloat64Array, h: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(6)
	for i in 6:
		out[i] = s[i] + rate[i] * h
	return out


## How the state [x, y, z, vx, vy, vz] changes, per second.
static func _rate(s: PackedFloat64Array, store: Dictionary, wind: Vector3) -> PackedFloat64Array:
	var ax: float = s[3] - wind.x
	var ay: float = s[4] - wind.y
	var az: float = s[5] - wind.z
	var speed: float = sqrt(ax * ax + ay * ay + az * az)
	var k: float = 0.0
	if speed > 0.0:
		var mach: float = speed / Atmosphere.speed_of_sound(s[1])
		k = 0.5 * Atmosphere.density(s[1]) * speed * float(store.drag_area_m2) \
				* _drag_factor(store.drag_mach, mach) / float(store.mass_kg)
	return PackedFloat64Array([s[3], s[4], s[5], -k * ax, -SimConstants.GRAVITY - k * ay, -k * az])


## The store's drag factor at a Mach number: straight lines between its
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


# --- Tests -------------------------------------------------------------------

## Bombs fall true (not in the gate; the base the Bombs test stands on): in
## 100 drops from both airframes, level and diving, fast and slow, high and
## low, in calm air and in wind, every bomb leaves from its pylon at the
## pylon's velocity (the jet's spin included), falls as a body of its own
## until it strikes the ground, and lands within 0.1 m and 0.002 s of where
## and when a slow check of the same fall says. Controls: a bomb blind to its
## drag, a bomb the wind doesn't carry, and bombs let go from the jet's centre
## at its own velocity are each caught.
func test_bombs_fall_true() -> Dictionary:
	var store: Dictionary = DataFiles.load_json(STORES_FILE)["heavy_bomb"]
	var all_good: bool = true
	var windy: int = 0
	var dives: int = 0
	var worst_m: float = 0.0
	var worst_s: float = 0.0
	var shortest: float = INF
	var longest: float = 0.0
	var farthest: float = 0.0
	var bad: int = 0
	for i in DROPS:
		var drop: Dictionary = _drop(i)
		var j: Dictionary = _judge(drop, store)
		var good: bool = j.left and j.landed and j.off_m <= AGREE_M and j.off_s <= AGREE_S
		if not good:
			bad += 1
		all_good = all_good and good
		if drop.wind != Vector3.ZERO:
			windy += 1
		if drop.dive > 0.0:
			dives += 1
		worst_m = maxf(worst_m, j.off_m)
		worst_s = maxf(worst_s, j.off_s)
		shortest = minf(shortest, j.fall_s)
		longest = maxf(longest, j.fall_s)
		farthest = maxf(farthest, j.carried_m)
	# Controls.
	var dragless_caught: int = 0
	var dragless_off: float = 0.0
	var windless_caught: int = 0
	var windless_tried: int = 0
	var windless_off: float = 0.0
	var centre_caught: int = 0
	for i in CONTROL_DROPS:
		var dragless: Dictionary = _judge(_drop(i, SimWorld, func(t: RefCounted) -> void: t.drag_area = 0.0), store)
		if dragless.off_m > AGREE_M or dragless.off_s > AGREE_S:
			dragless_caught += 1
		dragless_off = maxf(dragless_off, dragless.off_m)
		var windless_drop: Dictionary = _drop(i, SimWorld, func(t: RefCounted) -> void: t.body = WindlessBomb)
		if windless_drop.wind != Vector3.ZERO:
			windless_tried += 1
			var windless: Dictionary = _judge(windless_drop, store)
			if windless.off_m > AGREE_M or windless.off_s > AGREE_S:
				windless_caught += 1
			windless_off = maxf(windless_off, windless.off_m)
		if not _judge(_drop(i, CentreDropWorld, Callable(), false), store).left:
			centre_caught += 1
	var caught: bool = dragless_caught > 0 and windless_caught > 0 and centre_caught > 0
	return {
		"name": "Bombs fall true",
		"passed": all_good and windy >= 20 and dives >= 20 and caught,
		"detail": "in %d drops (light fighter and heavy interceptor, level or diving up to 45° (%d diving), 400 to 1,100 km/h, from 300 to 6,000 m over flat ground, %d in a steady wind of 5 to 30 m/s): %d bombs left from their pylon at the pylon's own velocity (the jet's spin included) and fell until they struck the ground, landing within %.3f m and %.4f s of a slow check of the same fall (gravity and the store's own drag through the moving air, by Runge-Kutta in 64-bit numbers; limits %.1f m and %.3f s); %d didn't; falls lasted %.1f to %.1f s and carried bombs up to %.2f km; controls: a bomb blind to its drag landed up to %.2f km off (caught in %d of %d drops), a bomb the wind doesn't carry landed up to %.0f m off (caught in %d of %d windy drops), and bombs let go from the jet's centre at its own velocity were caught in %d of %d drops (%s)" % [
			DROPS, dives, windy, DROPS - bad, worst_m, worst_s, AGREE_M, AGREE_S, bad, shortest, longest,
			farthest / 1000.0, dragless_off / 1000.0, dragless_caught, CONTROL_DROPS, windless_off, windless_caught,
			windless_tried, centre_caught, CONTROL_DROPS, "all caught" if caught else "NOT all caught"],
	}


## One drop with a truck parked where the slow check lands the bomb, the
## bomb's landing point anywhere within 80% of its half width and half
## length, at any heading, and a second truck 60 m away. Returns the drop
## and how the truck was parked {"base", "heading"}.
static func _strike(index: int, store: Dictionary, world_script: GDScript = SimWorld) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, "truck", index])
	var size: Array = DataFiles.load_json(TRUCKS_FILE)["truck"]["size_m"]
	var half := Vector3(float(size[0]), float(size[1]), float(size[2])) * 0.5
	var parked: Dictionary = {"half": half}
	var park := func(world: RefCounted, bomb: RefCounted, wind: Vector3) -> void:
		var slow: Dictionary = _slow_fall(store, bomb.position, bomb.velocity, wind, 0.0)
		var heading: float = rng.randf_range(-PI, PI)
		var right := Vector3(cos(heading), 0.0, sin(heading))
		var forward := Vector3(sin(heading), 0.0, -cos(heading))
		var landing := Vector3(slow.x, 0.0, slow.z)
		var base: Vector3 = landing - right * (rng.randf_range(-0.8, 0.8) * half.x) - forward * (rng.randf_range(-0.8, 0.8) * half.z)
		world.add_truck("truck", base.x, base.z, heading)
		world.add_truck("truck", base.x + 60.0, base.z, heading)
		parked["base"] = Vector3(base.x, 0.0, base.z)
		parked["heading"] = heading
	return [_drop(index, world_script, Callable(), true, park), parked]


## Bombs strike trucks (not in the gate; the direct hits the Bombs test
## stands on): in 40 drops onto a parked truck, from the same spread of
## jets, speeds, heights, dives and winds, every bomb bursts on the truck,
## where the slow check has its fall first enter the truck's box (within
## 5 cm and 0.002 s), whether through the roof or a side. Control: a world
## whose bombs fall through trucks to the ground is caught.
func test_bombs_strike_trucks() -> Dictionary:
	var store: Dictionary = DataFiles.load_json(STORES_FILE)["heavy_bomb"]
	var good_count: int = 0
	var roofs: int = 0
	var sides: int = 0
	var worst_m: float = 0.0
	var worst_s: float = 0.0
	for i in STRIKES:
		var strike: Array = _strike(i, store)
		var drop: Dictionary = strike[0]
		var parked: Dictionary = strike[1]
		if drop.end.is_empty() or not parked.has("base"):
			continue
		var entry: Dictionary = _slow_entry(store, drop.leave_at, drop.leave_velocity, drop.wind, parked.base,
				parked.heading, parked.half)
		if entry.is_empty():
			continue
		var end: Dictionary = drop.end
		var off_m: float = end.at.distance_to(entry.at)
		var off_s: float = absf((end.tick + end.share - drop.start_tick) * DT - entry.t)
		worst_m = maxf(worst_m, off_m)
		worst_s = maxf(worst_s, off_s)
		if end.truck == 0 and off_m <= STRIKE_M and off_s <= AGREE_S:
			good_count += 1
			if entry.roof:
				roofs += 1
			else:
				sides += 1
	var blind_caught: int = 0
	for i in CONTROL_DROPS:
		var blind: Dictionary = _strike(i, store, TruckBlindWorld)[0]
		if blind.end.is_empty() or blind.end.truck != 0:
			blind_caught += 1
	var caught: bool = blind_caught > 0
	return {
		"name": "Bombs strike trucks",
		"passed": good_count == STRIKES and roofs > 0 and sides > 0 and caught,
		"detail": "in %d drops onto a parked truck (the same spread of jets, speeds, heights, dives and winds; the bomb's landing point anywhere within 80%% of the truck's half width and half length, at any heading; a second truck 60 m off), %d bombs burst on the truck where a slow check has the fall first enter its box (within %.4f m and %.4f s; limits %.2f m and %.3f s): %d through the roof, %d through a side; control: a world whose bombs fall through trucks to the ground was caught in %d of %d drops (%s)" % [
			STRIKES, good_count, worst_m, worst_s, STRIKE_M, AGREE_S, roofs, sides, blind_caught, CONTROL_DROPS,
			"caught" if caught else "NOT caught"],
	}


## A light fighter with a heavy bomb under each wing, at 3,000 m over the
## test range, flying north at 220 m/s.
static func _bomber() -> RefCounted:
	var world: RefCounted = TestWorlds.test_range()
	var jet: RefCounted = JetFactory.create("light_fighter")
	jet.load_store(0, "heavy_bomb")
	jet.load_store(1, "heavy_bomb")
	jet.place(Vector3(0.0, 3000.0, 0.0), Vector3(0.0, 0.0, -220.0), Quaternion(Vector3.RIGHT, deg_to_rad(4.0)))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	return world


## The bombs that ended in a world's last tick: [id, tick, share, where].
static func _ends(world: RefCounted) -> Array:
	var out: Array = []
	for e in world.bomb_ends:
		out.append([e.id, e.tick, e.share, e.at])
	return out


## Bombs replay exactly: a minute's flight over the test range, letting go of
## a bomb at 20 s and another at 45 s, replayed from its inputs, ends
## identical to the bit, with every bomb landing on the same tick at the same
## point; rewound to 30 s with a bomb falling, it re-simulates the rest
## exactly. Control: the same flight with the second bomb let go a tick
## later is caught.
func test_bombs_replay_exactly() -> Dictionary:
	var first: RefCounted = _bomber()
	var jet: RefCounted = first.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.level(3000.0, 220.0)
	var flats: Array = []
	var middle := PackedFloat64Array()
	var falling_at_middle: int = 0
	var ends_first: Array = []
	for i in FLIGHT_TICKS:
		if i == 25 * 120:
			pilot.level_turn(2.0, 1.0, 220.0)
		if i == 35 * 120:
			pilot.level(3000.0, 220.0)
		var input: RefCounted = pilot.fly(jet, first)
		input.buttons = RELEASE if i in PRESSES else 0
		if i == MIDDLE:
			middle = first.snapshot()
			falling_at_middle = first.bombs.size()
		flats.append(first.step([input]))
		ends_first.append_array(_ends(first))
	var end_state: PackedFloat64Array = first.snapshot()
	var falling_at_end: int = first.bombs.size()
	var replay: RefCounted = _bomber()
	var ends_replay: Array = []
	for i in FLIGHT_TICKS:
		replay.step_flat(flats[i])
		ends_replay.append_array(_ends(replay))
	var same: bool = replay.snapshot() == end_state and ends_replay == ends_first
	var rewound: RefCounted = _bomber()
	rewound.restore(middle)
	var falling_at_rewind: int = rewound.bombs.size()
	var ends_rewound: Array = []
	for i in range(MIDDLE, FLIGHT_TICKS):
		rewound.step_flat(flats[i])
		ends_rewound.append_array(_ends(rewound))
	var ends_late: Array = ends_first.filter(func(e: Array) -> bool: return e[1] >= MIDDLE)
	var rewind_same: bool = rewound.snapshot() == end_state and ends_rewound == ends_late
	var moved: RefCounted = _bomber()
	for i in FLIGHT_TICKS:
		var flat: PackedFloat32Array = flats[i].duplicate()
		if i == PRESSES[1]:
			flat[4] = float(int(flat[4]) & ~RELEASE)
		if i == PRESSES[1] + 1:
			flat[4] = float(int(flat[4]) | RELEASE)
		moved.step_flat(flat)
	var caught: bool = moved.snapshot() != end_state
	var flew: bool = not jet.crashed and first.next_bomb_id == 3 and not ends_first.is_empty()
	return {
		"name": "Bombs replay exactly",
		"passed": same and rewind_same and falling_at_rewind > 0 and falling_at_end > 0 and flew and caught,
		"detail": "a minute's flight over the test range letting go of %d bombs (at 20 s and 45 s; %d landed, %d still falling at the end), replayed from its inputs, ended %s; rewound to 30 s with %d falling, it re-simulated the rest %s; control: the same flight with the second bomb let go a tick later %s" % [
			first.next_bomb_id - 1, ends_first.size(), falling_at_end,
			"identical to the bit, every bomb landing on the same tick at the same point" if same else "DIFFERENT",
			falling_at_rewind, "exactly" if rewind_same else "DIFFERENTLY",
			"ended differently, and was caught" if caught else "ended the same: NOT caught"],
	}
