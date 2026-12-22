## Scratch (Operation Poseidon's wip/): one of the waves test's meetings with
## both waves' state every 5 s from a time on.
## Run: godot --headless --path . --script res://wip/meeting_timeline.gd -- [n] [from_s]
extends SceneTree

const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://sim/pilots/column.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const WavesTest = preload("res://tests/front_line_waves_test.gd")
const GAP_LEAST_M: float = WavesTest.GAP_LEAST_M
const GAP_MOST_M: float = WavesTest.GAP_MOST_M
const OFF_MOST_M: float = WavesTest.OFF_MOST_M
const ROAD_M: float = WavesTest.ROAD_M
const REMNANT: Array[String] = WavesTest.REMNANT
const LIMIT_S: int = WavesTest.LIMIT_S
const WATCH_S: int = WavesTest.WATCH_S
const COLUMNS_FILE: String = WavesTest.COLUMNS_FILE
const SIGHTS_FILE: String = WavesTest.SIGHTS_FILE
const HOPE_FILE: String = WavesTest.HOPE_FILE


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(args[0]) if args.size() > 0 else 0
	var from_s: float = float(args[1]) if args.size() > 1 else 0.0
	print(JSON.stringify(meeting(n, Column, from_s)))
	quit()


static func _spent(column: RefCounted) -> bool:
	return WavesTest._spent(column)


static func _alive(column: RefCounted) -> int:
	return WavesTest._alive(column)


static func _lead_along(column: RefCounted) -> float:
	return WavesTest._lead_along(column)


static func meeting(n: int, script: GDScript, from_s: float) -> Dictionary:
	var lopsided: bool = n % 2 == 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 4241 + 7919 * n
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	# Level ground 10 m above the sea (at sea level it would be sea).
	world.terrain.make_flat(10.0)
	var march: Dictionary = DataFiles.load_json(COLUMNS_FILE)
	var sight_numbers: Dictionary = DataFiles.load_json(SIGHTS_FILE)
	var hope_numbers: Dictionary = DataFiles.load_json(HOPE_FILE)
	var gap: float = rng.randf_range(GAP_LEAST_M, GAP_MOST_M)
	var off: float = rng.randf_range(-OFF_MOST_M, OFF_MOST_M)
	var columns: Array = []
	var indices: Array = []
	for side in 2:
		var x: float = 0.0 if side == 0 else off
		var way: float = -1.0 if side == 0 else 1.0
		var points: Array = [[x, -way * ROAD_M], [x, way * ROAD_M]]
		var kinds: Array = march.wave if side == 0 or not lopsided else REMNANT
		var members: Array = []
		var places: Array = []
		for i in kinds.size():
			var z: float = -way * (gap * 0.5 + 25.0 * i)
			var k: int = world.add_vehicle(kinds[i], x, z, 0.0 if side == 0 else PI, side)
			places.append(k)
			members.append(world.vehicles[k])
		var column: RefCounted = script.new()
		column.form(members, points, march, sight_numbers, side)
		column.give_hope(hope_numbers, 31 * n + side + 1)
		column.man_guns(world.bomb_types, world.gun_types, 1009 * n + 101 * side)
		columns.append(column)
		indices.append(places)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var m: Dictionary = {"finish_s": -1.0, "winner": -1, "spent": false, "outcome": "none", "moved": 0.0,
		"first_seer": -1, "first_setter": -1}
	var seen_at: Array = [-1, -1]
	var set_at: Array = [-1, -1]
	var decided: int = -1
	var from_along: float = 0.0
	var tick: int = 0
	# Crews that bail out join their waves as the bases' do, and go where
	# their waves lead them.
	var squad_at: Array = [[], []]
	var squads_seen: int = 0
	var squad_drives: Array = []
	while tick < LIMIT_S * 120:
		squads_seen = BaseCommand.take_crews(world, columns, squad_at, squads_seen)
		for column in columns:
			column.look(world)
		var was_contact: Array = [columns[0].contact, columns[1].contact]
		var was_dug: Array = [columns[0].dug_in, columns[1].dug_in]
		for c in 2:
			var out: Array = columns[c].control()
			for i in out.size():
				drives[indices[c][i]] = out[i]
		for c in 2:
			if seen_at[c] < 0 and columns[c].contact < INF:
				seen_at[c] = tick
			if set_at[c] < 0 and columns[c].bounding:
				set_at[c] = tick
		if m.finish_s < 0.0:
			for c in 2:
				if columns[c].broken or columns[c].pulling_back or _alive(columns[c]) == 0:
					m.finish_s = tick / 120.0
					var other: int = 1 - c
					if not columns[other].broken and not columns[other].pulling_back and _alive(columns[other]) > 0:
						m.winner = other
					break
		elif m.winner >= 0 and decided < 0:
			var w: RefCounted = columns[m.winner]
			var dug: bool = w.dug_in and not was_dug[m.winner]
			var drove: bool = was_contact[m.winner] < INF and w.contact == INF and not w.dug_in and not w.broken \
					and not w.pulling_back
			if dug or drove:
				m.spent = _spent(w)
				m.outcome = "dug in" if dug else "drove on"
				decided = tick
				from_along = _lead_along(w)
			elif w.broken or w.pulling_back:
				m.outcome = "none"
				decided = tick
		squad_drives.resize(world.squads.size())
		for c in 2:
			for k in squad_at[c].size():
				squad_drives[squad_at[c][k]] = columns[c].squad_drives[k]
		world.step([], drives, squad_drives)
		tick += 1
		if tick >= roundi(from_s * 120.0) and tick % 600 == 0:
			var parts: Array = []
			for c in 2:
				var col: RefCounted = columns[c]
				var alive: int = 0
				for v in col.vehicles:
					alive += int(not v.wrecked)
				parts.append("%d: %s hope %.2f alive %d contact %s engaged %.0f s ago fire %.0f s ago under %s sees %.0f known %.0f cantwin %s spent %s" % [c,
						"broken" if col.broken else "pulling back" if col.pulling_back else "holding spot" if col.holding_spot
						else "dug in" if col.dug_in else "pursuing" if col.pursuing else "bounding" if col.bounding else "marching",
						col.hope.hope, alive, "INF" if col.contact == INF else "%.0f" % col.contact, (col.ticks - col._last_engaged) / 120.0,
						(col.ticks - col.hope.last_fire_at) / 120.0, col._under_fire(), col.hope.seen_enemies, col._known_enemies(),
						col._cant_win(), _spent(col)])
			print("  %5.0f s | %s" % [tick / 120.0, " || ".join(parts)])
		if decided >= 0 and tick - decided >= WATCH_S * 120:
			break
	if m.outcome == "drove on":
		m.moved = _lead_along(columns[m.winner]) - from_along
	if seen_at[0] >= 0 and seen_at[1] >= 0 and seen_at[0] != seen_at[1]:
		m.first_seer = 0 if seen_at[0] < seen_at[1] else 1
	elif seen_at[0] >= 0 and seen_at[1] < 0:
		m.first_seer = 0
	elif seen_at[1] >= 0 and seen_at[0] < 0:
		m.first_seer = 1
	if set_at[0] >= 0 and (set_at[1] < 0 or set_at[0] < set_at[1]):
		m.first_setter = 0
	elif set_at[1] >= 0 and (set_at[0] < 0 or set_at[1] < set_at[0]):
		m.first_setter = 1
	return m


