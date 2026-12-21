## Prototype missions, Front Line's navy, its helmsmen: they sail ships
## through their controls only, along a route to its end, or keeping station
## on a guide ship, holding its spot or sailing.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Helmsman = preload("res://sim/pilots/helmsman.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const EndAimingHelmsman = preload("res://tests/controls/end_aiming_helmsman.gd")
const NeverStoppingHelmsman = preload("res://tests/controls/never_stopping_helmsman.gd")
const GapKeepingHelmsman = preload("res://tests/controls/gap_keeping_helmsman.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_helmsmen_sail_routes",
	"test_helmsmen_keep_station_on_a_still_ship",
	"test_helmsmen_keep_station_on_a_moving_ship",
]

const KNOT: float = 1852.0 / 3600.0
## The route test: each kind sails the supply lane at its cruising speed, and
## must keep within LANE_M of it and stop within END_M of its end.
const ROUTE_KINDS: Array = [["destroyer", 16.0], ["patrol_boat", 20.0], ["landing_craft", 9.0], ["supply_ship", 14.0]]
const LANE_M: float = 25.0
const END_M: float = 30.0
## The still-station test: five destroyers take stations around a carrier
## holding its spot, from 2 to 7 km away, within STILL_SECONDS: an inner ring
## 1,500 m out on its beams, and an outer ring 3,000 m out ahead and astern
## on its quarters. They must be stopped within HOLD_M of their stations.
const CARRIER_AT := Vector2(-15500.0, 1500.0)
const STATIONS: Array = [[1500.0, 0.0], [-1500.0, 0.0], [0.0, 3000.0], [2600.0, -1500.0], [-2600.0, -1500.0]]
const STARTS: Array = [[-14000.0, 5000.0], [-17000.0, -2000.0], [-16500.0, 5500.0], [-13800.0, -1000.0], [-17200.0, 3000.0]]
const STILL_SECONDS: int = 1200
const HOLD_M: float = 60.0
## The moving-station test: the supply ship sails the supply lane at 14 kn
## with a destroyer 1,000 m ahead and a patrol boat 600 m out on each beam,
## each starting GAP_M behind its station. After FORM_SECONDS, while the
## supply ship sails, each must keep within KEEP_SHARE of its distance from
## the supply ship of its station.
const ESCORTS: Array = [["destroyer", 0.0, 1000.0], ["patrol_boat", 600.0, 0.0], ["patrol_boat", -600.0, 0.0]]
const GAP_M: float = 1500.0
const FORM_SECONDS: int = 300
const KEEP_SHARE: float = 0.25


static func _world() -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	world.structures.configure(DataFiles.load_json(TestWorlds.FRONT_LINE_MAP))
	return world


static func _lane() -> Array:
	return DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).front_line.supply_lane


## How far a point is from a route of [x, z] points.
static func _off(p: Vector2, points: Array) -> float:
	var best: float = INF
	for i in points.size() - 1:
		var a := Vector2(float(points[i][0]), float(points[i][1]))
		var b := Vector2(float(points[i + 1][0]), float(points[i + 1][1]))
		var t: float = clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a.lerp(b, t)))
	return best


## A ship of a kind sails the supply lane at a speed, by a helmsman from a
## script, from its start facing along it, until it has stopped (or an hour
## has gone). Returns {"off": the farthest it strayed from the lane, "end":
## how far from the lane's end it stopped, "stopped", "seconds"}.
static func _sail_lane(script: GDScript, kind: String, knots: float) -> Dictionary:
	var lane: Array = _lane()
	var a := Vector2(float(lane[0][0]), float(lane[0][1]))
	var b := Vector2(float(lane[1][0]), float(lane[1][1]))
	var world: RefCounted = _world()
	var k: int = world.add_ship(kind, a.x, a.y, atan2(b.x - a.x, -(b.y - a.y)))
	var ship: RefCounted = world.vehicles[k]
	var helm: RefCounted = script.new()
	helm.speed = knots * KNOT
	helm.sail_route(lane, ship)
	var off: float = 0.0
	var moved: bool = false
	var seconds: float = 0.0
	for t in 3600 * 120:
		world.step([], [helm.control(ship)])
		off = maxf(off, _off(Vector2(ship.ground_x, ship.ground_z), lane))
		moved = moved or ship.speed > 1.0
		if moved and absf(ship.speed) < 1e-6:
			seconds = (t + 1) / 120.0
			break
	var end := Vector2(float(lane[lane.size() - 1][0]), float(lane[lane.size() - 1][1]))
	return {"off": off, "end": Vector2(ship.ground_x, ship.ground_z).distance_to(end), "stopped": seconds > 0.0,
		"seconds": seconds}


