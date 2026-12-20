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
const RandomShrapnelWorld = preload("res://tests/controls/random_shrapnel_world.gd")
const SingleTargetWorld = preload("res://tests/controls/single_target_world.gd")
const HitboxCheck = preload("res://tests/hitbox_check.gd")

const STAGE: String = "Stage 10: Collision, fuses and damage"
const TESTS: Array[String] = [
	"test_bombs_fall_true",
	"test_bombs_strike_trucks",
	"test_bombs",
	"test_blast_spreads_up_and_out",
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
const BLASTS_FILE: String = "res://data/stores/blasts.json"
## The Bombs test: drops onto a ring of trucks, how many are flown twice, drops
## among three trucks, and each control's share.
const RING_DROPS: int = 40
const REPEATS: int = 10
const THREE_DROPS: int = 20
const BLAST_CONTROLS: int = 10
## The ring: each truck's nominal gap (m) from the landing point to its box.
const RING: Array[float] = [3.0, 7.0, 10.0, 13.0, 16.0, 19.0, 22.0, 25.0, 28.0, 32.0, 40.0]
## Three trucks: each one's middle this far (m) from the landing point.
const THREE_SPACING: float = 9.0
## How closely each truck's or part's damage must match its distance's.
const DAMAGE_AGREE: float = 0.01
## Bursts under a passing jet, in the up-and-out test.
const UP_CASES: int = 40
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
	var out: Dictionary = {"wind": wind, "dive": dive, "end": {}, "dropped": not world.bombs.is_empty(), "world": world}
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


## The blast's measure of how far a truck's box is from a burst, worked out
## here from how the truck was parked: the gaps across it, along it and up to
## it, where a gap up into the air counts 1 / up_share times as far.
static func _truck_gap(base: Vector3, heading: float, half: Vector3, burst: Vector3, up_share: float) -> float:
	var right := Vector3(cos(heading), 0.0, sin(heading))
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var dx: float = burst.x - base.x
	var dz: float = burst.z - base.z
	var across: float = maxf(absf(dx * right.x + dz * right.z) - half.x, 0.0)
	var along: float = maxf(absf(dx * forward.x + dz * forward.z) - half.z, 0.0)
	var up: float = 0.0
	if burst.y < base.y:
		up = (base.y - burst.y) / up_share
	elif burst.y > base.y + 2.0 * half.y:
		up = burst.y - (base.y + 2.0 * half.y)
	return sqrt(across * across + up * up + along * along)


## The damage at a blast distance, from the blast's data.
static func _falloff(blast: Dictionary, distance: float) -> float:
	var full_within: float = float(blast.full_within_m)
	var edge: float = float(blast.edge_m)
	if distance <= full_within:
		return float(blast.full)
	if distance >= edge:
		return 0.0
	return float(blast.full) * (edge - distance) / (edge - full_within)


## Parks trucks where the slow check lands the bomb: one at each of the RING
## gaps, on bearings spread all round, each at any heading, and on every
## other drop one more right over the landing point. Each is noted in
## `parked` as [base, heading], in the order parked.
static func _ring_park(index: int, store: Dictionary, half: Vector3, parked: Array) -> Callable:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, "ring", index])
	return func(world: RefCounted, bomb: RefCounted, wind: Vector3) -> void:
		var slow: Dictionary = _slow_fall(store, bomb.position, bomb.velocity, wind, 0.0)
		var landing := Vector3(slow.x, 0.0, slow.z)
		var first_bearing: float = rng.randf_range(-PI, PI)
		for n in RING.size():
			var bearing: float = first_bearing + TAU * n / RING.size()
			var way := Vector3(sin(bearing), 0.0, -cos(bearing))
			var heading: float = rng.randf_range(-PI, PI)
			var right := Vector3(cos(heading), 0.0, sin(heading))
			var forward := Vector3(sin(heading), 0.0, -cos(heading))
			# How far the box reaches toward the landing point from its middle.
			var reach: float = half.x * absf(right.dot(way)) + half.z * absf(forward.dot(way))
			var base: Vector3 = landing + way * (RING[n] + reach)
			world.add_truck("truck", base.x, base.z, heading)
			parked.append([Vector3(base.x, 0.0, base.z), heading])
		if index % 2 == 0:
			var heading: float = rng.randf_range(-PI, PI)
			var right := Vector3(cos(heading), 0.0, sin(heading))
			var forward := Vector3(sin(heading), 0.0, -cos(heading))
			var base: Vector3 = landing - right * (rng.randf_range(-0.8, 0.8) * half.x) - forward * (rng.randf_range(-0.8, 0.8) * half.z)
			world.add_truck("truck", base.x, base.z, heading)
			parked.append([Vector3(base.x, 0.0, base.z), heading])


