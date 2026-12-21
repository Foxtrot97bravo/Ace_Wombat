extends SceneTree
## An AI pilot flying level over parked trucks and vehicles: which its eyes
## pick up on each look over the ground, at what distance, and what a look
## costs.

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")


func _init() -> void:
	var world: RefCounted = TestWorlds.airfield()
	world.add_jet(JetFactory.create("light_fighter"))
	var kinds: Array = ["tank", "anti_air_vehicle", "scout_car", "supply_truck"]
	for k in 12:
		world.add_vehicle(kinds[k % 4], -1500.0 + 250.0 * k, -2000.0 - 400.0 * k, 0.0, 1)
	var truck_kind: String = "truck"
	for k in 6:
		world.add_truck(truck_kind, 1000.0 - 300.0 * k, -3000.0 - 700.0 * k, 0.0)
	var jet: RefCounted = world.jets[0]
	var facing := Basis.looking_at(Vector3(0.0, 0.0, -1.0), Vector3.UP)
	jet.place(Vector3(0.0, 1500.0, 2000.0), Vector3(0.0, 0.0, -200.0), facing.get_rotation_quaternion())
	jet.core_spool = 0.85
	jet.measure(world)
	var pilot: RefCounted = AIPilot.new(world, 0, PackedInt32Array([0]), null, Skill.make(2, "turn_fighter", DataFiles.load_json(Skill.AI_FILE)), {"seed": 3})
	var packed := PackedFloat32Array()
	packed.resize(world.input_width())
	var spent: int = 0
	var looks: int = 0
	for t in 120 * 40:
		var started: int = Time.get_ticks_usec()
		var picture: RefCounted = pilot.senses.look()
		spent += Time.get_ticks_usec() - started
		looks += 1
		if t % 240 == 0:
			var seen := PackedStringArray()
			for c in picture.ground:
				seen.append("%s %.1f km%s" % [c.what, (c.position - jet.position).length() / 1000.0, " WRECK" if c.dead else ""])
			print("%4.0f s at z %6.0f: %d on the ground in sight: %s" % [t / 120.0, jet.position.z, picture.ground.size(), ", ".join(seen)])
		pilot.brain.fly(picture).write_to(packed, 0)
		world.step_flat(packed)
	print("a look costs %.1f us on average" % [float(spent) / looks])
	quit()
