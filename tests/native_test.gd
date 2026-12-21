## The native module (native/, sim/native.gd): the sim's hottest loops in
## C++, loaded headless, each giving its GDScript version's answers to the
## bit, so a server, a client and a replay agree whichever runs.
extends RefCounted

const TestWorlds = preload("res://tests/test_worlds.gd")
const Native = preload("res://sim/native.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const RoadDriver = preload("res://sim/pilots/road_driver.gd")
const Rounds = preload("res://sim/bodies/rounds.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const DriveInput = preload("res://sim/drive_input.gd")
const FarSightedSight = preload("res://tests/controls/far_sighted_sight.gd")
const CoverblindSight = preload("res://tests/controls/coverblind_sight.gd")
const Structures = preload("res://sim/world/structures.gd")
const Craters = preload("res://sim/world/craters.gd")
const Smoke = preload("res://sim/air/smoke.gd")

const STAGE: String = "Native module"
const TESTS: Array[String] = [
	"test_native_terrain_walk_agrees",
	"test_native_rounds_agree",
	"test_native_looks_agree",
	"test_native_surfaces_agree",
	"test_native_craters_agree",
	"test_native_drive_agrees",
	"test_native_drivers_agree",
	"test_native_nearest_agrees",
]

## Paths tried on each map, a quarter each of a shell's tick (9.2 m), a
## missile's or a bomb's (120 m), a sight line (1.5 km) and a radar's (6 km),
## the longer two with a clearance.
const PATHS: int = 20000
const LENGTHS: Array[float] = [9.2, 120.0, 1500.0, 6000.0]
const CLEARANCES: Array[float] = [0.0, 0.0, 3.0, 25.0]
## The control's walk sits this much higher, m.
const CONTROL_RAISE_M: float = 0.001
## Rounds flown in each world, and for how many ticks.
const ROUNDS: int = 2000
const ROUND_TICKS: int = 180
## The control's rounds fly with this much more drag.
const CONTROL_DRAG: float = 1.000001
## Points asked of the surfaces on each map, before and after it changes.
const SURFACE_POINTS: int = 60000
## The control's roads are this much wider, m.
const CONTROL_WIDER_M: float = 0.02
## Craters left on each map at first, and as many more after; points asked
## about each crater, and as many again all over the map.
const CRATERS: int = 2000
const POINTS_PER_CRATER: int = 4
## A bomb's, a shell's and a rocket's craters' radii, m, in turn.
const CRATER_RADII: Array[float] = [6.0, 1.0, 1.25, 0.75, 1.0]
## The control's craters are this much wider, m.
const CONTROL_CRATER_WIDER_M: float = 0.02
## Waves a side for the looks, and how many ticks they look, in clear air and
## under fog.
const LOOK_WAVES: int = 2
const LOOK_TICKS_CLEAR: int = 1800
const LOOK_TICKS_FOG: int = 600
## Vehicles driven on each map, and for how many ticks.
const DRIVE_VEHICLES: int = 120
const DRIVE_TICKS: int = 1500
## The control's vehicles are this much heavier, as a share.
const CONTROL_HEAVIER: float = 1.000001
## Road drivers on each road, and for how many ticks they drive.
const DRIVERS_PER_ROAD: int = 24
const DRIVER_TICKS: int = 1500
## The control's drivers aim this much farther ahead, as a share.
const CONTROL_AIM: float = 1.000001
## Points tried about each road for the nearest point along it, and how far
## the control's points are moved, m.
const NEAREST_POINTS: int = 20000
const CONTROL_MOVED_M: float = 0.001


## Random paths over a terrain, from a seed: on and off the grid, starting a
## little under the ground to 60 m above it. Returns [[from, to, clearance]].
static func _paths(terrain: RefCounted, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var span_x: float = terrain.cells_x * terrain.cell_size
	var span_z: float = terrain.cells_z * terrain.cell_size
	var out: Array = []
	for n in PATHS:
		var kind: int = n % LENGTHS.size()
		var a := Vector3(terrain.origin_x + rng.randf_range(-0.1, 1.1) * span_x, 0.0,
			terrain.origin_z + rng.randf_range(-0.1, 1.1) * span_z)
		a.y = terrain.height_at(a.x, a.z) + rng.randf_range(-2.0, 60.0)
		var way := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 0.1), rng.randf_range(-1.0, 1.0)).normalized()
		out.append([a, a + way * LENGTHS[kind], CLEARANCES[kind]])
	return out


## How many of a terrain's paths the native walk answers differently from the
## GDScript walk, with the GDScript walk raised `raise` m (0 for none), and
## how many hit the ground. Returns [differ, hits].
static func _compare(terrain: RefCounted, paths: Array, raise: float) -> Array:
	var differ: int = 0
	var hits: int = 0
	for p in paths:
		var native: float = terrain._walker.first_hit(p[0], p[1], p[2])
		var here: float = terrain.walk_first_hit(p[0], p[1], p[2] + raise)
		if native >= 0.0:
			hits += 1
		if native != here:
			differ += 1
	return [differ, hits]


## The native terrain walk agrees with the GDScript one to the bit: 20,000
## paths each on the Front Line map and the test range, of every length, on
## and off the grid, with and without clearance, every answer the same, and it
## runs several times faster. Control: the GDScript walk raised a millimetre
## differs, and is caught.
func test_native_terrain_walk_agrees() -> Dictionary:
	var loaded: bool = Native.loaded()
	var front: RefCounted = TestWorlds.front_line_terrain()
	var range_terrain: RefCounted = TestWorlds.test_range_terrain()
	if not loaded or front._walker == null or range_terrain._walker == null:
		return {"name": "The native terrain walk agrees", "passed": false,
			"detail": "the native module didn't load (%s)" % Native.EXTENSION}
	var front_paths: Array = _paths(front, 6101)
	var range_paths: Array = _paths(range_terrain, 6102)
	var f: Array = _compare(front, front_paths, 0.0)
	var r: Array = _compare(range_terrain, range_paths, 0.0)
	var c: Array = _compare(front, front_paths, CONTROL_RAISE_M)
	var t0: int = Time.get_ticks_usec()
	for p in front_paths:
		front._walker.first_hit(p[0], p[1], p[2])
	var t1: int = Time.get_ticks_usec()
	for p in front_paths:
		front.walk_first_hit(p[0], p[1], p[2])
	var t2: int = Time.get_ticks_usec()
	var native_us: float = (t1 - t0) / float(front_paths.size())
	var here_us: float = (t2 - t1) / float(front_paths.size())
	return {
		"name": "The native terrain walk agrees",
		"passed": f[0] == 0 and r[0] == 0 and f[1] > 0 and r[1] > 0 and c[0] > 0,
		"detail": "%d paths on the Front Line map (%d hitting the ground) and %d on the test range (%d): %d and %d answers differed from the GDScript walk; natively %.2f us a path against %.2f in GDScript; control: the GDScript walk raised 1 mm differed on %d, caught" % [
			front_paths.size(), f[1], range_paths.size(), r[1], f[0], r[0], native_us, here_us, c[0]],
	}


## A world on the Front Line map for the rounds: 16 jets in a merge 300 m over
## the middle of the canyon road, turned every way, two of them crashed; the
## carrier at sea; calm, or in a layered wind.
static func _rounds_world(windy: bool) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	if windy:
		world.wind.configure([{"altitude": 0.0, "wind": [6.0, 0.0, -3.0]}, {"altitude": 3000.0, "wind": [25.0, 0.5, 10.0]}])
	var line: Array = RoadDriver.line_of(map.roads.canyon_road.points)
	var road: RefCounted = RoadDriver.new()
	road.route = line[0]
	road._along = line[1]
	var over: Vector2 = road.point_at(road.length() / 2.0)
	var middle := Vector3(over.x, 0.0, over.y)
	middle.y = world.terrain.height_at(middle.x, middle.z) + 300.0
	var sides := PackedInt32Array()
	for i in 16:
		var jet: RefCounted = JetFactory.create("light_fighter")
		var at: Vector3 = middle + Vector3((i % 4) * 300.0 - 450.0, (i / 4) * 60.0, (i / 4) * 250.0 - 375.0)
		var turn := Quaternion(Vector3(0.3, 1.0, 0.1).normalized(), 0.4 * i)
		jet.place(at, turn * Vector3(0.0, 0.0, -220.0), turn)
		world.add_jet(jet)
		sides.append(i % 2)
		if i == 5 or i == 11:
			jet.crashed = true
	world.jet_sides = sides
	return world


## The same rounds in a world, from a seed: fired at jets close by, at the
## ground, at the carrier's hull and past the jets, from jets and from
## vehicles, every seventh about to be spent.
static func _fill_rounds(world: RefCounted, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var gun: int = 0
	var lifetime: int = world.gun_types[gun].lifetime_ticks
	var structures: RefCounted = world.structures
	for n in ROUNDS:
		var shooter: int = rng.randi_range(0, 15) if rng.randf() < 0.9 else SimWorld.vehicle_launcher(rng.randi_range(0, 50))
		var from: Vector3
		var to: Vector3
		match n % 4:
			0, 1:
				to = world.jets[rng.randi_range(0, 15)].position + Vector3(rng.randf_range(-6.0, 6.0), rng.randf_range(-3.0, 3.0), rng.randf_range(-6.0, 6.0))
				from = to + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(30.0, 400.0)
			2:
				to = world.jets[0].position + Vector3(rng.randf_range(-3000.0, 3000.0), 0.0, rng.randf_range(-3000.0, 3000.0))
				to.y = world.terrain.height_at(to.x, to.z)
				from = to + Vector3(rng.randf_range(-300.0, 300.0), rng.randf_range(20.0, 600.0), rng.randf_range(-300.0, 300.0))
			3:
				if n % 8 == 3:
					to = structures.deck_centre + Vector3(rng.randf_range(-20.0, 20.0), rng.randf_range(-15.0, 0.0), rng.randf_range(-120.0, 120.0))
				else:
					to = world.jets[rng.randi_range(0, 15)].position + Vector3(rng.randf_range(-200.0, 200.0), rng.randf_range(-200.0, 200.0), rng.randf_range(-200.0, 200.0))
				from = to + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.2, 1.0), rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(100.0, 900.0)
		world.rounds.add(n + 1, shooter, gun, from, (to - from).normalized() * rng.randf_range(700.0, 1100.0))
		if n % 7 == 0:
			world.rounds.ages[world.rounds.ages.size() - 1] = lifetime - rng.randi_range(1, 30)


## Flies the same rounds in two worlds, one natively and one through GDScript
## alone, the GDScript ones with their drag scaled by `drag` (1 for none).
## Returns {"differ": ticks they differed on, rounds, ends or jets, byte for
## byte, "how": ends by how, "hull": ends on the carrier's hull, "native",
## "script": µs a tick}.
static func _fly_rounds(windy: bool, drag: float) -> Dictionary:
	var worlds: Array = [_rounds_world(windy), _rounds_world(windy)]
	worlds[1].rounds.use_native = false
	worlds[1].gun_types[0].drag_per_m *= drag
	for w in worlds:
		_fill_rounds(w, 6103)
	var structures: RefCounted = worlds[0].structures
	var differ: int = 0
	var how := [0, 0, 0]
	var hull: int = 0
	var spent := [0, 0]
	for t in ROUND_TICKS:
		for k in 2:
			var w: RefCounted = worlds[k]
			var froms := PackedVector3Array()
			var orientations: Array = []
			for jet in w.jets:
				froms.append(jet.position)
				orientations.append(jet.orientation)
			var t0: int = Time.get_ticks_usec()
			w.rounds.step(w, froms, orientations)
			spent[k] += Time.get_ticks_usec() - t0
			w.tick += 1
		var a: RefCounted = worlds[0].rounds
		var b: RefCounted = worlds[1].rounds
		var same: bool = var_to_bytes([a.ids, a.shooters, a.types, a.ages, a.positions, a.velocities, a.ends]) \
			== var_to_bytes([b.ids, b.shooters, b.types, b.ages, b.positions, b.velocities, b.ends])
		for j in worlds[0].jets.size():
			same = same and var_to_bytes(worlds[0].jets[j].structure) == var_to_bytes(worlds[1].jets[j].structure)
		if not same:
			differ += 1
		for e in a.ends:
			how[int(e.how)] += 1
			if int(e.how) == Rounds.End.GROUND and _on_hull(structures, e.at):
				hull += 1
	return {"differ": differ, "how": how, "hull": hull, "native": spent[0] / float(ROUND_TICKS),
		"script": spent[1] / float(ROUND_TICKS)}


## Whether a point is on the carrier's hull box (within a centimetre).
static func _on_hull(structures: RefCounted, at: Vector3) -> bool:
	var p: Vector3 = structures.deck_local(at)
	return absf(p.x) <= structures.deck_width * 0.5 + 0.01 and absf(p.z) <= structures.deck_length * 0.5 + 0.01 \
		and p.y >= structures.hull_bottom - structures.deck_centre.y - 0.01 and p.y <= 0.01


## The native rounds agree with the GDScript ones to the bit: 2,000 rounds
## flown 180 ticks in two worlds on the Front Line map, one natively and one
## through GDScript alone, calm and in a layered wind, fired at jets close by
## (two of them crashed), at the ground, at the carrier's hull and past the
## jets, from jets and vehicles: their rounds, their ends and the jets' damage
## the same byte for byte after every tick, with rounds ending in every way,
## and the native ones several times faster. Control: GDScript rounds with a
## millionth more drag differ, and are caught.
func test_native_rounds_agree() -> Dictionary:
	if Native.rounds_stepper() == null:
		return {"name": "The native rounds agree", "passed": false,
			"detail": "the native module has no rounds stepper (%s)" % Native.EXTENSION}
	var calm: Dictionary = _fly_rounds(false, 1.0)
	var windy: Dictionary = _fly_rounds(true, 1.0)
	var control: Dictionary = _fly_rounds(false, CONTROL_DRAG)
	var every_way: bool = true
	for r in [calm, windy]:
		every_way = every_way and r.how[Rounds.End.HIT] > 0 and r.how[Rounds.End.GROUND] > r.hull and r.hull > 0 \
			and r.how[Rounds.End.SPENT] > 0
	return {
		"name": "The native rounds agree",
		"passed": calm.differ == 0 and windy.differ == 0 and every_way and control.differ > 0,
		"detail": "%d rounds for %d ticks: calm, %d ticks differed (ended %d on jets, %d on the ground, %d on the hull, %d spent; natively %.2f ms a tick against %.2f in GDScript); in a layered wind, %d differed (%d, %d, %d, %d; %.2f ms against %.2f); control: GDScript rounds with a millionth more drag differed on %d ticks, caught" % [
			ROUNDS, ROUND_TICKS, calm.differ, calm.how[0], calm.how[1] - calm.hull, calm.hull, calm.how[2],
			calm.native / 1000.0, calm.script / 1000.0, windy.differ, windy.how[0], windy.how[1] - windy.hull,
			windy.hull, windy.how[2], windy.native / 1000.0, windy.script / 1000.0, control.differ],
	}


## Crews in pairs looking at the same world: the first of each pair handed the
## native view (as their base command hands it), the second not. Both waves
## of each side face each other along the canyon road, four tanks of one side
## stand on the carrier's deck, and 16 jets fly over (two crashed); the
## vehicles drive about and take cover, and one is wrecked every 40 ticks.
## first and second: the two crews' sight scripts. Returns {"differ":
## crew-ticks the pair's contacts, friends or kept contacts differed on,
## "replaced": [contacts each of the pair replaced], "contacts", "friends":
## the first's, summed over crew-ticks, "wrecked", "native", "script": ms a
## tick each looked}.
static func _looks_compared(first: GDScript, second: GDScript, foggy: bool, ticks: int) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var numbers: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var line: Array = RoadDriver.line_of(map.roads.canyon_road.points)
	var road: RefCounted = RoadDriver.new()
	road.route = line[0]
	road._along = line[1]
	var middle: float = road.length() / 2.0
	var over: Vector2 = road.point_at(middle)
	if foggy:
		var y: float = world.terrain.height_at(over.x, over.y)
		world.wind.configure_weather({"layers": [], "features": [{"type": "cloud_bank", "name": "fog",
			"centre_m": [over.x + 300.0, y + 150.0, over.y], "size_m": [1500.0, 400.0, 1500.0], "heading_deg": 30.0}]})
	var units: Array = []
	for side in 2:
		var away: float = 1.0 if side == 0 else -1.0
		var d: float = middle + away * 200.0
		for w in LOOK_WAVES:
			var members: Array = []
			for n in march.wave.size():
				var p: Vector2 = road.point_at(d)
				var heading: float = road.heading_at(d) + (PI if side == 0 else 0.0)
				p += Vector2(cos(heading), sin(heading)) * (9.0 if n % 2 == 0 else -9.0)
				members.append(world.vehicles[world.add_vehicle(march.wave[n], p.x, p.y, heading, side)])
				d += away * 30.0
			d += away * 100.0
			units.append([members, side])
	var deck: Vector3 = world.structures.deck_centre
	var on_deck: Array = []
	for n in 4:
		on_deck.append(world.vehicles[world.add_vehicle("tank", deck.x + (n - 1.5) * 6.0, deck.z + (n - 1.5) * 40.0, 0.0, 1)])
	units.append([on_deck, 1])
	var crews: Array = []
	for u in units.size():
		var members: Array = units[u][0]
		for i in members.size():
			var pair: Array = []
			for script in [first, second]:
				var sight: RefCounted = script.new().configure(members[i].id, numbers)
				sight.unit = members
				sight.phase = ((7 * u) + (i * Sight.LOOK_TICKS) / members.size()) % Sight.LOOK_TICKS
				sight.hear_m = float(hope.near_m)
				sight.strike_m = float(hope.strike_m)
				pair.append(sight)
			crews.append([pair[0], pair[1], members[i], units[u][1]])
	var sides := PackedInt32Array()
	for i in 16:
		var jet: RefCounted = JetFactory.create("light_fighter")
		var at := Vector3(over.x + (i - 8) * 400.0, 0.0, over.y + (i % 4) * 500.0 - 1000.0)
		at.y = world.terrain.height_at(at.x, at.z) + 300.0 + 120.0 * i
		jet.place(at, Vector3(220.0, 0.0, 0.0), Quaternion.IDENTITY)
		world.add_jet(jet)
		sides.append(i % 2)
		if i == 3 or i == 12:
			jet.crashed = true
	world.jet_sides = sides
	var drives: Array = []
	for k in world.vehicles.size():
		drives.append(DriveInput.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = 6104
	var out: Dictionary = {"differ": 0, "replaced": [0, 0], "contacts": 0, "friends": 0, "wrecked": 0, "smoke": 0, "native": 0.0,
		"script": 0.0, "crew_ticks": crews.size() * ticks}
	var spent := [0, 0]
	for t in ticks:
		var view: Object = Sight.view_of(world)
		for c in crews:
			var before: Array = [c[0].contacts.duplicate(), c[1].contacts.duplicate()]
			var a: int = Time.get_ticks_usec()
			c[0].view = view
			c[0].look(world, c[2], c[3])
			c[0].view = null
			var b: int = Time.get_ticks_usec()
			c[1].look(world, c[2], c[3])
			spent[0] += b - a
			spent[1] += Time.get_ticks_usec() - b
			var same: bool = var_to_bytes(c[0].contacts) == var_to_bytes(c[1].contacts) \
				and var_to_bytes(c[0].friends) == var_to_bytes(c[1].friends)
			for key in c[0].contacts:
				var kept: Array = []
				for which in 2:
					var had: bool = before[which].has(key) and c[which].contacts.has(key)
					kept.append(had and is_same(before[which][key], c[which].contacts[key]))
					if had and not kept[which]:
						out.replaced[which] += 1
				same = same and kept[0] == kept[1]
			if not same:
				out.differ += 1
			out.contacts += c[0].contacts.size()
			out.friends += c[0].friends.size()
			for which in 2:
				c[which].heard.clear()
				c[which].cheered.clear()
		for k in drives.size():
			var dr: RefCounted = drives[k]
			var phase: int = (t / 60 + k) % 4
			dr.throttle = [0.0, 0.6, 0.0, 0.4][phase]
			dr.brake = [1.0, 0.0, 1.0, 0.0][phase]
			dr.steer = sin(0.02 * t + k) * 0.5
			dr.buttons = DriveInput.COVER if phase == 2 else 0
		if t % 40 == 39:
			world.vehicles[rng.randi_range(0, world.vehicles.size() - 1)].wrecked = true
			out.wrecked += 1
		world.step([], drives)
		out.smoke = maxi(out.smoke, world.wind.smoke.columns_at(world.tick).size() / Smoke.VIEW_FIELDS)
	out.native = spent[0] / 1000.0 / ticks
	out.script = spent[1] / 1000.0 / ticks
	return out


## The native looks agree with the GDScript ones to the bit: two waves a side
## facing each other along the canyon road, tanks on the carrier's deck and 16
## jets overhead, each crew paired with a twin looking in GDScript, for 1,800
## ticks in clear air and 600 under a fog bank (the wind's cloud called
## back), with vehicles driving, taking cover and being wrecked, the wrecks'
## smoke rising among them: every
## crew-tick's contacts and friends the same byte for byte, contacts kept and
## replaced alike, and the native ones faster. A sight that changes the look
## (a crew blind to cover) looks in GDScript even handed the view, the same as
## its twin. Control: a GDScript twin that sees any distance differs, and is
## caught.
func test_native_looks_agree() -> Dictionary:
	if Native.sight_looker() == null:
		return {"name": "The native looks agree", "passed": false,
			"detail": "the native module has no sight looker (%s)" % Native.EXTENSION}
	var clear: Dictionary = _looks_compared(Sight, Sight, false, LOOK_TICKS_CLEAR)
	var fog: Dictionary = _looks_compared(Sight, Sight, true, LOOK_TICKS_FOG)
	var changed: Dictionary = _looks_compared(CoverblindSight, CoverblindSight, false, LOOK_TICKS_FOG)
	var control: Dictionary = _looks_compared(Sight, FarSightedSight, false, LOOK_TICKS_FOG)
	var fog_shows_less: bool = float(fog.contacts) / LOOK_TICKS_FOG < float(clear.contacts) / LOOK_TICKS_CLEAR
	return {
		"name": "The native looks agree",
		"passed": clear.differ == 0 and fog.differ == 0 and changed.differ == 0 and control.differ > 0
				and clear.replaced[0] > 0 and clear.replaced[0] == clear.replaced[1] and clear.contacts > 0
				and clear.friends > 0 and clear.wrecked > 0 and clear.smoke > 0 and fog.smoke > 0 and fog_shows_less \
				and clear.native < clear.script,
		"detail": "in clear air, %d crew-ticks of %d differed (contacts replaced %d and %d; %d contacts and %d friends a tick; %d wrecked, up to %d smoke columns at once; natively %.2f ms a tick against %.2f in GDScript); under fog, %d differed (%d contacts a tick); a crew blind to cover handed the view, %d; control: a GDScript twin seeing any distance differed on %d crew-ticks, caught" % [
			clear.differ, clear.crew_ticks, clear.replaced[0], clear.replaced[1], clear.contacts / LOOK_TICKS_CLEAR,
			clear.friends / LOOK_TICKS_CLEAR, clear.wrecked, clear.smoke, clear.native, clear.script, fog.differ,
			fog.contacts / LOOK_TICKS_FOG, changed.differ, control.differ],
	}


## Points over a map and close about its roads, sand, runway and deck, from a
## seed.
static func _surface_points(structures: RefCounted, terrain: RefCounted, map: Dictionary, count: int,
		seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var span_x: float = terrain.cells_x * terrain.cell_size
	var span_z: float = terrain.cells_z * terrain.cell_size
	var near: Array = []
	for road in map.get("roads", {}).values():
		for p in road.points:
			near.append(Vector2(float(p[0]), float(p[1])))
	for strip in map.get("sand", []):
		for i in strip.from_x.size():
			var z: float = float(strip.z0) + i * float(strip.dz)
			near.append(Vector2(float(strip.from_x[i]), z))
			near.append(Vector2(float(strip.to_x[i]), z))
	if structures.has_runway:
		near.append(Vector2(structures.runway_threshold.x, structures.runway_threshold.z))
	if structures.has_carrier:
		near.append(Vector2(structures.deck_centre.x, structures.deck_centre.z))
	var points: Array = []
	for n in count:
		if n % 2 == 0 or near.is_empty():
			points.append(Vector2(terrain.origin_x + rng.randf_range(-0.1, 1.1) * span_x,
				terrain.origin_z + rng.randf_range(-0.1, 1.1) * span_z))
		else:
			points.append(near[rng.randi_range(0, near.size() - 1)] + Vector2(rng.randf_range(-120.0, 120.0),
				rng.randf_range(-120.0, 120.0)))
	return points


## How many points the native surfaces answer differently from GDScript ones
## (`other`'s, or the same structures' when null), and each surface's count.
## Returns [differ, {surface: count}].
static func _surfaces_compared(structures: RefCounted, other: RefCounted, terrain: RefCounted, points: Array) -> Array:
	var reference: RefCounted = other if other != null else structures
	var differ: int = 0
	var kinds: Dictionary = {}
	for p in points:
		var here: Array = reference.walk_surface_at(p.x, p.y, terrain)
		if var_to_bytes(structures.surface_at(p.x, p.y, terrain)) != var_to_bytes(here):
			differ += 1
		kinds[here[1]] = kinds.get(here[1], 0) + 1
	return [differ, kinds]


## The native surfaces agree with structures.gd's to the bit: 60,000 points on
## the Front Line map and on the test range, all over each and close about
## their roads, sand, runways and carrier decks, every answer the same, with
## every kind of surface met; and again after the cover is set up anew with
## the roads moved, the deck moved and turned and the runway taken away, so
## the native copy keeps up with every change. Control: GDScript surfaces with
## roads 2 cm wider differ, and are caught.
func test_native_surfaces_agree() -> Dictionary:
	if Native.ground_surfaces() == null:
		return {"name": "The native surfaces agree", "passed": false,
			"detail": "the native module has no ground surfaces (%s)" % Native.EXTENSION}
	var lines: Array = []
	var passed: bool = true
	var kinds: Dictionary = {}
	for name in ["Front Line map", "test range"]:
		var front: bool = name == "Front Line map"
		var terrain: RefCounted = TestWorlds.front_line_terrain() if front else TestWorlds.test_range_terrain()
		var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP if front else TestWorlds.TEST_RANGE_MAP)
		var structures: RefCounted = Structures.new()
		structures.configure(map)
		var before: Array = _surfaces_compared(structures, null, terrain, _surface_points(structures, terrain, map, SURFACE_POINTS, 6105))
		var moved: Dictionary = map.duplicate(true)
		for road in moved.get("roads", {}).values():
			for p in road.points:
				p[0] = float(p[0]) + 7.0
		structures.cover.configure(moved)
		if structures.has_carrier:
			structures.deck_centre = structures.deck_centre + Vector3(40.0, 0.0, -25.0)
			structures.deck_forward = Vector3(0.6, 0.0, -0.8)
			structures.deck_right = structures.deck_forward.cross(Vector3.UP).normalized()
		structures.has_runway = false
		var after: Array = _surfaces_compared(structures, null, terrain, _surface_points(structures, terrain, moved, SURFACE_POINTS / 2, 6106))
		passed = passed and before[0] == 0 and after[0] == 0
		for kind in before[1]:
			kinds[kind] = true
		lines.append("on the %s %d answers differed before the changes and %d after (%s)" % [name, before[0], after[0], str(before[1])])
	# The control: GDScript surfaces whose roads are a little wider.
	var terrain: RefCounted = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var structures: RefCounted = Structures.new()
	structures.configure(map)
	var wider_map: Dictionary = map.duplicate(true)
	for road in wider_map.roads.values():
		road.width_m = float(road.width_m) + CONTROL_WIDER_M
	var wider: RefCounted = Structures.new()
	wider.configure(wider_map)
	var control: Array = _surfaces_compared(structures, wider, terrain, _surface_points(structures, terrain, map, SURFACE_POINTS, 6107))
	var every_kind: bool = kinds.has("ground") and kinds.has("road") and kinds.has("sand") and kinds.has("sea") \
		and kinds.has("runway") and kinds.has("deck")
	return {
		"name": "The native surfaces agree",
		"passed": passed and every_kind and control[0] > 0,
		"detail": "%s; control: GDScript surfaces with roads %.0f cm wider differed on %d points, caught" % [
			"; ".join(lines), CONTROL_WIDER_M * 100.0, control[0]],
	}


## Leaves a crater about each point, a bomb's, a shell's and a rocket's wide
## in turn, `wider` m wider each.
static func _add_craters(structures: RefCounted, centres: Array, wider: float) -> void:
	for i in centres.size():
		var c: Vector2 = centres[i]
		structures.craters.add(c.x, c.y, CRATER_RADII[i % CRATER_RADII.size()] + wider)


## Points about the craters, within 2 m of each one's edge, and as many again
## all over the map and about its roads, sand, runway and deck.
static func _crater_points(structures: RefCounted, terrain: RefCounted, map: Dictionary, centres: Array,
		seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var points: Array = []
	for i in centres.size():
		var reach: float = CRATER_RADII[i % CRATER_RADII.size()] + 2.0
		for n in POINTS_PER_CRATER:
			points.append(centres[i] + Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach)))
	points.append_array(_surface_points(structures, terrain, map, points.size(), seed_value + 1))
	return points


## How many points the native surfaces find a vehicle driving on differently
## from GDScript ones (other's, or the structures' own): [differ, surfaces
## met (name -> points)].
static func _drive_surfaces_compared(structures: RefCounted, other: RefCounted, terrain: RefCounted,
		points: Array) -> Array:
	var reference: RefCounted = other if other != null else structures
	var differ: int = 0
	var kinds: Dictionary = {}
	for p in points:
		var here: Array = reference.walk_drive_surface_at(p.x, p.y, terrain)
		if var_to_bytes(structures.drive_surface_at(p.x, p.y, terrain)) != var_to_bytes(here):
			differ += 1
		kinds[here[1]] = kinds.get(here[1], 0) + 1
	return [differ, kinds]


## The native craters agree with craters.gd's to the bit: on the Front Line
## map and on the test range, 2,000 craters a bomb's, a shell's or a rocket's
## wide all over each and close about their roads, sand, runways and decks,
## and the surface a vehicle drives on asked at 16,000 points, half of them
## within 2 m of a crater's edge, every answer the same, with a crater met
## and the roads, sand, runway and deck winning over a crater on them where
## they should; again after 2,000 more are left, handed over one at a time;
## and again after the craters are set anew from the world's state with only
## the first 1,000, so the native copy keeps up with every change. Control:
## GDScript craters 2 cm wider differ, and are caught.
func test_native_craters_agree() -> Dictionary:
	if Native.ground_surfaces() == null:
		return {"name": "The native craters agree", "passed": false,
			"detail": "the native module has no ground surfaces (%s)" % Native.EXTENSION}
	var lines: Array = []
	var passed: bool = true
	var met: Dictionary = {}
	for name in ["Front Line map", "test range"]:
		var front: bool = name == "Front Line map"
		var terrain: RefCounted = TestWorlds.front_line_terrain() if front else TestWorlds.test_range_terrain()
		var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP if front else TestWorlds.TEST_RANGE_MAP)
		var structures: RefCounted = Structures.new()
		structures.configure(map)
		var native: bool = structures.native_surfaces(terrain.get("_walker")) != null
		var centres: Array = _surface_points(structures, terrain, map, 2 * CRATERS, 6301 if front else 6302)
		_add_craters(structures, centres.slice(0, CRATERS), 0.0)
		var first: Array = _drive_surfaces_compared(structures, null, terrain,
			_crater_points(structures, terrain, map, centres.slice(0, CRATERS), 6303))
		_add_craters(structures, centres.slice(CRATERS), 0.0)
		var more: Array = _drive_surfaces_compared(structures, null, terrain,
			_crater_points(structures, terrain, map, centres, 6305))
		var fewer: RefCounted = Craters.new()
		for i in CRATERS / 2:
			fewer.add(centres[i].x, centres[i].y, CRATER_RADII[i % CRATER_RADII.size()])
		var state := PackedFloat64Array()
		fewer.write_state(state)
		structures.craters.read_state(state, 0)
		var anew: Array = _drive_surfaces_compared(structures, null, terrain,
			_crater_points(structures, terrain, map, centres, 6307))
		passed = passed and native and first[0] == 0 and more[0] == 0 and anew[0] == 0 \
			and structures.craters.count() == CRATERS / 2
		for kinds in [first[1], more[1], anew[1]]:
			for kind in kinds:
				met[kind] = true
		lines.append("on the %s %d, %d and %d answers differed (%s)%s" % [name, first[0], more[0], anew[0],
			str(more[1]), "" if native else ", but the native surfaces weren't used"])
	# The control: GDScript craters a little wider.
	var terrain: RefCounted = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var structures: RefCounted = Structures.new()
	structures.configure(map)
	var wider: RefCounted = Structures.new()
	wider.configure(map)
	var centres: Array = _surface_points(structures, terrain, map, CRATERS, 6309)
	_add_craters(structures, centres, 0.0)
	_add_craters(wider, centres, CONTROL_CRATER_WIDER_M)
	var control: Array = _drive_surfaces_compared(structures, wider, terrain,
		_crater_points(structures, terrain, map, centres, 6310))
	var every_kind: bool = met.has("crater") and met.has("ground") and met.has("road") and met.has("sand") \
		and met.has("sea") and met.has("runway") and met.has("deck")
	return {
		"name": "The native craters agree",
		"passed": passed and every_kind and control[0] > 0,
		"detail": "%s; control: GDScript craters %.0f cm wider differed on %d points, caught" % [
			"; ".join(lines), CONTROL_CRATER_WIDER_M * 100.0, control[0]],
	}