## Parks three trucks round where the slow check lands the bomb, each one's
## middle THREE_SPACING m from it, a third of the way round from the last,
## each at any heading.
static func _three_park(index: int, store: Dictionary, parked: Array) -> Callable:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, "three", index])
	return func(world: RefCounted, bomb: RefCounted, wind: Vector3) -> void:
		var slow: Dictionary = _slow_fall(store, bomb.position, bomb.velocity, wind, 0.0)
		var landing := Vector3(slow.x, 0.0, slow.z)
		var first_bearing: float = rng.randf_range(-PI, PI)
		for n in 3:
			var bearing: float = first_bearing + TAU * n / 3.0
			var base: Vector3 = landing + Vector3(sin(bearing), 0.0, -cos(bearing)) * THREE_SPACING
			var heading: float = rng.randf_range(-PI, PI)
			world.add_truck("truck", base.x, base.z, heading)
			parked.append([Vector3(base.x, 0.0, base.z), heading])


## How a drop's blast came out against the blast's own rule, worked out
## here: each truck must have been handed the direct hit if the bomb struck
## it, else its distance's damage, and be wrecked exactly when that's its
## whole structure. Returns counts {"trucks", "wrong", "direct", "full",
## "falling", "none"} and the damage each truck was handed.
static func _judge_blast(drop: Dictionary, parked: Array, blast: Dictionary, half: Vector3, strength: float) -> Dictionary:
	var out: Dictionary = {"trucks": 0, "wrong": 0, "direct": 0, "full": 0, "falling": 0, "none": 0, "handed": []}
	if drop.end.is_empty():
		out.wrong = parked.size()
		return out
	var end: Dictionary = drop.end
	var world: RefCounted = drop.world
	for k in parked.size():
		var expected: float = float(blast.direct_hit)
		var gap: float = 0.0
		if k != end.truck:
			gap = _truck_gap(parked[k][0], parked[k][1], half, end.at, float(blast.up_share))
			expected = _falloff(blast, gap)
		var got: float = end.damage.trucks.get(k, 0.0)
		out.handed.append(got)
		out.trucks += 1
		if absf(got - expected) > DAMAGE_AGREE or world.trucks[k].wrecked != (expected >= strength):
			out.wrong += 1
		if k == end.truck:
			out.direct += 1
		elif gap <= float(blast.full_within_m):
			out.full += 1
		elif gap < float(blast.edge_m):
			out.falling += 1
		else:
			out.none += 1
	return out


