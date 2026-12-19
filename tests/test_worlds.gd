## Standard worlds for gate tests. Every test builds its world here, so when a
## later stage replaces a body (Stage 2 swaps in the flight solver), every
## earlier test reruns against the new body automatically.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const Terrain = preload("res://sim/world/terrain.gd")

const TEST_RANGE_TERRAIN: String = "res://data/terrain/test_range.terrain"

static var _test_range_terrain: RefCounted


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


## A test range world with `count` jets of the default airframe, spaced 500 m
## apart at 3,000 m over the airfield, flying north at 200 m/s.
static func jets(count: int) -> RefCounted:
	var world: RefCounted = test_range()
	for i in count:
		var jet: RefCounted = JetFactory.create()
		jet.place(Vector3(i * 500.0, 3000.0, 0.0), Vector3(0.0, 0.0, -200.0), Quaternion.IDENTITY)
		world.add_jet(jet)
	return world
