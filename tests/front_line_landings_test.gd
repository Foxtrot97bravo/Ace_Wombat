## Prototype missions, Front Line's navy, its landings (sim/pilots/fleet.gd
## and the carrier's base command, sim/pilots/base_command.gd): the carrier
## side's waves go ashore in landing craft, each wave in lanes of its own,
## and come ashore on dry sand once every craft carrying them has beached.
## Everything is measured from outside, from where the craft and vehicles
## are and the ground under them.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const Helmsman = preload("res://sim/pilots/helmsman.gd")
const MiddleLanesFleet = preload("res://tests/controls/middle_lanes_fleet.gd")
const TeleportingFleet = preload("res://tests/controls/teleporting_fleet.gd")
const WaterlineFleet = preload("res://tests/controls/waterline_fleet.gd")
const SalvagingFleet = preload("res://tests/controls/salvaging_fleet.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_landing_craft_land_waves",
	"test_a_sunk_craft_loses_its_load",
	"test_a_landing_waits_for_its_lanes",
]

const FLEET_FILE: String = "res://data/naval/fleet.json"
const WAVES_FILE: String = "res://data/ground/waves.json"
const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const HOPE_FILE: String = "res://data/ground/hope.json"

## A landing is watched this long at most, s.
const LIMIT_S: int = 1200
## No two craft may ever come within a craft's length of each other, m.
const CLOSEST_M: float = 30.0
## A beached craft's bow must be within this of its lane's waterline, m.
const BOW_M: float = 1.0
## A wave's vehicles must still be whole this long after coming ashore, s.
const WHOLE_S: int = 60
## A wave's lead must pass within this of the beach exit and then get this
## far beyond it, m.
const EXIT_M: float = 30.0
const ON_M: float = 300.0
## The narrowed beach of the waiting test: room for five lanes.
const NARROW_BEACH: Dictionary = {"from_z": 1200.0, "to_z": 1800.0}
## The craft sunk in the sinking test: the third of the first wave's, this
## far into its run in, s.
const SINK_LOAD: int = 2
const SINK_S: int = 150


## Where, going east along the line z from far out at sea, the ground first
## rises above sea level (where a ship runs aground), to a centimetre.
static func _waterline(world: RefCounted, z: float, from_x: float) -> float:
	var x: float = from_x
	while world.terrain.height_at(x, z) <= 0.0:
		x += 5.0
	var lo: float = x - 5.0
	var hi: float = x
	while hi - lo > 0.01:
		var mid: float = 0.5 * (lo + hi)
		if world.terrain.height_at(mid, z) > 0.0:
			hi = mid
		else:
			lo = mid
	return hi


