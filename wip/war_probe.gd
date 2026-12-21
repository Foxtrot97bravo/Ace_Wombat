## Scratch (Operation Poseidon's wip/): the cost of a full Front Line lobby:
## both bases sending company waves on the Front Line map, and jets (8 a side
## by default) flown by AI pilots, too tough to shoot down, fighting over the
## middle of the canyon road where the first waves meet. Times every part of
## every tick and prints the averages and the worst ticks part by part.
## Also estimates each tick with the gunners' target search spread over its
## 24 ticks (each tick's driving and gunning swapped for its window's average),
## as it would be once each gunner searches on its own tick.
## Run: godot --headless --path . --script res://wip/war_probe.gd -- [minutes] [jets a side] [worst to show]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const Radio = preload("res://sim/pilots/ai/radio.gd")
const AIFights = preload("res://tests/ai_fights.gd")
const ProfilingWorld = preload("res://wip/profiling_world.gd")
const ProfilingColumn = preload("res://wip/profiling_column.gd")

const PARTS: Array[String] = ["sending", "looking", "driving and gunning", "AI pilots", "the step"]
## The step's parts the profiling world times.
const STEP_PARTS: Array[String] = ["flares", "jets", "jets' ground", "vehicles", "one vehicle's most", "missiles",
	"launches", "rounds", "firing", "falling", "shells", "stores", "resupply"]
## The columns' parts the profiling column times (march holds hold, hold
## holds trucks).
const COLUMN_PARTS: Array[String] = ["gunners", "gunners: tank", "gunners: anti_air_vehicle",
	"one gunner's most", "gunners over 1 ms", "march", "hold", "trucks", "run", "cover", "column look",
	"crews' looks", "listening", "friends", "spotted lists", "spotted lists for gunners", "spotted lists made", "nearest along"]
