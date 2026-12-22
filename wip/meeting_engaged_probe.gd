## Scratch (Operation Poseidon's wip/): one of the waves test's meetings,
## stepped here as the test steps it, printing after the loser breaks what
## keeps the winner's fight from being over: every enemy its crews have in
## sight within the contact distance that isn't running from it, and the
## loser's living vehicles' speed and place.
## Given a vehicle of the loser's, it prints its driver's every second for
## 20 s after the break.
## Run: godot --headless --path . --script res://wip/meeting_engaged_probe.gd -- <meeting> [vehicle]
extends SceneTree

const WavesTest = preload("res://tests/front_line_waves_test.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const Terrain = preload("res://sim/world/terrain.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Column = preload("res://sim/pilots/column.gd")
const AccountHope = preload("res://wip/account_hope.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var n: int = int(args[0]) if args.size() > 0 else 6
	var watch_one: int = int(args[1]) if args.size() > 1 else -1
	var verbose: bool = args.size() > 2 and args[2] == "verbose"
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
		column.give_hope(hope_numbers, 31 * n + side + 1, AccountHope)
		column.man_guns(world.bomb_types, world.gun_types, 1009 * n + 101 * side)
		columns.append(column)
		indices.append(places)
	var drives: Array = []
	drives.resize(world.vehicles.size())
	var finish: int = -1
	var winner: int = -1
	for tick in WavesTest.LIMIT_S * 120:
		for column in columns:
			column.look(world)
		for c in 2:
			var out: Array = columns[c].control()
			for i in out.size():
				drives[indices[c][i]] = out[i]
		if finish < 0:
			for c in 2:
				if columns[c].broken:
					finish = tick
					winner = 1 - c
					columns[winner].hope.watch_from = columns[winner].ticks + 1
					print("side %d broke at %.1f s; winner %d, lost %d, hope %.2f, spent %s" % [c, tick / 120.0, winner,
						columns[winner].vehicles.size() - WavesTest._alive(columns[winner]), columns[winner].hope.hope,
						WavesTest._spent(columns[winner])])
		elif watch_one >= 0 and (tick - finish) % 120 == 0 and tick - finish <= 20 * 120:
			var l: RefCounted = columns[1 - winner]
			var d: RefCounted = l.drivers[watch_one]
			var v: RefCounted = l.vehicles[watch_one]
			var room: float = d.leader_driver.along - d.along - (d.leader.half.z + v.half.z) - d.gap if d.leader != null else INF
			print("  %.0f s: %s %d speed %.2f heading %.2f throttle %.2f brake %.2f steer %.2f along %.1f lane %.1f off %.1f leader %s room %.1f stop_at %s route %d pts" % [
				(tick - finish) / 120.0, v.id, watch_one, v.speed, v.heading, d.drive.throttle, d.drive.brake, d.drive.steer,
				d.along, d.lane, d.off_line(v), d.leader.id if d.leader != null else "none", room, str(d.stop_at), d.route.size()])
		if finish >= 0 and (tick - finish) % (30 * 120) == 0 and tick > finish:
			var w: RefCounted = columns[winner]
			var l: RefCounted = columns[1 - winner]
			print("%.0f s after: winner dug in %s, broken %s, bounding %s, pursuing %s (chased %.0f m), contact %.0f, %.1f s since engaged, %.1f s since a runner; loser has lost %d" % [
				(tick - finish) / 120.0, w.dug_in, w.broken, w.bounding, w.pursuing,
				w._foremost_in_line() - w._pursue_from if w.pursuing else 0.0, w.contact, (w.ticks - w._last_engaged) / 120.0,
				(w.ticks - w._last_runner) / 120.0, l.vehicles.size() - WavesTest._alive(l)])
			for i in (w.vehicles.size() if verbose else 0):
				if w.vehicles[i].wrecked:
					continue
				for seen in w.sights[i].spotted():
					if seen.kind == "vehicle" and seen.in_sight and w._fights_on(w.vehicles[i], seen):
						print("   %s %d engaged by one at %s heading %s, %.0f m off" % [w.vehicles[i].id, i, str(seen.at),
							str(seen.heading), w.vehicles[i].position.distance_to(seen.at)])
			for i in (l.vehicles.size() if verbose else 0):
				var v: RefCounted = l.vehicles[i]
				if not v.wrecked:
					print("   loser's %s %d at (%.0f, %.0f) speed %.1f along %.0f pulled off %s" % [v.id, i, v.ground_x,
						v.ground_z, v.speed, l.drivers[i].along, l.drivers[i].pulled_off])
			if w.dug_in or w.broken or not w.bounding or (tick - finish) > 400 * 120:
				break
		world.step([], drives)
	quit()