## The carrier side's base with its fleet (from a script) on the Front Line
## map, its beach narrowed to `beach` if given, sending the war's first wave
## down each of its roads by sea (and no later ones), the craft carrying load
## `sink` of the first wave sunk SINK_S into the war if it's 0 or more.
## Watched until `until`: "ashore", both waves ashore and watched WHOLE_S, or
## "home", that and both waves' leads gone ON_M beyond the beach exit and
## every craft back at its berth; at most LIMIT_S. Returns what it saw:
## {"craft": craft put to sea, "early_craft": those at sea a second in,
## "closest": the closest any two came, m, "same_lane": the least gap along
## the beach between two craft aground at once (INF if never), "off_beach":
## craft that ran aground anywhere but on the beach at their lane's
## waterline, "waves": each {"road", "vehicles", "beached_s": when the last
## of its craft afloat ran aground (-1 if one never did), "ashore_s"},
## "early": waves ashore before all their craft afloat had beached, "wet":
## vehicles that came ashore on wet sand or were wrecked within WHOLE_S,
## "near_exit", "beyond_exit": each wave's lead's closest to the beach exit
## and its distance from it at the end, m, "home": craft back at their
## berths and stopped, "spent": tickets spent, "ended_s"}.
static func _land(script: GDScript, until: String, beach: Dictionary = {}, sink: int = -1) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).duplicate(true)
	for key in beach:
		map.front_line.beach[key] = beach[key]
	world.structures.configure(map)
	var waves: Dictionary = DataFiles.load_json(WAVES_FILE).duplicate(true)
	waves.every_s = LIMIT_S * 2.0
	var base: RefCounted = BaseCommand.new().configure("carrier", waves, map, DataFiles.load_json(COLUMNS_FILE),
			DataFiles.load_json(SIGHTS_FILE), DataFiles.load_json(HOPE_FILE))
	var fleet: RefCounted = script.new().configure_group(world, DataFiles.load_json(FLEET_FILE), map, base.side)
	base.fleet = fleet
	var landing_numbers: Dictionary = DataFiles.load_json(FLEET_FILE).landing
	var exit := Vector2(float(map.front_line.beach.exit[0]), float(map.front_line.beach.exit[1]))
	var out: Dictionary = {"craft": 0, "early_craft": 0, "closest": INF, "same_lane": INF, "off_beach": 0, "waves": [],
		"early": 0, "wet": 0, "near_exit": [], "beyond_exit": [], "home": 0, "spent": 0, "ended_s": 0.0}
	var tickets: int = base.tickets
	var aground_at: Dictionary = {}
	var wet_ones: Dictionary = {}
	var ashore_at: Array = []
	var drives: Array = []
	var ticks: int = LIMIT_S * 120
	for t in ticks:
		var before: int = base.columns.size()
		base.update(world)
		for c in range(before, base.columns.size()):
			ashore_at.append(t)
			out.near_exit.append(INF)
			out.beyond_exit.append(0.0)
			for vehicle in base.columns[c].vehicles:
				if world.structures.surface_at(vehicle.ground_x, vehicle.ground_z, world.terrain)[1] == "sea":
					wet_ones[vehicle] = true
		drives.resize(world.vehicles.size())
		base.look(world)
		base.control(drives)
		fleet.control(world, drives)
		world.step([], drives)
		if t == 120:
			out.early_craft = fleet.craft.size()
		if sink >= 0 and t == SINK_S * 120 and fleet.landings.size() > 0 and fleet.landings[0].craft.size() > sink:
			fleet.craft_ships[fleet.landings[0].craft[sink]].take_hit(INF)
		# Where the craft run aground, and how close they come.
		for c in fleet.craft.size():
			var ship: RefCounted = fleet.craft_ships[c]
			if ship.aground and not aground_at.has(c):
				aground_at[c] = t
				var bow: Vector2 = Vector2(ship.ground_x, ship.ground_z) + Vector2(sin(ship.heading), -cos(ship.heading)) * float(ship.half.z)
				var on_beach: bool = bow.y >= float(map.front_line.beach.from_z) and bow.y <= float(map.front_line.beach.to_z)
				if not on_beach or absf(bow.x - _waterline(world, bow.y, bow.x - 300.0)) > BOW_M:
					out.off_beach += 1
		if t % 12 == 0:
			for a in fleet.craft.size():
				var ship_a: RefCounted = fleet.craft_ships[a]
				for b in range(a + 1, fleet.craft.size()):
					var ship_b: RefCounted = fleet.craft_ships[b]
					out.closest = minf(out.closest, Vector2(ship_a.ground_x - ship_b.ground_x, ship_a.ground_z - ship_b.ground_z).length())
					if ship_a.aground and ship_b.aground:
						out.same_lane = minf(out.same_lane, absf(ship_a.ground_z - ship_b.ground_z))
		# The waves ashore: whole, and their leads marching off the beach.
		for c in base.columns.size():
			var lead: RefCounted = base.columns[c].vehicles[0]
			var gap: float = Vector2(lead.ground_x, lead.ground_z).distance_to(exit)
			out.near_exit[c] = minf(out.near_exit[c], gap)
			out.beyond_exit[c] = gap
			if t == ashore_at[c] + WHOLE_S * 120:
				for vehicle in base.columns[c].vehicles:
					if vehicle.wrecked:
						wet_ones[vehicle] = true
		var settled: bool = ashore_at.size() >= 2 and t >= ashore_at.max() + WHOLE_S * 120
		if settled and until == "home":
			for c in base.columns.size():
				settled = settled and out.near_exit[c] <= EXIT_M and out.beyond_exit[c] >= ON_M
			for c in fleet.craft.size():
				var ship: RefCounted = fleet.craft_ships[c]
				settled = settled and (ship.wrecked or (absf(ship.speed) < 1e-6
						and Vector2(ship.ground_x, ship.ground_z).distance_to(fleet.berth_point(fleet.craft_berth[c])) <= Helmsman.HOLD_M))
		if settled or t == ticks - 1:
			out.ended_s = (t + 1) / 120.0
			break
	out.wet = wet_ones.size()
	out.craft = fleet.craft.size()
	out.spent = tickets - base.tickets
	for c in fleet.craft.size():
		var ship: RefCounted = fleet.craft_ships[c]
		if not ship.wrecked and absf(ship.speed) < 1e-6 \
				and Vector2(ship.ground_x, ship.ground_z).distance_to(fleet.berth_point(fleet.craft_berth[c])) <= Helmsman.HOLD_M:
			out.home += 1
	# Each wave: when its craft afloat had all beached, when it came ashore.
	var matched: Array = []
	for landing in fleet.landings:
		var beached: int = 0
		for c in landing.craft:
			if not aground_at.has(c):
				if not fleet.craft_ships[c].wrecked:
					beached = -1
					break
				continue
			beached = maxi(beached, aground_at[c])
		var wave: Dictionary = {"road": landing.road, "vehicles": 0, "beached_s": beached / 120.0 if beached >= 0 else -1.0,
			"ashore_s": -1.0}
		for c in base.columns.size():
			if base.route_of[c] == landing.road and not matched.has(c):
				matched.append(c)
				wave.vehicles = base.columns[c].vehicles.size()
				wave.ashore_s = ashore_at[c] / 120.0
				if beached < 0 or ashore_at[c] < beached:
					out.early += 1
				break
		out.waves.append(wave)
	return out


