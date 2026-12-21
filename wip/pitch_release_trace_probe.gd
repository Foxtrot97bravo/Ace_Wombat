extends SceneTree
## Traces a full pull let go: the light fighter at a speed pulls full back
## stick for 2 s, then centres it. Every 0.05 s from just before the let go:
## the fly-by-wire's angle-of-attack command, the angle of attack, the G,
## the pitch rate and the elevator. Args: speed m/s (default 250), stick
## (default 1.0).

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var v: float = float(args[0]) if args.size() > 0 else 250.0
	var stick: float = float(args[1]) if args.size() > 1 else 1.0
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
	inputs.pitch = stick
	for t in 240 + 180:
		if t == 240:
			inputs.pitch = 0.0
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		if (t < 90 and t % 3 == 0) or (t >= 228 and t % 6 == 0 and t < 372):
			print("%5.2f s  %s  alpha command %5.1f  alpha %5.1f  G %4.1f  pitch rate %5.1f deg/s  elevator %5.1f  trim %+.3f" % [t / 120.0, "PULL" if t < 240 else "let go",
				rad_to_deg(jet.fbw_alpha_command), rad_to_deg(jet.alpha), jet.load_factor, rad_to_deg(jet.angular_velocity.x), rad_to_deg(jet.elevator), jet.fbw_trim])
	quit()
