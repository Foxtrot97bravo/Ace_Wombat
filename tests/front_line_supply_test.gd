## Prototype missions, Front Line's navy, its supply runs (sim/pilots/supply_run.gd,
## run by the carrier's fleet, its tickets landing in the carrier's base
## command): the supply ship sails the supply lane in escorted by the sea
## wave; one that gets through brings the carrier side tickets, one that's
## sunk brings nothing. Measured from outside, from where the ships are, how
## they face and the base's tickets.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const SupplyRun = preload("res://sim/pilots/supply_run.gd")
const Helmsman = preload("res://sim/pilots/helmsman.gd")
const PayOnLeavingSupplyRun = preload("res://tests/controls/pay_on_leaving_supply_run.gd")
const UnformedSupplyRun = preload("res://tests/controls/unformed_supply_run.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_a_supply_ship_gets_through",
	"test_a_sunk_supply_ship_brings_nothing",
]

const FLEET_FILE: String = "res://data/naval/fleet.json"
const WAVES_FILE: String = "res://data/ground/waves.json"
const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const HOPE_FILE: String = "res://data/ground/hope.json"

## Watched this long at most, s.
const LIMIT_S: int = 7200
## Its escorts must keep within this share of their station's distance from
## the supply ship, from FORM_S after it leaves until it's within SLOWING_M
## of the lane's end; a run leaves with them within it.
const KEEP_SHARE: float = 0.25
const FORM_S: int = 300
const SLOWING_M: float = 2000.0
## The supply ship must sail in within this of its way in, m.
const ROUTE_M: float = 60.0
## No ship of the convoy may come within this of land, m (looked for on rings
## every 50 m, every 15°, every 10 s).
const LAND_M: float = 500.0
## Waiting between runs, it must face in along the lane within this, degrees.
const FACING_DEG: float = 10.0
## The sinking test: the supply ship and its destroyer are sunk this far into
## the first run, s.
const SINK_S: int = 900