## A world on a map with vehicles of every kind spread over it, on roads,
## sand, open ground, hills, the runway and the carrier's deck, a few at the
## sea's edge facing out to sea and a few in the sea. With `in_gdscript` every
## vehicle drives in GDScript; `heavier` scales their mass. Returns [the
## world, which vehicles face the sea].
static func _drive_world(front: bool, in_gdscript: bool, heavier: float) -> Array:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain() if front else TestWorlds.test_range_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP if front else TestWorlds.TEST_RANGE_MAP)
	world.structures.configure(map)
	var points: Array = _surface_points(world.structures, world.terrain, map, DRIVE_VEHICLES * 12, 6201 if front else 6202)
	var kinds: Array = ["tank", "scout_car", "anti_air_vehicle", "supply_truck"]
	var per_surface: Dictionary = {}
	var seaward: Array = []
	var in_sea: int = 0
	for p in points:
		if world.vehicles.size() >= DRIVE_VEHICLES:
			break
		var surface: String = world.structures.walk_surface_at(p.x, p.y, world.terrain)[1]
		var heading: float = fmod(p.x * 0.37 + p.y * 0.11, TAU) - PI
		var to_sea: bool = false
		if surface == "sea":
			if in_sea >= 4:
				continue
			in_sea += 1
		elif seaward.size() < 8:
			for d in 8:
				var h: float = d * TAU / 8.0 - PI
				if world.structures.walk_surface_at(p.x + sin(h) * 40.0, p.y - cos(h) * 40.0, world.terrain)[1] == "sea":
					heading = h
					to_sea = true
					break
		if not to_sea and surface != "sea" and per_surface.get(surface, 0) >= DRIVE_VEHICLES / 3:
			continue
		per_surface[surface] = per_surface.get(surface, 0) + 1
		var k: int = world.add_vehicle(kinds[world.vehicles.size() % 4], p.x, p.y, heading, world.vehicles.size() % 2)
		if to_sea:
			seaward.append(k)
	# A wreck in the way of every seventh vehicle, 12 m ahead and turned a
	# little across its way.
	var drivers: int = world.vehicles.size()
	for k in drivers:
		if k % 7 != 3:
			continue
		var v: RefCounted = world.vehicles[k]
		var w: int = world.add_vehicle("tank", v.ground_x + sin(v.heading) * 12.0, v.ground_z - cos(v.heading) * 12.0,
			v.heading + 0.3, 1)
		world.vehicles[w].take_hit(1.0e9)
		world.vehicles[w].set_meta("planted", true)
	# Craters in the way of every third vehicle, one under where it starts
	# and three more ahead: a bomb's for every sixth, a shell's for the rest.
	for k in drivers:
		if k % 3 != 1:
			continue
		var v: RefCounted = world.vehicles[k]
		for n in 4:
			var radius: float = 6.0 if k % 6 == 1 else 1.0 + 0.5 * n
			world.structures.craters.add(v.ground_x + sin(v.heading) * 12.0 * n,
				v.ground_z - cos(v.heading) * 12.0 * n, radius)
	for v in world.vehicles:
		if in_gdscript:
			v._drive_parts_changed = 1
		v.mass = v.mass * heavier
	return [world, seaward]


