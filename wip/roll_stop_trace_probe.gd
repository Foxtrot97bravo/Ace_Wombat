extends SceneTree
## Traces one roll let go while pulling: the light fighter at a speed, half
## back stick and full roll for 1.5 s, then the roll stick centred with the
## pull held. Every 0.05 s: roll rate, the fly-by-wire's roll command, the
## angle of attack, the ailerons and rudder, and the sideslip.
## Args: speed m/s (default 160), pull (default 0.5).

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var v: float = float(args[0]) if args.size() > 0 else 160.0
	var pull: float = float(args[1]) if args.size() > 1 else 0.5
	var world: RefCounted = TestWorlds.airfield()
	world.add_jet(JetFactory.create("light_fighter"))
	var jet: RefCounted = world.jets[0]
	for p in jet.pylons.size():
		jet.load_store(p, "")
	var facing := Basis.looking_at(Vector3(0.0, 0.0, -1.0), Vector3.UP)
	jet.place(Vector3(0.0, 1500.0, 20000.0), Vector3(0.0, 0.0, -v), facing.get_rotation_quaternion())
	jet.core_spool = 0.85
	jet.measure(world)
	var lift_needed: float = jet.mass * SimConstants.GRAVITY / maxf(jet.dynamic_pressure * jet.wing_area, 1.0)
	var a: float = 0.0
	while a < 20.0 and jet.lift.at(a) * jet.lift_mach.at(jet.mach) < lift_needed:
		a += 0.05
	jet.orientation = (facing * Basis(Vector3.RIGHT, deg_to_rad(a))).get_rotation_quaternion()
	jet.measure(world)
	var packed := PackedFloat32Array()
	packed.resize(world.input_width())
	var inputs: RefCounted = SimInput.new()
	inputs.throttle = 0.8
	for t in 240:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
	inputs.pitch = pull
	inputs.roll = 1.0
	for t in 180 + 120:
		if t == 180:
			inputs.roll = 0.0
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		if t >= 168 and t % 6 == 0:
			var air: Vector3 = jet.orientation.inverse() * jet.velocity
			print("%5.2f s  %s  p %5.0f deg/s  command %5.0f  alpha %5.1f  G %4.1f  aileron %5.1f  rudder %5.1f  slip %5.1f  speed %3.0f" % [t / 120.0,
				"ROLL" if t < 180 else "let go", rad_to_deg(-jet.angular_velocity.z), rad_to_deg(jet.fbw_roll_command), rad_to_deg(jet.alpha), jet.load_factor,
				rad_to_deg(jet.aileron), rad_to_deg(jet.rudder), rad_to_deg(asin(clampf(air.x / jet.velocity.length(), -1.0, 1.0))), jet.velocity.length()])
	quit()