## The carrier's fleet on the Front Line map with its supply runs from a
## script, its base sending no waves; the supply ship and its destroyer sunk
## `sink_s` into the war if that's 0 or more. Watched until the second run
## has left and sailed 60 s ("second_leaves") or until the tickets have
## risen once ("paid"); at most LIMIT_S. Returns what it saw: {"rises": each
## [s, tickets, whether the supply ship then lay stopped at the lane's end],
## "off_route": the farthest the supply ship sailed off its way in, m,
## "stray": each escort's farthest from its station while sailing in, as a
## share of its station's distance, "land": the nearest land to any convoy
## ship (INF if none within LAND_M), "touch": the least gap between a convoy
## ship and any other ship afloat, m, "arrived_s", "back_s": when it lay
## waiting again, "facing_deg": how far from facing in, "left": each run's
## {"s", "formed": the farthest any escort was off its station then, as a
## share, "escorts": escorts afloat}, "by_wreck": each surviving escort's
## distance from its station around the wreck just before the next run was
## due, m, "ended_s"}.
static func _supply(script: GDScript, until: String, sink_s: int = -1) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var waves: Dictionary = DataFiles.load_json(WAVES_FILE).duplicate(true)
	waves.first_s = LIMIT_S * 2.0
	var base: RefCounted = BaseCommand.new().configure("carrier", waves, map, DataFiles.load_json(COLUMNS_FILE),
			DataFiles.load_json(SIGHTS_FILE), DataFiles.load_json(HOPE_FILE))
	var fleet: RefCounted = Fleet.new()
	fleet.supply_script = script
	fleet.configure_group(world, DataFiles.load_json(FLEET_FILE), map, base.side)
	base.fleet = fleet
	var run: RefCounted = fleet.supply
	var numbers: Dictionary = DataFiles.load_json(FLEET_FILE).supply_run
	var lane: Array = map.front_line.supply_lane
	var lane_end := Vector2(float(lane[lane.size() - 1][0]), float(lane[lane.size() - 1][1]))
	var way_in: Array = [[run.waiting_at.x, run.waiting_at.y]]
	way_in.append_array(lane)
	var in_heading: float = atan2(float(lane[1][0]) - float(lane[0][0]), -(float(lane[1][1]) - float(lane[0][1])))
	var out: Dictionary = {"rises": [], "off_route": 0.0, "stray": [], "land": INF, "touch": INF, "arrived_s": -1.0,
		"back_s": -1.0, "facing_deg": -1.0, "left": [], "by_wreck": [], "ended_s": 0.0}
	for station in numbers.sea_wave:
		out.stray.append(0.0)
	var tickets: int = base.tickets
	var runs: int = 0
	var left_at: int = -1
	var drives: Array = []
	var ticks: int = LIMIT_S * 120
	for t in ticks:
		base.update(world)
		# Each run as it leaves: how formed up its escorts are, as it saw them.
		if run.runs > runs:
			runs = run.runs
			left_at = t
			var leaving: RefCounted = world.vehicles[run.ship]
			var worst: float = 0.0
			var afloat: int = 0
			for i in run.escorts.size():
				var escort: RefCounted = world.vehicles[run.escorts[i]]
				if escort.wrecked:
					continue
				afloat += 1
				worst = maxf(worst, _off_station(escort, leaving, numbers.sea_wave[i]))
			out.left.append({"s": t / 120.0, "formed": worst, "escorts": afloat})
		drives.resize(world.vehicles.size())
		fleet.control(world, drives)
		world.step([], drives)
		var supply: RefCounted = world.vehicles[run.ship]
		var convoy: Array = [run.ship]
		convoy.append_array(run.escorts)
		if sink_s >= 0 and t == sink_s * 120:
			supply.take_hit(INF)
			world.vehicles[run.escorts[0]].take_hit(INF)
		if sink_s >= 0 and t == (sink_s + int(numbers.reload_s)) * 120 - 1:
			for i in range(1, run.escorts.size()):
				var escort: RefCounted = world.vehicles[run.escorts[i]]
				out.by_wreck.append(Vector2(escort.ground_x, escort.ground_z).distance_to(_station(supply, numbers.sea_wave[i])))
		# Tickets: when they rise and where the supply ship lay then.
		if base.tickets != tickets:
			var at_end: bool = absf(supply.speed) < 1e-6 and Vector2(supply.ground_x, supply.ground_z).distance_to(lane_end) <= Helmsman.HOLD_M
			out.rises.append([t / 120.0, base.tickets - tickets, at_end])
			tickets = base.tickets
			if at_end and out.arrived_s < 0.0:
				out.arrived_s = t / 120.0
		var sailing_in: bool = left_at >= 0 and not supply.wrecked and out.arrived_s < 0.0
		if sailing_in:
			out.off_route = maxf(out.off_route, _off_line(Vector2(supply.ground_x, supply.ground_z), way_in))
			if t >= left_at + FORM_S * 120 and Vector2(supply.ground_x, supply.ground_z).distance_to(lane_end) > SLOWING_M:
				for i in run.escorts.size():
					var escort: RefCounted = world.vehicles[run.escorts[i]]
					if not escort.wrecked:
						out.stray[i] = maxf(out.stray[i], _off_station(escort, supply, numbers.sea_wave[i]))
		# Back waiting after getting through: stopped where it waits, facing.
		if out.arrived_s >= 0.0 and out.back_s < 0.0 and t > out.arrived_s * 120 and absf(supply.speed) < 1e-6 \
				and Vector2(supply.ground_x, supply.ground_z).distance_to(run.waiting_at) <= Helmsman.HOLD_M:
			out.back_s = t / 120.0
			out.facing_deg = rad_to_deg(absf(wrapf(supply.heading - in_heading, -PI, PI)))
		if t % 12 == 0:
			for k in convoy:
				var body: RefCounted = world.vehicles[k]
				if body.wrecked:
					continue
				for j in world.vehicles.size():
					var other: RefCounted = world.vehicles[j]
					if j == k or other.wrecked or (convoy.has(j) and j < k):
						continue
					if Vector2(body.ground_x - other.ground_x, body.ground_z - other.ground_z).length() < 400.0:
						out.touch = minf(out.touch, _gap(body, other))
		if t % 1200 == 0:
			for k in convoy:
				var body: RefCounted = world.vehicles[k]
				if not body.wrecked:
					out.land = minf(out.land, _land_within(world, Vector2(body.ground_x, body.ground_z)))
		var done: bool = (until == "paid" and not out.rises.is_empty()) \
				or (until == "second_leaves" and out.left.size() >= 2 and t >= left_at + 60 * 120)
		if done or t == ticks - 1:
			out.ended_s = (t + 1) / 120.0
			break
	return out


