extends SceneTree
## Tunes the fly-by-wire's pitch loop: for its two gains,
## steps full and part pulls from trimmed level flight at a range of speeds
## and two heights, holds them 2 s, lets go, and reports how fast the G
## comes on (90% of where it settles), how far it overshoots, the most G it
## ever pulls, how fast it lets go (back within 0.2 G of 1 G) and how far
## below 1 G it dips. Args: the pitch loop's two gains and its lead on the
## command's movement (default the jet's), airframe.

const TestWorlds = preload("res://tests/test_worlds.gd")
const JetFactory = preload("res://sim/jet_factory.gd")
const SimConstants = preload("res://sim/sim_constants.gd")
const SimInput = preload("res://sim/sim_input.gd")

var gain: float = -1.0
var rate_gain: float = -1.0
var lead: float = -1.0
var airframe: String = "light_fighter"


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() >= 2:
		gain = float(args[0])
		rate_gain = float(args[1])
	if args.size() >= 3:
		lead = float(args[2])
	if args.size() >= 4:
		airframe = args[3]
	var worst_rise: float = 0.0
	var worst_let_go: float = 0.0
	var worst_over: float = 0.0
	var most_g: float = 0.0
	var worst_dip: float = INF
	for altitude in [1500.0, 8000.0]:
		for v in [120.0, 160.0, 200.0, 250.0, 300.0]:
			for stick in [1.0, 0.3]:
				var r: Dictionary = _step(v, altitude, stick)
				print("%5.0f m %3.0f m/s pull %.1f: settles %.1f G, 90%% in %.2f s, overshoot %3.0f%%, most %.1f G; let go: back in %.2f s, dips to %.2f G" % [
					altitude, v, stick, r.settled, r.rise, r.over * 100.0, r.most, r.let_go, r.dip])
				worst_rise = maxf(worst_rise, r.rise)
				worst_let_go = maxf(worst_let_go, r.let_go)
				worst_over = maxf(worst_over, r.over)
				most_g = maxf(most_g, r.most)
				worst_dip = minf(worst_dip, r.dip)
	print("worst: 90%% in %.2f s, back in %.2f s, overshoot %.0f%%, most G %.2f, lowest after letting go %.2f G" % [worst_rise, worst_let_go, worst_over * 100.0, most_g, worst_dip])
	quit()


func _step(v: float, altitude: float, stick: float) -> Dictionary:
	var world: RefCounted = TestWorlds.airfield()
	world.add_jet(JetFactory.create(airframe))
	var jet: RefCounted = world.jets[0]
	if gain >= 0.0:
		jet.fbw_alpha_gain = gain
		jet.fbw_alpha_rate_gain = rate_gain
	if lead >= 0.0:
		jet.fbw_alpha_lead = lead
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
	inputs.throttle = 1.0
	for t in 240:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
	inputs.pitch = stick
	var gs := PackedFloat32Array()
	for t in 240:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		gs.append(jet.load_factor)
	# Where it settles: the G 0.6 s to 1 s in, before the speed bleeds far.
	var settled: float = 0.0
	for i in range(72, 120):
		settled += gs[i]
	settled /= 48.0
	var most: float = 0.0
	for g in gs:
		most = maxf(most, g)
	var rise: float = 2.0
	for i in gs.size():
		if gs[i] - 1.0 >= 0.9 * (settled - 1.0):
			rise = i / 120.0
			break
	var over: float = 0.0
	for i in 120:
		over = maxf(over, (gs[i] - settled) / maxf(settled - 1.0, 0.1))
	inputs.pitch = 0.0
	var let_go: float = 2.0
	var dip: float = INF
	for t in 240:
		inputs.write_to(packed, 0)
		world.step_flat(packed)
		dip = minf(dip, jet.load_factor)
		if let_go >= 2.0 and absf(jet.load_factor - 1.0) < 0.2:
			let_go = (t + 1) / 120.0
	return {"settled": settled, "rise": rise, "over": over, "most": most, "let_go": let_go, "dip": dip}
