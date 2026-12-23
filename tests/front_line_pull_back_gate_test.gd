## Front Line piece 13's gate, Pulling back pays (the Build plan): in 100
## scripted fights, a unit that pulls back in good time keeps at least twice
## the vehicles and men of the same unit holding until it breaks, and
## everything that falls back joins its side's next wave without costing
## tickets again; no unit pulls back from a fight it's winning.
##
## The fights come in twins (PAIRS of them), the measured wave deciding for
## itself and then, if it pulled back, the same fight with it told to hold
## (holding until it breaks). Two kinds, turn about:
## - attack: a wave on the march comes over a low ridge FAR out (drawn per
##   fight, past the defender's reach) into one wave set up hull-down on the
##   forward slope of another (its crest CREST_Z behind it, its convoy over
##   it); the attacking wave is measured.
## - hold: a wave set up hull-down on open ground, the crest of a low ridge
##   CREST behind it (drawn per fight) and its road home over it, faces two or
##   three waves coming on from COMING_FROM_M out; it is measured.
## Either way the measured wave's base sends its next wave down its road the
## moment the measured wave gives way (pulls back or breaks), and another once
## all it has left is home. What it kept: pulling back, its own vehicles and
## men alive once it is out of the fight (dug in at its spot, home, or joined
## with its next wave, whichever first); broken, KEEP_S after it broke. A
## vehicle's crew counts as men, in it or bailed out. Kept is summed over the
## twins where the deciding wave pulled back. It joined once every living
## member of it rides in a wave its base sent later, and that cost nothing if
## its base spent no more than the waves it sent. A fight is won once every
## enemy wave has broken, pulled back or died while the measured wave hadn't
## given way; an enemy wave that starts to pull back after the measured wave
## gave way pulled back from a fight it was winning.
##
## Each fight's record is kept in user://pull_back_gate/<key>/, the key a
## hash of every file the fights can depend on (sim/, data/, native/bin/,
## the controls it uses, this file and the hope test it borrows from), so a
## run cut off by a restart picks up where it stopped, and fights already
## fought on the same code by wip/gate_fill.gd (two at once, one a core) are
## read back rather than fought again. The sim is the same every time from
## the same start, so a kept record is the fight itself.
##
## Controls, each deciding on a few of the same fights and held against the
## gate's own wave held on them, each caught by the gate: a wave that pulls
## back on its hope alone (pulls back from fights held would win), one that
## pulls back only once its hope is all but gone and one that throws no smoke
## (keep less than twice what holding does), a base whose waves never join
## and one that charges for joining.
extends RefCounted

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const HopeTest = preload("res://tests/front_line_hope_test.gd")
const HopeOnlyColumn = preload("res://tests/controls/hope_only_column.gd")
const LateColumn = preload("res://tests/controls/late_column.gd")
const SmokelessColumn = preload("res://tests/controls/smokeless_column.gd")
const ApartBaseCommand = preload("res://tests/controls/apart_base_command.gd")
const ChargingJoinBaseCommand = preload("res://tests/controls/charging_join_base_command.gd")

const STAGE: String = "Prototype missions: Front Line"
const TESTS: Array = ["test_pulling_back_pays"]

const COLUMNS_FILE: String = "res://data/ground/columns.json"
const SIGHTS_FILE: String = "res://data/ground/sights.json"
const HOPE_FILE: String = "res://data/ground/hope.json"
const WAVES_FILE: String = "res://data/ground/waves.json"

