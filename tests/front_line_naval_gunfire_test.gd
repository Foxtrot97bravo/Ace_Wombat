## Prototype missions, Front Line's navy, its gunfire (sim/pilots/fleet.gd's
## crews, the carrier's base command's show_targets): the armed ships'
## crews look out and their guns are laid and fired by the gunner, used as
## it is (gunner.gd), on what they see; and the troops show them targets
## they can't see from the sea by firing on them. Measured from outside:
## where shells burst, whose they were, when guns fired and what's wrecked.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const DataFiles = preload("res://sim/data_files.gd")
const TestWorlds = preload("res://tests/test_worlds.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const Fleet = preload("res://sim/pilots/fleet.gd")
const Sight = preload("res://sim/pilots/sight.gd")
const UnmannedFleet = preload("res://tests/controls/unmanned_fleet.gd")
const SilentTroopsCommand = preload("res://tests/controls/silent_troops_command.gd")
const StickyShowingCommand = preload("res://tests/controls/sticky_showing_command.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array[String] = [
	"test_ships_fire_on_what_they_see",
	"test_troops_show_the_ships_a_target",
]

const FLEET_FILE: String = "res://data/naval/fleet.json"
const WAVES_FILE: String = "res://data/ground/waves.json"
const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const HOPE_FILE: String = "res://data/ground/hope.json"
const SHELLS_FILE: String = "res://data/ground/shells.json"

## The seen test: three enemy tanks on the landing beach's sand, in front of
## the beach exit, in plain view of the sea.
const ON_THE_BEACH: Array = [[-9450.0, 1300.0], [-9450.0, 1500.0], [-9450.0, 1700.0]]
## The shown test: three enemy tanks on the coast road from this point on,
## two road points apart, behind the cliffs; and the troops, two tanks, sent
## up the road toward them from this point to this one.
const HIDDEN_FROM: int = 170
const TROOPS_FROM: int = 140
const TROOPS_TO: int = 160
## Each is watched this long at most, s, and ends this long after the last
## enemy is wrecked.
const LIMIT_S: int = 150
const AFTER_S: int = 20
## Once the last enemy is wrecked, no ship may fire later than this, s.
const STOPS_WITHIN_S: float = 2.0


## The carrier side's base (from a script) with its fleet (from a script) on
## the Front Line map, sending no waves; enemy tanks at points; and, if
## `troops`, the troops sent up the coast road. Returns {"ship_fired": each
## time a ship fired, s, "ship_bursts": how far each ship's shell burst from
## the nearest enemy, m, "troops_near_s": when the troops' fire first burst
## within show_m of an enemy (-1 if never), "wrecked_s": when each enemy was
## wrecked (-1 if not), "round_ships_fired": rounds fired by the ships whose
## guns fire rounds, "hidden": whether every enemy was out of every armed
## ship's sight at the start, by line of sight and reach, "ended_s"}.
static func _gunfire(base_script: GDScript, fleet_script: GDScript, enemies_at: Array, troops: bool) -> Dictionary:
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	world.structures.configure(map)
	var waves: Dictionary = DataFiles.load_json(WAVES_FILE).duplicate(true)
	waves.first_s = LIMIT_S * 2.0
	var sights: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var base: RefCounted = base_script.new().configure("carrier", waves, map, DataFiles.load_json(COLUMNS_FILE),
			sights, DataFiles.load_json(HOPE_FILE))
	var fleet: RefCounted = fleet_script.new().configure_group(world, DataFiles.load_json(FLEET_FILE), map, base.side)
	base.fleet = fleet
	var enemies: Array = []
	for at in enemies_at:
		enemies.append(world.add_vehicle("tank", float(at[0]), float(at[1]), float(at[2]) if at.size() > 2 else 0.0, 0))
	var troop_places: Array = []
	if troops:
		var road: Array = map.roads.coast_road.points
		base._send_wave(world, 0, 0, ["tank", "tank"], road.slice(TROOPS_FROM, TROOPS_TO))
		troop_places = base.indices[0]
	# Which ships are armed: every ship of the fleet's with a gun.
	var armed: Array = []
	for k in world.vehicles.size():
		if world.vehicles[k].has_method("sail_speed") and world.vehicles[k].has_gun:
			armed.append(k)
	var out: Dictionary = {"ship_fired": [], "ship_bursts": [], "troops_near_s": -1.0, "wrecked_s": [], "round_ships_fired": 0,
		"hidden": _hidden(world, armed, enemies, sights), "ended_s": 0.0}
	for k in enemies:
		out.wrecked_s.append(-1.0)
	var show_m: float = float(sights.show_m)
	var drives: Array = []
	var last_wreck: int = -1
	for t in LIMIT_S * 120:
		base.update(world)
		drives.resize(world.vehicles.size())
		base.look(world)
		base.control(drives)
		fleet.control(world, drives)
		var ammo: Array = []
		for k in armed:
			ammo.append(world.vehicles[k].ammo)
		world.step([], drives)
		for i in armed.size():
			var ship: RefCounted = world.vehicles[armed[i]]
			var spent: int = ammo[i] - ship.ammo
			if spent > 0:
				if ship.fires_shells:
					out.ship_fired.append(t / 120.0)
				else:
					out.round_ships_fired += spent
		for end in world.bomb_ends:
			var bomb: RefCounted = end.get("bomb")
			if bomb == null or bomb.launcher > -2:
				continue
			var by: int = -2 - bomb.launcher
			var at: Vector3 = end.get("at", bomb.position)
			var nearest: float = INF
			for k in enemies:
				nearest = minf(nearest, Vector2(at.x, at.z).distance_to(Vector2(world.vehicles[k].ground_x, world.vehicles[k].ground_z)))
			if armed.has(by):
				out.ship_bursts.append(nearest)
			elif troop_places.has(by) and nearest <= show_m and out.troops_near_s < 0.0:
				out.troops_near_s = t / 120.0
		var all_wrecked: bool = true
		for i in enemies.size():
			if world.vehicles[enemies[i]].wrecked and out.wrecked_s[i] < 0.0:
				out.wrecked_s[i] = t / 120.0
				last_wreck = t
			all_wrecked = all_wrecked and out.wrecked_s[i] >= 0.0
		if (all_wrecked and t >= last_wreck + AFTER_S * 120) or t == LIMIT_S * 120 - 1:
			out.ended_s = (t + 1) / 120.0
			break
	return out


## Whether every enemy is out of every armed ship's crew's sight: the line
## from their eyes to its top blocked, or it beyond their eyes' reach.
static func _hidden(world: RefCounted, armed: Array, enemies: Array, sights: Dictionary) -> bool:
	for k in armed:
		var ship: RefCounted = world.vehicles[k]
		var eyes: Vector3 = Sight.eyes_of(ship)
		var reach: float = Sight.FIGHTER_SPOT_M * float(sights.optics.get(ship.id, 1.0)) / Sight.FIGHTER_SIZE_M
		for e in enemies:
			var enemy: RefCounted = world.vehicles[e]
			var top: Vector3 = enemy.position + Vector3(0.0, 2.0 * enemy.half.y, 0.0)
			if eyes.distance_to(top) <= reach * 2.0 * enemy.half.z and Sight.clear_line(world, eyes, top, world.tick):
				return false
	return true


static func _median(values: Array) -> float:
	if values.is_empty():
		return -1.0
	var sorted: Array = values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


static func _least(values: Array) -> float:
	return values.min() if not values.is_empty() else -1.0


static func _seconds(values: Array) -> String:
	var parts: Array = []
	for v in values:
		parts.append("%.1f" % v if v >= 0.0 else "never")
	return ", ".join(parts)


## Ships fire on what they see: three enemy tanks on the landing beach's
## sand, in plain view of the carrier group. The armed ships' crews spot
## them and the destroyers' main guns, laid by the gunner, shell them: their
## shells burst on or by the tanks, within a naval shell's full blast of one
## at least, and all three are wrecked within two minutes. The patrol boats'
## and carrier's guns, which fire rounds at jets, fire none. Control: a fleet
## with no crews at its guns fires nothing and wrecks nothing, and is caught.
func test_ships_fire_on_what_they_see() -> Dictionary:
	var enemies: Array = []
	for at in ON_THE_BEACH:
		enemies.append([at[0], at[1], PI * 0.5])
	var r: Dictionary = _gunfire(BaseCommand, Fleet, enemies, false)
	var control: Dictionary = _gunfire(BaseCommand, UnmannedFleet, enemies, false)
	var full_m: float = float(DataFiles.load_json(SHELLS_FILE).naval_shell.blast.full_within_m)
	var all_wrecked: bool = true
	for s in r.wrecked_s:
		all_wrecked = all_wrecked and s >= 0.0 and s <= 120.0
	var passed: bool = not r.hidden and all_wrecked and not r.ship_bursts.is_empty() and _least(r.ship_bursts) <= full_m \
			and r.round_ships_fired == 0
	var caught: bool = control.ship_fired.is_empty()
	for s in control.wrecked_s:
		caught = caught and s < 0.0
	return {
		"name": "Ships fire on what they see",
		"passed": passed and caught,
		"detail": "three enemy tanks on the beach, %s; the ships fired %d shells, the first at %.1f s, bursting %.1f m from a tank at the nearest and %.0f m at the median; the tanks wrecked at %s s; the round-firing guns fired %d; control: a fleet with no crews at its guns fired %d shells, %s" % [
			"in sight of the sea" if not r.hidden else "NOT in sight of any ship", r.ship_fired.size(),
			r.ship_fired[0] if not r.ship_fired.is_empty() else -1.0, _least(r.ship_bursts), _median(r.ship_bursts),
			_seconds(r.wrecked_s), r.round_ships_fired, control.ship_fired.size(), "caught" if caught else "NOT caught"],
	}


## Troops show the ships a target: three enemy tanks on the coast road behind
## the cliffs, out of every armed ship's sight, and two tanks of the troops
## sent up the road toward them. No ship fires until the troops' fire first
## bursts by one of the enemy; then the destroyers shell them where the troops
## see them, their shells bursting within a naval shell's blast of one at
## least, and all three are wrecked. Once the last is wrecked no ship fires
## more than 2 s later. Controls: troops who never show the ships a target
## leave the ships silent, and troops who keep a target shown after they've
## seen it go up have the ships firing on, and both are caught.
func test_troops_show_the_ships_a_target() -> Dictionary:
	var road: Array = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP).roads.coast_road.points
	var enemies: Array = []
	for i in 3:
		var p: Array = road[HIDDEN_FROM + i * 2]
		var q: Array = road[HIDDEN_FROM + i * 2 + 1]
		enemies.append([p[0], p[1], atan2(float(q[0]) - float(p[0]), -(float(q[1]) - float(p[1])))])
	var r: Dictionary = _gunfire(BaseCommand, Fleet, enemies, true)
	var silent: Dictionary = _gunfire(SilentTroopsCommand, Fleet, enemies, true)
	var sticky: Dictionary = _gunfire(StickyShowingCommand, Fleet, enemies, true)
	var edge_m: float = float(DataFiles.load_json(SHELLS_FILE).naval_shell.blast.edge_m)
	var last_wreck: float = -1.0
	var all_wrecked: bool = true
	for s in r.wrecked_s:
		all_wrecked = all_wrecked and s >= 0.0
		last_wreck = maxf(last_wreck, s)
	var waited: bool = r.troops_near_s >= 0.0 and not r.ship_fired.is_empty() and r.ship_fired[0] >= r.troops_near_s
	var stopped: bool = all_wrecked and not r.ship_fired.is_empty() and r.ship_fired[-1] <= last_wreck + STOPS_WITHIN_S
	var passed: bool = r.hidden and waited and all_wrecked and _least(r.ship_bursts) <= edge_m and stopped
	var sticky_last: float = -1.0
	for s in sticky.wrecked_s:
		sticky_last = maxf(sticky_last, s)
	var caught_silent: bool = silent.ship_fired.is_empty()
	var caught_sticky: bool = not sticky.ship_fired.is_empty() and sticky.ship_fired[-1] > sticky_last + STOPS_WITHIN_S
	return {
		"name": "Troops show the ships a target",
		"passed": passed and caught_silent and caught_sticky,
		"detail": "three enemy tanks on the coast road, %s; the troops' fire first burst by one at %.1f s, the ships first fired at %.1f s and fired %d shells, bursting %.1f m from a tank at the nearest and %.0f m at the median; the tanks wrecked at %s s, the ships' last shot %.1f s after the last; controls: troops never showing a target left the ships firing %d shells, %s; troops keeping a target shown had the ships still firing %.1f s after the last wreck, %s" % [
			"out of every armed ship's sight" if r.hidden else "IN some ship's sight", r.troops_near_s,
			r.ship_fired[0] if not r.ship_fired.is_empty() else -1.0, r.ship_fired.size(), _least(r.ship_bursts),
			_median(r.ship_bursts), _seconds(r.wrecked_s),
			(r.ship_fired[-1] - last_wreck) if not r.ship_fired.is_empty() else -1.0, silent.ship_fired.size(),
			"caught" if caught_silent else "NOT caught",
			(sticky.ship_fired[-1] - sticky_last) if not sticky.ship_fired.is_empty() else -1.0,
			"caught" if caught_sticky else "NOT caught"],
	}
