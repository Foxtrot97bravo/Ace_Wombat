## Scratch (Operation Poseidon's wip/): how helmsmen sail. A destroyer sails
## the supply lane; five destroyers take stations in rings around a carrier
## holding its spot; and a destroyer and two patrol boats keep station on the
## supply ship as it sails the lane. Prints how far each strays and settles.
## Run: godot --headless --path . --script res://wip/helm_probe.gd
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Helmsman = preload("res://sim/pilots/helmsman.gd")
const KNOT: float = 1852.0 / 3600.0


func _world() -> RefCounted:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	world.structures.configure(DataFiles.load_json(TestWorlds.FRONT_LINE_MAP))
	return world


## The distance from a point to a polyline.
func _off(p: Vector2, points: Array) -> float:
	var best: float = INF
	for i in points.size() - 1:
		var a := Vector2(points[i][0], points[i][1])
		var b := Vector2(points[i + 1][0], points[i + 1][1])
		var t: float = clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a.lerp(b, t)))
	return best


func _initialize() -> void:
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var lane: Array = map.front_line.supply_lane
	# A destroyer sails the supply lane.
	var world: RefCounted = _world()
	var a := Vector2(lane[0][0], lane[0][1])
	var b := Vector2(lane[1][0], lane[1][1])
	var k: int = world.add_ship("destroyer", a.x, a.y, atan2(b.x - a.x, -(b.y - a.y)))
	var ship: RefCounted = world.vehicles[k]
	var helm: RefCounted = Helmsman.new()
	helm.speed = 16.0 * KNOT
	helm.sail_route(lane, ship)
	var worst: float = 0.0
	var t_end: int = 0
	for t in 2400 * 120:
		world.step([], [helm.control(ship)])
		worst = maxf(worst, _off(Vector2(ship.ground_x, ship.ground_z), lane))
		if t > 600 and absf(ship.speed) < 1e-6:
			t_end = t
			break
	var end := Vector2(lane[lane.size() - 1][0], lane[lane.size() - 1][1])
	print("route: strayed at most %.0f m from the lane; stopped at %.0f s, %.0f m from its end" % [
		worst, t_end / 120.0, Vector2(ship.ground_x, ship.ground_z).distance_to(end)])
	# Rings around a carrier holding its spot.
	world = _world()
	var c: int = world.add_ship("carrier", -15500.0, 1500.0, 0.0)
	var carrier: RefCounted = world.vehicles[c]
	var helms: Array = []
	var stations: Array = [[1500.0, 0.0], [-1500.0, 0.0], [0.0, 3000.0], [2600.0, -1500.0], [-2600.0, -1500.0]]
	var starts: Array = [[-14000.0, 5000.0], [-17000.0, -2000.0], [-16500.0, 5500.0], [-13800.0, -1000.0], [-17200.0, 3000.0]]
	var drives: Array = [null]
	for i in stations.size():
		var s: int = world.add_ship("destroyer", starts[i][0], starts[i][1], float(i))
		var h: RefCounted = Helmsman.new()
		h.speed = 20.0 * KNOT
		h.keep_station(carrier, stations[i][0], stations[i][1])
		helms.append([h, world.vehicles[s]])
		drives.append(null)
	var settled: Array = []
	for i in helms.size():
		settled.append(-1)
	for t in 1200 * 120:
		for i in helms.size():
			drives[i + 1] = helms[i][0].control(helms[i][1])
		world.step([], drives)
		for i in helms.size():
			var gap: float = Vector2(helms[i][1].ground_x, helms[i][1].ground_z).distance_to(helms[i][0].station())
			if settled[i] < 0 and gap <= 60.0 and absf(helms[i][1].speed) < 1e-6:
				settled[i] = t
			if i == 1 and t % 2400 == 0:
				print("  ship 1 at %.0f s: %.0f m off, heading %.0f deg, %.1f m/s, rudder %.2f, throttle %.2f" % [t / 120.0, gap, rad_to_deg(helms[i][1].heading), helms[i][1].speed, drives[i + 1].steer, drives[i + 1].throttle])
	var line := "rings: "
	for i in helms.size():
		var gap: float = Vector2(helms[i][1].ground_x, helms[i][1].ground_z).distance_to(helms[i][0].station())
		line += "%.0f m off, settled at %.0f s, speed %.2f; " % [gap, settled[i] / 120.0, helms[i][1].speed]
	print(line)
	# Escorts keeping station on the supply ship as it sails the lane.
	world = _world()
	var sup: int = world.add_ship("supply_ship", a.x, a.y, atan2(b.x - a.x, -(b.y - a.y)))
	var supply: RefCounted = world.vehicles[sup]
	var supply_helm: RefCounted = Helmsman.new()
	supply_helm.speed = 14.0 * KNOT
	supply_helm.sail_route(lane, supply)
	var escorts: Array = []
	var escort_spots: Array = [["destroyer", 0.0, 1000.0], ["patrol_boat", 600.0, 0.0], ["patrol_boat", -600.0, 0.0]]
	drives = [null]
	for e in escort_spots:
		var s: int = world.add_ship(e[0], a.x + e[1], a.y + 200.0 - e[2] * 0.0, atan2(b.x - a.x, -(b.y - a.y)))
		var h: RefCounted = Helmsman.new()
		h.speed = 25.0 * KNOT
		h.keep_station(supply, e[1], e[2])
		escorts.append([h, world.vehicles[s]])
		drives.append(null)
	var worst_gap: Array = [0.0, 0.0, 0.0]
	for t in 1800 * 120:
		drives[0] = supply_helm.control(supply)
		for i in escorts.size():
			drives[i + 1] = escorts[i][0].control(escorts[i][1])
		world.step([], drives)
		if t > 300 * 120 and absf(supply.speed) > 0.5:
			for i in escorts.size():
				worst_gap[i] = maxf(worst_gap[i], Vector2(escorts[i][1].ground_x, escorts[i][1].ground_z).distance_to(escorts[i][0].station()))
		if t > 600 and absf(supply.speed) < 1e-6:
			print("the supply ship stopped at %.0f s" % (t / 120.0))
			break
	print("escorts, the worst gap from their stations after 5 minutes while the supply ship sailed: %s" % str(worst_gap))
	quit()