static func _waves_text(waves: Array) -> String:
	var parts: Array = []
	for wave in waves:
		parts.append("road %d: %d vehicles, its craft beached by %.0f s, ashore at %.0f s" % [wave.road, wave.vehicles,
			wave.beached_s, wave.ashore_s])
	return "; ".join(parts)


## Landing craft land waves: the carrier side's base on the Front Line map
## sends its first two waves, one down each road, by sea. Each goes in five
## landing craft, ten in all, each to a lane of its own: no two craft ever
## come within a craft's length of each other, and no two ever lie beached
## within half a lane of each other; every craft runs aground on the beach
## with its bow at its lane's waterline. Neither wave comes ashore before
## the last of its craft has beached, and then all 20 of its vehicles do,
## none on wet sand and every one still whole a minute later; each wave's
## lead marches through the beach exit and on up its road. The craft back
## off, sail back and are all at their berths, stopped. Controls: a fleet
## that sends every landing into the middle lanes, two craft to a lane; one
## that puts each wave ashore the tick it embarks; and one that puts the
## vehicles ashore at the waterline, where they flood, are each caught.
func test_landing_craft_land_waves() -> Dictionary:
	var r: Dictionary = _land(Fleet, "home")
	var shared: Dictionary = _land(MiddleLanesFleet, "ashore")
	var teleported: Dictionary = _land(TeleportingFleet, "ashore")
	var wet: Dictionary = _land(WaterlineFleet, "ashore")
	var lane_m: float = float(DataFiles.load_json(FLEET_FILE).landing.lane_m)
	var whole: bool = r.waves.size() == 2
	for wave in r.waves:
		whole = whole and wave.vehicles == 20
	var marched: bool = r.near_exit.size() == 2
	for c in r.near_exit.size():
		marched = marched and r.near_exit[c] <= EXIT_M and r.beyond_exit[c] >= ON_M
	var passed: bool = r.craft == 10 and r.closest >= CLOSEST_M and r.same_lane >= lane_m * 0.5 and r.off_beach == 0 \
			and r.early == 0 and whole and r.wet == 0 and marched and r.home == r.craft
	var caught_shared: bool = shared.same_lane < lane_m * 0.5 or shared.closest < CLOSEST_M
	var caught_teleported: bool = teleported.early > 0
	var caught_wet: bool = wet.wet > 0
	return {
		"name": "Landing craft land waves",
		"passed": passed and caught_shared and caught_teleported and caught_wet,
		"detail": "%d craft for two waves; the closest any two came %.1f m (at least %.0f), the closest two beached at once %.1f m apart along the beach (at least %.0f), %d ran aground anywhere but their lane's waterline; %s; %d waves ashore early, %d vehicles wet or wrecked; the leads came within %s m of the beach exit and ended %s m beyond it; %d of %d craft back at their berths and stopped, %.0f s in; controls: a fleet sending every landing into the middle lanes had two craft beached %.1f m apart along the beach and two come %.1f m apart, %s; one putting waves ashore as they embark put %d ashore early, %s; one putting vehicles ashore at the waterline had %d wet or wrecked, %s" % [
			r.craft, r.closest, CLOSEST_M, r.same_lane, lane_m * 0.5, r.off_beach, _waves_text(r.waves), r.early, r.wet,
			_metres(r.near_exit), _metres(r.beyond_exit), r.home, r.craft, r.ended_s,
			shared.same_lane, shared.closest, "caught" if caught_shared else "NOT caught",
			teleported.early, "caught" if caught_teleported else "NOT caught",
			wet.wet, "caught" if caught_wet else "NOT caught"],
	}