## Helmsmen sail routes: a destroyer, a patrol boat, a landing craft and the
## supply ship each sail the supply lane at their cruising speeds, never more
## than 25 m off it, and stop within 30 m of its end. Control: a helmsman
## that sails straight for the end from the start strays from the lane, and
## is caught.
func test_helmsmen_sail_routes() -> Dictionary:
	var lines: Array = []
	var passed: bool = true
	for entry in ROUTE_KINDS:
		var run: Dictionary = _sail_lane(Helmsman, entry[0], entry[1])
		passed = passed and run.off <= LANE_M and run.end <= END_M and run.stopped
		lines.append("%s at %.0f kn at most %.1f m off, stopped %.1f m from its end after %.0f s" % [
			entry[0], entry[1], run.off, run.end, run.seconds])
	var control: Dictionary = _sail_lane(EndAimingHelmsman, "destroyer", 16.0)
	return {
		"name": "Helmsmen sail routes",
		"passed": passed and control.off > LANE_M,
		"detail": "along the %.1f km supply lane: %s; control: a helmsman sailing straight from its start for the end strayed %.0f m from the lane, caught" % [
			_lane_length() / 1000.0, "; ".join(lines), control.off],
	}


static func _lane_length() -> float:
	var lane: Array = _lane()
	var length: float = 0.0
	for i in lane.size() - 1:
		length += Vector2(float(lane[i][0]), float(lane[i][1])).distance_to(Vector2(float(lane[i + 1][0]), float(lane[i + 1][1])))
	return length


## Five destroyers take stations by helmsmen from a script around a carrier
## holding its spot. Returns {"settled": seconds by which each was stopped
## within HOLD_M of its station (-1 if never), "gaps": how far each ended
## from it, "moving": whether any still had way on at the end}.
static func _rings(script: GDScript) -> Dictionary:
	var world: RefCounted = _world()
	var c: int = world.add_ship("carrier", CARRIER_AT.x, CARRIER_AT.y, 0.0)
	var carrier: RefCounted = world.vehicles[c]
	var helms: Array = []
	var drives: Array = [null]
	for i in STATIONS.size():
		var k: int = world.add_ship("destroyer", float(STARTS[i][0]), float(STARTS[i][1]), float(i))
		var helm: RefCounted = script.new()
		helm.speed = 20.0 * KNOT
		helm.keep_station(carrier, float(STATIONS[i][0]), float(STATIONS[i][1]))
		helms.append([helm, world.vehicles[k]])
		drives.append(null)
	var settled: Array = []
	for i in helms.size():
		settled.append(-1.0)
	for t in STILL_SECONDS * 120:
		for i in helms.size():
			drives[i + 1] = helms[i][0].control(helms[i][1])
		world.step([], drives)
		for i in helms.size():
			var ship: RefCounted = helms[i][1]
			var gap: float = Vector2(ship.ground_x, ship.ground_z).distance_to(helms[i][0].station())
			if gap <= HOLD_M and absf(ship.speed) < 1e-6:
				if settled[i] < 0.0:
					settled[i] = (t + 1) / 120.0
			else:
				settled[i] = -1.0
	var gaps: Array = []
	var moving: bool = false
	for h in helms:
		gaps.append(Vector2(h[1].ground_x, h[1].ground_z).distance_to(h[0].station()))
		moving = moving or absf(h[1].speed) >= 1e-6
	return {"settled": settled, "gaps": gaps, "moving": moving}


