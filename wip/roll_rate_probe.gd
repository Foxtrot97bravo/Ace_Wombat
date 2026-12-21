extends SceneTree
## The light fighter's roll rate at full side stick while holding G: how far
## the angle of attack pulls it below the rate the ailerons could hold. For
## each speed and G: the angle of attack, the steady roll rate, and its share
## of the instruments' roll_rate_available.

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const Hands = preload("res://sim/pilots/ai/hands.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var world: RefCounted = TestWorlds.airfield()
	world.add_jet(JetFactory.create("light_fighter"))
	var ai: Dictionary = DataFiles.load_json(Skill.AI_FILE)
	for v in [100.0, 120.0, 150.0, 200.0, 260.0]:
		for share in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var jet: RefCounted = world.jets[0]
			var forward := Vector3(0.0, 0.0, -1.0)
			for pylon in jet.pylons.size():
				jet.load_store(pylon, "")
			var facing := Basis.looking_at(forward, Vector3.UP)
			jet.place(Vector3(0.0, 4000.0, 0.0), forward * v, facing.get_rotation_quaternion())
			jet.core_spool = 0.85
			jet.measure(world)
			var pilot: RefCounted = AIPilot.new(world, 0, PackedInt32Array([0]), null, Skill.make(2, "turn_fighter", ai), {"seed": 7})
			var packed := PackedFloat32Array()
			packed.resize(world.input_width())
			var inputs: RefCounted = SimInput.new()
			var own: RefCounted = pilot.senses.look().own
			var g: float = 1.0 + share * maxf(own.g_available - 1.0, 0.0)
			var available: float = own.roll_rate_available
			var p_sum: float = 0.0
			var a_sum: float = 0.0
			var n: int = 0
			for t in 180:
				inputs.pitch = Hands.stick_for_g(own, g)
				inputs.roll = 1.0 if t >= 30 else 0.0
				inputs.throttle = 1.0
				inputs.write_to(packed, 0)
				world.step_flat(packed)
				own = pilot.senses.look().own
				if t >= 140:
					p_sum += -own.angular_velocity.z
					a_sum += own.alpha
					n += 1
			var p: float = p_sum / n
			var a: float = a_sum / n
			print("v %3.0f  G %3.1f  alpha %5.1f deg  roll %5.0f deg/s  available %4.0f deg/s  share %4.2f  (speed now %3.0f)" % [v, g, rad_to_deg(a), rad_to_deg(p), rad_to_deg(available), p / available, own.velocity.length()])
	quit()