## The gate: twins of fights, and what a wave that pulls back keeps against
## its held twin, at least.
const PAIRS: int = 50
const KEEPS_AT_LEAST: float = 2.0
## The ground: level GROUND_M above the sea, each ridge RIDGE_M high with
## slopes SLOPE_M long.
const GROUND_M: float = 10.0
const RIDGE_M: float = 25.0
const SLOPE_M: float = 400.0
## attack: the defender's crest behind its line; the attacker's ridge between
## these out in front; the attacking wave on the march, its lead this far
## behind that crest and the rest strung out behind it on its road, which
## starts this far behind the crest.
const CREST_Z: float = 150.0
const FAR_LEAST_M: float = 3600.0
const FAR_MOST_M: float = 4800.0
const BEHIND_FAR_M: float = 200.0
const ATTACK_BACK_M: float = 2200.0
## hold: the crest behind the measured wave's line between these; the waves
## coming on start this far out, on roads this far to each side.
const CREST_LEAST_M: float = 150.0
const CREST_MOST_M: float = 1200.0
const COMING_FROM_M: float = 3000.0
const COMING_OFF_LEAST_M: float = 350.0
const COMING_OFF_MOST_M: float = 550.0
## Both: the holding wave's road runs this far back to its base.
const ROAD_BACK_M: float = 1500.0
## A fight runs at most this long; it ends this long after the measured wave
## joined its next wave or its kept was counted held, or after it won.
const MOST_S: float = 480.0
const AFTER_S: float = 5.0
const WON_AFTER_S: float = 20.0
## A broken wave's kept is counted this long after it broke.
const KEEP_S: float = 90.0
## The controls' fights: holding against two waves, holding against three,
## and attacking.
const HOLD_TWO_FIGHTS: Array = [1, 5, 9, 13]
const HOLD_THREE_FIGHTS: Array = [3, 7, 11, 15]
const ATTACK_FIGHTS: Array = [0, 2]


func test_pulling_back_pays() -> Dictionary:
	var main: Dictionary = gate(range(PAIRS), Column, BaseCommand)
	# The controls decide alone; each is held against the gate's own wave held
	# until it broke on the same fight (one that never pulled back fought it
	# as held).
	var hope_only: Dictionary = against(gate(HOLD_TWO_FIGHTS, HopeOnlyColumn, BaseCommand, true).records, main.records)
	var late: Dictionary = against(gate(HOLD_THREE_FIGHTS, LateColumn, BaseCommand, true).records, main.records)
	var smokeless: Dictionary = against(gate(HOLD_THREE_FIGHTS, SmokelessColumn, BaseCommand, true).records, main.records)
	var apart: Dictionary = _sum(gate(ATTACK_FIGHTS, Column, ApartBaseCommand, true).records, ATTACK_FIGHTS)
	var charging: Dictionary = _sum(gate(ATTACK_FIGHTS, Column, ChargingJoinBaseCommand, true).records, ATTACK_FIGHTS)
	var same_two: Dictionary = against(_only(main.records, HOLD_TWO_FIGHTS), main.records)
	var same_three: Dictionary = against(_only(main.records, HOLD_THREE_FIGHTS), main.records)
	var same_attack: Dictionary = _sum(main.records, ATTACK_FIGHTS)
	var caught_hope_only: bool = hope_only.won_pulled > 0
	var caught_late: bool = not _keeps(late)
	var caught_smokeless: bool = not _keeps(smokeless)
	var caught_apart: bool = apart.joined < apart.pulled
	var caught_charging: bool = charging.join_cost > 0
	var caught: bool = caught_hope_only and caught_late and caught_smokeless and caught_apart and caught_charging
	return {
		"name": "Pulling back pays",
		"passed": main.passed and caught,
		"detail": ("in %d fights (%d twins), %d waves pulled back, %d never did (%d of them won); "
				+ "pulling back kept %d vehicles and %d men, the same waves held until they broke %d and %d (%.2fx and %.2fx, at least %.0fx); %s; "
				+ "%d of %d that pulled back joined their side's next wave, for %d tickets more; %d pulled back from a fight their held twin won; "
				+ "%d enemy waves pulled back after the measured wave gave way; "
				+ "controls: pulling back on hope alone pulled back from %d fights its held twin won (the gate's wave %d, same fights) %s; "
				+ "pulling back late kept %.2fx and %.2fx of holding (the gate's wave %.2fx and %.2fx) %s; "
				+ "throwing no smoke kept %.2fx and %.2fx %s; "
				+ "a base whose waves never join had %d of %d join (the gate's %d of %d) %s; "
				+ "one charging for it spent %d tickets more (the gate's %d) %s; %s") % [
			main.fights, main.twins, main.pulled, main.fights - main.pulled, main.won, main.kept_vehicles, main.kept_men,
			main.held_vehicles, main.held_men, main.ratio_vehicles, main.ratio_men, KEEPS_AT_LEAST, _by_kind(main),
			main.joined, main.pulled, main.join_cost, main.won_pulled, main.enemy_after,
			hope_only.won_pulled, same_two.won_pulled, "caught" if caught_hope_only else "NOT caught",
			late.ratio_vehicles, late.ratio_men, same_three.ratio_vehicles, same_three.ratio_men,
			"caught" if caught_late else "NOT caught",
			smokeless.ratio_vehicles, smokeless.ratio_men, "caught" if caught_smokeless else "NOT caught",
			apart.joined, apart.pulled, same_attack.joined, same_attack.pulled, "caught" if caught_apart else "NOT caught",
			charging.join_cost, same_attack.join_cost, "caught" if caught_charging else "NOT caught",
			"all caught" if caught else "NOT all caught"],
	}