## Drives a world's vehicles a tick on controls that start, stop, brake,
## turn, reverse and hold cover, digging in some; every ninth stays put
## holding cover and digging in all the while, and those facing the sea drive
## straight at it.
static func _drive_tick(world: RefCounted, seaward: Array, drives: Array, t: int) -> void:
	for k in drives.size():
		var d: RefCounted = drives[k]
		var phase: int = (t / 120 + k) % 5
		d.throttle = [0.0, 0.7, 1.0, -0.5, 0.0][phase]
		d.brake = [1.0, 0.0, 0.0, 0.0, 0.3][phase]
		d.steer = sin(0.01 * t + k) if phase != 0 else 0.0
		d.buttons = DriveInput.COVER | (DriveInput.DIG if k % 3 == 0 else 0) if phase == 0 else 0
		if k % 9 == 4:
			d.throttle = 0.0
			d.brake = 1.0
			d.steer = 0.0
			d.buttons = DriveInput.COVER | DriveInput.DIG
		if seaward.has(k):
			d.throttle = 1.0
			d.brake = 0.0
			d.steer = 0.0
	world.step([], drives)


## Drives twin worlds side by side and counts the vehicle-ticks whose state
## differs. Returns [differ, surfaces driven on (name -> vehicle-ticks),
## flooded, most covered share, µs the first world's steps took, µs the
## second's].
static func _drives_compared(a: Array, b: Array) -> Array:
	var drives: Array = []
	for k in a[0].vehicles.size():
		drives.append(DriveInput.new())
	var differ: int = 0
	var surfaces: Dictionary = {}
	var most_covered: float = 0.0
	var spent_a: int = 0
	var spent_b: int = 0
	for t in DRIVE_TICKS:
		var start: int = Time.get_ticks_usec()
		_drive_tick(a[0], a[1], drives, t)
		var middle: int = Time.get_ticks_usec()
		_drive_tick(b[0], b[1], drives, t)
		spent_a += middle - start
		spent_b += Time.get_ticks_usec() - middle
		for k in a[0].vehicles.size():
			var va: RefCounted = a[0].vehicles[k]
			var state_a := PackedFloat64Array()
			var state_b := PackedFloat64Array()
			va.write_state(state_a)
			b[0].vehicles[k].write_state(state_b)
			if state_a != state_b:
				differ += 1
			most_covered = maxf(most_covered, va.covered)
			if t % 10 == 0 and not va.wrecked:
				var on: String = a[0].structures.walk_drive_surface_at(va.ground_x, va.ground_z, a[0].terrain)[1]
				surfaces[on] = surfaces.get(on, 0) + 1
				var wrecks: RefCounted = a[0].structures.wrecks
				for w in wrecks.near(va.ground_x, va.ground_z, va.half.length()):
					if wrecks.overlaps(w, va.ground_x, va.ground_z, sin(va.heading), cos(va.heading), va.half.x + 0.5,
							va.half.z + 0.5):
						surfaces["against a wreck"] = surfaces.get("against a wreck", 0) + 1
						break
	var flooded: int = 0
	for v in a[0].vehicles:
		if v.wrecked and not v.has_meta("planted"):
			flooded += 1
	return [differ, surfaces, flooded, most_covered, spent_a, spent_b]