## Bombs (gate): the same bomb at the same distance does the same damage
## every time, and a heavy bomb landing among three trucks wrecks all three.
## In 40 drops onto a ring of trucks parked at every distance from where it
## lands, from the whole spread of jets, speeds, heights, dives and winds,
## each truck takes exactly the damage of its distance from the burst (or
## the direct hit, if the bomb struck it), so trucks at the same distance
## take the same damage whatever brought the bomb there; flown again, 10
## drops hand out the same damage to the bit. In 20 drops among three trucks
## parked 9 m from where the bomb lands, all three are wrecked. Controls: a
## blast with random shrapnel, and a blast that only hurts the nearest
## truck, are each caught.
func test_bombs() -> Dictionary:
	var store: Dictionary = DataFiles.load_json(STORES_FILE)["heavy_bomb"]
	var blast: Dictionary = DataFiles.load_json(BLASTS_FILE)["heavy_bomb"]
	var truck_data: Dictionary = DataFiles.load_json(TRUCKS_FILE)["truck"]
	var size: Array = truck_data["size_m"]
	var half := Vector3(float(size[0]), float(size[1]), float(size[2])) * 0.5
	var strength: float = float(truck_data["structure"])
	var totals: Dictionary = {"trucks": 0, "wrong": 0, "direct": 0, "full": 0, "falling": 0, "none": 0}
	var same_again: int = 0
	for i in RING_DROPS:
		var parked: Array = []
		var drop: Dictionary = _drop(i, SimWorld, Callable(), true, _ring_park(i, store, half, parked))
		var judged: Dictionary = _judge_blast(drop, parked, blast, half, strength)
		for key in totals:
			totals[key] += judged[key]
		if i < REPEATS:
			var again_parked: Array = []
			var again: Dictionary = _drop(i, SimWorld, Callable(), true, _ring_park(i, store, half, again_parked))
			var again_judged: Dictionary = _judge_blast(again, again_parked, blast, half, strength)
			if not drop.end.is_empty() and not again.end.is_empty() and again.end.at == drop.end.at \
					and again_judged.handed == judged.handed:
				same_again += 1
	var wrecked_all: int = 0
	var wrecked_trucks: int = 0
	for i in THREE_DROPS:
		var parked: Array = []
		var drop: Dictionary = _drop(i, SimWorld, Callable(), true, _three_park(i, store, parked))
		var wrecks: int = 0
		for truck in drop.world.trucks:
			if truck.wrecked:
				wrecks += 1
		wrecked_trucks += wrecks
		if wrecks == 3:
			wrecked_all += 1
	# Controls.
	var random_caught: int = 0
	var single_caught: int = 0
	for i in BLAST_CONTROLS:
		var parked: Array = []
		var drop: Dictionary = _drop(i, RandomShrapnelWorld, Callable(), true, _ring_park(i, store, half, parked))
		if _judge_blast(drop, parked, blast, half, strength).wrong > 0:
			random_caught += 1
		var three: Array = []
		var single: Dictionary = _drop(i, SingleTargetWorld, Callable(), true, _three_park(i, store, three))
		var wrecks: int = 0
		for truck in single.world.trucks:
			if truck.wrecked:
				wrecks += 1
		if wrecks < 3:
			single_caught += 1
	var caught: bool = random_caught > 0 and single_caught > 0
	var passed: bool = totals.wrong == 0 and same_again == REPEATS and wrecked_all == THREE_DROPS \
			and totals.direct > 0 and totals.full > 0 and totals.falling > 0 and totals.none > 0 and caught
	return {
		"name": "Bombs",
		"passed": passed,
		"detail": "in %d drops of the heavy bomb onto a ring of trucks parked 3 to 40 m from where it lands (the whole spread of jets, speeds, heights, dives and winds), %d trucks each took exactly the damage of their distance from the burst (%d wrong): %d took the direct hit (%.0f), %d within %.0f m the full blast (%.0f, a wreck: a truck holds %.0f), %d past that a share falling off to nothing at %.0f m, %d past it nothing; so trucks at the same distance took the same damage whatever brought the bomb there, and %d of %d drops flown again handed out the same damage to the bit; among three trucks parked %.0f m from where it lands, %d of %d bombs wrecked all three (%d of %d trucks); controls: a blast with random shrapnel was caught in %d of %d drops, and a blast that only hurts the nearest truck in %d of %d (%s)" % [
			RING_DROPS, totals.trucks, totals.wrong, totals.direct, float(blast.direct_hit), totals.full,
			float(blast.full_within_m), float(blast.full), strength, totals.falling, float(blast.edge_m), totals.none,
			same_again, REPEATS, THREE_SPACING, wrecked_all, THREE_DROPS, wrecked_trucks, THREE_DROPS * 3,
			random_caught, BLAST_CONTROLS, single_caught, BLAST_CONTROLS, "both caught" if caught else "NOT both caught"],
	}