## The gunners search for targets once every this many ticks.
const SEARCH_TICKS: int = 24


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = float(args[0]) if args.size() > 0 else 12.0
	var per_side: int = int(args[1]) if args.size() > 1 else 8
	var show: int = int(args[2]) if args.size() > 2 else 12
	var world: RefCounted = ProfilingWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	world.structures.configure(DataFiles.load_json(TestWorlds.FRONT_LINE_MAP))
	ProfilingWorld.clear()
	var waves: Dictionary = DataFiles.load_json("res://data/ground/waves.json")
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sights: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var bases: Array = []
	for name in ["airbase", "carrier"]:
		var base: RefCounted = BaseCommand.new().configure(name, waves, map, march, sights, hope)
		base.column_script = ProfilingColumn
		bases.append(base)
	# The jets: team 0 (the airbase's side) to the east, team 1 to the west,
	# over the middle of the canyon road.
	var road: Array = map.roads.canyon_road.points
	var middle_point: Array = road[road.size() / 2]
	var middle := Vector3(float(middle_point[0]), 0.0, float(middle_point[1]))
	middle.y = world.terrain.height_at(middle.x, middle.z) + 1800.0
	AIFights.warm_up()
	var ai_data: Dictionary = AIFights.ai_data()
	var team_of := PackedInt32Array()
	var callsigns: Dictionary = {}
	for i in 2 * per_side:
		team_of.append(i % 2)
		callsigns[i] = "%s %d" % [["Viper", "Raven"][i % 2], i + 1]
	world.jet_sides = team_of
	for i in 2 * per_side:
		var east: float = 1.0 if team_of[i] == 0 else -1.0
		var at: Vector3 = middle + Vector3(east * 3000.0, 150.0 * (i / 2), 400.0 * (i / 2) - 200.0 * per_side)
		var ahead := Vector3(-east, 0.0, 0.0)
		var facing := Basis.looking_at(ahead, Vector3.UP)
		var jet: RefCounted = JetFactory.create("light_fighter")
		jet.place(at, ahead * 220.0, facing.get_rotation_quaternion())
		jet.core_spool = 0.85
		for k in jet.structure.size():
			jet.structure[k] = 1.0e12
		world.add_jet(jet)
		jet.measure(world)
	var radio: RefCounted = Radio.new(float(ai_data.radio.call_s))
	var pilots: Array = []
	for i in 2 * per_side:
		var skill: RefCounted = Skill.make(Skill.Level.VETERAN, "turn_fighter", ai_data)
		pilots.append(AIPilot.new(world, i, team_of, radio, skill, {"flight": PackedInt32Array([i]),
			"job": {"kind": "patrol"}, "callsigns": callsigns, "seed": 7 + i, "home": middle}))
	var drives: Array = []
	var ticks: Array = []
	var total := [0, 0, 0, 0, 0]
	var step_total: Dictionary = {}
	var count: int = roundi(minutes * 60.0 * 120.0)
	for tick in count:
		ProfilingWorld.clear()
		var t := [Time.get_ticks_usec(), 0, 0, 0, 0, 0]
		for base in bases:
			base.update(world)
		drives.resize(world.vehicles.size())
		t[1] = Time.get_ticks_usec()
		BaseCommand.look_all(world, bases)
		t[2] = Time.get_ticks_usec()
		for base in bases:
			base.control(drives)
		t[3] = Time.get_ticks_usec()
		var inputs: Array = []
		for p in pilots:
			inputs.append(p.fly())
		t[4] = Time.get_ticks_usec()
		world.step(inputs, drives)
		t[5] = Time.get_ticks_usec()
		var step_parts: Dictionary = ProfilingWorld.spent.duplicate()
		for key in step_parts:
			step_total[key] = step_total.get(key, 0) + step_parts[key]
		var parts: Array = []
		for p in 5:
			parts.append(t[p + 1] - t[p])
			total[p] += t[p + 1] - t[p]
		ticks.append([t[5] - t[0], tick, parts, world.vehicles.size(), step_parts, world.missiles.size(),
			world.rounds.count()])
	# Each tick with the gunners' search spread: its driving and gunning
	# swapped for the average over its window of SEARCH_TICKS ticks.
	var spread := PackedInt32Array()
	spread.resize(count)
	for w in range(0, count, SEARCH_TICKS):
		var end: int = mini(w + SEARCH_TICKS, count)
		var dg: int = 0
		for k in range(w, end):
			dg += ticks[k][2][2]
		for k in range(w, end):
			spread[k] = ticks[k][0] - ticks[k][2][3] - ticks[k][2][2] + dg / (end - w)
	# Minute by minute, as every seat a player's: the average, the worst, and
	# the worst with the search spread.
	for m in range(0, count, 7200):
		var end: int = mini(m + 7200, count)
		var sum_m: int = 0
		var worst_m: int = 0
		var worst_spread: int = 0
		var over_spread: int = 0
		for k in range(m, end):
			var without: int = ticks[k][0] - ticks[k][2][3]
			sum_m += without
			worst_m = maxi(worst_m, without)
			worst_spread = maxi(worst_spread, spread[k])
			if spread[k] > 8333:
				over_spread += 1
		print("minute %2d: %3d vehicles, %4d rounds at its end; without AI %.2f ms average, worst %.2f ms; gunners spread: worst %.2f ms, %d ticks over 8.3 ms" % [
			m / 7200 + 1, ticks[end - 1][3], ticks[end - 1][6], sum_m / 1000.0 / (end - m), worst_m / 1000.0,
			worst_spread / 1000.0, over_spread])
	var by_spread: Array = []
	for k in count:
		by_spread.append([spread[k], ticks[k]])
	by_spread.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var over_spread_all: int = 0
	for e in by_spread:
		if e[0] > 8333:
			over_spread_all += 1
	print("with the gunners' search spread and every seat a player's: %d ticks over 8.3 ms (%.2f%%)" % [over_spread_all, 100.0 * over_spread_all / count])
	for i in mini(show, by_spread.size()):
		var e: Array = by_spread[i][1]
		var s3: String = "  spread: tick %6d (%.1f s), %3d vehicles: %.2f ms = sending %.2f, looking %.2f, the step %.2f (" % [
			e[1], e[1] / 120.0, e[3], by_spread[i][0] / 1000.0, e[2][0] / 1000.0, e[2][1] / 1000.0, e[2][4] / 1000.0]
		for key in STEP_PARTS:
			if e[4].get(key, 0) >= 100:
				s3 += "%s %.2f, " % [key, e[4][key] / 1000.0]
		s3 += "%d rounds in the air)" % e[6]
		print(s3)
	# The anti-air gunners' calls, timed from outside, by how many enemy jets
	# their crew had in sight.
	var by_jets: Dictionary = {}
	for c in ProfilingWorld.anti_air_calls:
		var b: int = mini(c[1], 8)
		if not by_jets.has(b):
			by_jets[b] = [0, 0, 0, 0, 0]
		var row: Array = by_jets[b]
		if c[3]:
			row[2] += 1
			row[3] += c[0]
			row[4] = maxi(row[4], c[0])
		else:
			row[0] += 1
			row[1] += c[0]
	var keys: Array = by_jets.keys()
	keys.sort()
	print("anti-air gunners' calls by enemy jets in their crew's sight (calls under 1 ms sampled 1 in 24):")
	for b in keys:
		var row: Array = by_jets[b]
		print("  %s jets in sight: %d sampled under 1 ms averaging %.2f ms; %d over 1 ms averaging %.2f ms, the most %.2f ms" % [
			str(b) + ("+" if b == 8 else ""), row[0], row[1] / 1000.0 / maxi(row[0], 1), row[2],
			row[3] / 1000.0 / maxi(row[2], 1), row[4] / 1000.0])
	print("%d ticks where one vehicle's drive took over 1 ms; the worst: %s" % [ProfilingWorld.slow_vehicles.size(),
		str(ProfilingWorld.slow_vehicles.slice(0, 0))])
	var slow: Array = ProfilingWorld.slow_vehicles.duplicate()
	slow.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	for e in slow.slice(0, 8):
		print("  slow drive: tick %d, %.2f ms, a %s, wrecked %s, speed %.1f m/s, covered %.2f, on %s at %s" % [
			e[0], e[1] / 1000.0, e[2], e[3], e[4], e[5], e[6], str(e[7])])
	ticks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var line: String = "%d ticks, %d jets, %d vehicles at the end; average per tick" % [count, world.jets.size(), world.vehicles.size()]
	var sum: float = 0.0
	for p in 5:
		line += " %.3f ms %s," % [total[p] / 1000.0 / count, PARTS[p]]
		sum += total[p] / 1000.0 / count
	print(line + " %.3f ms in all" % sum)
	var in_step: String = "  of the step:"
	for key in STEP_PARTS:
		in_step += " %s %.3f ms," % [key, step_total.get(key, 0) / 1000.0 / count]
	print(in_step)
	var in_columns: String = "  of driving and gunning:"
	for key in COLUMN_PARTS:
		in_columns += " %s %.3f ms," % [key, step_total.get(key, 0) / 1000.0 / count]
	print(in_columns)
	var over: int = 0
	var over_humans: int = 0
	var worst_humans: Array = []
	for e in ticks:
		if e[0] > 8333:
			over += 1
		var without: int = e[0] - e[2][3]
		if without > 8333:
			over_humans += 1
		worst_humans.append([without, e])
	worst_humans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("%d ticks over 8.3 ms (%.2f%%); without the AI pilots, as with every seat a player's, %d (%.2f%%), the worst %.2f ms" % [
		over, 100.0 * over / count, over_humans, 100.0 * over_humans / count, worst_humans[0][0] / 1000.0])
	for i in mini(4, worst_humans.size()):
		var e: Array = worst_humans[i][1]
		var s2: String = "  without AI: tick %6d (%.1f s): %.2f ms =" % [e[1], e[1] / 120.0, worst_humans[i][0] / 1000.0]
		for p in 5:
			if p != 3:
				s2 += " %s %.2f," % [PARTS[p], e[2][p] / 1000.0]
		s2 += " (of the step:"
		for key in STEP_PARTS:
			if e[4].get(key, 0) >= 100:
				s2 += " %s %.2f," % [key, e[4].get(key, 0) / 1000.0]
		s2 += " %d rounds in the air; of driving and gunning:" % e[6]
		for key in COLUMN_PARTS:
			s2 += " %s %.2f," % [key, e[4].get(key, 0) / 1000.0]
		s2 += ")"
		print(s2)
	for i in mini(show, ticks.size()):
		var e: Array = ticks[i]
		var s: String = "tick %6d (%.1f s), %3d vehicles: %.2f ms =" % [e[1], e[1] / 120.0, e[3], e[0] / 1000.0]
		for p in 5:
			s += " %s %.2f," % [PARTS[p], e[2][p] / 1000.0]
		s += " (of the step:"
		for key in STEP_PARTS:
			s += " %s %.2f," % [key, e[4].get(key, 0) / 1000.0]
		s += " %d missiles, %d rounds in the air)" % [e[5], e[6]]
		print(s)
	quit()
