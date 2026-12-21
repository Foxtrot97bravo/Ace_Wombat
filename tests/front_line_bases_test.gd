## Prototype missions, Front Line's bases and the win (sim/bodies/site.gd,
## sim/pilots/defenses.gd, airfield.gd, match.gd and the base command): the
## land side's defenses fire on what their crews see and its radar calls the
## alert fighters; a cratered runway or a hit deck can't launch or rearm; and
## only a fallen base ends a match. Measured from outside: rounds and shells
## fired and where they struck, where the jet was when the scramble came,
## when each flight line could launch, and when the match ended.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const DronePilot = preload("res://sim/pilots/drone_pilot.gd")
const Helmsman = preload("res://sim/pilots/helmsman.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const Defenses = preload("res://sim/pilots/defenses.gd")
const Airfield = preload("res://sim/pilots/airfield.gd")
const Match = preload("res://sim/pilots/match.gd")
const UnmannedDefenses = preload("res://tests/controls/unmanned_defenses.gd")
const BlindRadarDefenses = preload("res://tests/controls/blind_radar_defenses.gd")
const BurstBlindAirfield = preload("res://tests/controls/burst_blind_airfield.gd")
const ClockMatch = preload("res://tests/controls/clock_match.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_defenses_fire_on_what_they_see",
	"test_the_radar_calls_the_scramble",
	"test_a_hit_runway_or_deck_cant_launch",
	"test_only_a_fallen_base_ends_a_match",
]

const DEFENSES_FILE: String = "res://data/ground/defenses.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const SITES_FILE: String = "res://data/ground/sites.json"
const WAVES_FILE: String = "res://data/ground/waves.json"
const COLUMNS_FILE: String = "res://data/ground/columns.json"
const HOPE_FILE: String = "res://data/ground/hope.json"

## The raid: a light fighter flown straight and level by a drone pilot, from
## far out over the sea in the west, over the landing beach, at the airbase.
const RAID_FROM := Vector3(-16500.0, 1500.0, 300.0)
const RAID_SPEED: float = 220.0
## Seen by the radar the raid must be at least this far out, km; seen only by
## eye no more than this, km, and at least this much later, s.
const RADAR_KM: float = 15.0
const EYE_KM: float = 8.0
const LATER_S: float = 60.0
## The run in: a landing craft sails in for the beach from out of the coastal
## guns' reach.
const RUN_IN_FROM := Vector2(-14000.0, 1500.0)
const RUN_IN_TO := Vector2(-9600.0, 1500.0)
## The coastal guns must hold their fire until within their reach, and open
## within this of it, m. They lay for where the craft will be when the shell
## lands, about 3 s on, so they may open with it up to this much farther off
## than their reach, m.
const OPENS_WITHIN_M: float = 400.0
const LEAD_SLACK_M: float = 50.0
## The flight lines: heavy bombs dropped from this high over their points.
const DROP_M: float = 100.0
## The stalemate runs this long, s: over three hours.
const STALEMATE_S: int = 3 * 3600 + 300


static func _defenses(world: RefCounted, script: GDScript) -> RefCounted:
	var numbers: Dictionary = DataFiles.load_json(DEFENSES_FILE)
	return script.new().configure(world, numbers.front_line, 0, DataFiles.load_json(SIGHTS_FILE), float(numbers.raid_over_s))


## The raid over the land side's defenses (from a script), its radar
## standing or wrecked first. Returns {"rounds": rounds fired by each
## anti-air site, "shells": shells fired by the coastal guns, "hits": rounds
## that struck the jet, "called_s": when the scramble came (-1 if never),
## "called_km": the jet's distance from the radar then, "by_radar"}.
static func _raid(script: GDScript, radar_standing: bool) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	var defenses: RefCounted = _defenses(world, script)
	var radar: RefCounted = world.vehicles[defenses.radars[0]]
	if not radar_standing:
		radar.take_hit(INF)
	var jet: RefCounted = JetFactory.create("light_fighter")
	jet.place(RAID_FROM, Vector3(RAID_SPEED, 0.0, 0.0), Quaternion(Vector3.UP, -PI * 0.5))
	jet.core_spool = 0.8
	world.add_jet(jet)
	jet.measure(world)
	world.jet_sides = PackedInt32Array([1])
	var pilot: RefCounted = DronePilot.new()
	pilot.altitude = RAID_FROM.y
	pilot.speed = RAID_SPEED
	pilot.heading = PI * 0.5
	pilot.start(DronePilot.Move.STRAIGHT)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var out: Dictionary = {"rounds": {}, "shells": 0, "hits": 0, "called_s": -1.0, "called_km": -1.0, "by_radar": false}
	for t in 160 * 120:
		defenses.look(world)
		if out.called_s < 0.0 and defenses.scramble_called() >= 0:
			out.called_s = t / 120.0
			out.called_km = jet.position.distance_to(radar.position) / 1000.0
			out.by_radar = defenses.raid_by_radar
		defenses.control(drives)
		world.step([pilot.fly(jet)], drives)
		for end in world.rounds.ends:
			if end.get("jet", -1) == 0:
				out.hits += 1
		if jet.crashed or jet.position.x > 16000.0:
			break
	for k in defenses.sites:
		var site: RefCounted = world.vehicles[k]
		if site.has_gun and not site.fires_shells:
			out.rounds[k] = site.rounds_fired
		elif site.has_gun:
			out.shells += site.load_full - site.ammo
	return out


## An enemy landing craft sails in for the beach past the land side's
## defenses (from a script). Returns {"opened_m": each coastal gun's distance
## from the craft when it first fired (-1 if it never did), "reach_m": the
## coastal guns' reach, "nearest": the nearest a coastal gun's shell burst to
## the craft, m, "sunk_s", "beached_s" (-1 if not)}.
static func _run_in(script: GDScript) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	var defenses: RefCounted = _defenses(world, script)
	var c: int = world.add_ship("landing_craft", RUN_IN_FROM.x, RUN_IN_FROM.y, PI * 0.5, 1)
	var craft: RefCounted = world.vehicles[c]
	var helm: RefCounted = Helmsman.new()
	helm.speed = 22.0 * Fleet.KNOT
	helm.sail_route([[RUN_IN_FROM.x, RUN_IN_FROM.y], [RUN_IN_TO.x, RUN_IN_TO.y]], craft)
	var guns: Array = []
	for k in defenses.sites:
		if world.vehicles[k].has_gun and world.vehicles[k].fires_shells:
			guns.append(k)
	var out: Dictionary = {"opened_m": [], "reach_m": float(DataFiles.load_json(SITES_FILE).coastal_gun.gun.reach_m), "nearest": INF,
		"sunk_s": -1.0, "beached_s": -1.0}
	for k in guns:
		out.opened_m.append(-1.0)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	for t in 600 * 120:
		defenses.look(world)
		defenses.control(drives)
		drives[c] = helm.control(craft)
		var ammo: Array = []
		for k in guns:
			ammo.append(world.vehicles[k].ammo)
		world.step([], drives)
		for i in guns.size():
			var gun: RefCounted = world.vehicles[guns[i]]
			if gun.ammo < ammo[i] and out.opened_m[i] < 0.0:
				out.opened_m[i] = gun.position.distance_to(craft.position)
		for end in world.bomb_ends:
			var bomb: RefCounted = end.get("bomb")
			if bomb != null and guns.has(-2 - bomb.launcher):
				var at: Vector3 = end.get("at", bomb.position)
				out.nearest = minf(out.nearest, Vector2(at.x, at.z).distance_to(Vector2(craft.ground_x, craft.ground_z)))
		if craft.wrecked:
			out.sunk_s = (t + 1) / 120.0
			break
		if craft.aground:
			out.beached_s = (t + 1) / 120.0
			break
	return out


## Defenses fire on what they see: the raid flies over the landing beach and
## the airbase. Every anti-air site, at the beach and around the airbase,
## fires at it and their rounds strike it; the coastal guns, whose shells are
## for ships and ground targets, fire none at it. An enemy landing craft
## sailing in for the beach: the coastal guns hold their fire until it's
## within their reach (give or take the 50 m it sails while a shell flies),
## open within 400 m of it, and sink it before it beaches. Control: defenses with no crews at their guns fire nothing, and
## the landing craft beaches, caught.
func test_defenses_fire_on_what_they_see() -> Dictionary:
	var raid: Dictionary = _raid(Defenses, true)
	var unmanned_raid: Dictionary = _raid(UnmannedDefenses, true)
	var run: Dictionary = _run_in(Defenses)
	var unmanned_run: Dictionary = _run_in(UnmannedDefenses)
	var all_fired: bool = not raid.rounds.is_empty()
	var rounds: Array = []
	for k in raid.rounds:
		all_fired = all_fired and raid.rounds[k] > 0
		rounds.append(str(raid.rounds[k]))
	var held: bool = not run.opened_m.is_empty()
	var opened: Array = []
	for d in run.opened_m:
		held = held and d > 0.0 and d <= run.reach_m + LEAD_SLACK_M and d >= run.reach_m - OPENS_WITHIN_M
		opened.append("%.0f" % d)
	var passed: bool = all_fired and raid.hits > 0 and raid.shells == 0 and held and run.sunk_s >= 0.0
	var unmanned_rounds: int = 0
	for k in unmanned_raid.rounds:
		unmanned_rounds += unmanned_raid.rounds[k]
	var caught: bool = unmanned_rounds == 0 and unmanned_run.beached_s >= 0.0
	return {
		"name": "Defenses fire on what they see",
		"passed": passed and caught,
		"detail": "the raid over the beach and the airbase: the %d anti-air sites fired %s rounds, %d striking the jet; the coastal guns fired %d shells at it; a landing craft sailing in: the coastal guns opened at %s m (their reach %.0f m), a shell burst %.1f m from it at the nearest, and it sank at %.0f s; control: defenses with no crews fired %d rounds, and the landing craft beached at %.0f s, caught" % [
			raid.rounds.size(), ", ".join(rounds), raid.hits, raid.shells, ", ".join(opened), run.reach_m, run.nearest, run.sunk_s,
			unmanned_rounds, unmanned_run.beached_s],
	}


## The radar calls the scramble: the raid flies in at the airbase. With its
## radar standing, the scramble comes while the jet is more than 15 km from
## the radar, seen by the radar. With the radar wrecked first, it comes only
## when a crew close around the base sees the jet, within 8 km, and at least a
## minute later: kill the radar first and they launch late. Control: defenses
## whose radar sees nothing call the scramble that late even with it
## standing, caught.
func test_the_radar_calls_the_scramble() -> Dictionary:
	var standing: Dictionary = _raid(Defenses, true)
	var wrecked: Dictionary = _raid(Defenses, false)
	var blind: Dictionary = _raid(BlindRadarDefenses, true)
	var passed: bool = standing.called_s >= 0.0 and standing.by_radar and standing.called_km >= RADAR_KM \
			and wrecked.called_s >= 0.0 and not wrecked.by_radar and wrecked.called_km <= EYE_KM \
			and wrecked.called_s >= standing.called_s + LATER_S
	var caught: bool = blind.called_s < 0.0 or blind.called_s >= standing.called_s + LATER_S
	return {
		"name": "The radar calls the scramble",
		"passed": passed and caught,
		"detail": "with the radar standing the scramble came at %.1f s, %s, the jet %.1f km from the radar; with it wrecked, at %.1f s, %s, the jet %.1f km away, %.0f s later; control: a radar that sees nothing had the scramble come at %.1f s, %.1f km away, caught" % [
			standing.called_s, "seen by the radar" if standing.by_radar else "seen by eye", standing.called_km,
			wrecked.called_s, "seen by the radar" if wrecked.by_radar else "seen by eye", wrecked.called_km,
			wrecked.called_s - standing.called_s, blind.called_s, blind.called_km],
	}


## The airbase's runway and the carrier's deck (flight lines from a script)
## under heavy bombs: on the runway at the start and again a minute later,
## one beside it at the start, and one on the carrier's deck at the start;
## the carrier sunk 700 s in. Returns {"runway": each [from, to] s it was
## closed, "craters": the most it had to repair at once, "deck": each [from,
## to] s the deck was closed, "deck_at_end": whether it could launch at the
## end, "repair_s"}.
static func _flight_lines(script: GDScript) -> Dictionary:
	var world: RefCounted = TestWorlds.front_line()
	var deck_at: Vector3 = world.structures.deck_centre
	var carrier: int = world.add_ship("carrier", deck_at.x, deck_at.z, 0.0, 1)
	var repair_s: float = float(DataFiles.load_json(DEFENSES_FILE).repair_s)
	var runway: RefCounted = script.new().configure_runway(repair_s)
	var deck: RefCounted = script.new().configure_deck(carrier, repair_s)
	var heavy: int = world.bomb_type_index("heavy_bomb")
	var on_runway := Vector2(8500.0, 0.0)
	var beside := Vector2(8600.0, 400.0)
	var again := Vector2(8500.0, -600.0)
	for p in [on_runway, beside]:
		world.drop_bomb(heavy, -1, Vector3(p.x, world.terrain.height_at(p.x, p.y) + DROP_M, p.y), Vector3(0.0, -50.0, 0.0))
	world.drop_bomb(heavy, -1, deck_at + Vector3(0.0, DROP_M, 0.0), Vector3(0.0, -50.0, 0.0))
	var out: Dictionary = {"runway": [], "craters": 0, "deck": [], "deck_at_end": true, "repair_s": repair_s}
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var runway_open: bool = true
	var deck_open: bool = true
	for t in 1300 * 120:
		if t == 60 * 120:
			world.drop_bomb(heavy, -1, Vector3(again.x, world.terrain.height_at(again.x, again.y) + DROP_M, again.y), Vector3(0.0, -50.0, 0.0))
		if t == 700 * 120:
			world.vehicles[carrier].take_hit(INF)
		runway.update(world)
		deck.update(world)
		out.craters = maxi(out.craters, runway.damage.size())
		var r: bool = runway.can_launch(world)
		if r != runway_open:
			if not r:
				out.runway.append([t / 120.0, -1.0])
			else:
				out.runway[-1][1] = t / 120.0
			runway_open = r
		var d: bool = deck.can_launch(world)
		if d != deck_open:
			if not d:
				out.deck.append([t / 120.0, -1.0])
			else:
				out.deck[-1][1] = t / 120.0
			deck_open = d
		world.step([], drives)
	out.deck_at_end = deck.can_launch(world)
	return out


static func _spans(spans: Array) -> String:
	var parts: Array = []
	for s in spans:
		parts.append("%.1f to %s s" % [s[0], "%.1f" % s[1] if s[1] >= 0.0 else "the end"])
	return ", ".join(parts) if not parts.is_empty() else "never"


## A hit runway or deck can't launch or rearm: heavy bombs on the airbase's
## runway at the start and a minute later close it from the first burst
## until its crews have filled both craters, one at a time, two repair times
## later; one bursting beside it leaves no crater. A heavy bomb on the
## carrier's deck closes it for one repair time; once the carrier is sunk its
## deck never opens again. Control: a flight line blind to bursts never
## closes, caught.
func test_a_hit_runway_or_deck_cant_launch() -> Dictionary:
	var r: Dictionary = _flight_lines(Airfield)
	var blind: Dictionary = _flight_lines(BurstBlindAirfield)
	var repair: float = float(r.repair_s)
	var runway_ok: bool = r.runway.size() == 1 and r.craters == 2 and r.runway[0][1] >= 0.0 \
			and absf((r.runway[0][1] - r.runway[0][0]) - 2.0 * repair) <= 0.5
	var deck_ok: bool = r.deck.size() == 2 and r.deck[0][1] >= 0.0 and absf((r.deck[0][1] - r.deck[0][0]) - repair) <= 0.5 \
			and r.deck[1][1] < 0.0 and r.deck[1][0] >= 700.0 and not r.deck_at_end
	var caught: bool = blind.runway.is_empty() and blind.deck.size() <= 1 and (blind.deck.is_empty() or blind.deck[0][0] >= 700.0)
	return {
		"name": "A hit runway or deck can't launch",
		"passed": runway_ok and deck_ok and caught,
		"detail": "the runway, cratered twice (%d at once at most) and missed once beside it, was closed %s (two repairs of %.0f s); the deck, hit once, was closed %s, and with the carrier sunk at 700 s it %s; control: a flight line blind to bursts had the runway closed %s and the deck %s, caught" % [
			r.craters, _spans(r.runway), repair, _spans(r.deck), "never opened again" if not r.deck_at_end else "opened again",
			_spans(blind.runway), _spans(blind.deck)],
	}


## The two bases at war on the Front Line map: the airbase with its core
## buildings and the carrier (no waves, both sides out of tickets), and a
## match (from a script). In "airbase" the core buildings are wrecked one at a
## time, every 10 s from 10 s; in "carrier" the carrier is sunk at 10 s; in
## "stalemate" nothing happens. Returns {"over", "winner", "ended_s",
## "last_core_s": when the airbase's last core building was wrecked,
## "ran_s"}.
static func _match(script: GDScript, scenario: String) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var waves: Dictionary = DataFiles.load_json(WAVES_FILE).duplicate(true)
	waves.first_s = STALEMATE_S * 2.0
	var sights: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var columns: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var hope: Dictionary = DataFiles.load_json(HOPE_FILE)
	var land: RefCounted = BaseCommand.new().configure("airbase", waves, map, columns, sights, hope)
	var numbers: Dictionary = DataFiles.load_json(DEFENSES_FILE)
	land.defenses = Defenses.new().configure(world, {"airbase": {"core": numbers.front_line.airbase.core}}, land.side, sights,
			float(numbers.raid_over_s))
	var sea: RefCounted = BaseCommand.new().configure("carrier", waves, map, columns, sights, hope)
	sea.fleet = Fleet.new()
	var deck_at: Vector3 = world.structures.deck_centre
	sea.fleet.carrier = world.add_ship("carrier", deck_at.x, deck_at.z, 0.0, sea.side)
	land.tickets = 0
	sea.tickets = 0
	var match: RefCounted = script.new().configure([land, sea])
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var out: Dictionary = {"over": false, "winner": -1, "ended_s": -1.0, "last_core_s": -1.0, "ran_s": 0.0}
	var limit: int = STALEMATE_S * 120 if scenario == "stalemate" else 120 * 120
	for t in limit:
		if scenario == "airbase" and t >= 10 * 120 and t % (10 * 120) == 0:
			var n: int = t / (10 * 120) - 1
			if n < land.defenses.core.size():
				world.vehicles[land.defenses.core[n]].take_hit(INF)
				if n == land.defenses.core.size() - 1:
					out.last_core_s = t / 120.0
		if scenario == "carrier" and t == 10 * 120:
			world.vehicles[sea.fleet.carrier].take_hit(INF)
		land.update(world)
		sea.update(world)
		world.step([], drives)
		out.ran_s = (t + 1) / 120.0
		if match.update(world):
			out.over = true
			out.winner = match.winner
			out.ended_s = match.ended_at / 120.0
			break
	return out


## Only a fallen base ends a match (the No clock gate): with both sides out
## of tickets, the airbase's core buildings are wrecked one by one, and the
## match ends only on the tick its last one goes, the carrier side the
## winner; the carrier sunk ends a match with the land side the winner; and
## a stalemate, nothing happening and neither side with a ticket left, runs
## past three hours without ending. Control: a match that ends on a clock is
## caught ending the stalemate.
func test_only_a_fallen_base_ends_a_match() -> Dictionary:
	var airbase: Dictionary = _match(Match, "airbase")
	var carrier: Dictionary = _match(Match, "carrier")
	var stalemate: Dictionary = _match(Match, "stalemate")
	var clock: Dictionary = _match(ClockMatch, "stalemate")
	var passed: bool = airbase.over and airbase.winner == 1 and airbase.last_core_s >= 0.0 \
			and absf(airbase.ended_s - airbase.last_core_s) <= 1.0 / 60.0 \
			and carrier.over and carrier.winner == 0 and absf(carrier.ended_s - 10.0) <= 1.0 / 60.0 \
			and not stalemate.over and stalemate.ran_s >= 3.0 * 3600.0
	var caught: bool = clock.over
	return {
		"name": "Only a fallen base ends a match",
		"passed": passed and caught,
		"detail": "with neither side holding a ticket: the airbase's last core building wrecked at %.1f s, the match ended at %.1f s, won by side %d; the carrier sunk at 10 s, it ended at %.1f s, won by side %d; a stalemate ran %.0f s (%.1f hours) and %s; control: a match on a clock ended the stalemate at %.0f s, caught" % [
			airbase.last_core_s, airbase.ended_s, airbase.winner, carrier.ended_s, carrier.winner, stalemate.ran_s,
			stalemate.ran_s / 3600.0, "never ended" if not stalemate.over else "ENDED", clock.ended_s],
	}