## Where an escort's station is around a ship: [kind, right, ahead].
static func _station(on: RefCounted, station: Array) -> Vector2:
	var h: float = on.heading
	return Vector2(on.ground_x, on.ground_z) + Vector2(cos(h), sin(h)) * float(station[1]) \
			+ Vector2(sin(h), -cos(h)) * float(station[2])


## How far an escort is off its station around a ship, as a share of its
## station's distance from the ship.
static func _off_station(escort: RefCounted, on: RefCounted, station: Array) -> float:
	var reach: float = Vector2(float(station[1]), float(station[2])).length()
	return Vector2(escort.ground_x, escort.ground_z).distance_to(_station(on, station)) / reach


## How far a point is from a line of [x, z] points.
static func _off_line(p: Vector2, points: Array) -> float:
	var best: float = INF
	for i in points.size() - 1:
		var a := Vector2(float(points[i][0]), float(points[i][1]))
		var b := Vector2(float(points[i + 1][0]), float(points[i + 1][1]))
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## The nearest land to a point within LAND_M (on rings every 50 m, every
## 15°), or INF.
static func _land_within(world: RefCounted, p: Vector2) -> float:
	var r: float = 50.0
	while r <= LAND_M:
		for k in 24:
			var q: Vector2 = p + Vector2.from_angle(k * TAU / 24.0) * r
			if world.terrain.height_at(q.x, q.y) > 0.0:
				return r
		r += 50.0
	return INF


## A ship's hull outline from above: its box's corners, [x, z].
static func _outline(body: RefCounted) -> PackedVector2Array:
	var h: float = body.heading
	var along: Vector2 = Vector2(sin(h), -cos(h)) * float(body.half.z)
	var across: Vector2 = Vector2(cos(h), sin(h)) * float(body.half.x)
	var c := Vector2(body.ground_x, body.ground_z)
	return PackedVector2Array([c + along + across, c + along - across, c - along - across, c - along + across])


## The gap between two ships' hulls from above, m: 0 where they overlap.
static func _gap(a: RefCounted, b: RefCounted) -> float:
	var pa: PackedVector2Array = _outline(a)
	var pb: PackedVector2Array = _outline(b)
	if not Geometry2D.intersect_polygons(pa, pb).is_empty():
		return 0.0
	var best: float = INF
	for i in 4:
		for j in 4:
			var near: PackedVector2Array = Geometry2D.get_closest_points_between_segments(pa[i], pa[(i + 1) % 4], pb[j], pb[(j + 1) % 4])
			best = minf(best, near[0].distance_to(near[1]))
	return best


static func _rises_text(rises: Array) -> String:
	var parts: Array = []
	for rise in rises:
		parts.append("+%d at %.0f s%s" % [rise[1], rise[0], " (lying at the lane's end)" if rise[2] else " (NOT at the lane's end)"])
	return ", ".join(parts) if not parts.is_empty() else "none"