## The native drive agrees with vehicle.gd's to the bit: 120 vehicles of
## every kind on the Front Line map and on the test range, on roads, sand,
## open ground, hills, the runway, the carrier's deck and through craters
## bombs and shells left, some up against wrecks in their way, driven 1,500
## ticks
## on controls that start, stop, brake, turn, reverse and take cover, some
## settling hull-down and digging in, some driving into the sea and some
## starting in it, every vehicle's state the
## same every tick as their twins' driving in GDScript. Control: GDScript
## vehicles a millionth heavier differ, and are caught.
func test_native_drive_agrees() -> Dictionary:
	if Native.vehicle_drive() == null:
		return {"name": "The native drive agrees", "passed": false,
			"detail": "the native module has no vehicle drive (%s)" % Native.EXTENSION}
	var lines: Array = []
	var passed: bool = true
	var met: Dictionary = {}
	var faster: Array = []
	for name in ["Front Line map", "test range"]:
		var front: bool = name == "Front Line map"
		var native: Array = _drive_world(front, false, 1.0)
		var native_count: int = 0
		for v in native[0].vehicles:
			if v._native_ground(native[0]) != null:
				native_count += 1
		var compared: Array = _drives_compared(native, _drive_world(front, true, 1.0))
		passed = passed and compared[0] == 0 and native_count == native[0].vehicles.size()
		for on in compared[1]:
			met[on] = true
		faster.append(float(compared[5]) / maxf(float(compared[4]), 1.0))
		lines.append("on the %s %d of %d vehicle-ticks differed (%d of %d vehicles driving natively; on %s; %d flooded, covered up to %.3f of their height)" % [
			name, compared[0], DRIVE_TICKS * native[0].vehicles.size(), native_count, native[0].vehicles.size(),
			str(compared[1]), compared[2], compared[3]])
		passed = passed and compared[2] > 0 and compared[3] > float(native[0]._cover_numbers.hull_down_share)
	var control: Array = _drives_compared(_drive_world(true, false, 1.0), _drive_world(true, true, CONTROL_HEAVIER))
	var every_kind: bool = met.has("ground") and met.has("road") and met.has("sand") and met.has("runway") \
		and met.has("deck") and met.has("crater") and met.has("against a wreck")
	return {
		"name": "The native drive agrees",
		"passed": passed and every_kind and control[0] > 0,
		"detail": "%s; the worlds stepped %.1fx and %.1fx faster driving natively; control: GDScript vehicles a millionth heavier differed on %d vehicle-ticks, caught" % [
			"; ".join(lines), faster[0], faster[1], control[0]],
	}


