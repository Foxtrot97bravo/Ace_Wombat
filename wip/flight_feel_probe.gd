extends SceneTree
## How the light fighter answers the stick, assists on, measured straight
## from the sim (no keyboard ramp, no hands): from trimmed level flight at a
## range of speeds, a full pull, a small pull, the pull let go, a full roll
## and the roll let go, a roll while pulling, and the rudder. For each: how
## long it takes to build, how far it gets, how it settles.
## Args: airframe (default light_fighter), altitude (default 1500).

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")

var airframe: String = "light_fighter"
var altitude: float = 1500.0


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		airframe = args[0]
	if args.size() > 1:
		altitude = float(args[1])
	for v in [120.0, 160.0, 200.0, 250.0, 300.0]:
		print("--- %s at %.0f m/s (%.0f km/h), %.0f m" % [airframe, v, v * 3.6, altitude])
		_pull(v, 1.0)
		_pull(v, 0.3)
		_pull(v, 0.15)
		_roll(v, 1.0, 0.0)
		_roll(v, 0.3, 0.0)
		_roll(v, 1.0, 0.5)
		_rudder(v)
	quit()


func _jet_at(v: float) -> Array:
	var world: RefCounted = TestWorlds.airfield()
	world.add_jet(JetFactory.create(airframe))
	var jet: RefCounted = world.jets[0]
	for p in jet.pylons.size():
		jet.load_store(p, "")
	var facing := Basis.looking_at(Vector3(0.0, 0.0, -1.0), Vector3.UP)
	jet.place(Vector3(0.0, altitude, 20000.0), Vector3(0.0, 0.0, -v), facing.get_rotation_quaternion())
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
	# Settle hands off first, so the fly-by-wire has caught up with the jet.
	for t in 240:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
	return [world, jet, packed, inputs]


static func _bank(jet: RefCounted) -> float:
	var up: Vector3 = jet.orientation * Vector3.UP
	var right: Vector3 = jet.orientation * Vector3.RIGHT
	return atan2(-right.y, up.y)


## A pull of `stick` held 3 s, then let go for 2 s.
func _pull(v: float, stick: float) -> void:
	var s: Array = _jet_at(v)
	var world: RefCounted = s[0]
	var jet: RefCounted = s[1]
	var packed: PackedFloat32Array = s[2]
	var inputs: RefCounted = s[3]
	var gs := PackedFloat32Array()
	var peak_rate: float = 0.0
	var speed0: float = jet.velocity.length()
	inputs.pitch = stick
	for t in 360:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		gs.append(jet.load_factor)
		peak_rate = maxf(peak_rate, absf(jet.angular_velocity.x))
	var peak: float = 0.0
	for g in gs:
		peak = maxf(peak, g)
	var settled: float = gs[gs.size() - 1]
	var half_t: float = -1.0
	var ninety_t: float = -1.0
	for i in gs.size():
		if half_t < 0.0 and gs[i] - 1.0 >= 0.5 * (settled - 1.0):
			half_t = i / 120.0
		if ninety_t < 0.0 and gs[i] - 1.0 >= 0.9 * (settled - 1.0):
			ninety_t = i / 120.0
	var speed_after: float = jet.velocity.length()
	inputs.pitch = 0.0
	var back_t: float = -1.0
	var low: float = INF
	for t in 240:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		low = minf(low, jet.load_factor)
		if back_t < 0.0 and absf(jet.load_factor - 1.0) < 0.2:
			back_t = (t + 1) / 120.0
	print("  pull %.2f: %.1f G at 3 s (peak %.1f), half way in %.2f s, 90%% in %.2f s, pitch rate up to %.0f deg/s, speed %.0f -> %.0f m/s; let go: back to 1 G in %.2f s, lowest %.1f G" % [
		stick, settled, peak, half_t, ninety_t, rad_to_deg(peak_rate), speed0, speed_after, back_t, low])


## Full or part roll stick held 1.5 s (with `pull` of pitch), then let go.
func _roll(v: float, stick: float, pull: float) -> void:
	var s: Array = _jet_at(v)
	var world: RefCounted = s[0]
	var jet: RefCounted = s[1]
	var packed: PackedFloat32Array = s[2]
	var inputs: RefCounted = s[3]
	inputs.roll = stick
	inputs.pitch = pull
	var rates := PackedFloat32Array()
	var turned: float = 0.0
	var last: float = _bank(jet)
	var nose0: Vector3 = jet.orientation * Vector3.FORWARD
	for t in 180:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		rates.append(-jet.angular_velocity.z)
		var b: float = _bank(jet)
		turned += wrapf(b - last, -PI, PI)
		last = b
	var peak: float = 0.0
	for r in rates:
		peak = maxf(peak, r)
	var ninety_t: float = -1.0
	for i in rates.size():
		if ninety_t < 0.0 and rates[i] >= 0.9 * peak:
			ninety_t = i / 120.0
	var nose_moved: float = rad_to_deg(nose0.angle_to(jet.orientation * Vector3.FORWARD))
	inputs.roll = 0.0
	var after: float = 0.0
	var stop_t: float = -1.0
	var slip: float = 0.0
	for t in 240:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		# The roll after letting go, about the jet's own axis.
		after += -jet.angular_velocity.z / 120.0
		var air: Vector3 = jet.orientation.inverse() * jet.velocity
		slip = maxf(slip, absf(asin(clampf(air.x / jet.velocity.length(), -1.0, 1.0))))
		if stop_t < 0.0 and absf(jet.angular_velocity.z) < deg_to_rad(3.0):
			stop_t = (t + 1) / 120.0
	print("  roll %.1f%s: up to %.0f deg/s, 90%% of that in %.2f s, %.0f deg rolled in 1.5 s, nose swung %.0f deg; let go: stopped in %.2f s, rolled %+.0f deg more, sideslip up to %.1f deg" % [
		stick, " pulling %.1f" % pull if pull > 0.0 else "", rad_to_deg(peak), ninety_t, rad_to_deg(turned), nose_moved, stop_t, rad_to_deg(after), rad_to_deg(slip)])


## Full right rudder for 2 s.
func _rudder(v: float) -> void:
	var s: Array = _jet_at(v)
	var world: RefCounted = s[0]
	var jet: RefCounted = s[1]
	var packed: PackedFloat32Array = s[2]
	var inputs: RefCounted = s[3]
	var heading0: float = atan2(jet.velocity.x, -jet.velocity.z)
	inputs.yaw = 1.0
	var slip: float = 0.0
	for t in 240:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		var air: Vector3 = jet.orientation.inverse() * jet.velocity
		slip = maxf(slip, absf(asin(clampf(air.x / jet.velocity.length(), -1.0, 1.0))))
	var turned: float = rad_to_deg(wrapf(atan2(jet.velocity.x, -jet.velocity.z) - heading0, -PI, PI))
	print("  rudder: sideslip up to %.1f deg, heading %+.1f deg in 2 s, bank now %+.0f deg" % [rad_to_deg(slip), turned, rad_to_deg(_bank(jet))])
