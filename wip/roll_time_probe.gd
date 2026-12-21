extends SceneTree
## How long the light fighter really takes to roll to a bank under an AI
## pilot's hands, against what the brain's _roll_time predicts. Each case: a
## second and a bit of rolling right while pulling some G, to build up the
## angle of attack and a roll rate, then a roll to a bank `angle` away, the
## way it's rolling or against it, flown the way a pull-out flies it. Prints
## each case and the worst ratio of real to predicted.
## Args: "old" to call the brain's roll time with an unsigned angle;
## "trace v pull way angle" to print one case's roll every 6 ticks;
## "heavy" to fly the heavy interceptor.

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")
const DataFiles = preload("res://sim/data_files.gd")
const Skill = preload("res://sim/pilots/ai/skill.gd")
const AIPilot = preload("res://sim/pilots/ai/ai_pilot.gd")
const FlightCommand = preload("res://sim/pilots/ai/flight_command.gd")
const Hands = preload("res://sim/pilots/ai/hands.gd")

const LEAD_IN_S: float = 1.2

static var _trace: bool = false
const SETTLED: float = deg_to_rad(8.0)


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var old: bool = "old" in args
	var world: RefCounted = TestWorlds.airfield()
	world.add_jet(JetFactory.create("heavy_interceptor" if "heavy" in args else "light_fighter"))
	var ai: Dictionary = DataFiles.load_json(Skill.AI_FILE)
	var at: int = args.find("trace")
	if at >= 0:
		_trace = true
		var r: Dictionary = _case(world, Skill.make(2, "turn_fighter", ai), float(args[at + 1]), float(args[at + 2]), int(args[at + 3]), float(args[at + 4]), old)
		print(r)
		quit()
		return
	var worst: float = 0.0
	var worst_case: String = ""
	var cases: int = 0
	var late: int = 0
	for level in [0, 2]:
		for v in [100.0, 120.0, 150.0, 200.0, 260.0]:
			for pull in [0.0, 0.5, 0.95]:
				for way in [1, -1]:
					for angle in [1.0, 2.2, 3.0]:
						var r: Dictionary = _case(world, Skill.make(level, "turn_fighter", ai), v, pull, way, angle, old)
						cases += 1
						var ratio: float = r["real"] / maxf(r["predicted"], 0.01)
						if ratio > 1.0:
							late += 1
						var line: String = "%s v %3.0f (now %3.0f)  G %3.1f  alpha %4.1f  p0 %5.0f deg/s  roll %3.0f deg %s  predicted %4.2f s  real %4.2f s  ratio %4.2f" % [
							["rookie", "veteran", "ace"][level], v, r["speed"], r["g"], r["alpha"], r["p0"], rad_to_deg(angle), "with" if way > 0 else "AGAINST",
							r["predicted"], r["real"], ratio]
						print(line)
						if ratio > worst:
							worst = ratio
							worst_case = line
	print("%d cases, %d took longer than predicted; worst: %s" % [cases, late, worst_case])
	quit()


static func _case(world: RefCounted, skill: RefCounted, v: float, pull: float, way: int, angle: float, old: bool) -> Dictionary:
	var jet: RefCounted = world.jets[0]
	var forward := Vector3(0.0, 0.0, -1.0)
	for pylon in jet.pylons.size():
		jet.load_store(pylon, "")
	var facing := Basis.looking_at(forward, Vector3.UP)
	jet.place(Vector3(0.0, 3000.0, 0.0), forward * v, facing.get_rotation_quaternion())
	jet.core_spool = 0.85
	jet.measure(world)
	var lift_needed: float = jet.mass * SimConstants.GRAVITY / maxf(jet.dynamic_pressure * jet.wing_area, 1.0)
	var a: float = 0.0
	while a < 20.0 and jet.lift.at(a) * jet.lift_mach.at(jet.mach) < lift_needed:
		a += 0.05
	jet.orientation = (facing * Basis(Vector3.RIGHT, deg_to_rad(a))).get_rotation_quaternion()
	jet.measure(world)
	var pilot: RefCounted = AIPilot.new(world, 0, PackedInt32Array([0]), null, skill, {"seed": 7})
	var packed := PackedFloat32Array()
	packed.resize(world.input_width())
	var own: RefCounted
	for t in int(LEAD_IN_S * SimConstants.TICK_RATE):
		own = pilot.senses.look().own
		var cmd: RefCounted = FlightCommand.new()
		cmd.use_aim = false
		cmd.bank = Hands.bank_of(own.orientation) + 0.6
		cmd.g = 1.0 + pull * maxf(own.g_available - 1.0, 0.0)
		cmd.g_max = own.g_max
		cmd.throttle = 1.0
		pilot.brain.hands.fly(own, cmd).write_to(packed, 0)
		world.step_flat(packed)
	own = pilot.senses.look().own
	var bank_now: float = Hands.bank_of(own.orientation)
	var target: float = wrapf(bank_now + way * angle, -PI, PI)
	var error: float = wrapf(target - bank_now, -PI, PI)
	var predicted: float = pilot.brain._roll_time(own, absf(error)) if old else pilot.brain._roll_time(own, error)
	var info: Dictionary = {"speed": own.velocity.length(), "g": own.g, "alpha": rad_to_deg(own.alpha), "p0": rad_to_deg(-own.angular_velocity.z), "predicted": predicted}
	var t: int = 0
	while t < 8 * int(SimConstants.TICK_RATE):
		var cmd: RefCounted = FlightCommand.new()
		cmd.use_aim = false
		cmd.bank = target
		cmd.g = own.g_available
		cmd.g_max = own.g_max
		cmd.g_min = 0.0
		cmd.throttle = 1.0
		pilot.brain.hands.fly(own, cmd).write_to(packed, 0)
		world.step_flat(packed)
		t += 1
		own = pilot.senses.look().own
		if _trace and t % 6 == 0:
			print("  %4.2f s  error %5.0f  p %5.0f deg/s  alpha %5.1f  g %4.1f  speed %4.0f  stick roll %5.2f pitch %5.2f" % [t / 120.0,
				rad_to_deg(wrapf(target - Hands.bank_of(own.orientation), -PI, PI)), rad_to_deg(-own.angular_velocity.z), rad_to_deg(own.alpha), own.g,
				own.velocity.length(), packed[1], packed[0]])
		if absf(wrapf(target - Hands.bank_of(own.orientation), -PI, PI)) < SETTLED:
			break
	info["real"] = t / float(SimConstants.TICK_RATE)
	return info