## The gate over `fights`, the measured wave from `column_script` under a base
## from `base_script`: each fight decided, and held too where it pulled back
## (unless `deciding_only`). Returns its sums, whether it passed, and each
## fight's record.
static func gate(fights: Array, column_script: GDScript, base_script: GDScript, deciding_only: bool = false) -> Dictionary:
	var records: Array = []
	for n in fights:
		var decides: Dictionary = fight(n, false, column_script, base_script)
		var held: Dictionary = {}
		if decides.pulled_s >= 0.0 and not deciding_only:
			held = fight(n, true, column_script, base_script)
		records.append({"n": n, "decides": decides, "held": held})
	var r: Dictionary = _sum(records, fights)
	r.records = records
	return r


## Deciding waves' records against the gate's own records of the same fights
## held: what each decider kept against its fight held until it broke (the
## gate's held twin, or the gate's decider where it never pulled back, which
## fought it as held), over all of them; and how many pulled back from a fight
## held won.
static func against(records: Array, main: Array) -> Dictionary:
	var r: Dictionary = {"twins": 0, "kept_vehicles": 0, "kept_men": 0, "held_vehicles": 0, "held_men": 0, "won_pulled": 0}
	for record in records:
		var held: Dictionary = {}
		for m in main:
			if m.n == record.n:
				held = m.decides if m.held.is_empty() else m.held
		if held.is_empty():
			continue
		var d: Dictionary = record.decides
		r.twins += 1
		r.kept_vehicles += int(d.kept.vehicles)
		r.kept_men += int(d.kept.men)
		r.held_vehicles += int(held.kept.vehicles)
		r.held_men += int(held.kept.men)
		r.won_pulled += int(d.pulled_s >= 0.0 and held.won_s >= 0.0)
	r.ratio_vehicles = float(r.kept_vehicles) / maxf(float(r.held_vehicles), 1.0)
	r.ratio_men = float(r.kept_men) / maxf(float(r.held_men), 1.0)
	return r


static func _only(records: Array, fights: Array) -> Array:
	var out: Array = []
	for record in records:
		if fights.has(record.n):
			out.append(record)
	return out


## Sums the records of `fights`.
static func _sum(records: Array, fights: Array) -> Dictionary:
	var r: Dictionary = {"fights": 0, "twins": 0, "pulled": 0, "won": 0, "kept_vehicles": 0, "kept_men": 0, "held_vehicles": 0,
		"held_men": 0, "joined": 0, "join_cost": 0, "won_pulled": 0, "enemy_after": 0, "kinds": {}}
	for record in records:
		if not fights.has(record.n):
			continue
		var d: Dictionary = record.decides
		var h: Dictionary = record.held
		r.fights += 1
		r.enemy_after += int(d.enemy_pulled_after) + int(h.get("enemy_pulled_after", 0))
		if d.pulled_s < 0.0:
			r.won += int(d.won_s >= 0.0)
			continue
		r.pulled += 1
		r.joined += int(d.joined_s >= 0.0)
		r.join_cost += maxi(int(d.get("join_cost", 0)), 0)
		if h.is_empty():
			continue
		r.twins += 1
		r.won_pulled += int(h.won_s >= 0.0)
		r.kept_vehicles += int(d.kept.vehicles)
		r.kept_men += int(d.kept.men)
		r.held_vehicles += int(h.kept.vehicles)
		r.held_men += int(h.kept.men)
		if not r.kinds.has(d.kind):
			r.kinds[d.kind] = [0, 0, 0, 0, 0]
		var k: Array = r.kinds[d.kind]
		k[0] += 1
		k[1] += int(d.kept.vehicles)
		k[2] += int(d.kept.men)
		k[3] += int(h.kept.vehicles)
		k[4] += int(h.kept.men)
	r.ratio_vehicles = float(r.kept_vehicles) / maxf(float(r.held_vehicles), 1.0)
	r.ratio_men = float(r.kept_men) / maxf(float(r.held_men), 1.0)
	r.passed = r.twins > 0 and _keeps(r) and r.joined == r.pulled and r.join_cost == 0 and r.won_pulled == 0 \
			and r.enemy_after == 0
	return r