## A world with road drivers on the Front Line map's three roads: every kind
## of vehicle, on the line and out on verges either side, half on a line
## shared with the others and half on their own, some following the one in
## front, some told to stop at a line and some facing back the way the road
## runs, so they turn about. With `in_gdscript` every driver works its
## controls in GDScript; `aim` scales how far ahead they aim. Returns [the
## world, its drivers].
static func _drivers_world(in_gdscript: bool, aim: float) -> Array:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var kinds: Array = ["tank", "scout_car", "anti_air_vehicle", "supply_truck"]
	var drivers: Array = []
	for road_name in ["canyon_road", "coast_road", "plain_road"]:
		var points: Array = map.roads[road_name].points
		var line: Array = RoadDriver.line_of(points)
		var probe: RefCounted = RoadDriver.new()
		probe.route = line[0]
		probe._along = line[1]
		for n in DRIVERS_PER_ROAD:
			var d: float = 300.0 + n * 45.0
			var p: Vector2 = probe.point_at(d)
			var heading: float = probe.heading_at(d)
			var lane: float = [0.0, 9.0, -9.0][n % 3]
			p += Vector2(cos(heading), sin(heading)) * lane
			if n % 8 == 7:
				heading = wrapf(heading + PI, -PI, PI)
			var k: int = world.add_vehicle(kinds[n % 4], p.x, p.y, heading, 0)
			var driver: RefCounted = RoadDriver.new()
			if n % 2 == 0:
				driver.follow_line(line, world.vehicles[k])
			else:
				driver.follow(points, world.vehicles[k])
			driver.lane = lane
			driver.speed = 6.0 + (n % 5) * 2.0
			driver.aim_seconds = driver.aim_seconds * aim
			if n % 4 == 1 and n > 0:
				driver.leader = world.vehicles[k - 1]
				driver.leader_driver = drivers[drivers.size() - 1]
				driver.gap = 25.0
			if n % 6 == 5:
				driver.stop_at = driver.along + 400.0
			if in_gdscript:
				driver._parts_changed = 1
			drivers.append(driver)
	return [world, drivers]