## A heavy bomb bursting on flat ground under a jet flying level: the bomb let
## go (by no jet) half a metre up, falling 60 m/s, so it bursts on its first
## tick, and the jet (a light fighter or heavy interceptor at 150 to 250 m/s
## on any heading) passing 4 to 25 m above the ground, 0 to 15 m to the side.
## `tune` changes the bomb type. Returns how the bomb ended and where the jet
## was at the start and end of the tick it burst in.
static func _burst_under(index: int, tune: Callable = Callable()) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, "up", index])
	var world: RefCounted = SimWorld.new()
	world.terrain.make_flat(0.0)
	var airframe: String = "light_fighter" if rng.randf() < 0.5 else "heavy_interceptor"
	var height: float = rng.randf_range(4.0, 25.0)
	var side: float = rng.randf_range(0.0, 15.0)
	var heading: float = rng.randf_range(-PI, PI)
	var speed: float = rng.randf_range(150.0, 250.0)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	var right := Vector3(cos(heading), 0.0, sin(heading))
	var jet: RefCounted = JetFactory.create(airframe)
	jet.place(right * side + Vector3(0.0, height, 0.0), forward * speed, Quaternion(Vector3.UP, -heading) * Quaternion(Vector3.RIGHT, 0.05))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	var type_index: int = world.bomb_type_index("heavy_bomb")
	if tune.is_valid():
		tune.call(world.bomb_types[type_index])
	world.drop_bomb(type_index, -1, Vector3(0.0, 0.5, 0.0), Vector3(0.0, -60.0, 0.0))
	var input := SimInput.new()
	input.throttle = 1.0
	var out: Dictionary = {"end": {}, "jet": jet, "height": height, "side": side}
	for i in 4:
		var from: Vector3 = jet.position
		var from_turn: Quaternion = jet.orientation
		world.step([input])
		if not world.bomb_ends.is_empty():
			out.end = world.bomb_ends[0]
			out["from"] = from
			out["from_turn"] = from_turn
			out["to"] = jet.position
			out["to_turn"] = jet.orientation
			break
	return out