static func _keeps(r: Dictionary) -> bool:
	return r.twins > 0 and r.ratio_vehicles >= KEEPS_AT_LEAST and r.ratio_men >= KEEPS_AT_LEAST


static func _by_kind(r: Dictionary) -> String:
	var parts: Array = []
	for kind in ["attack", "hold"]:
		if r.kinds.has(kind):
			var k: Array = r.kinds[kind]
			parts.append("%s: %d twins, %d and %d against %d and %d" % [kind, k[0], k[1], k[2], k[3], k[4]])
	return "; ".join(parts)


## Where kept records live: one folder per hash of the code and data.
const KEPT_DIR: String = "user://pull_back_gate"
## The folders and files whose contents the fights depend on.
const DEPENDS_ON: Array = ["res://sim", "res://data", "res://native/bin",
	"res://tests/front_line_pull_back_gate_test.gd", "res://tests/front_line_hope_test.gd",
	"res://tests/controls/hope_only_column.gd", "res://tests/controls/late_column.gd",
	"res://tests/controls/smokeless_column.gd", "res://tests/controls/apart_base_command.gd",
	"res://tests/controls/charging_join_base_command.gd", "res://tests/controls/charging_base_command.gd"]

static var _key: String = ""


## Fight n, its measured wave from `column_script` under a base from
## `base_script`, told to hold or not: the record kept for it on this code if
## there is one, else fought and kept.
static func fight(n: int, holds: bool, column_script: GDScript, base_script: GDScript) -> Dictionary:
	var path: String = "%s/%s/%d_%s_%s_%s.json" % [KEPT_DIR, source_key(), n, "held" if holds else "decides",
		column_script.resource_path.get_file().get_basename(), base_script.resource_path.get_file().get_basename()]
	if FileAccess.file_exists(path):
		var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if kept is Dictionary:
			return kept
	var r: Dictionary = _fight(n, holds, column_script, base_script)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(r))
	return r


## A hash of every file the fights depend on (DEPENDS_ON), worked out once.
static func source_key() -> String:
	if _key != "":
		return _key
	var files: Array = []
	for root in DEPENDS_ON:
		if root.ends_with(".gd"):
			files.append(root)
		else:
			_list_files(root, files)
	files.sort()
	var lines: PackedStringArray = []
	for f in files:
		lines.append("%s %s" % [f, FileAccess.get_md5(f)])
	_key = "\n".join(lines).md5_text()
	return _key


static func _list_files(dir_path: String, out: Array) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for f in dir.get_files():
		if not f.ends_with(".import") and not f.ends_with(".uid"):
			out.append(dir_path.path_join(f))
	for d in dir.get_directories():
		_list_files(dir_path.path_join(d), out)