## A sunk landing craft loses its load: the carrier side's first two waves
## go by sea and the third craft of the first is sunk on its way in. That
## wave comes ashore once its other four have beached, with their 16
## vehicles, the sunk craft's four lost with it; the second wave lands all
## 20; both were paid for in full, 40 tickets. Control: a fleet that puts a
## sunk craft's load ashore anyway lands 20 and is caught.
func test_a_sunk_craft_loses_its_load() -> Dictionary:
	var r: Dictionary = _land(Fleet, "ashore", {}, SINK_LOAD)
	var salvaged: Dictionary = _land(SalvagingFleet, "ashore", {}, SINK_LOAD)
	var landed: Array = []
	for wave in r.waves:
		landed.append(wave.vehicles)
	var salvaged_landed: Array = []
	for wave in salvaged.waves:
		salvaged_landed.append(wave.vehicles)
	var passed: bool = landed == [16, 20] and r.spent == 40 and r.early == 0 and r.wet == 0
	var caught: bool = salvaged_landed != [16, 20]
	return {
		"name": "A sunk landing craft loses its load",
		"passed": passed and caught,
		"detail": "the first wave's third craft sunk %d s into its run in: %s; %d tickets spent, %d waves ashore early, %d vehicles wet or wrecked; control: a fleet that lands a sunk craft's load anyway landed %s, %s" % [
			SINK_S, _waves_text(r.waves), r.spent, r.early, r.wet, salvaged_landed, "caught" if caught else "NOT caught"],
	}


## A landing waits for its lanes: on a beach narrowed to five lanes, the
## carrier side's first two waves leave together. The first goes in at
## once, five craft; the second waits aboard, with no craft at sea for it,
## until the first's craft have backed off the beach and freed the lanes,
## then goes in and lands after it. No two craft ever lie beached within half
## a lane of each other or come within a craft's length, and both waves land
## all 20 of their vehicles on dry sand. Control: a fleet that sends every
## landing into the middle lanes, held or not, puts both waves' craft in the
## same lanes at once and is caught.
func test_a_landing_waits_for_its_lanes() -> Dictionary:
	var r: Dictionary = _land(Fleet, "ashore", NARROW_BEACH)
	var shared: Dictionary = _land(MiddleLanesFleet, "ashore", NARROW_BEACH)
	var lane_m: float = float(DataFiles.load_json(FLEET_FILE).landing.lane_m)
	var back_off_s: float = float(DataFiles.load_json(FLEET_FILE).landing.back_off_s)
	var landed: Array = []
	for wave in r.waves:
		landed.append(wave.vehicles)
	var after: bool = r.waves.size() == 2 and r.waves[1].ashore_s >= r.waves[0].ashore_s + back_off_s
	var passed: bool = r.early_craft == 5 and r.craft == 10 and after and r.same_lane >= lane_m * 0.5 \
			and r.closest >= CLOSEST_M and landed == [20, 20] and r.early == 0 and r.wet == 0 and r.off_beach == 0
	var caught: bool = shared.same_lane < lane_m * 0.5 or shared.closest < CLOSEST_M
	return {
		"name": "A landing waits for its lanes",
		"passed": passed and caught,
		"detail": "on a beach with room for five lanes, %d craft at sea a second in, %d by the end; %s; the closest two beached at once %.1f m apart along the beach, the closest any two came %.1f m; %d waves ashore early, %d vehicles wet or wrecked, %d craft aground anywhere but their lane's waterline; control: a fleet sending every landing into the middle lanes had %d craft at sea a second in, two beached %.1f m apart along the beach, %s" % [
			r.early_craft, r.craft, _waves_text(r.waves), r.same_lane, r.closest, r.early, r.wet, r.off_beach,
			shared.early_craft, shared.same_lane, "caught" if caught else "NOT caught"],
	}


static func _metres(values: Array) -> String:
	var parts: Array = []
	for v in values:
		parts.append("%.0f" % v)
	return ", ".join(parts)