## A supply ship gets through: the carrier side's convoy waits offshore of
## the supply lane, facing in, and its first run leaves at once with its
## escorts formed up. The supply ship sails in within 60 m of its way, its
## destroyer and patrol boats each keeping within a quarter of their
## distance from it of their stations from 5 minutes on, until it slows for
## the lane's end. It comes to a stop there, and only then do the carrier
## side's tickets rise, by its tickets, once. It sails back out, turning
## about clear of land, and lies waiting where it started, facing in; the
## next run leaves when its reload time is up, formed up. No ship of the
## convoy ever comes within 500 m of land or touches another ship afloat.
## Control: a supply run that pays as it leaves is caught paying before it
## got through.
func test_a_supply_ship_gets_through() -> Dictionary:
	var numbers: Dictionary = DataFiles.load_json(FLEET_FILE).supply_run
	var r: Dictionary = _supply(SupplyRun, "second_leaves")
	var paid_early: Dictionary = _supply(PayOnLeavingSupplyRun, "paid")
	var kept: bool = true
	for share in r.stray:
		kept = kept and share <= KEEP_SHARE
	var left_ok: bool = r.left.size() == 2
	for run in r.left:
		left_ok = left_ok and run.formed <= KEEP_SHARE and run.escorts == numbers.sea_wave.size()
	var reloaded: bool = left_ok and r.back_s >= 0.0 and absf(r.left[1].s - (r.back_s + float(numbers.reload_s))) <= 1.0
	var paid_once: bool = r.rises.size() == 1 and r.rises[0][1] == int(numbers.tickets) and r.rises[0][2]
	var passed: bool = paid_once and r.off_route <= ROUTE_M and kept and left_ok and reloaded \
			and r.facing_deg >= 0.0 and r.facing_deg <= FACING_DEG and r.land == INF and r.touch > 0.0
	var caught: bool = not paid_early.rises.is_empty() and not paid_early.rises[0][2]
	var lefts: Array = []
	for run in r.left:
		lefts.append("%.0f s (escorts at most %.0f%% off, %d of them)" % [run.s, run.formed * 100.0, run.escorts])
	var strays: Array = []
	for share in r.stray:
		strays.append("%.0f%%" % (share * 100.0))
	return {
		"name": "A supply ship gets through",
		"passed": passed and caught,
		"detail": "runs left at %s; the supply ship sailed in at most %.1f m off its way, its escorts at most %s of their distance off their stations; tickets %s, the supply ship arrived at %.0f s; it lay waiting again at %.0f s, %.1f° off facing in; %s; nearest land to the convoy %s, the closest it came to another ship afloat %.1f m; control: a run paying as it leaves rose %s, caught" % [
			", ".join(lefts), r.off_route, ", ".join(strays), _rises_text(r.rises), r.arrived_s, r.back_s, r.facing_deg,
			"the next run left its reload time later" if reloaded else "the next run did NOT leave its reload time later",
			"none within %.0f m" % LAND_M if r.land == INF else "%.0f m" % r.land, r.touch, _rises_text(paid_early.rises)],
	}


## A sunk supply ship brings nothing: 15 minutes into the first run the
## supply ship and its destroyer are sunk. The carrier side's tickets don't
## rise; its patrol boats stay at their stations by the wreck, each within
## 120 m of its station, until the next run is due. That run brings a new
## supply ship and a new destroyer to wait offshore, and leaves only once
## all three escorts have formed up around it; that supply ship gets
## through and only then do the tickets rise, by its tickets, once. Control:
## a run that leaves without waiting for its escorts sails while they're
## still far off, and is caught.
func test_a_sunk_supply_ship_brings_nothing() -> Dictionary:
	var numbers: Dictionary = DataFiles.load_json(FLEET_FILE).supply_run
	var r: Dictionary = _supply(SupplyRun, "paid", SINK_S)
	var unformed: Dictionary = _supply(UnformedSupplyRun, "second_leaves", SINK_S)
	var stayed: bool = r.by_wreck.size() == numbers.sea_wave.size() - 1
	for gap in r.by_wreck:
		stayed = stayed and gap <= 2.0 * Helmsman.HOLD_M
	var second_ok: bool = r.left.size() == 2 and r.left[1].formed <= KEEP_SHARE and r.left[1].escorts == numbers.sea_wave.size()
	var paid_once: bool = r.rises.size() == 1 and r.rises[0][1] == int(numbers.tickets) and r.rises[0][2] and r.rises[0][0] > r.left[-1].s
	var passed: bool = stayed and second_ok and paid_once and r.land == INF
	var caught: bool = unformed.left.size() >= 2 and unformed.left[1].formed > KEEP_SHARE
	var wreck_gaps: Array = []
	for gap in r.by_wreck:
		wreck_gaps.append("%.0f m" % gap)
	return {
		"name": "A sunk supply ship brings nothing",
		"passed": passed and caught,
		"detail": "sunk with its destroyer %d s in; its patrol boats lay %s from their stations by the wreck before the next run was due; the next run left at %.0f s with %d escorts, at most %.0f%% off their stations; tickets %s; nearest land to the convoy %s; control: a run leaving without its escorts left with them up to %.0f%% of their distance off, caught" % [
			SINK_S, ", ".join(wreck_gaps), r.left[-1].s if r.left.size() >= 2 else -1.0,
			r.left[-1].escorts if r.left.size() >= 2 else 0, (r.left[-1].formed if r.left.size() >= 2 else 0.0) * 100.0,
			_rises_text(r.rises), "none within %.0f m" % LAND_M if r.land == INF else "%.0f m" % r.land,
			(unformed.left[1].formed if unformed.left.size() >= 2 else 0.0) * 100.0],
	}