## Fight n, fought.
static func _fight(n: int, holds: bool, column_script: GDScript, base_script: GDScript) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6007 + 7919 * n
	var attack: bool = n % 2 == 0
	var far: float = rng.randf_range(FAR_LEAST_M, FAR_MOST_M)
	var crest: float = CREST_Z if attack else rng.randf_range(CREST_LEAST_M, CREST_MOST_M)
	var coming: int = 2 + (n / 2) % 2
	var off: float = rng.randf_range(COMING_OFF_LEAST_M, COMING_OFF_MOST_M)
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	make_ground(world.terrain, crest, -far if attack else INF)
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var sight_numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var hope_numbers: Dictionary = DataFiles.load_json(HOPE_FILE)
	var numbers: Dictionary = DataFiles.load_json(WAVES_FILE).duplicate(true)
	numbers.every_s = 1.0e9
	var back: float = float(numbers.bunched_m) * (march.wave.size() - 1)
	var map := {"roads": {"home": {"points": [[0.0, ROAD_BACK_M], [0.0, 0.0]]}}}
	if attack:
		numbers.bases = {
			"holder": {"side": 0, "tickets": 400, "routes": [{"road": "home", "from": "start"}]},
			"other": {"side": 1, "tickets": 400, "routes": [{"road": "attack", "from": "start"}]}}
		map.roads["attack"] = {"points": [[0.0, -far - ATTACK_BACK_M], [0.0, ROAD_BACK_M]]}
	else:
		numbers.bases = {
			"holder": {"side": 0, "tickets": 400, "routes": [{"road": "home", "from": "start"}]},
			"other": {"side": 1, "tickets": -1, "routes": [{"road": "left", "from": "start"},
				{"road": "right", "from": "start"}, {"road": "middle", "from": "start"}].slice(0, coming)}}
		map.roads["left"] = {"points": [[-off, -COMING_FROM_M - back], [-off, ROAD_BACK_M]]}
		map.roads["right"] = {"points": [[off, -COMING_FROM_M - back], [off, ROAD_BACK_M]]}
		map.roads["middle"] = {"points": [[0.0, -COMING_FROM_M - back], [0.0, ROAD_BACK_M]]}
	var holder: RefCounted = (BaseCommand if attack else base_script).new().configure("holder", numbers, map, march,
			sight_numbers, hope_numbers)
	var other: RefCounted = (base_script if attack else BaseCommand).new().configure("other", numbers, map, march,
			sight_numbers, hope_numbers)
	other.waves_sent = 2 * n
	var base: RefCounted = other if attack else holder
	base.column_script = column_script
	var column: RefCounted = _set_up_holder(world, holder, Column if attack else column_script, march, sight_numbers,
			hope_numbers, numbers, n)
	holder.next_tick = 1 << 50
	var measured: RefCounted = column
	if attack:
		other.next_tick = 1 << 50
		measured = _set_up_attacker(world, other, march, sight_numbers, hope_numbers, numbers, map.roads.attack.points,
				ATTACK_BACK_M - BEHIND_FAR_M)
	var bases: Array = [holder, other]
	var drives: Array = []
	var squad_drives: Array = []
	var r: Dictionary = {"kind": "attack" if attack else "hold", "far": snappedf(far, 1.0), "crest": snappedf(crest, 1.0),
		"coming": 1 if attack else coming, "pulled_s": -1.0, "broke_s": -1.0, "joined_s": -1.0, "won_s": -1.0,
		"enemy_pulled_after": 0, "spot": -1.0}
	var members: Array = measured.vehicles + measured.squads
	var tickets: int = base.tickets
	var waves_sent_at: int = base.waves_sent
	var gave_way: int = -1
	var enemy_pulled: Dictionary = {}
	var kept_at: int = -1
	var home_sent: bool = false
	var tick: int = 0
	while tick < roundi(MOST_S * SimConstants.TICK_RATE):
		_tick(world, bases, drives, squad_drives)
		tick += 1
		measured.holds = holds
		var enemies: Array = holder.columns if attack else other.columns
		var now: float = snappedf(tick / SimConstants.TICK_RATE, 0.1)
		if r.pulled_s < 0.0 and measured.pulling_back:
			r.pulled_s = now
			r.spot = snappedf(measured.fall_back_to, 1.0) if measured.fall_back_to > -INF else -1.0
		if r.broke_s < 0.0 and measured.broken:
			r.broke_s = now
		# Giving way, its base sends its next wave.
		if gave_way < 0 and (measured.pulling_back or measured.broken):
			gave_way = tick
			base.next_tick = tick + 1
		if r.won_s < 0.0 and gave_way < 0 and not enemies.is_empty():
			var all_beaten: bool = true
			for c in enemies:
				if not c.broken and not c.pulling_back and _alive(c.vehicles + c.squads) > 0:
					all_beaten = false
			if all_beaten:
				r.won_s = now
		for c in enemies:
			if gave_way >= 0 and c.pulling_back and not enemy_pulled.get(c, false):
				r.enemy_pulled_after += 1
			enemy_pulled[c] = c.pulling_back
		# Home, broken or with no spot: once all it has left is home, its base
		# sends its next wave, which takes them along.
		if not home_sent and (measured.broken or (measured.pulling_back and measured.fall_back_to == -INF)) \
				and _all_home(base, measured):
			home_sent = true
			base.next_tick = tick + 1
		if r.joined_s < 0.0 and not holds and (measured.pulling_back or measured.holding_spot or measured.handed.size() > 0) \
				and _joined(base, measured, members):
			r.joined_s = now
			r.join_cost = tickets - base.tickets - (base.waves_sent - waves_sent_at) * base.wave_cost()
		if kept_at < 0 and (r.joined_s >= 0.0 or (measured.holding_spot and measured.dug_in) or (home_sent and r.broke_s < 0.0)
				or (r.broke_s >= 0.0 and tick >= roundi((r.broke_s + KEEP_S) * SimConstants.TICK_RATE))):
			kept_at = tick
			r.kept = _kept(members)
		if kept_at >= 0 and (r.joined_s >= 0.0 or holds) and tick >= kept_at + roundi(AFTER_S * SimConstants.TICK_RATE):
			break
		if _alive(members) == 0:
			break
		if r.won_s >= 0.0 and gave_way < 0 and tick >= roundi((r.won_s + WON_AFTER_S) * SimConstants.TICK_RATE):
			break
	if kept_at < 0:
		r.kept = _kept(members)
	r.end_s = snappedf(tick / SimConstants.TICK_RATE, 0.1)
	return r