## The blast spreads up and out (not in the gate): a jet over a burst takes
## the damage of each part's distance stretched by how steeply it's above
## the burst, so up into the air the blast reaches half as far as along the
## ground (up_share 0.5). In 40 bursts under jets passing 4 to 25 m up, each
## part's damage matches the rule worked out here from the hitboxes. Control:
## a blast that reaches as far up as along the ground is caught.
func test_blast_spreads_up_and_out() -> Dictionary:
	var blast: Dictionary = DataFiles.load_json(BLASTS_FILE)["heavy_bomb"]
	var up_share: float = float(blast.up_share)
	var parts: int = 0
	var wrong: int = 0
	var full_parts: int = 0
	var falling_parts: int = 0
	var none_parts: int = 0
	var less_than_ground: int = 0
	var highest_full: float = 0.0
	var highest_any: float = 0.0
	var control_caught: int = 0
	for i in UP_CASES:
		for control in [false, true]:
			var tune: Callable = (func(t: RefCounted) -> void: t.up_share = 1.0) if control else Callable()
			var burst: Dictionary = _burst_under(i, tune)
			if burst.end.is_empty():
				wrong += 1
				continue
			var end: Dictionary = burst.end
			var jet: RefCounted = burst.jet
			var place: Vector3 = burst.from.lerp(burst.to, end.share)
			var turn: Quaternion = (burst.from_turn as Quaternion).slerp(burst.to_turn, end.share)
			var d: PackedFloat64Array = HitboxCheck.part_distances_from(jet, end.at - place, turn)
			var rise: Vector3 = place - end.at
			var steep: float = rise.y / rise.length()
			var stretch: float = sqrt(1.0 - steep * steep + (steep / up_share) * (steep / up_share))
			var handed: PackedFloat64Array = end.damage.jets.get(0, PackedFloat64Array([0.0, 0.0, 0.0, 0.0]))
			var case_wrong: bool = false
			for part in d.size():
				var expected: float = _falloff(blast, d[part] * stretch)
				if absf(handed[part] - expected) > DAMAGE_AGREE:
					case_wrong = true
				if control:
					continue
				parts += 1
				if expected >= float(blast.full):
					full_parts += 1
					highest_full = maxf(highest_full, rise.y)
				elif expected > 0.0:
					falling_parts += 1
				else:
					none_parts += 1
				if expected > 0.0:
					highest_any = maxf(highest_any, rise.y)
				if expected < _falloff(blast, d[part]):
					less_than_ground += 1
			if control:
				if case_wrong:
					control_caught += 1
			elif case_wrong:
				wrong += 1
	var caught: bool = control_caught > 0
	return {
		"name": "The blast spreads up and out",
		"passed": wrong == 0 and full_parts > 0 and falling_parts > 0 and none_parts > 0 and caught,
		"detail": "in %d heavy-bomb bursts under jets passing 4 to 25 m up (light fighter and heavy interceptor, 150 to 250 m/s, up to 15 m to the side), %d jet parts each took the damage of their distance from the burst stretched by how steeply the jet was above it (%d bursts wrong): %d the full blast (the jet up to %.1f m above the burst), %d a share, %d nothing (the highest jet hurt %.1f m up); %d parts took less than a truck at the same distance along the ground would (up into the air the blast reaches %.0f%% as far); control: a blast reaching as far up as along the ground was caught in %d of %d bursts (%s)" % [
			UP_CASES, parts, wrong, full_parts, highest_full, falling_parts, none_parts, highest_any, less_than_ground,
			up_share * 100.0, control_caught, UP_CASES, "caught" if caught else "NOT caught"],
	}


## A light fighter with a heavy bomb under each wing, at 3,000 m over the
## test range, flying north at 220 m/s; and, if `trucks_at` is given, three
## trucks parked round that point.
static func _bomber(trucks_at: Vector3 = Vector3.INF) -> RefCounted:
	var world: RefCounted = TestWorlds.test_range()
	var jet: RefCounted = JetFactory.create("light_fighter")
	jet.load_store(0, "heavy_bomb")
	jet.load_store(1, "heavy_bomb")
	jet.place(Vector3(0.0, 3000.0, 0.0), Vector3(0.0, 0.0, -220.0), Quaternion(Vector3.RIGHT, deg_to_rad(4.0)))
	jet.core_spool = 1.0
	world.add_jet(jet)
	jet.measure(world)
	if trucks_at != Vector3.INF:
		for n in 3:
			var bearing: float = TAU * n / 3.0
			world.add_truck("truck", trucks_at.x + 8.0 * sin(bearing), trucks_at.z - 8.0 * cos(bearing), bearing)
	return world


## The replay flight's inputs: a pilot holding 3,000 m at 220 m/s, turning at
## 2 G from 25 s to 35 s, letting go of a bomb at each of PRESSES. Returns the
## packed inputs, tick by tick, and where the first bomb burst.
static func _replay_flight() -> Array:
	var world: RefCounted = _bomber()
	var jet: RefCounted = world.jets[0]
	var pilot := TestPilot.new(jet)
	pilot.level(3000.0, 220.0)
	var flats: Array = []
	var first_burst := Vector3.INF
	for i in FLIGHT_TICKS:
		if i == 25 * 120:
			pilot.level_turn(2.0, 1.0, 220.0)
		if i == 35 * 120:
			pilot.level(3000.0, 220.0)
		var input: RefCounted = pilot.fly(jet, world)
		input.buttons = RELEASE if i in PRESSES else 0
		flats.append(world.step([input]))
		for e in world.bomb_ends:
			if first_burst == Vector3.INF:
				first_burst = e.at
	return [flats, first_burst]