## Drives twin worlds of road drivers side by side: at 700 ticks they change
## speed, and at 900 every fifth pulls off the road. Counts the driver-ticks
## whose controls, place along the route or vehicle's state differ. Returns
## [differ, driver-ticks turning about, driver-ticks following, µs the first
## world's drivers took, µs the second's].
static func _drivers_compared(a: Array, b: Array) -> Array:
	var differ: int = 0
	var about: int = 0
	var following: int = 0
	var spent_a: int = 0
	var spent_b: int = 0
	for t in DRIVER_TICKS:
		var sides: Array = [a, b]
		var controls: Array = [[], []]
		for s in 2:
			var world: RefCounted = sides[s][0]
			var drivers: Array = sides[s][1]
			for i in drivers.size():
				if t == 700:
					drivers[i].speed = 14.0 - drivers[i].speed * 0.5
				if t == 900 and i % 5 == 3:
					drivers[i].pull_off(world.vehicles[i], 1.0 if i % 2 == 0 else -1.0, 12.0)
			var start: int = Time.get_ticks_usec()
			var drives: Array = []
			for i in drivers.size():
				var dr: RefCounted = drivers[i].control(world.vehicles[i])
				drives.append(dr)
				controls[s].append([dr.throttle, dr.brake, dr.steer, drivers[i].along, drivers[i]._segment,
					drivers[i]._trim])
			var took: int = Time.get_ticks_usec() - start
			if s == 0:
				spent_a += took
			else:
				spent_b += took
			world.step([], drives)
		for i in controls[0].size():
			var va := PackedFloat64Array()
			var vb := PackedFloat64Array()
			a[0].vehicles[i].write_state(va)
			b[0].vehicles[i].write_state(vb)
			if controls[0][i] != controls[1][i] or va != vb:
				differ += 1
			if controls[0][i][2] == 1.0 or controls[0][i][2] == -1.0:
				about += 1
			if a[1][i].leader != null:
				following += 1
	return [differ, about, following, spent_a, spent_b]