## The holding wave, set up hull-down in its line at the end of its road
## (from `column_script`), its platoon on foot between its pairs' tanks, its
## convoy convoy_back_m behind, led by `holder`.
static func _set_up_holder(world: RefCounted, holder: RefCounted, column_script: GDScript, march: Dictionary,
		sight_numbers: Dictionary, hope_numbers: Dictionary, numbers: Dictionary, n: int) -> RefCounted:
	var held: Array = HopeTest._held_places(march)
	for i in march.wave.size():
		if Column.ROLES[march.wave[i]] == Column.Role.TRUCK:
			held[1][i] = float(held[1][i]) - HopeTest.HOLD_CONVOY_M + float(march.convoy_back_m)
	var unit: RefCounted = HopeTest._unit(world, march, sight_numbers, [[0.0, ROAD_BACK_M], [0.0, 0.0]], ROAD_BACK_M,
			held[1], 0, HopeTest.Role.HOLDS, column_script, held[0])
	var column: RefCounted = unit.column
	var tanks: Array = []
	for i in march.wave.size():
		if march.wave[i] == "tank":
			tanks.append(i)
	var bodies: Array = []
	var rides: Array = []
	var squad_at: Array = []
	for k in march.platoon.size():
		var a: int = tanks[(2 * k) % tanks.size()]
		var b: int = tanks[(2 * k + 1) % tanks.size()]
		var q: int = world.add_squad(String(march.platoon[k].kind), 0.5 * (float(held[0][a]) + float(held[0][b])),
				maxf(float(held[1][a]), float(held[1][b])), 0.0, 0)
		squad_at.append(q)
		bodies.append(world.squads[q])
		rides.append(int(march.platoon[k].rides))
	column.take_platoon(bodies, rides, sight_numbers)
	column.set_up_in_place()
	column.give_hope(hope_numbers, 100003 + 101 * n)
	column.man_guns(world.bomb_types, world.gun_types, 7919 + 97 * n)
	var crews: Dictionary = numbers.levels[0]
	for sight in column.sights + column.squad_sights:
		sight.reaction = float(crews.reaction_s)
		sight.optics *= float(crews.optics)
	holder.columns.append(column)
	holder.indices.append(unit.indices)
	holder.squad_indices.append(squad_at)
	holder.route_of.append(0)
	holder.level_of.append(0)
	holder.waves_sent = 1
	return column