## The bombs that ended in a world's last tick: [id, tick, share, where].
static func _ends(world: RefCounted) -> Array:
	var out: Array = []
	for e in world.bomb_ends:
		out.append([e.id, e.tick, e.share, e.at])
	return out


## Bombs replay exactly: a minute's flight over the test range, letting go of
## a bomb at 20 s and another at 45 s, the first landing among three trucks,
## replayed from its inputs, ends identical to the bit, with every bomb
## landing on the same tick at the same point and every truck as wrecked;
## rewound to 30 s with a bomb falling, it re-simulates the rest exactly.
## Control: the same flight with the second bomb let go a tick later is
## caught.
func test_bombs_replay_exactly() -> Dictionary:
	var flight: Array = _replay_flight()
	var flats: Array = flight[0]
	var trucks_at: Vector3 = flight[1]
	var first: RefCounted = _bomber(trucks_at)
	var jet: RefCounted = first.jets[0]
	var middle := PackedFloat64Array()
	var ends_first: Array = []
	for i in FLIGHT_TICKS:
		if i == MIDDLE:
			middle = first.snapshot()
		first.step_flat(flats[i])
		ends_first.append_array(_ends(first))
	var end_state: PackedFloat64Array = first.snapshot()
	var falling_at_end: int = first.bombs.size()
	var wrecked: int = 0
	for truck in first.trucks:
		if truck.wrecked:
			wrecked += 1
	var replay: RefCounted = _bomber(trucks_at)
	var ends_replay: Array = []
	for i in FLIGHT_TICKS:
		replay.step_flat(flats[i])
		ends_replay.append_array(_ends(replay))
	var same: bool = replay.snapshot() == end_state and ends_replay == ends_first
	var rewound: RefCounted = _bomber(trucks_at)
	rewound.restore(middle)
	var falling_at_rewind: int = rewound.bombs.size()
	var ends_rewound: Array = []
	for i in range(MIDDLE, FLIGHT_TICKS):
		rewound.step_flat(flats[i])
		ends_rewound.append_array(_ends(rewound))
	var ends_late: Array = ends_first.filter(func(e: Array) -> bool: return e[1] >= MIDDLE)
	var rewind_same: bool = rewound.snapshot() == end_state and ends_rewound == ends_late
	var moved: RefCounted = _bomber(trucks_at)
	for i in FLIGHT_TICKS:
		var flat: PackedFloat32Array = flats[i].duplicate()
		if i == PRESSES[1]:
			flat[4] = float(int(flat[4]) & ~RELEASE)
		if i == PRESSES[1] + 1:
			flat[4] = float(int(flat[4]) | RELEASE)
		moved.step_flat(flat)
	var caught: bool = moved.snapshot() != end_state
	var flew: bool = not jet.crashed and first.next_bomb_id == 3 and not ends_first.is_empty() and wrecked > 0
	return {
		"name": "Bombs replay exactly",
		"passed": same and rewind_same and falling_at_rewind > 0 and falling_at_end > 0 and flew and caught,
		"detail": "a minute's flight over the test range letting go of %d bombs (at 20 s and 45 s; %d landed, wrecking %d of the 3 trucks it landed among, and %d still falling at the end), replayed from its inputs, ended %s; rewound to 30 s with %d falling, it re-simulated the rest %s; control: the same flight with the second bomb let go a tick later %s" % [
			first.next_bomb_id - 1, ends_first.size(), wrecked, falling_at_end,
			"identical to the bit, every bomb landing on the same tick at the same point" if same else "DIFFERENT",
			falling_at_rewind, "exactly" if rewind_same else "DIFFERENTLY",
			"ended differently, and was caught" if caught else "ended the same: NOT caught"],
	}