## The native road drivers agree with road_driver.gd's to the bit: 24 drivers
## on each of the Front Line map's three roads, of every kind, on the line and
## on verges, following others, stopping at lines and turning about, changing
## speed and pulling off the road, driven 1,500 ticks, every driver's controls
## and place along its route and every vehicle's state the same every tick as
## their twins' working in GDScript. Control: GDScript drivers aiming a
## millionth farther ahead differ, and are caught.
func test_native_drivers_agree() -> Dictionary:
	if Native.route_follower() == null:
		return {"name": "The native drivers agree", "passed": false,
			"detail": "the native module has no route follower (%s)" % Native.EXTENSION}
	var native: Array = _drivers_world(false, 1.0)
	var native_count: int = 0
	for driver in native[1]:
		if driver._follows_natively():
			native_count += 1
	var compared: Array = _drivers_compared(native, _drivers_world(true, 1.0))
	var control: Array = _drivers_compared(_drivers_world(false, 1.0), _drivers_world(true, CONTROL_AIM))
	var count: int = native[1].size()
	return {
		"name": "The native drivers agree",
		"passed": compared[0] == 0 and native_count == count and compared[1] > 0 and compared[2] > 0 and control[0] > 0,
		"detail": "%d of %d driver-ticks differed (%d of %d drivers working natively; %d driver-ticks hard over, %d following); the drivers took %.1fx less time natively; control: GDScript drivers aiming a millionth farther ahead differed on %d driver-ticks, caught" % [
			compared[0], DRIVER_TICKS * count, native_count, count, compared[1], compared[2],
			float(compared[4]) / maxf(float(compared[3]), 1.0), control[0]],
	}


