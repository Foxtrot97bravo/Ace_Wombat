## Prototype missions, Front Line's navy, its fleet: the carrier group sails
## in its rings, laid out from the fleet data, its escorts keeping station by
## their helmsmen.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const HelmlessFleet = preload("res://tests/controls/helmless_fleet.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_carrier_group_holds_its_rings",
]

const FLEET_FILE: String = "res://data/naval/fleet.json"
## Every station in open water at least this far from land; the picket out
## ahead within this many degrees of the way to the enemy's airbase.
const CLEAR_OF_LAND_M: float = 500.0
const AHEAD_WITHIN_DEG: float = 45.0
## Held this long from where they're put, each escort must stay within
## HOLD_M of its station; then each is pushed PUSHED_M off it, turned across,
## and must be back on it, stopped, within RETURN_SECONDS.
const HOLD_SECONDS: int = 600
const HOLD_M: float = 60.0
const PUSHED_M: float = 1000.0
const RETURN_SECONDS: int = 900


## Whether any land lies within `reach` metres of a point (searched on rings
## every 25 m, 72 ways).
static func _land_near(world: RefCounted, p: Vector2, reach: float) -> bool:
	var r: float = 0.0
	while r <= reach:
		for a in 72:
			var q: Vector2 = p + Vector2.from_angle(a * TAU / 72.0) * r
			if world.terrain.height_at(q.x, q.y) > 0.0:
				return true
		r += 25.0
	return false


## Puts the carrier group to sea with a fleet from a script, holds it, then
## pushes every escort off its station and lets it come back. Returns
## {"distances": each escort's distance from the carrier, "clear": whether
## every station is in open water clear of land, "picket_off_deg": how far
## the picket's bearing is from the way to the enemy airbase, "picket_out":
## whether the picket is the farthest out, "held": the farthest any escort
## strayed while held, "back": seconds until every pushed escort was back on
## its station and stopped, -1 if not all were}.
static func _group(script: GDScript) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var fleet: RefCounted = script.new().configure_group(world, DataFiles.load_json(FLEET_FILE), map, 1)
	var carrier: RefCounted = world.vehicles[fleet.carrier]
	var at := Vector2(carrier.ground_x, carrier.ground_z)
	var out: Dictionary = {"distances": [], "clear": true, "picket_off_deg": 0.0, "picket_out": true, "held": 0.0, "back": -1.0}
	var farthest: float = 0.0
	for i in range(1, fleet.ships.size()):
		var ship: RefCounted = world.vehicles[fleet.ships[i]]
		var d: float = at.distance_to(Vector2(ship.ground_x, ship.ground_z))
		out.distances.append(d)
		out.clear = out.clear and not _land_near(world, Vector2(ship.ground_x, ship.ground_z), CLEAR_OF_LAND_M)
		farthest = maxf(farthest, d)
	var picket: RefCounted = world.vehicles[fleet.ships[fleet.ships.size() - 1]]
	out.picket_out = at.distance_to(Vector2(picket.ground_x, picket.ground_z)) >= farthest
	var airbase: Array = map.front_line.airbase.centre
	var to_enemy: Vector2 = Vector2(float(airbase[0]), float(airbase[2])) - at
	var to_picket: Vector2 = Vector2(picket.ground_x, picket.ground_z) - at
	out.picket_off_deg = rad_to_deg(absf(to_enemy.angle_to(to_picket)))
	var drives: Array = []
	drives.resize(world.vehicles.size())
	for t in HOLD_SECONDS * 120:
		fleet.control(world, drives)
		world.step([], drives)
		for i in range(1, fleet.ships.size()):
			var ship: RefCounted = world.vehicles[fleet.ships[i]]
			out.held = maxf(out.held, Vector2(ship.ground_x, ship.ground_z).distance_to(_station(fleet, world, i)))
	for i in range(1, fleet.ships.size()):
		var ship: RefCounted = world.vehicles[fleet.ships[i]]
		var away: Vector2 = Vector2.from_angle(i * 2.4) * PUSHED_M
		ship.place(world, ship.ground_x + away.x, ship.ground_z + away.y, wrapf(ship.heading + PI * 0.5, -PI, PI))
	for t in RETURN_SECONDS * 120:
		fleet.control(world, drives)
		world.step([], drives)
		var all_back: bool = true
		for i in range(1, fleet.ships.size()):
			var ship: RefCounted = world.vehicles[fleet.ships[i]]
			var gap: float = Vector2(ship.ground_x, ship.ground_z).distance_to(_station(fleet, world, i))
			all_back = all_back and gap <= HOLD_M and absf(ship.speed) < 1e-6
		if all_back:
			out.back = (t + 1) / 120.0
			break
	return out


## Where the fleet's i-th ship's station is now.
static func _station(fleet: RefCounted, world: RefCounted, i: int) -> Vector2:
	var group: Dictionary = DataFiles.load_json(FLEET_FILE).carrier_group
	var escorts: Array = group.inner_ring + group.outer_ring + [group.picket]
	var escort: Array = escorts[i - 1]
	return Fleet.station_of(world.vehicles[fleet.carrier], float(escort[1]), float(escort[2]))


## The carrier group holds its rings: on the Front Line map the carrier holds
## its spot with two destroyers in an inner ring 1.5 km out on its beams,
## three in an outer ring about 3 km out, and a picket destroyer the farthest
## out, toward the enemy's airbase, every station in open water at least 500
## m from land. Held 10 minutes, no escort strays 60 m from its station; each
## pushed 1 km off it and turned across, every one is back on it and stopped
## within 15 minutes. Control: a fleet with no one at its escorts' helms
## leaves them where they were pushed, and is caught.
func test_carrier_group_holds_its_rings() -> Dictionary:
	var result: Dictionary = _group(Fleet)
	var control: Dictionary = _group(HelmlessFleet)
	var distances: Array = []
	for d in result.distances:
		distances.append("%.0f" % d)
	var passed: bool = result.clear and result.picket_out and result.picket_off_deg <= AHEAD_WITHIN_DEG \
			and result.held <= HOLD_M and result.back >= 0.0
	return {
		"name": "The carrier group holds its rings",
		"passed": passed and control.back < 0.0,
		"detail": "escorts %s m from the carrier (inner ring, outer ring, picket), every station %s; the picket the farthest out, %.0f° off the way to the enemy's airbase; held %d s, none strayed more than %.1f m; pushed %.0f m off and turned across, all were back and stopped in %.0f s; control: a fleet with no one at the helm %s, caught" % [
			", ".join(distances), "clear of land by at least %.0f m" % CLEAR_OF_LAND_M if result.clear else "NOT clear of land",
			result.picket_off_deg, HOLD_SECONDS, result.held, PUSHED_M, result.back,
			"never had them back" if control.back < 0.0 else "had them back"],
	}
