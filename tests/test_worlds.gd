## Standard worlds for gate tests. Every test builds its world here, so when a
## later stage replaces a body (Stage 2 swaps in the flight solver), every
## earlier test reruns against the new body automatically.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")

const TEST_RANGE_TERRAIN: String = "res://data/terrain/test_range.terrain"
const TEST_RANGE_MAP: String = "res://data/maps/test_range.json"
const FRONT_LINE_TERRAIN: String = "res://data/terrain/front_line.terrain"
const FRONT_LINE_MAP: String = "res://data/maps/front_line.json"

static var _test_range_terrain: RefCounted
static var _front_line_terrain: RefCounted


## The Front Line map's terrain, loaded once and shared.
static func front_line_terrain() -> RefCounted:
	if _front_line_terrain == null:
		_front_line_terrain = Terrain.new()
		_front_line_terrain.load_file(FRONT_LINE_TERRAIN)
	return _front_line_terrain


## An empty world on the Front Line map: its terrain, and its structures and
## ground cover (the runway, the carrier, the roads and the sand).
static func front_line() -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = front_line_terrain()
	world.structures.configure(DataFiles.load_json(FRONT_LINE_MAP))
	return world


## The test range's terrain, loaded once and shared: terrain never changes.
static func test_range_terrain() -> RefCounted:
	if _test_range_terrain == null:
		_test_range_terrain = Terrain.new()
		_test_range_terrain.load_file(TEST_RANGE_TERRAIN)
	return _test_range_terrain


## An empty world over the test range terrain.
static func test_range() -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = test_range_terrain()
	return world


## The test range with its structures: the runway and the carrier.
static func airfield() -> RefCounted:
	var world: RefCounted = test_range()
	world.structures.configure(DataFiles.load_json(TEST_RANGE_MAP))
	return world


## A test range world with `count` jets of the default airframe, spaced 500 m
## apart at 3,000 m over the airfield, flying north at 200 m/s.
static func jets(count: int) -> RefCounted:
	var world: RefCounted = test_range()
	for i in count:
		var jet: RefCounted = JetFactory.create()
		jet.place(Vector3(i * 500.0, 3000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion(Vector3.RIGHT, deg_to_rad(3.0)))
		world.add_jet(jet)
		jet.measure(world)
	return world


## Open air: one jet with the ground 10 km below sea level, so tests can fly
## in sea-level air with nothing to hit. The jet starts in level flight at a
## speed, nose up by the angle of attack that holds 1 G, engine at the given
## throttle state.
static func open_air(airframe: Variant, altitude: float, speed: float, full_afterburner: bool = true) -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(-10000.0)
	var jet: RefCounted = airframe if airframe is RefCounted else JetFactory.create(String(airframe))
	jet.place(Vector3(0.0, altitude, 0.0), Vector3(0.0, 0.0, -speed), Quaternion.IDENTITY)
	world.add_jet(jet)
	jet.measure(world)
	var lift_needed: float = jet.mass * 9.80665 / maxf(jet.dynamic_pressure * jet.wing_area, 1.0)
	var a: float = 0.0
	while a < 20.0 and jet.lift.at(a) * jet.lift_mach.at(jet.mach) < lift_needed:
		a += 0.05
	# Placed again nose up by that angle of attack, so the fly-by-wire starts
	# from it too rather than from the level nose it was placed with first.
	jet.place(Vector3(0.0, altitude, 0.0), Vector3(0.0, 0.0, -speed), Quaternion(Vector3.RIGHT, deg_to_rad(a)))
	if full_afterburner:
		jet.core_spool = 1.0
		jet.afterburner = 1.0
	jet.measure(world)
	return world