## The attacking wave (from its base's column_script), on the march down
## `points`, its lead `lead_at` m along and the rest strung out behind it at
## its march gaps, its platoon riding, as its base would lead it.
static func _set_up_attacker(world: RefCounted, base: RefCounted, march: Dictionary, sight_numbers: Dictionary,
		hope_numbers: Dictionary, numbers: Dictionary, points: Array, lead_at: float) -> RefCounted:
	var unit: RefCounted = HopeTest._unit(world, march, sight_numbers, points, lead_at, HopeTest._march_back(march), 1,
			HopeTest.Role.COMES_ON, base.column_script)
	var column: RefCounted = unit.column
	var bodies: Array = []
	var rides: Array = []
	var squad_at: Array = []
	for entry in march.platoon:
		var i: int = int(entry.rides)
		var carrier: RefCounted = column.vehicles[i]
		var k: int = world.add_squad(String(entry.kind), carrier.position.x, carrier.position.z, carrier.heading, 1)
		world.squad_ride(k, unit.indices[i], carrier.seats[0])
		bodies.append(world.squads[k])
		rides.append(i)
		squad_at.append(k)
	column.take_platoon(bodies, rides, sight_numbers)
	var number: int = base.waves_sent
	column.give_hope(hope_numbers, 100003 * 2 + 101 * number)
	column.man_guns(world.bomb_types, world.gun_types, 7919 * 2 + 97 * number)
	var crews: Dictionary = numbers.levels[0]
	for sight in column.sights + column.squad_sights:
		sight.reaction = float(crews.reaction_s)
		sight.optics *= float(crews.optics)
	base.columns.append(column)
	base.indices.append(unit.indices)
	base.squad_indices.append(squad_at)
	base.route_of.append(0)
	base.level_of.append(0)
	base.waves_sent += 1
	return column


## Whether every living member of `column` now rides in a wave its base sent
## later (joined where they met, or handed over at home and taken out).
static func _joined(base: RefCounted, column: RefCounted, members: Array) -> bool:
	var any: bool = false
	for body in members:
		if body.wrecked:
			continue
		any = true
		var found: bool = false
		for c in base.columns:
			if c != column and (c.vehicles.has(body) or c.squads.has(body)):
				found = true
				break
		if not found:
			return false
	return any


static func _all_home(base: RefCounted, column: RefCounted) -> bool:
	for body in column.vehicles + column.squads:
		if not body.wrecked and not base._home(column, body):
			return false
	return true


## How many of a wave's own vehicles and men are alive: a vehicle's crew
## counts as men, in it or bailed out.
static func _kept(members: Array) -> Dictionary:
	var vehicles: int = 0
	var men: int = 0
	for body in members:
		if body.wrecked:
			continue
		if body.get("men") != null:
			men += body.men
		else:
			vehicles += 1
			men += body.crew
	return {"vehicles": vehicles, "men": men}


static func _alive(members: Array) -> int:
	var alive: int = 0
	for body in members:
		alive += int(not body.wrecked)
	return alive


## Level ground GROUND_M above the sea with a low ridge across it, its crest
## at `crest` (behind the holding wave's line at z 0), and another at `far`
## if that's finite.
static func make_ground(terrain: RefCounted, crest: float, far: float) -> void:
	terrain.cell_size = 10.0
	terrain.cells_x = 1
	terrain.cells_z = 1200
	terrain.origin_x = 0.0
	terrain.origin_z = -9000.0
	var heights := PackedFloat32Array()
	for j in terrain.cells_z + 1:
		var z: float = terrain.origin_z + j * terrain.cell_size
		var h: float = GROUND_M
		for at in [crest, far]:
			if is_inf(at):
				continue
			var u: float = (z - at) / SLOPE_M
			if absf(u) < 1.0:
				h += RIDGE_M * 0.5 * (1.0 + cos(PI * u))
		heights.append(h)
		heights.append(h)
	terrain.heights = heights
	terrain._setup()


static func _tick(world: RefCounted, bases: Array, drives: Array, squad_drives: Array) -> void:
	for base in bases:
		base.update(world)
	drives.resize(world.vehicles.size())
	squad_drives.resize(world.squads.size())
	BaseCommand.look_all(world, bases)
	for base in bases:
		base.control(drives, squad_drives)
	world.step([], drives, squad_drives)