## How many points about the Front Line map's roads a native road driver puts
## at a different place along the route, or segment, than one finding it in
## GDScript with its grid, with the GDScript points moved `moved` m (0 for
## none): on the road, beside it, and out to 5 km off. Returns [differ,
## points, µs natively, µs in GDScript].
static func _nearest_compared(moved: float) -> Array:
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6301
	var differ: int = 0
	var total: int = 0
	var native_us: int = 0
	var gdscript_us: int = 0
	for name in map.roads:
		var points: Array = map.roads[name].points
		var line: Array = RoadDriver.line_of(points)
		var native: RefCounted = RoadDriver.new()
		var here: RefCounted = RoadDriver.new()
		for driver in [native, here]:
			driver.route = line[0]
			driver._along = line[1]
		here._parts_changed = 1
		for n in NEAREST_POINTS:
			var p: Array = points[rng.randi_range(0, points.size() - 1)]
			var off: float = [0.0, 9.0, 40.0, 600.0, 5000.0][n % 5]
			var q := Vector2(float(p[0]), float(p[1])) + Vector2.from_angle(rng.randf() * TAU) * off * rng.randf()
			var t0: int = Time.get_ticks_usec()
			var a: float = native.nearest_along(q)
			var t1: int = Time.get_ticks_usec()
			var b: float = here.nearest_along(q + Vector2(moved, 0.0))
			gdscript_us += Time.get_ticks_usec() - t1
			native_us += t1 - t0
			total += 1
			if a != b or native._segment != here._segment:
				differ += 1
	return [differ, total, native_us, gdscript_us]


## The native nearest point along a route agrees with road_driver.gd's grid to
## the bit: 20,000 points about each of the Front Line map's roads, on them,
## beside them and out to 5 km off, every distance along and segment the
## same. Control: GDScript points a millimetre away differ, and are caught.
func test_native_nearest_agrees() -> Dictionary:
	if Native.route_follower() == null:
		return {"name": "The native nearest point agrees", "passed": false,
			"detail": "the native module has no route follower (%s)" % Native.EXTENSION}
	var compared: Array = _nearest_compared(0.0)
	var control: Array = _nearest_compared(CONTROL_MOVED_M)
	return {
		"name": "The native nearest point agrees",
		"passed": compared[0] == 0 and control[0] > 0,
		"detail": "%d of %d points differed, at %.2f µs a point natively against %.2f with the grid in GDScript; control: points %.0f mm away differed on %d, caught" % [
			compared[0], compared[1], float(compared[2]) / compared[1], float(compared[3]) / compared[1],
			CONTROL_MOVED_M * 1000.0, control[0]],
	}
