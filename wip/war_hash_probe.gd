## Scratch (Operation Poseidon's wip/): a fingerprint of a Front Line war, to
## check a change gives the same war to the bit: the war probe's war (both
## bases sending waves, 8 AI jets a side over the canyon road), with no timers
## in it, the world's state hashed every second and the hashes printed every
## minute. With "uncached", every vehicle works its orientation out afresh
## every time it's asked, as before vehicles kept it.
## Run: godot --headless --path . --script res://wip/war_hash_probe.gd -- [minutes] [uncached]
extends SceneTree

const TestWorlds = preload("res://tests/test_worlds.gd")
const DataFiles = preload("res://sim/data_files.gd")
const SimWorld = preload("res://sim/sim_world.gd")
const BaseCommand = preload("res://sim/pilots/base_command.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const Radio = preload("res://sim/pilots/ai/radio.gd")
const AIFights = preload("res://tests/ai_fights.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var minutes: float = float(args[0]) if args.size() > 0 else 2.0
	var uncached: bool = args.size() > 1 and args[1] == "uncached"
	var per_side: int = 8
	var world: RefCounted = SimWorld.new()
	world.terrain = TestWorlds.front_line_terrain()
	world.structures.configure(DataFiles.load_json(TestWorlds.FRONT_LINE_MAP))
	var waves: Dictionary = DataFiles.load_json("res://data/ground/waves.json")
	var map: Dictionary = DataFiles.load_json(TestWorlds.FRONT_LINE_MAP)
	var march: Dictionary = DataFiles.load_json("res://data/ground/columns.json")
	var sights: Dictionary = DataFiles.load_json("res://data/ground/sights.json")
	var hope: Dictionary = DataFiles.load_json("res://data/ground/hope.json")
	var bases: Array = []
	for name in ["airbase", "carrier"]:
		bases.append(BaseCommand.new().configure(name, waves, map, march, sights, hope))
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
	var trace := PackedInt64Array()
	var count: int = roundi(minutes * 60.0 * 120.0)
	var started: int = Time.get_ticks_msec()
	for tick in count:
		if uncached:
			for v in world.vehicles:
				v._turn_parts_changed = 1
		for base in bases:
			base.update(world)
		drives.resize(world.vehicles.size())
		BaseCommand.look_all(world, bases)
		for base in bases:
			base.control(drives)
		var inputs: Array = []
		for p in pilots:
			inputs.append(p.fly())
		world.step(inputs, drives)
		if tick % 120 == 119:
			trace.append(hash(var_to_bytes(world.snapshot())))
		if tick % 7200 == 7199:
			print("minute %d: %d vehicles, fingerprint %s" % [(tick + 1) / 7200, world.vehicles.size(),
				str(hash(var_to_bytes(trace)))])
	print("war fingerprint%s: %s over %d s of war (%.0f s to run)" % [" (orientations uncached)" if uncached else "",
		str(hash(var_to_bytes(trace))), count / 120, (Time.get_ticks_msec() - started) / 1000.0])
	quit()
