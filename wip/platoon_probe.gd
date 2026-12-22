## Scratch (Operation Poseidon's wip/): the waves test's meetings with each
## full wave bringing its platoon (columns.json), riding as the base command
## puts it on. Prints, side by side, when and where each squad got off, how
## long it took to its first place, how many bounds it ran, its share of set-up
## ticks gone to ground, the men it lost and to what, its anti-tank shots and
## hits; when the line moved up; how the meeting ended, the remount and who
## was left behind; and what the squads cost the tick.
## Run: godot --headless --path . --script res://wip/platoon_probe.gd -- [first] [count] [no squads: 0/1]
extends SceneTree

const WavesTest = preload("res://tests/front_line_waves_test.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://wip/timed_column.gd")
const TimedGunner = preload("res://wip/timed_gunner.gd")
const SimConstants = preload("res://sim/sim_constants.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var first: int = int(args[0]) if args.size() > 0 else 0
	var count: int = int(args[1]) if args.size() > 1 else 2
	var bare: bool = args.size() > 2 and args[2] == "1"
	for n in range(first, first + count):
		_meeting(n, bare)
	quit()


func _meeting(n: int, bare: bool) -> void:
	var lopsided: bool = n % 2 == 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 4241 + 7919 * n
	var world: RefCounted = SimWorld.new()
	world.terrain = Terrain.new()
	world.terrain.make_flat(10.0)
	var march: Dictionary = DataFiles.load_json(WavesTest.COLUMNS_FILE)
	var sight_numbers: Dictionary = DataFiles.load_json(WavesTest.SIGHTS_FILE)
	var hope_numbers: Dictionary = DataFiles.load_json(WavesTest.HOPE_FILE)
	var gap: float = rng.randf_range(WavesTest.GAP_LEAST_M, WavesTest.GAP_MOST_M)
	var off: float = rng.randf_range(-WavesTest.OFF_MOST_M, WavesTest.OFF_MOST_M)
	var columns: Array = []
	var indices: Array = []
	var squad_at: Array = []
	for side in 2:
		var x: float = 0.0 if side == 0 else off
		var way: float = -1.0 if side == 0 else 1.0
		var points: Array = [[x, -way * WavesTest.ROAD_M], [x, way * WavesTest.ROAD_M]]
		var kinds: Array = march.wave if side == 0 or not lopsided else WavesTest.REMNANT
		var members: Array = []
		var places: Array = []
		for i in kinds.size():
			var z: float = -way * (gap * 0.5 + 25.0 * i)
			var k: int = world.add_vehicle(kinds[i], x, z, 0.0 if side == 0 else PI, side)
			places.append(k)
			members.append(world.vehicles[k])
		var column: RefCounted = Column.new()
		column.form(members, points, march, sight_numbers, side)
		var bodies: Array = []
		var rides: Array = []
		var mine: Array = []
		if not bare and kinds.size() == march.wave.size():
			for entry in march.platoon:
				var i: int = int(entry.rides)
				var carrier: RefCounted = members[i]
				var k: int = world.add_squad(entry.kind, carrier.position.x, carrier.position.z, carrier.heading, side)
				world.squad_ride(k, places[i], carrier.seats[0])
				bodies.append(world.squads[k])
				rides.append(i)
				mine.append(k)
		column.take_platoon(bodies, rides, sight_numbers)
		column.give_hope(hope_numbers, 31 * n + side + 1)
		column.man_guns(world.bomb_types, world.gun_types, 1009 * n + 101 * side)
		for s in column.squads.size():
			if column.squad_gunners[s] != null:
				var timed: RefCounted = TimedGunner.new()
				timed.take_post(column.squads[s], column.squad_sights[s], world.bomb_types[column.squads[s].shell_type],
					null, 1009 * n + 101 * side + 50 + s)
				column.squad_gunners[s] = timed
		columns.append(column)
		indices.append(places)
		squad_at.append(mine)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var squad_drives: Array = []
	squad_drives.resize(world.squads.size())
	# Per squad: got off (s, along route, metres behind the line), first place
	# (s), bounds, set-up ticks, of them gone to ground, men lost by cause,
	# shots, hits.
	var log: Array = []
	for k in world.squads.size():
		log.append({"off_s": -1.0, "off_behind": 0.0, "placed_s": -1.0, "bounds": 0, "set": 0, "down": 0,
			"lost": {}, "shots": 0, "hits": 0, "goal": Vector2.INF})
	var advances: Array = [[], []]
	var line_was: Array = [columns[0].line_at, columns[1].line_at]
	var finish_s: float = -1.0
	var winner: int = -1
	var outcome: String = "none"
	var remount: Array = [-1.0, -1.0]
	var remounted: Array = [-1.0, -1.0]
	var pursued: Array = [[-1.0, -1.0], [-1.0, -1.0]]
	var decided: int = -1
	var spent_ms: float = 0.0
	var look_ms: float = 0.0
	var control_ms: float = 0.0
	var step_ms: float = 0.0
	var tick: int = 0
	while tick < 1500 * 120:
		var t0: int = Time.get_ticks_usec()
		for column in columns:
			column.look(world)
		var t1: int = Time.get_ticks_usec()
		look_ms += (t1 - t0) / 1000.0
		var was_contact: Array = [columns[0].contact, columns[1].contact]
		var was_dug: Array = [columns[0].dug_in, columns[1].dug_in]
		for c in 2:
			var out: Array = columns[c].control()
			for i in out.size():
				drives[indices[c][i]] = out[i]
			for s in squad_at[c].size():
				squad_drives[squad_at[c][s]] = columns[c].squad_drives[s]
		var riding: Array = []
		for squad in world.squads:
			riding.append(squad.riding)
		var t2: int = Time.get_ticks_usec()
		control_ms += (t2 - t1) / 1000.0
		world.step([], drives, squad_drives)
		var t3: int = Time.get_ticks_usec()
		step_ms += (t3 - t2) / 1000.0
		spent_ms += (t3 - t0) / 1000.0
		for end in world.bomb_ends:
			var squads_hit: Dictionary = end.damage.get("squads", {})
			for k in squads_hit:
				var by: String = end.bomb.type.id
				log[k].lost[by] = int(log[k].lost.get(by, 0)) + int(squads_hit[k])
			var launcher: int = int(end.launcher)
			for k in world.squads.size():
				if launcher == world.squad_launcher(k):
					if int(end.get("vehicle", -1)) >= 0:
						log[k].hits += 1
		for k in world.squads.size():
			var squad: RefCounted = world.squads[k]
			var c: int = 0 if squad_at[0].has(k) else 1
			var s: int = squad_at[c].find(k)
			var column: RefCounted = columns[c]
			if squad.shells_to_fire > 0:
				log[k].shots += 1
			if riding[k] >= 0 and squad.riding < 0 and log[k].off_s < 0.0:
				log[k].off_s = tick / 120.0
				log[k].off_behind = column.line_at - column._squad_along(s)
			if column.bounding and not column.broken and not column.pursuing and column._remount_since < 0 \
					and squad.riding < 0 and not squad.wrecked:
				log[k].set += 1
				if squad.covered >= 1.0:
					log[k].down += 1
				var goal: Variant = column.leaders[s].goal
				if goal != null and goal != log[k].goal:
					if log[k].goal != Vector2.INF and goal.distance_to(log[k].goal) > 20.0:
						log[k].bounds += 1
					log[k].goal = goal
				if log[k].placed_s < 0.0 and goal != null and column.leaders[s].there():
					log[k].placed_s = tick / 120.0
		for c in 2:
			if columns[c].line_at != line_was[c] and columns[c].deployed:
				advances[c].append(roundi(tick / 120.0))
			line_was[c] = columns[c].line_at
			if columns[c]._remount_since >= 0 and remount[c] < 0.0:
				remount[c] = tick / 120.0
			if columns[c]._remount_since < 0 and remount[c] >= 0.0 and remounted[c] < 0.0:
				remounted[c] = tick / 120.0
			if columns[c].pursuing and pursued[c][0] < 0.0:
				pursued[c][0] = tick / 120.0
			if not columns[c].pursuing and pursued[c][0] >= 0.0 and pursued[c][1] < 0.0:
				pursued[c][1] = tick / 120.0
		if finish_s < 0.0:
			for c in 2:
				if columns[c].broken or WavesTest._alive(columns[c]) == 0:
					finish_s = tick / 120.0
					if not columns[1 - c].broken and WavesTest._alive(columns[1 - c]) > 0:
						winner = 1 - c
					break
		elif winner >= 0 and decided < 0:
			var w: RefCounted = columns[winner]
			if w.dug_in and not was_dug[winner]:
				outcome = "dug in"
				decided = tick
			elif was_contact[winner] < INF and w.contact == INF and not w.dug_in and not w.broken:
				outcome = "drove on"
				decided = tick
		tick += 1
		if decided >= 0 and tick - decided >= WavesTest.WATCH_S * 120:
			break
	print("== meeting %d (%s, %s): over at %.0f s, winner %d, %s; %.2f ms a tick over %d ticks (looks %.2f, controls %.2f, step %.2f)" % [n,
		"lopsided" if lopsided else "even", "no squads" if bare else "with squads", finish_s, winner, outcome,
		spent_ms / tick, tick, look_ms / tick, control_ms / tick, step_ms / tick])
	print("  in the controls: march %.2f ms, guns %.2f ms, squads %.2f ms a tick" % [Column.march_us / 1000.0 / tick,
		Column.guns_us / 1000.0 / tick, Column.lead_us / 1000.0 / tick])
	print("  squads' gunners: %.2f ms a tick over %d calls" % [TimedGunner.control_us / 1000.0 / tick, TimedGunner.calls])
	for c in 2:
		var column: RefCounted = columns[c]
		print("  side %d: line moved up at %s s; pursued %.0f to %.0f s; remount %.0f to %.0f s; broken %s, dug in %s" % [c,
			str(advances[c]), pursued[c][0], pursued[c][1], remount[c], remounted[c], column.broken, column.dug_in])
		for s in squad_at[c].size():
			var k: int = squad_at[c][s]
			var squad: RefCounted = world.squads[k]
			var l: Dictionary = log[k]
			print("    %-16s men %2d, off at %5.0f s (%4.0f m behind the line), first place %5.0f s, %d bounds, down %3d%% of %4.0f s set up, lost %s, shots %d hits %d, riding %d, %.0f m along"
				% [squad.id, squad.men, l.off_s, l.off_behind, l.placed_s, l.bounds,
				roundi(100.0 * l.down / maxf(l.set, 1.0)), l.set / 120.0, str(l.lost), l.shots, l.hits, squad.riding,
				column._squad_along(s)])
		var lead: float = WavesTest._lead_along(column)
		print("    its lead vehicle %.0f m along" % lead)