## Helmsmen keep station on a ship holding its spot: five destroyers from 2 to
## 7 km away take their stations in an inner and an outer ring around the
## carrier within 20 minutes, each stopped within 60 m of its station and
## staying there. Control: a helmsman that never takes the way off its ship
## coasts past its station, and is caught.
func test_helmsmen_keep_station_on_a_still_ship() -> Dictionary:
	var result: Dictionary = _rings(Helmsman)
	var passed: bool = not result.moving
	var parts: Array = []
	for i in STATIONS.size():
		passed = passed and result.settled[i] >= 0.0 and result.gaps[i] <= HOLD_M
		parts.append("%.0f m off from %.0f s" % [result.gaps[i], result.settled[i]])
	var control: Dictionary = _rings(NeverStoppingHelmsman)
	var control_settled: int = 0
	for s in control.settled:
		if s >= 0.0:
			control_settled += 1
	return {
		"name": "Helmsmen keep station on a still ship",
		"passed": passed and control_settled < STATIONS.size(),
		"detail": "five destroyers took their rings around the carrier, each stopped %s; control: helmsmen that never take the way off their ships had %d of 5 settled after %d minutes, caught" % [
			", ".join(parts), control_settled, STILL_SECONDS / 60],
	}


## The supply ship sails the supply lane with its escorts keeping station by
## helmsmen from a script, each starting GAP_M behind its station. Returns
## {"worst": each escort's farthest from its station after FORM_SECONDS while
## the supply ship sailed, as a share of its station's distance from the
## supply ship}.
static func _escorted(script: GDScript) -> Dictionary:
	var lane: Array = _lane()
	var a := Vector2(float(lane[0][0]), float(lane[0][1]))
	var b := Vector2(float(lane[1][0]), float(lane[1][1]))
	var heading: float = atan2(b.x - a.x, -(b.y - a.y))
	var way := Vector2(sin(heading), -cos(heading))
	var right := Vector2(cos(heading), sin(heading))
	var world: RefCounted = _world()
	var s: int = world.add_ship("supply_ship", a.x, a.y, heading)
	var supply: RefCounted = world.vehicles[s]
	var supply_helm: RefCounted = Helmsman.new()
	supply_helm.speed = 14.0 * KNOT
	supply_helm.sail_route(lane, supply)
	var escorts: Array = []
	var drives: Array = [null]
	for e in ESCORTS:
		var at: Vector2 = a + right * float(e[1]) + way * (float(e[2]) - GAP_M)
		var k: int = world.add_ship(e[0], at.x, at.y, heading)
		var helm: RefCounted = script.new()
		helm.speed = 25.0 * KNOT
		helm.keep_station(supply, float(e[1]), float(e[2]))
		escorts.append([helm, world.vehicles[k], Vector2(float(e[1]), float(e[2])).length()])
		drives.append(null)
	var worst: Array = []
	for e in escorts:
		worst.append(0.0)
	for t in 3600 * 120:
		drives[0] = supply_helm.control(supply)
		for i in escorts.size():
			drives[i + 1] = escorts[i][0].control(escorts[i][1])
		world.step([], drives)
		if t >= FORM_SECONDS * 120 and absf(supply.speed) > 0.5:
			for i in escorts.size():
				var gap: float = Vector2(escorts[i][1].ground_x, escorts[i][1].ground_z).distance_to(escorts[i][0].station())
				worst[i] = maxf(worst[i], gap / escorts[i][2])
		if t > 600 and absf(supply.speed) < 1e-6:
			break
	return {"worst": worst}


## Helmsmen keep station on a moving ship: the supply ship sails the 10.7 km
## supply lane at 14 kn, with a destroyer 1,000 m ahead and a patrol boat 600
## m out on each beam, each starting 1,500 m behind its station; after 5
## minutes, while it sails, each keeps within a quarter of its distance from
## the supply ship of its station. Control: helmsmen that only match the
## supply ship's speed never close the gap they started with, and are
## caught.
func test_helmsmen_keep_station_on_a_moving_ship() -> Dictionary:
	var result: Dictionary = _escorted(Helmsman)
	var control: Dictionary = _escorted(GapKeepingHelmsman)
	var passed: bool = true
	var parts: Array = []
	for i in ESCORTS.size():
		passed = passed and result.worst[i] <= KEEP_SHARE
		parts.append("the %s at most %.0f%% of its distance off" % [ESCORTS[i][0], result.worst[i] * 100.0])
	var control_worst: float = 0.0
	for w in control.worst:
		control_worst = maxf(control_worst, w)
	return {
		"name": "Helmsmen keep station on a moving ship",
		"passed": passed and control_worst > KEEP_SHARE,
		"detail": "escorting the supply ship along the supply lane, from %d s on: %s; control: helmsmen only matching its speed were still up to %.0f%% of their distance off, caught" % [
			FORM_SECONDS, ", ".join(parts), control_worst * 100.0],
	}
