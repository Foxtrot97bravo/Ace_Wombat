## Scratch (Operation Poseidon's wip/): the cost of a full Front Line lobby:
## both bases sending company waves on the Front Line map, and jets (8 a side
## by default) flown by AI pilots, too tough to shoot down, fighting over the
## middle of the canyon road where the first waves meet. Times every part of
## every tick and prints the averages and the worst ticks part by part.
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

const PARTS: Array[String] = ["sending", "looking", "driving and gunning", "AI pilots", "the step"]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = float(args[0]) if args.size() > 0 else 12.0
	var per_side: int = int(args[1]) if args.size() > 1 else 8
	var show: int = int(args[2]) if args.size() > 2 else 12
	var world: RefCounted = TestWorlds.front_line()
	var waves: Dictionary = DataFiles.load_json("res://data/ground/waves.json")
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sights: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var bases: Array = []
	for name in ["airbase", "carrier"]:
		bases.append(BaseCommand.new().configure(name, waves, map, march, sights, hope))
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
	var count: int = roundi(minutes * 60.0 * 120.0)
	var most_rounds: int = 0
	for tick in count:
		var t := [Time.get_ticks_usec(), 0, 0, 0, 0, 0]
		for base in bases:
			base.update(world)
		drives.resize(world.vehicles.size())
		t[1] = Time.get_ticks_usec()
		for base in bases:
			base.look(world)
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
		var parts: Array = []
		for p in 5:
			parts.append(t[p + 1] - t[p])
			total[p] += t[p + 1] - t[p]
		var in_air: int = world.rounds.count() if world.rounds.has_method("count") else 0
		most_rounds = maxi(most_rounds, in_air)
		ticks.append([t[5] - t[0], tick, parts, world.vehicles.size()])
	ticks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var line: String = "%d ticks, %d jets, %d vehicles at the end; average per tick" % [count, world.jets.size(), world.vehicles.size()]
	var sum: float = 0.0
	for p in 5:
		line += " %.3f ms %s," % [total[p] / 1000.0 / count, PARTS[p]]
		sum += total[p] / 1000.0 / count
	print(line + " %.3f ms in all" % sum)
	var over: int = 0
	for e in ticks:
		if e[0] > 8333:
			over += 1
	print("%d ticks over 8.3 ms (%.2f%%)" % [over, 100.0 * over / count])
	for i in mini(show, ticks.size()):
		var e: Array = ticks[i]
		var s: String = "tick %6d (%.1f s), %3d vehicles: %.2f ms =" % [e[1], e[1] / 120.0, e[3], e[0] / 1000.0]
		for p in 5:
			s += " %s %.2f," % [PARTS[p], e[2][p] / 1000.0]
		print(s)
	quit()
